unit WlxViewer;

interface

uses Winapi.Windows, System.Types, PdfRenderService, WlxToolbar;

type
  TWlxViewer = class
  private
    FWindow: HWND;
    FService: TPdfRenderService;
    FRequest: TPdfRequest;
    FNavigation: TPdfNavigationGate;
    FScrollTarget: Integer;
    FResult: TPdfResult;
    FBitmap: TObject;
    FToolbar: TWlxToolbar;
    FHighlightTile: TObject;
    FMatchPage: Integer;
    FHotButton, FPressedButton: Integer;
    FScrollX, FScrollY, FAnchor, FCaret, FMatchStart, FMatchLength: Integer;
    FPasswordAttempts: Integer;
    FError: string;
    FDark, FClosing: Boolean;
    function Dpi: Integer;
    function ToolbarHeight: Integer;
    procedure ExecuteToolbar(AButton: Integer);
    procedure Submit;
    procedure Navigate(ADirection: Integer; AToEnd: Boolean);
    procedure ApplyResult(const AResult: TPdfResult);
    procedure UpdateScroll;
    procedure Scroll(AHorizontal: Boolean; ACode: Integer);
    procedure Paint;
    procedure InvalidateToolbar;
    procedure InvalidatePage;
    function CharacterAt(X, Y: Integer): Integer;
    function SelectedText: string;
    function WaitForResult(out AResult: TPdfResult): Boolean;
  public
    constructor Create(AParent: HWND; const AFileName: string; AFlags: Integer);
    destructor Destroy; override;
    function Load(const AFileName: string; AFlags: Integer): Boolean;
    function Search(const AText: string; AFlags: Integer): Integer;
    function Command(ACommand, AParameter: Integer): Integer;
    function WindowMessage(AMessage: UINT; AWParam: WPARAM; ALParam: LPARAM): LRESULT;
    property Window: HWND read FWindow;
  end;

function ViewerFromWindow(AWindow: HWND): TWlxViewer;

implementation

uses Winapi.Messages, System.SysUtils, System.Classes, System.Math, Vcl.Graphics, Vcl.Direct2D,
  PdfZoom, PdfHighlights;

const
  VIEW_CLASS = 'TriplumPDF.WlxViewer';
  TIMER_POLL = 1;
  LIST_OK = 0;
  LIST_ERROR = 1;
  LC_COPY = 1;
  LC_NEWPARAMS = 2;
  LC_SELECTALL = 3;
  LC_SETPERCENT = 4;
  LCP_DARKMODE = 128;
  LCS_MATCHCASE = 2;
  LCS_WHOLEWORDS = 4;
  LCS_BACKWARDS = 8;
  LCS_FINDFIRST = 1;
  PASSWORD_DIALOG = 101;
  PASSWORD_EDIT = 102;

function PasswordDialogProc(AWindow: HWND; AMessage: UINT; AWParam: WPARAM; ALParam: LPARAM): INT_PTR; stdcall;
var
  Count: Integer;
  Value: string;
begin
  Result := 0;
  if AMessage = WM_INITDIALOG then
  begin
    SetWindowLongPtr(AWindow, DWLP_USER, ALParam);
    SetFocus(GetDlgItem(AWindow, PASSWORD_EDIT));
    Exit(0);
  end;
  if AMessage <> WM_COMMAND then Exit;
  case LoWord(AWParam) of
    IDOK:
      begin
        Count := GetWindowTextLength(GetDlgItem(AWindow, PASSWORD_EDIT));
        SetLength(Value, Count + 1);
        GetDlgItemText(AWindow, PASSWORD_EDIT, PChar(Value), Count + 1);
        SetLength(Value, Count);
        if GetWindowLongPtr(AWindow, DWLP_USER) <> 0 then
          PString(GetWindowLongPtr(AWindow, DWLP_USER))^ := Value;
        EndDialog(AWindow, IDOK);
      end;
    IDCANCEL: EndDialog(AWindow, IDCANCEL);
  else
    Exit;
  end;
  Result := 1;
end;

