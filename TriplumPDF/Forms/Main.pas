unit Main;

interface

uses
  Winapi.Messages, System.Classes, System.Actions, System.Types, Vcl.Forms, Vcl.Controls, Vcl.ActnList,
  Vcl.ExtCtrls, Vcl.StdCtrls, Vcl.Menus, Vcl.Graphics, Vcl.ComCtrls, Vcl.Buttons, PdfRenderService, PdfView,
  AppMainForm, AppSettingsForm;

type
  TMainForm = class(TAppMainForm)
  private
    FService: TPdfRenderService;
    FView: TPdfView;
    FScroll: TScrollBox;
    FSearchPanel: TPanel;
    FSearch: TEdit;
    FSearchCount: TStaticText;
    FSearchPrevious, FSearchNext: TSpeedButton;
    FSearchDue: UInt64;
    FSearchOpen: Boolean;
    FPageEdit: TEdit;
    FPageSlot: TToolButton;
    FTimer: TTimer;
    FRequest: TPdfRequest;
    FNavigation: TPdfNavigationGate;
    FPageCount: Integer;
    FLastQuery: string;
    FMatchPage, FMatchStart, FMatchLength: Integer;
    FActions: array[0..12] of TAction;
    FResizePending, FShown: Boolean;
    FWheelRemainder, FScrollTarget: Integer;
    FDisplayZoom: Integer;
    FWheelCtrl, FHasZoomAnchor: Boolean;
    FRenderPending: Boolean;
    FRenderStarted: UInt64;
    FZoomAnchorX, FZoomAnchorY: Double;
    FZoomMousePos: TPoint;
    procedure CommandExecute(Sender: TObject);
    procedure Tick(Sender: TObject);
    procedure ScrollResize(Sender: TObject);
    procedure StatusResize(Sender: TObject);
    procedure DrawStatusPanel(StatusBar: TStatusBar; Panel: TStatusPanel; const Rect: TRect);
    procedure SearchKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure SearchChanged(Sender: TObject);
    procedure SearchNavigate(Sender: TObject);
    procedure PageKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure ViewerMouseWheel(Sender: TObject; Shift: TShiftState; WheelDelta: Integer;
      MousePos: TPoint; var Handled: Boolean);
    procedure PositionToolbarControls;
    function ChangeZoom(ADirection: Integer): Boolean;
    procedure Submit;
    procedure SubmitNavigation;
    procedure PositionView;
    procedure OpenFile(const AFileName: string);
    procedure UpdateCommands;
    procedure AddMenuCommand(AParent: TMenuItem; ACommand: Integer);
    procedure CMDialogKey(var Message: TWMKeyDown); message CM_DIALOGKEY;
    procedure WMMouseWheel(var Message: TWMMouseWheel); message WM_MOUSEWHEEL;
  protected
    procedure InitializeApplication; override;
    procedure ConfigureToolbar; override;
    procedure DoShow; override;
    procedure RefreshPreferences; override;
    function CreateSettingsForm: TAppSettingsForm; override;
  public
    destructor Destroy; override;
  end;

var
  MainForm: TMainForm;

implementation

uses
  Winapi.Windows, Winapi.Dwmapi, System.SysUtils, System.Math, System.UITypes,
  Vcl.Dialogs, Vcl.Clipbrd, Vcl.Themes, AppContext, AppIcons, PdfPassword, PdfZoom, Settings;

{$R *.dfm}
{$R Icons.res}

const
  CMD_OPEN = 0;
  CMD_PREVIOUS = 1;
  CMD_NEXT = 2;
  CMD_ZOOM_IN = 3;
  CMD_ZOOM_OUT = 4;
  CMD_FIT_PAGE = 5;
  CMD_FIT_WIDTH = 6;
  CMD_ROTATE = 7;
  CMD_FIND = 8;
  CMD_COPY = 9;
  CMD_FIND_NEXT = 10;
  CMD_FIND_PREVIOUS = 11;
  CMD_ACTUAL_SIZE = 12;
  COMMAND_KEYS: array[0..12] of string = ('OpenPdf', 'PreviousPage', 'NextPage', 'ZoomIn', 'ZoomOut',
    'FitPage', 'FitWidth', 'Rotate', 'FindText', 'CopyPage', 'FindNext', 'FindPrevious', 'ActualSize');
  COMMAND_SHORTCUTS: array[0..12] of string = ('Ctrl+O', '', '', 'Ctrl+Add', 'Ctrl+Subtract',
    '', '', 'Ctrl+R', 'Ctrl+F', 'Ctrl+C', 'F3', 'Shift+F3', 'Ctrl+0');