function ViewerFromWindow(AWindow: HWND): TWlxViewer;
begin
  Result := nil;
  if IsWindow(AWindow) then
    Result := TWlxViewer(Pointer(GetWindowLongPtr(AWindow, GWLP_USERDATA)));
end;

function ViewerProc(AWindow: HWND; AMessage: UINT; AWParam: WPARAM; ALParam: LPARAM): LRESULT; stdcall;
var
  Viewer: TWlxViewer;
begin
  Viewer := ViewerFromWindow(AWindow);
  if AMessage = WM_NCCREATE then
  begin
    Viewer := TWlxViewer(PCREATESTRUCT(ALParam)^.lpCreateParams);
    Viewer.FWindow := AWindow;
    SetWindowLongPtr(AWindow, GWLP_USERDATA, LONG_PTR(Viewer));
  end;
  if Viewer = nil then
    Exit(DefWindowProc(AWindow, AMessage, AWParam, ALParam));
  try
    Result := Viewer.WindowMessage(AMessage, AWParam, ALParam);
  except
    Result := DefWindowProc(AWindow, AMessage, AWParam, ALParam);
  end;
  if AMessage = WM_NCDESTROY then
  begin
    SetWindowLongPtr(AWindow, GWLP_USERDATA, 0);
    Viewer.FWindow := 0;
    if not Viewer.FClosing then
      Viewer.Free;
  end;
end;

procedure RegisterViewerClass;
var
  WC: WNDCLASSEX;
begin
  FillChar(WC, SizeOf(WC), 0);
  WC.cbSize := SizeOf(WC);
  WC.lpfnWndProc := @ViewerProc;
  WC.hInstance := HInstance;
  WC.hCursor := LoadCursor(0, IDC_ARROW);
  WC.lpszClassName := VIEW_CLASS;
  if (RegisterClassEx(WC) = 0) and (GetLastError <> ERROR_CLASS_ALREADY_EXISTS) then
    RaiseLastOSError;
end;

constructor TWlxViewer.Create(AParent: HWND; const AFileName: string; AFlags: Integer);
var
  R: TRect;
begin
  inherited Create;
  FHotButton := -1;
  FPressedButton := -1;
  FToolbar := TWlxToolbar.Create;
  FHighlightTile := TBitmap.Create;
  TBitmap(FHighlightTile).SetSize(1, 1);
  FMatchPage := -1;
  FAnchor := -1;
  FCaret := -1;
  FMatchStart := -1;
  FBitmap := TBitmap.Create;
  TBitmap(FBitmap).PixelFormat := pf32bit;
  FService := TPdfRenderService.Create;
  RegisterViewerClass;
  GetClientRect(AParent, R);
  if CreateWindowEx(0, VIEW_CLASS, '', WS_CHILD or WS_VISIBLE or WS_TABSTOP or WS_VSCROLL or WS_HSCROLL,
    0, 0, R.Width, R.Height, AParent, 0, HInstance, Self) = 0 then
    RaiseLastOSError;
  SetTimer(FWindow, TIMER_POLL, 30, nil);
  if not Load(AFileName, AFlags) then
    raise Exception.Create('Cannot open PDF file.');
end;

destructor TWlxViewer.Destroy;
begin
  FClosing := True;
  if FWindow <> 0 then
  begin
    KillTimer(FWindow, TIMER_POLL);
    DestroyWindow(FWindow);
  end;
  FService.Free;
  FBitmap.Free;
  FToolbar.Free;
  FHighlightTile.Free;
  inherited;
end;

function TWlxViewer.Load(const AFileName: string; AFlags: Integer): Boolean;
var
  Stream: TFileStream;
  Header: array[0..1023] of AnsiChar;
  HeaderText: AnsiString;
  Count: Integer;