procedure TMainForm.InitializeApplication;
var
  I: Integer;
  DocumentIcon: TResourceStream;
begin
  inherited;
  DocumentIcon := TResourceStream.Create(HInstance, 'PDF_DOCUMENT', RT_RCDATA);
  try
    Icon.LoadFromStream(DocumentIcon);
  finally
    DocumentIcon.Free;
  end;
  MainStatusBar.SimplePanel := False;
  MainStatusBar.Panels.Clear;
  MainStatusBar.Panels.Add.Text := Language.Text('Ready');
  MainStatusBar.Panels.Add.Style := psOwnerDraw;
  MainStatusBar.Panels[1].Text := '100%';
  MainStatusBar.OnDrawPanel := DrawStatusPanel;
  MainStatusBar.OnResize := StatusResize;
  StatusResize(MainStatusBar);
  FService := TPdfRenderService.Create;
  FRequest.Zoom := 100;
  FDisplayZoom := 100;
  FRequest.Fit := pfPage;
  FScroll := TScrollBox.Create(Self);
  FScroll.Parent := ClientPanel;
  FScroll.Align := alClient;
  FScroll.BorderStyle := bsNone;
  FScroll.ParentColor := False;
  FScroll.StyleElements := [seFont, seBorder];
  FScroll.Color := clBtnFace;
  FScroll.OnResize := ScrollResize;
  OnMouseWheel := ViewerMouseWheel;
  FView := TPdfView.Create(Self);
  FView.Parent := FScroll;
  FView.Clear;
  FSearchPanel := TPanel.Create(Self);
  FSearchPanel.Parent := Self;
  FSearchPanel.Align := alNone;
  FSearchPanel.Width := ScaleValue(314);
  FSearchPanel.BevelOuter := bvNone;
  FSearchPanel.Visible := False;
  FSearch := TEdit.Create(Self);
  FSearch.Parent := FSearchPanel;
  FSearch.SetBounds(ScaleValue(4), ScaleValue(3), ScaleValue(170), ScaleValue(24));
  FSearch.OnKeyDown := SearchKeyDown;
  FSearch.OnChange := SearchChanged;
  FSearchCount := TStaticText.Create(Self);
  FSearchCount.Parent := FSearchPanel;
  FSearchCount.AutoSize := False;
  FSearchCount.BorderStyle := sbsNone;
  FSearchCount.Alignment := taRightJustify;
  FSearchCount.SetBounds(ScaleValue(178), ScaleValue(7), ScaleValue(75), ScaleValue(20));
  FSearchCount.Caption := '0 / 0';
  FSearchPrevious := TSpeedButton.Create(Self);
  FSearchPrevious.Parent := FSearchPanel;
  FSearchPrevious.SetBounds(ScaleValue(254), ScaleValue(3), ScaleValue(26), ScaleValue(24));
  FSearchPrevious.Flat := True;
  FSearchNext := TSpeedButton.Create(Self);
  FSearchNext.Parent := FSearchPanel;
  FSearchNext.SetBounds(ScaleValue(280), ScaleValue(3), ScaleValue(26), ScaleValue(24));
  FSearchNext.Flat := True;
  FSearchPrevious.Enabled := False;
  FSearchNext.Enabled := False;
  for I := 0 to High(FActions) do
  begin
    FActions[I] := TAction.Create(Self);
    FActions[I].ActionList := Commands;
    FActions[I].Tag := I;
    FActions[I].Caption := Language.Text(COMMAND_KEYS[I]);
    FActions[I].ShortCut := TextToShortCut(COMMAND_SHORTCUTS[I]);
    FActions[I].OnExecute := CommandExecute;
  end;
  FActions[CMD_PREVIOUS].ShortCut := VK_PRIOR;
  FActions[CMD_NEXT].ShortCut := VK_NEXT;
  FSearchPrevious.OnClick := SearchNavigate;
  FSearchNext.OnClick := SearchNavigate;
  FSearchPrevious.Tag := CMD_FIND_PREVIOUS;
  FSearchNext.Tag := CMD_FIND_NEXT;
  AddMenuCommand(MenuFile, CMD_OPEN);
  AddMenuCommand(MenuEdit, CMD_COPY);
  AddMenuCommand(MenuEdit, CMD_FIND);
  AddMenuCommand(MenuEdit, CMD_FIND_NEXT);
  AddMenuCommand(MenuEdit, CMD_FIND_PREVIOUS);
  for I := CMD_PREVIOUS to CMD_ROTATE do
  begin
    AddMenuCommand(MenuView, I);
    if I = CMD_ZOOM_OUT then
      AddMenuCommand(MenuView, CMD_ACTUAL_SIZE);
  end;
  FTimer := TTimer.Create(Self);
  FTimer.Interval := 30;
  FTimer.OnTimer := Tick;
  UpdateCommands;