begin
  Result := False;
  try
    Stream := TFileStream.Create(AFileName, fmOpenRead or fmShareDenyNone);
    try
      Count := Stream.Read(Header, SizeOf(Header));
      SetString(HeaderText, PAnsiChar(@Header[0]), Count);
      if Pos('%PDF-', HeaderText) = 0 then
        Exit;
    finally
      Stream.Free;
    end;
    FRequest := Default(TPdfRequest);
    FRequest.FileName := AFileName;
    FRequest.Fit := pfPage;
    FRequest.Zoom := 100;
    FRequest.CopyPage := True;
    FDark := (AFlags and LCP_DARKMODE) <> 0;
    FToolbar.SetDark(FDark);
    FResult := Default(TPdfResult);
    FError := '';
    FAnchor := -1;
    FCaret := -1;
    FMatchPage := -1;
    FMatchStart := -1;
    FMatchLength := 0;
    FPasswordAttempts := 0;
    FScrollX := 0;
    FScrollY := 0;
    FScrollTarget := 0;
    TBitmap(FBitmap).SetSize(0, 0);
    Submit;
    Result := True;
  except
    Result := False;
  end;
end;

function TWlxViewer.Dpi: Integer;
type
  TGetWindowDpi = function(Wnd: HWND): UINT; stdcall;
var
  Proc: TGetWindowDpi;
begin
  Result := 96;
  Proc := TGetWindowDpi(GetProcAddress(GetModuleHandle('user32.dll'), 'GetDpiForWindow'));
  if Assigned(Proc) and (FWindow <> 0) then Result := Proc(FWindow);
  if Result <= 0 then Result := 96;
end;

function TWlxViewer.ToolbarHeight: Integer;
begin
  if Assigned(FToolbar) then Result := FToolbar.Height(Dpi) else Result := 0;
end;

procedure TWlxViewer.ExecuteToolbar(AButton: Integer);
begin
  if FResult.PageCount <= 0 then Exit;
  if AButton in [0, 1] then
  begin
    if AButton = 0 then Navigate(-1, False) else Navigate(1, False);
    Exit;
  end;
  FScrollTarget := 0;
  FRequest.SearchDirection := 0;
  FAnchor := -1;
  FCaret := -1;
  case AButton of
    2, 3:
      begin
        if FRequest.Fit <> pfZoom then FRequest.Zoom := Max(25, FResult.ZoomPercent);
        if AButton = 2 then FRequest.Zoom := NextZoomLevel(FRequest.Zoom, 25, 1)
        else FRequest.Zoom := NextZoomLevel(FRequest.Zoom, 25, -1);
        FRequest.Fit := pfZoom;
      end;
    4: begin FRequest.Fit := pfZoom; FRequest.Zoom := 100; end;
    5: FRequest.Fit := pfPage;
    6: FRequest.Fit := pfWidth;
    7: FRequest.Rotation := (FRequest.Rotation + 1) mod 4;
  else
    Exit;
  end;
  Submit;
end;

procedure TWlxViewer.Submit;
var
  R: TRect;
begin
  if FWindow = 0 then
    Exit;
  FNavigation.Cancel;
  GetClientRect(FWindow, R);
  FRequest.ViewWidth := Max(1, R.Width);
  FRequest.ViewHeight := Max(1, R.Height - ToolbarHeight);
  Inc(FRequest.Serial);
  FService.Submit(FRequest);
end;

procedure TWlxViewer.Navigate(ADirection: Integer; AToEnd: Boolean);
var
  Page: Integer;
begin
  if FResult.PageCount <= 0 then Exit;
  Page := EnsureRange(FRequest.Page + ADirection, 0, FResult.PageCount - 1);
  if Page = FRequest.Page then Exit;
  FRequest.Page := Page;
  FRequest.SearchDirection := 0;
  FAnchor := -1;
  FCaret := -1;
  if AToEnd then FScrollTarget := -1 else FScrollTarget := 1;
  if FNavigation.Request(GetTickCount64) then
    Submit
  else
    Inc(FRequest.Serial);
end;

procedure TWlxViewer.ApplyResult(const AResult: TPdfResult);
var
  Y: Integer;
  R: TRect;
  Bitmap: TBitmap;
  Password: string;
  ToolbarChanged: Boolean;
begin
  ToolbarChanged := (FResult.Page <> AResult.Page) or (FResult.PageCount <> AResult.PageCount) or
    (FResult.ZoomPercent <> AResult.ZoomPercent);
  FError := AResult.Error;
  if (AResult.ErrorCode = 4) and (FPasswordAttempts < 3) then
  begin
    Inc(FPasswordAttempts);
    if DialogBoxParam(HInstance, MakeIntResource(PASSWORD_DIALOG), FWindow, @PasswordDialogProc,
      LPARAM(@Password)) = IDOK then
    begin
      FRequest.Password := Password;
      Password := '';
      Submit;
      Exit;
    end;
  end;
  if FError = '' then
  begin
    FResult := AResult;
    FRequest.Page := AResult.Page;
    Bitmap := TBitmap(FBitmap);
    Bitmap.SetSize(AResult.Width, AResult.Height);
    if Length(AResult.Pixels) = Int64(AResult.Width) * AResult.Height * 4 then
      for Y := 0 to AResult.Height - 1 do
        Move(AResult.Pixels[NativeInt(Y) * AResult.Width * 4], Bitmap.ScanLine[Y]^, AResult.Width * 4);
    FResult.Pixels := nil;
    if FScrollTarget <> 0 then
    begin
      GetClientRect(FWindow, R);
      if FScrollTarget < 0 then
        FScrollY := Max(0, Bitmap.Height - (R.Height - ToolbarHeight))
      else
        FScrollY := 0;
      FScrollTarget := 0;
    end;
    if FRequest.SearchDirection <> 0 then
    begin
      FMatchPage := AResult.Page;
      FMatchStart := AResult.MatchStart;
      FMatchLength := AResult.MatchLength;
      FAnchor := -1;
      FCaret := -1;
      FRequest.SearchDirection := 0;
      if (FMatchStart >= 0) and (FMatchStart < Length(FResult.Characters)) then
        FScrollY := FResult.Characters[FMatchStart].Bounds.Top;
    end;
    PostMessage(GetParent(FWindow), WM_COMMAND, MakeLong(Min(100, (FRequest.Page + 1) * 100 div
      Max(1, FResult.PageCount)), $FFFE), LPARAM(FWindow));
  end;
  UpdateScroll;
  InvalidatePage;
  if ToolbarChanged then InvalidateToolbar;
end;

procedure TWlxViewer.UpdateScroll;
var
  R: TRect;
  Info: TScrollInfo;
  Bitmap: TBitmap;
  procedure ApplyBar(ABar: Integer);
  var
    Current: TScrollInfo;
  begin
    FillChar(Current, SizeOf(Current), 0);
    Current.cbSize := SizeOf(Current);
    Current.fMask := SIF_RANGE or SIF_PAGE or SIF_POS;
    if GetScrollInfo(FWindow, ABar, Current) and (Current.nMin = Info.nMin) and
      (Current.nMax = Info.nMax) and (Current.nPage = Info.nPage) and (Current.nPos = Info.nPos) then Exit;
    SetScrollInfo(FWindow, ABar, Info, True);
  end;
begin
  GetClientRect(FWindow, R);
  Bitmap := TBitmap(FBitmap);
  FScrollX := EnsureRange(FScrollX, 0, Max(0, Bitmap.Width - R.Width));
  FScrollY := EnsureRange(FScrollY, 0, Max(0, Bitmap.Height - (R.Height - ToolbarHeight)));
  FillChar(Info, SizeOf(Info), 0);
  Info.cbSize := SizeOf(Info);
  Info.fMask := SIF_RANGE or SIF_PAGE or SIF_POS;
  Info.nMin := 0;
  Info.nMax := Max(0, Bitmap.Width - 1);
  Info.nPage := Max(1, R.Width);
  Info.nPos := FScrollX;
  ApplyBar(SB_HORZ);
  Info.nMax := Max(0, Bitmap.Height - 1);
  Info.nPage := Max(1, R.Height - ToolbarHeight);
  Info.nPos := FScrollY;
  ApplyBar(SB_VERT);
end;

procedure TWlxViewer.Scroll(AHorizontal: Boolean; ACode: Integer);
var
  Info: TScrollInfo;
  Bar, PosValue: Integer;