end;

procedure TMainForm.AddMenuCommand(AParent: TMenuItem; ACommand: Integer);
var
  Item: TMenuItem;
begin
  Item := TMenuItem.Create(Self);
  Item.Action := FActions[ACommand];
  if AParent = MenuFile then
    AParent.Insert(0, Item)
  else
    AParent.Add(Item);
end;

function IsDarkPdfTheme: Boolean;
begin
  Result := GetRValue(ColorToRGB(StyleServices.GetStyleColor(scWindow))) < 128;
end;

procedure TMainForm.RefreshPreferences;
var
  I, Dark: Integer;
  IsDark: Boolean;
begin
  inherited;
  IsDark := IsDarkPdfTheme;
  if Assigned(FScroll) then
  begin
    if IsDark then
      FScroll.Color := RGB(48, 48, 48)
    else
      FScroll.Color := RGB(232, 232, 232);
    FScroll.Invalidate;
  end;
  if Assigned(FPageSlot) then
  begin
    FPageSlot.Visible := Preferences.ReadBool('Appearance', 'ShowPageNumber', False);
    PositionToolbarControls;
  end;
  if HandleAllocated then
  begin
    Dark := Ord(IsDark);
    DwmSetWindowAttribute(Handle, 20, @Dark, SizeOf(Dark));
  end;
  for I := 0 to High(FActions) do
    if Assigned(FActions[I]) then
    begin
      FActions[I].Caption := Language.Text(COMMAND_KEYS[I]);
      if I <= CMD_FIND_NEXT then
      begin
        LoadCommandIcon(CommandImages, 'PDF_CMD_' + IntToStr(I));
        FActions[I].ImageIndex := CommandImages.Count - 1;
      end;
      UpdateActionHint(FActions[I]);
    end;
  FActions[CMD_ACTUAL_SIZE].Hint := Language.Text('ActualSizeHint') + ' (Ctrl+0)';
  FActions[CMD_FIND_PREVIOUS].ImageIndex := FActions[CMD_PREVIOUS].ImageIndex;
  FActions[CMD_FIND_NEXT].ImageIndex := FActions[CMD_NEXT].ImageIndex;
  FSearchPrevious.Images := CommandImages;
  FSearchPrevious.ImageIndex := FActions[CMD_FIND_PREVIOUS].ImageIndex;
  FSearchNext.Images := CommandImages;
  FSearchNext.ImageIndex := FActions[CMD_FIND_NEXT].ImageIndex;
  FSearchPrevious.Hint := Language.Text('FindPrevious') + ' (Shift+F3)';
  FSearchNext.Hint := Language.Text('FindNext') + ' (F3)';
  FSearchPrevious.ShowHint := True;
  FSearchNext.ShowHint := True;
end;

function TMainForm.CreateSettingsForm: TAppSettingsForm;
begin
  Result := TSettingsForm.Create(Self);
end;

procedure TMainForm.CMDialogKey(var Message: TWMKeyDown);
begin
  if Message.CharCode = VK_ESCAPE then
  begin
    if FSearchOpen then
    begin
      FSearchOpen := False;
      FSearchDue := 0;
      FSearchPanel.Visible := False;
      FView.SetHighlights(nil, -1);
      FView.SelectRange(-1, 0);
      if FView.CanFocus then
        FView.SetFocus;
    end
    else
      Close;
    Message.Result := 1;
    Exit;
  end;
  inherited;
end;

procedure TMainForm.ConfigureToolbar;
var
  I: Integer;
  Button: TToolButton;