begin
  if AHorizontal then Bar := SB_HORZ else Bar := SB_VERT;
  FillChar(Info, SizeOf(Info), 0);
  Info.cbSize := SizeOf(Info);
  Info.fMask := SIF_ALL;
  GetScrollInfo(FWindow, Bar, Info);
  PosValue := Info.nPos;
  case ACode of
    SB_LINEUP: Dec(PosValue, 40);
    SB_LINEDOWN: Inc(PosValue, 40);
    SB_PAGEUP: Dec(PosValue, Max(1, Integer(Info.nPage)));
    SB_PAGEDOWN: Inc(PosValue, Max(1, Integer(Info.nPage)));
    SB_THUMBPOSITION, SB_THUMBTRACK: PosValue := Info.nTrackPos;
    SB_TOP: PosValue := 0;
    SB_BOTTOM: PosValue := Info.nMax;
  else
    Exit;
  end;
  PosValue := EnsureRange(PosValue, Info.nMin, Max(Info.nMin, Info.nMax - Integer(Info.nPage) + 1));
  if (AHorizontal and (PosValue = FScrollX)) or (not AHorizontal and (PosValue = FScrollY)) then Exit;
  if AHorizontal then FScrollX := PosValue else FScrollY := PosValue;
  UpdateScroll;
  InvalidatePage;
end;

procedure TWlxViewer.InvalidatePage;
var
  R: TRect;
begin
  if (FWindow = 0) or not GetClientRect(FWindow, R) then Exit;
  R.Top := Min(R.Bottom, ToolbarHeight);
  if R.Top < R.Bottom then InvalidateRect(FWindow, @R, False);
end;

procedure TWlxViewer.InvalidateToolbar;
var
  R: TRect;
begin
  if (FWindow = 0) or not GetClientRect(FWindow, R) then Exit;
  R.Bottom := Min(R.Bottom, ToolbarHeight);
  InvalidateRect(FWindow, @R, False);
end;

procedure TWlxViewer.Paint;
var
  PS: TPaintStruct;
  DC: HDC;
  R, ClientBounds: TRect;
  Bitmap: TBitmap;
  D2D: TDirect2DCanvas;
  X, Y, First, Last: Integer;
  Match: TPdfMatch;
  FocusStart: Integer;
  Brush: HBRUSH;
  SavedDC, PageDC: Integer;
begin
  PageDC := 0;
  DC := BeginPaint(FWindow, PS);
  try
    GetClientRect(FWindow, ClientBounds);
    if PS.rcPaint.Bottom <= ToolbarHeight then Exit;
    PageDC := SaveDC(DC);
    if PageDC <> 0 then
      IntersectClipRect(DC, 0, ToolbarHeight, ClientBounds.Right, ClientBounds.Bottom);
    R := ClientBounds;
    Bitmap := TBitmap(FBitmap);
    X := Max(0, (R.Width - Bitmap.Width) div 2) - FScrollX;
    Y := ToolbarHeight + Max(0, (R.Height - ToolbarHeight - Bitmap.Height) div 2) - FScrollY;
    SavedDC := SaveDC(DC);
    try
      if not Bitmap.Empty and (SavedDC <> 0) then
        ExcludeClipRect(DC, X, Y, X + Bitmap.Width, Y + Bitmap.Height);
      if FDark then Brush := CreateSolidBrush(RGB(48, 48, 48))
      else Brush := CreateSolidBrush(RGB(232, 232, 232));
      FillRect(DC, R, Brush);
      DeleteObject(Brush);
    finally
      if SavedDC <> 0 then RestoreDC(DC, SavedDC);
    end;
    if Bitmap.Empty then
    begin
      if FError <> '' then
      begin
        SetBkMode(DC, TRANSPARENT);
        if FDark then SetTextColor(DC, RGB(240, 240, 240))
        else SetTextColor(DC, GetSysColor(COLOR_WINDOWTEXT));
        DrawText(DC, PChar(FError), -1, R, DT_CENTER or DT_VCENTER or DT_SINGLELINE);
      end;
      Exit;
    end;
    try
      if (PS.rcPaint.Top < ToolbarHeight) and TDirect2DCanvas.Supported then
      begin
        D2D := TDirect2DCanvas.Create(DC, R);
        try
          D2D.BeginDraw;
          try
            D2D.Draw(X, Y, Bitmap);
          finally
            D2D.EndDraw;
          end;
        finally
          D2D.Free;
        end;
      end
      else
        BitBlt(DC, X, Y, Bitmap.Width, Bitmap.Height, Bitmap.Canvas.Handle, 0, 0, SRCCOPY);
    except
      BitBlt(DC, X, Y, Bitmap.Width, Bitmap.Height, Bitmap.Canvas.Handle, 0, 0, SRCCOPY);
    end;
    FocusStart := -1;
    if FMatchPage = FResult.Page then FocusStart := FMatchStart;
    for Match in FResult.Matches do
      if Match.Start <> FocusStart then
        DrawPdfHighlight(DC, TBitmap(FHighlightTile), FResult.Characters, Match.Start, Match.Length,
          RGB(255, 235, 140), Odd(FResult.Rotation), X, Y);
    for Match in FResult.Matches do
      if Match.Start = FocusStart then
        DrawPdfHighlight(DC, TBitmap(FHighlightTile), FResult.Characters, Match.Start, Match.Length,
          RGB(255, 185, 65), Odd(FResult.Rotation), X, Y);
    if (FAnchor >= 0) and (FCaret >= 0) then
    begin
      First := Min(FAnchor, FCaret);
      Last := Max(FAnchor, FCaret);
      DrawPdfHighlight(DC, TBitmap(FHighlightTile), FResult.Characters, First, Last - First,
        RGB(175, 215, 255), Odd(FResult.Rotation), X, Y);
    end;
  finally
    try
      if (PS.rcPaint.Bottom > ToolbarHeight) and (PageDC <> 0) then RestoreDC(DC, PageDC);
      if Assigned(FToolbar) and (PS.rcPaint.Top < ToolbarHeight) then
        FToolbar.Draw(DC, ClientBounds, Dpi, FResult.Page, FResult.PageCount,
          FResult.ZoomPercent, FHotButton, FRequest.Fit);
    finally
      EndPaint(FWindow, PS);
    end;
  end;
end;

function TWlxViewer.CharacterAt(X, Y: Integer): Integer;
var
  R: TRect;
  I: Integer;
begin
  Result := -1;
  GetClientRect(FWindow, R);
  if Y < ToolbarHeight then Exit;
  X := X + FScrollX - Max(0, (R.Width - TBitmap(FBitmap).Width) div 2);
  Y := Y - ToolbarHeight + FScrollY - Max(0, (R.Height - ToolbarHeight - TBitmap(FBitmap).Height) div 2);
  for I := 0 to High(FResult.Characters) do
    if PtInRect(FResult.Characters[I].Bounds, Point(X, Y)) then
      Exit(I);
end;

function TWlxViewer.SelectedText: string;
var
  I: Integer;
begin
  Result := '';
  if (FAnchor < 0) or (FCaret < 0) then Exit;
  for I := Min(FAnchor, FCaret) to Min(Max(FAnchor, FCaret), Length(FResult.Characters)) - 1 do
    Result := Result + FResult.Characters[I].Text;
end;

function TWlxViewer.WaitForResult(out AResult: TPdfResult): Boolean;
var
  Started: UInt64;
begin
  Started := GetTickCount64;
  repeat
    if FService.TakeResult(AResult) and (AResult.Serial = FRequest.Serial) then
      Exit(AResult.Error = '');
    Sleep(1);
  until GetTickCount64 - Started > 15000;
  Result := False;
end;

function TWlxViewer.Search(const AText: string; AFlags: Integer): Integer;
var
  Response: TPdfResult;