begin
  MainToolBar.ShowCaptions := False;
  MainToolBar.AllowTextButtons := True;
  for I := 0 to CMD_ZOOM_OUT do
    AddToolCommand(FActions[I]);
  Button := TToolButton.Create(Self);
  Button.Left := SettingsButton.Left;
  Button.Style := tbsTextButton;
  Button.Parent := MainToolBar;
  Button.Action := FActions[CMD_ACTUAL_SIZE];
  Button.AutoSize := True;
  for I := CMD_FIT_PAGE to CMD_FIND do
    AddToolCommand(FActions[I]);
  FPageSlot := TToolButton.Create(Self);
  FPageSlot.Left := MainToolBar.Width;
  FPageSlot.Parent := MainToolBar;
  FPageSlot.Style := tbsSeparator;
  FPageSlot.Width := ScaleValue(70);
  FPageSlot.Visible := False;
  FPageEdit := TEdit.Create(Self);
  FPageEdit.Parent := Self;
  FPageEdit.Width := ScaleValue(56);
  FPageEdit.Visible := False;
  FPageEdit.OnKeyDown := PageKeyDown;
  inherited;
end;

procedure TMainForm.PositionToolbarControls;
var
  SearchWidth, SearchLeft, PageLeft, PageTop: Integer;
  ShowPage: Boolean;
begin
  if Assigned(FSearchPanel) then
  begin
    SearchWidth := ScaleValue(314);
    SearchLeft := MainToolBar.Left + Max(0, MainToolBar.ClientWidth - SearchWidth);
    FSearchPanel.Visible := FSearchOpen and MainToolBar.Visible;
    if (FSearchPanel.Left <> SearchLeft) or (FSearchPanel.Top <> MainToolBar.Top) or
      (FSearchPanel.Height <> MainToolBar.ClientHeight) then
    begin
      FSearchPanel.SetBounds(SearchLeft, MainToolBar.Top, SearchWidth, MainToolBar.ClientHeight);
      FSearchPanel.BringToFront;
    end;
  end;
  if not Assigned(FPageEdit) or not Assigned(FPageSlot) then
    Exit;
  PageLeft := MainToolBar.Left + FPageSlot.Left + ScaleValue(6);
  PageTop := MainToolBar.Top + Max(0, (MainToolBar.ClientHeight - FPageEdit.Height) div 2);
  ShowPage := MainToolBar.Visible and FPageSlot.Visible and
    (PageLeft + FPageEdit.Width <= MainToolBar.Left + MainToolBar.ClientWidth) and
    (not FSearchOpen or (PageLeft + FPageEdit.Width <= FSearchPanel.Left));
  if (FPageEdit.Left <> PageLeft) or (FPageEdit.Top <> PageTop) then
    FPageEdit.SetBounds(PageLeft, PageTop, FPageEdit.Width, FPageEdit.Height);
  if FPageEdit.Visible <> ShowPage then
  begin
    FPageEdit.Visible := ShowPage;
    if ShowPage then
      FPageEdit.BringToFront;
  end;
end;

procedure TMainForm.DoShow;
var
  Dark: Integer;
begin
  inherited;
  Dark := Ord(IsDarkPdfTheme);
  DwmSetWindowAttribute(Handle, 20, @Dark, SizeOf(Dark));
  if not FShown then
  begin
    FShown := True;
    if ParamCount > 0 then
      OpenFile(ExpandFileName(ParamStr(1)));
  end;
end;

procedure TMainForm.OpenFile(const AFileName: string);
begin
  FScrollTarget := 0;
  FWheelRemainder := 0;
  FHasZoomAnchor := False;
  FRequest.FileName := AFileName;
  FRequest.Password := '';
  FRequest.Page := 0;
  FRequest.Rotation := 0;
  FRequest.Fit := pfPage;
  FRequest.Query := '';
  FRequest.SearchDirection := 0;
  FRequest.CopyPage := False;
  FPageCount := 0;
  FLastQuery := '';
  FMatchPage := -1;
  FMatchLength := 0;
  FSearchDue := 0;
  FSearchCount.Caption := '0 / 0';
  FSearchPrevious.Enabled := False;
  FSearchNext.Enabled := False;
  FView.Clear;
  Submit;
end;

procedure TMainForm.Submit;
begin
  if (FService = nil) or (FRequest.FileName = '') then
    Exit;
  FNavigation.Cancel;
  Inc(FRequest.Serial);
  FRequest.ViewWidth := Max(1, FScroll.ClientWidth - ScaleValue(24));
  FRequest.ViewHeight := Max(1, FScroll.ClientHeight - ScaleValue(24));
  FService.Submit(FRequest);
  if not FRenderPending then
  begin
    FRenderPending := True;
    FRenderStarted := GetTickCount64;
  end;
end;

procedure TMainForm.SubmitNavigation;
begin
  if FNavigation.Request(GetTickCount64) then
    Submit
  else
    Inc(FRequest.Serial); // Discard results for the previous destination while waiting.
end;

procedure TMainForm.StatusResize(Sender: TObject);
begin
  if MainStatusBar.Panels.Count < 2 then
    Exit;
  MainStatusBar.Panels[0].Width := Max(0, MainStatusBar.ClientWidth - ScaleValue(190) -
    GetSystemMetrics(SM_CXVSCROLL));
end;

procedure TMainForm.DrawStatusPanel(StatusBar: TStatusBar; Panel: TStatusPanel; const Rect: TRect);
var
  TextRect: TRect;
  Text: string;
begin
  StatusBar.Canvas.Brush.Color := StyleServices.GetStyleColor(scPanel);
  StatusBar.Canvas.FillRect(Rect);
  StatusBar.Canvas.Font.Assign(StatusBar.Font);
  StatusBar.Canvas.Font.Color := StyleServices.GetStyleFontColor(sfStatusPanelTextNormal);
  TextRect := Rect;
  InflateRect(TextRect, -ScaleValue(6), 0);
  Dec(TextRect.Right, Max(ScaleValue(16), GetSystemMetrics(SM_CXVSCROLL)));
  Text := Panel.Text;
  DrawText(StatusBar.Canvas.Handle, PChar(Text), Length(Text), TextRect,
    DT_RIGHT or DT_SINGLELINE or DT_VCENTER or DT_NOPREFIX);
end;

function TMainForm.ChangeZoom(ADirection: Integer): Boolean;
var
  Zoom, NextZoom: Integer;
begin
  Result := False;
  if FPageCount = 0 then
    Exit;
  if FRequest.Fit = pfZoom then
    Zoom := FRequest.Zoom
  else if FDisplayZoom > 0 then
    Zoom := FDisplayZoom
  else
    Zoom := 100;
  NextZoom := NextZoomLevel(Zoom, Preferences.ReadInteger('PDF', 'ZoomStep', 25), ADirection);
  if (FRequest.Fit = pfZoom) and (NextZoom = Zoom) then Exit;
  FRequest.Zoom := NextZoom;
  Result := True;
  FRequest.Fit := pfZoom;
  FRequest.SearchDirection := 0;
  FRequest.CopyPage := False;
end;

procedure TMainForm.PositionView;
begin
  FView.Left := Max(ScaleValue(12), (FScroll.ClientWidth - FView.Width) div 2) - FScroll.HorzScrollBar.Position;
  FView.Top := ScaleValue(12) - FScroll.VertScrollBar.Position;
end;

procedure TMainForm.Tick(Sender: TObject);
var
  Response: TPdfResult;
  Anchor: TPoint;