begin
  Result := LIST_ERROR;
  if AText = '' then Exit;
  FScrollTarget := 0;
  FRequest.Query := AText;
  FRequest.SearchFlags := 0;
  if (AFlags and LCS_MATCHCASE) <> 0 then FRequest.SearchFlags := FRequest.SearchFlags or 1;
  if (AFlags and LCS_WHOLEWORDS) <> 0 then FRequest.SearchFlags := FRequest.SearchFlags or 2;
  if (AFlags and LCS_BACKWARDS) <> 0 then FRequest.SearchDirection := -1
  else FRequest.SearchDirection := 1;
  if (AFlags and LCS_FINDFIRST) <> 0 then
  begin
    FRequest.Page := 0;
    if FRequest.SearchDirection < 0 then FRequest.SearchStart := -1
    else FRequest.SearchStart := 0;
  end
  else if FRequest.SearchDirection > 0 then
    FRequest.SearchStart := Max(0, FMatchStart + FMatchLength)
  else
    FRequest.SearchStart := FMatchStart - 1;
  FRequest.CopyPage := True;
  Submit;
  if WaitForResult(Response) then
  begin
    ApplyResult(Response);
    if Response.MatchCount > 0 then Result := LIST_OK;
  end;
end;

function TWlxViewer.Command(ACommand, AParameter: Integer): Integer;
var
  Text: string;
  Mem: HGLOBAL;
  Ptr: Pointer;
begin
  Result := LIST_OK;
  case ACommand of
    LC_COPY:
      begin
        Text := SelectedText;
        if Text = '' then Exit(LIST_ERROR);
        Mem := GlobalAlloc(GMEM_MOVEABLE, (Length(Text) + 1) * SizeOf(Char));
        if Mem = 0 then Exit(LIST_ERROR);
        Ptr := GlobalLock(Mem);
        if Ptr = nil then begin GlobalFree(Mem); Exit(LIST_ERROR); end;
        Move(PChar(Text)^, Ptr^, (Length(Text) + 1) * SizeOf(Char));
        GlobalUnlock(Mem);
        if not OpenClipboard(FWindow) then begin GlobalFree(Mem); Exit(LIST_ERROR); end;
        try
          if not EmptyClipboard then begin GlobalFree(Mem); Exit(LIST_ERROR); end;
          if SetClipboardData(CF_UNICODETEXT, Mem) = 0 then
          begin
            GlobalFree(Mem);
            Exit(LIST_ERROR);
          end;
        finally
          CloseClipboard;
        end;
      end;
    LC_NEWPARAMS:
      begin
        FDark := (AParameter and LCP_DARKMODE) <> 0;
        FToolbar.SetDark(FDark);
        InvalidateRect(FWindow, nil, False);
      end;
    LC_SELECTALL:
      begin
        FAnchor := 0;
        FCaret := Length(FResult.Characters);
        InvalidateRect(FWindow, nil, False);
      end;
    LC_SETPERCENT:
      begin
        if FResult.PageCount > 0 then
        begin
          FRequest.Page := Min(FResult.PageCount - 1, EnsureRange(AParameter, 0, 100) * FResult.PageCount div 100);
          FRequest.SearchDirection := 0;
          FScrollY := 0;
          FAnchor := -1;
          FCaret := -1;
          Submit;
        end;
      end;
  else
    Result := LIST_ERROR;
  end;
end;

function TWlxViewer.WindowMessage(AMessage: UINT; AWParam: WPARAM; ALParam: LPARAM): LRESULT;
var
  Response: TPdfResult;
  R: TRect;
  Delta, Direction, Index, Button: Integer;
  Track: TTrackMouseEvent;