begin
  PositionToolbarControls;
  if FNavigation.TakeDue(GetTickCount64) then
    Submit;
  if (FSearchDue <> 0) and (GetTickCount64 >= FSearchDue) then
  begin
    FSearchDue := 0;
    if FSearchPanel.Visible and (FSearch.Text <> '') and (FPageCount > 0) then
      CommandExecute(FActions[CMD_FIND_NEXT]);
  end;
  if FRenderPending and (GetTickCount64 - FRenderStarted >= 350) and
    (MainStatusBar.Panels[0].Text <> 'Rendering...') then
    MainStatusBar.Panels[0].Text := 'Rendering...';
  if FResizePending then
  begin
    FResizePending := False;
    if (FRequest.Fit <> pfZoom) and (FPageCount > 0) then
      Submit;
    PositionView;
  end;
  if not FService.TakeResult(Response) or (Response.Serial <> FRequest.Serial) then
    Exit;
  FRenderPending := False;
  if MainStatusBar.Panels[0].Text <> Language.Text('Ready') then
    MainStatusBar.Panels[0].Text := Language.Text('Ready');
  if Response.Error <> '' then
  begin
    if Response.ErrorCode = 4 then
    begin
      if PromptPdfPassword(FRequest.Password) then
        Submit;
    end
    else
      MessageDlg(Response.Error, mtError, [mbOK], 0);
    Exit;
  end;
  FPageCount := Response.PageCount;
  FDisplayZoom := Response.ZoomPercent;
  FRequest.Page := Response.Page;
  FView.SetPage(Response);
  PositionView;
  if FHasZoomAnchor then
  begin
    Anchor := FView.ClientToScreen(Point(Round(FZoomAnchorX * FView.Width), Round(FZoomAnchorY * FView.Height)));
    FScroll.HorzScrollBar.Position := FScroll.HorzScrollBar.Position + Anchor.X - FZoomMousePos.X;
    FScroll.VertScrollBar.Position := FScroll.VertScrollBar.Position + Anchor.Y - FZoomMousePos.Y;
    FHasZoomAnchor := False;
  end;
  if FScrollTarget <> 0 then
  begin
    if FScrollTarget < 0 then
      FScroll.VertScrollBar.Position := MaxInt
    else
      FScroll.VertScrollBar.Position := 0;
    FScrollTarget := 0;
  end;
  FPageEdit.Text := IntToStr(FRequest.Page + 1);
  MainStatusBar.Panels[1].Text := Format('%d / %d   |   %d%%', [FRequest.Page + 1, FPageCount, FDisplayZoom]);
  Caption := ExtractFileName(FRequest.FileName) + ' - TriplumPDF';
  UpdateCommands;
  if FRequest.SearchDirection <> 0 then
  begin
    if FSearch.Text = FLastQuery then
    begin
      FMatchPage := Response.Page;
      FMatchStart := Response.MatchStart;
      FMatchLength := Response.MatchLength;
      FSearchCount.Caption := Format('%d / %d', [Response.MatchNumber, Response.MatchCount]);
      FSearchPrevious.Enabled := Response.MatchCount > 0;
      FSearchNext.Enabled := Response.MatchCount > 0;
    end;
    FRequest.SearchDirection := 0;
  end;
  if FSearchOpen and (FSearch.Text <> '') and (FSearch.Text = FLastQuery) then
  begin
    if FMatchPage = Response.Page then
      FView.SetHighlights(Response.Matches, FMatchStart)
    else
      FView.SetHighlights(Response.Matches, -1);
  end
  else
    FView.SetHighlights(nil, -1);
  if not FRequest.CopyPage then
  begin
    FRequest.CopyPage := True;
    Submit;
  end
  else if FSearchOpen and (FSearch.Text = FLastQuery) and
    (FMatchPage = Response.Page) and (FMatchLength > 0) then
    FView.SelectRange(FMatchStart, FMatchLength);
end;

procedure TMainForm.ViewerMouseWheel(Sender: TObject; Shift: TShiftState; WheelDelta: Integer;
  MousePos: TPoint; var Handled: Boolean);
var
  Info: TScrollInfo;
  Direction, MaxPosition, Step: Integer;
  LocalPoint: TPoint;
  IsCtrl: Boolean;