begin
  Result := 0;
  case AMessage of
    WM_ERASEBKGND: Exit(1);
    WM_PAINT: Paint;
    WM_SIZE:
      if Assigned(FService) and (FRequest.FileName <> '') then Submit;
    WM_TIMER:
      if AWParam = TIMER_POLL then
      begin
        if FNavigation.TakeDue(GetTickCount64) then Submit;
        if FService.TakeResult(Response) and (Response.Serial = FRequest.Serial) then
          ApplyResult(Response);
      end;
    WM_HSCROLL: Scroll(True, LoWord(AWParam));
    WM_VSCROLL: Scroll(False, LoWord(AWParam));
    WM_SETFOCUS: ;
    WM_LBUTTONDOWN:
      begin
        SetFocus(FWindow);
        Button := FToolbar.HitTest(SmallInt(LoWord(ALParam)), SmallInt(HiWord(ALParam)), Dpi);
        if Button >= 0 then
        begin
          FPressedButton := Button;
          FHotButton := Button;
          SetCapture(FWindow);
          InvalidateToolbar;
          Exit;
        end;
        FAnchor := CharacterAt(SmallInt(LoWord(ALParam)), SmallInt(HiWord(ALParam)));
        FCaret := FAnchor;
        SetCapture(FWindow);
      end;
    WM_MOUSEMOVE:
      begin
        Button := FToolbar.HitTest(SmallInt(LoWord(ALParam)), SmallInt(HiWord(ALParam)), Dpi);
        if Button <> FHotButton then
        begin
          FHotButton := Button;
          InvalidateToolbar;
        end;
        FillChar(Track, SizeOf(Track), 0);
        Track.cbSize := SizeOf(Track);
        Track.dwFlags := TME_LEAVE;
        Track.hwndTrack := FWindow;
        TrackMouseEvent(Track);
        if (GetCapture = FWindow) and (FPressedButton < 0) then
        begin
          Index := CharacterAt(SmallInt(LoWord(ALParam)), SmallInt(HiWord(ALParam)));
          if Index >= 0 then FCaret := Index + 1;
          InvalidatePage;
        end;
      end;
    WM_MOUSELEAVE:
      begin
        FHotButton := -1;
        InvalidateToolbar;
      end;
    WM_CAPTURECHANGED:
      FPressedButton := -1;
    WM_LBUTTONUP:
      begin
        Button := FPressedButton;
        FPressedButton := -1;
        if GetCapture = FWindow then ReleaseCapture;
        if (Button >= 0) and (Button = FToolbar.HitTest(SmallInt(LoWord(ALParam)), SmallInt(HiWord(ALParam)), Dpi)) then
          ExecuteToolbar(Button);
        InvalidateToolbar;
      end;
    WM_MOUSEWHEEL, WM_KEYDOWN:
      begin
        Direction := 0;
        if AMessage = WM_MOUSEWHEEL then
        begin
          Delta := SmallInt(HiWord(AWParam));
          if Delta > 0 then Direction := -1 else if Delta < 0 then Direction := 1;
          if Direction = 0 then Exit;
          if (LoWord(AWParam) and MK_CONTROL) <> 0 then
          begin
            if FRequest.Fit = pfZoom then Index := FRequest.Zoom else Index := Max(25, FResult.ZoomPercent);
            Index := NextZoomLevel(Index, 25, -Direction);
            if (FRequest.Fit = pfZoom) and (Index = FRequest.Zoom) then Exit;
            FRequest.Zoom := Index;
            FRequest.Fit := pfZoom;
            FRequest.SearchDirection := 0;
            Submit;
            Exit;
          end;
          GetClientRect(FWindow, R);
          if (Direction < 0) and (FScrollY > 0) then
          begin
            Scroll(False, SB_LINEUP);
            Exit;
          end;
          if (Direction > 0) and (FScrollY < Max(0, TBitmap(FBitmap).Height - (R.Height - ToolbarHeight))) then
          begin
            Scroll(False, SB_LINEDOWN);
            Exit;
          end;
          if Direction <> 0 then Navigate(Direction, Direction < 0);
          Exit;
        end
        else
          case AWParam of
            VK_PRIOR: Direction := -1;
            VK_NEXT: Direction := 1;
            VK_UP: begin Scroll(False, SB_LINEUP); Exit; end;
            VK_DOWN: begin Scroll(False, SB_LINEDOWN); Exit; end;
            Ord('C'): if GetKeyState(VK_CONTROL) < 0 then begin Command(LC_COPY, 0); Exit; end;
            Ord('A'): if GetKeyState(VK_CONTROL) < 0 then begin Command(LC_SELECTALL, 0); Exit; end;
          end;
        if Direction <> 0 then Navigate(Direction, False);
      end;
  else
    Result := DefWindowProc(FWindow, AMessage, AWParam, ALParam);
  end;
end;

end.