begin
  if not Assigned(FScroll) or (FPageCount = 0) or ((Shift <> []) and (Shift <> [ssCtrl])) then
    Exit;
  if not PtInRect(FScroll.ClientRect, FScroll.ScreenToClient(MousePos)) then
    Exit;
  Handled := True;
  IsCtrl := ssCtrl in Shift;
  if IsCtrl <> FWheelCtrl then
    FWheelRemainder := 0;
  FWheelCtrl := IsCtrl;
  if (FWheelRemainder <> 0) and ((FWheelRemainder > 0) <> (WheelDelta > 0)) then
    FWheelRemainder := 0;
  Inc(FWheelRemainder, WheelDelta);
  Step := ScaleValue(48);
  while Abs(FWheelRemainder) >= WHEEL_DELTA do
  begin
    if FWheelRemainder > 0 then
      Direction := -1
    else
      Direction := 1;
    Inc(FWheelRemainder, Direction * WHEEL_DELTA);
    if IsCtrl then
    begin
      if FView.Width <= 1 then
        Continue;
      if ChangeZoom(-Direction) then
      begin
        LocalPoint := FView.ScreenToClient(MousePos);
        FZoomAnchorX := EnsureRange(LocalPoint.X / FView.Width, 0.0, 1.0);
        FZoomAnchorY := EnsureRange(LocalPoint.Y / FView.Height, 0.0, 1.0);
        FZoomMousePos := MousePos;
        FHasZoomAnchor := True;
        Submit;
      end;
      Continue;
    end;
    FillChar(Info, SizeOf(Info), 0);
    Info.cbSize := SizeOf(Info);
    Info.fMask := SIF_RANGE or SIF_PAGE or SIF_POS;
    GetScrollInfo(FScroll.Handle, SB_VERT, Info);
    if ((GetWindowLongPtr(FScroll.Handle, GWL_STYLE) and WS_VSCROLL) = 0) or (Info.nPage = 0) then
    begin
      Info.nPos := 0;
      MaxPosition := 0;
    end
    else
      MaxPosition := Max(0, Info.nMax - Integer(Info.nPage) + 1);
    if ((Direction < 0) and (Info.nPos > 0)) or
      ((Direction > 0) and (Info.nPos < MaxPosition)) then
      FScroll.VertScrollBar.Position := EnsureRange(Info.nPos + Direction * Step, 0, MaxPosition)
    else if (FRequest.Page + Direction >= 0) and (FRequest.Page + Direction < FPageCount) then
    begin
      if Direction < 0 then
      begin
        CommandExecute(FActions[CMD_PREVIOUS]);
        FScrollTarget := -1;
      end
      else
      begin
        CommandExecute(FActions[CMD_NEXT]);
        FScrollTarget := 1;
      end;
    end;
  end;
end;

procedure TMainForm.WMMouseWheel(var Message: TWMMouseWheel);
var
  Handled: Boolean;
  Shift: TShiftState;
begin
  Shift := [];
  if (Message.Keys and MK_CONTROL) <> 0 then Include(Shift, ssCtrl);
  if (Message.Keys and MK_SHIFT) <> 0 then Include(Shift, ssShift);
  Handled := False;
  ViewerMouseWheel(Self, Shift, Message.WheelDelta, SmallPointToPoint(Message.Pos), Handled);
  if Handled then
    Message.Result := 1
  else
    inherited;
end;

procedure TMainForm.ScrollResize(Sender: TObject);
begin
  FResizePending := True;
end;

procedure TMainForm.UpdateCommands;
var
  I: Integer;
begin
  if Assigned(FPageEdit) then
    FPageEdit.Enabled := FPageCount > 0;
  for I := 1 to High(FActions) do
    if Assigned(FActions[I]) then
      FActions[I].Enabled := FPageCount > 0;
  if Assigned(FActions[CMD_PREVIOUS]) then
    FActions[CMD_PREVIOUS].Enabled := FRequest.Page > 0;
  if Assigned(FActions[CMD_NEXT]) then
    FActions[CMD_NEXT].Enabled := FRequest.Page + 1 < FPageCount;
end;

procedure TMainForm.CommandExecute(Sender: TObject);
var
  Dialog: TOpenDialog;
  Command: Integer;
begin
  Command := TAction(Sender).Tag;
  if ((Command = CMD_PREVIOUS) and (FRequest.Page <= 0)) or
    ((Command = CMD_NEXT) and (FRequest.Page + 1 >= FPageCount)) then
    Exit;
  FScrollTarget := 0;
  FHasZoomAnchor := False;
  FRequest.SearchDirection := 0;
  FRequest.CopyPage := False;
  case Command of
    CMD_OPEN:
      begin
        Dialog := TOpenDialog.Create(Self);
        try
          Dialog.Filter := 'PDF files (*.pdf)|*.pdf|All files (*.*)|*.*';
          if Dialog.Execute then
            OpenFile(Dialog.FileName);
        finally
          Dialog.Free;
        end;
        Exit;
      end;
    CMD_PREVIOUS, CMD_NEXT:
      begin
        if Command = CMD_PREVIOUS then
          FRequest.Page := Max(0, FRequest.Page - 1)
        else
          FRequest.Page := Min(FPageCount - 1, FRequest.Page + 1);
        FScrollTarget := 1;
      end;
    CMD_ZOOM_IN, CMD_ZOOM_OUT:
      begin
        if Command = CMD_ZOOM_IN then
        begin
          if not ChangeZoom(1) then Exit;
        end
        else if not ChangeZoom(-1) then Exit;
      end;
    CMD_FIT_PAGE: FRequest.Fit := pfPage;
    CMD_FIT_WIDTH: FRequest.Fit := pfWidth;
    CMD_ACTUAL_SIZE:
      begin
        FRequest.Zoom := 100;
        FRequest.Fit := pfZoom;
      end;
    CMD_ROTATE: FRequest.Rotation := (FRequest.Rotation + 1) mod 4;
    CMD_FIND:
      begin
        if not MainToolBar.Visible then
          ApplyBarVisibility(True, MainStatusBar.Visible);
        FSearchOpen := True;
        PositionToolbarControls;
        FSearch.SetFocus;
        FSearch.SelectAll;
        if (FSearch.Text <> '') and (FSearch.Text = FLastQuery) and (FPageCount > 0) then
        begin
          FRequest.SearchDirection := 0;
          FRequest.CopyPage := True;
          Submit;
        end;
        Exit;
      end;
    CMD_COPY:
      begin
        if FView.SelectedText <> '' then
          Clipboard.AsText := FView.SelectedText;
        Exit;
      end;
    CMD_FIND_NEXT, CMD_FIND_PREVIOUS:
      begin
        if not MainToolBar.Visible then
          ApplyBarVisibility(True, MainStatusBar.Visible);
        FSearchOpen := True;
        PositionToolbarControls;
        if FSearch.Text = '' then
        begin
          FSearch.SetFocus;
          Exit;
        end;
        FSearchDue := 0;
        FRequest.Query := FSearch.Text;
        if (FLastQuery = FSearch.Text) and (FMatchPage = FRequest.Page) then
        begin
          if Command = CMD_FIND_NEXT then
            FRequest.SearchStart := FMatchStart + FMatchLength
          else
            FRequest.SearchStart := FMatchStart - 1;
        end
        else
        begin
          if Command = CMD_FIND_NEXT then
            FRequest.SearchStart := 0
          else
            FRequest.SearchStart := MaxInt;
        end;
        FLastQuery := FSearch.Text;
        if Command = CMD_FIND_NEXT then
          FRequest.SearchDirection := 1
        else
          FRequest.SearchDirection := -1;
        FRequest.CopyPage := False;
        Submit;
        Exit;
      end;
  end;
  FRequest.CopyPage := Command in [CMD_PREVIOUS, CMD_NEXT];
  FMatchLength := 0;
  if Command in [CMD_PREVIOUS, CMD_NEXT] then
  begin
    UpdateCommands;
    SubmitNavigation;
  end
  else
    Submit;
end;

procedure TMainForm.SearchChanged(Sender: TObject);
begin
  FLastQuery := '';
  FRequest.Query := '';
  FRequest.SearchDirection := 0;
  FView.SetHighlights(nil, -1);
  FView.SelectRange(-1, 0);
  FMatchPage := -1;
  FMatchLength := 0;
  FSearchCount.Caption := '0 / 0';
  FSearchPrevious.Enabled := False;
  FSearchNext.Enabled := False;
  FSearchDue := 0;
  if FSearch.Text <> '' then
    FSearchDue := GetTickCount64 + 300;
end;

procedure TMainForm.SearchNavigate(Sender: TObject);
begin
  CommandExecute(FActions[TSpeedButton(Sender).Tag]);
end;

procedure TMainForm.SearchKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if Key = VK_RETURN then
  begin
    if ssShift in Shift then
      CommandExecute(FActions[CMD_FIND_PREVIOUS])
    else
      CommandExecute(FActions[CMD_FIND_NEXT]);
    Key := 0;
  end
  else if Key = VK_ESCAPE then
  begin
    FSearchOpen := False;
    FSearchDue := 0;
    FSearchPanel.Visible := False;
    FView.SetHighlights(nil, -1);
    FView.SelectRange(-1, 0);
    if FView.CanFocus then
      FView.SetFocus;
    Key := 0;
  end;
end;

procedure TMainForm.PageKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
var
  Page: Integer;
begin
  if Key = VK_RETURN then
  begin
    Page := StrToIntDef(FPageEdit.Text, 0);
    if (Page >= 1) and (Page <= FPageCount) then
    begin
      FRequest.Page := Page - 1;
      FRequest.SearchDirection := 0;
      FRequest.CopyPage := True;
      Submit;
    end;
    Key := 0;
  end;
end;

destructor TMainForm.Destroy;
begin
  if Assigned(FTimer) then
    FTimer.Enabled := False;
  FService.Free;
  inherited;
end;

end.

