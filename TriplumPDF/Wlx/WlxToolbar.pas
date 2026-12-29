unit WlxToolbar;

interface

uses Winapi.Windows, System.Types, Vcl.Graphics, Vcl.Imaging.pngimage, PdfRenderService;

type
  TWlxToolbar = class
  private
    FIcons: array[0..7] of TPngImage;
    FDark: Boolean;
    FBuffer: TBitmap;
    FBufferValid: Boolean;
    FBufferDpi, FBufferPage, FBufferPageCount, FBufferZoom, FBufferHot: Integer;
    FBufferFit: TPdfFit;
    function ButtonWidth(AIndex, ADpi: Integer): Integer;
    procedure DrawContent(DC: HDC; const ABounds: TRect; ADpi, APage, APageCount, AZoom, AHot: Integer;
      AFit: TPdfFit);
  public
    constructor Create;
    destructor Destroy; override;
    procedure SetDark(AValue: Boolean);
    function Height(ADpi: Integer): Integer;
    function HitTest(X, Y, ADpi: Integer): Integer;
    procedure Draw(DC: HDC; const ABounds: TRect; ADpi, APage, APageCount, AZoom, AHot: Integer;
      AFit: TPdfFit);
  end;

implementation

uses System.SysUtils, System.Math;

const
  ICON_COMMANDS: array[0..7] of Integer = (1, 2, 3, 4, -1, 5, 6, 7);

constructor TWlxToolbar.Create;
begin
  inherited;
  FBuffer := TBitmap.Create;
  FBuffer.PixelFormat := pf32bit;
  SetDark(True);
  SetDark(False);
end;

destructor TWlxToolbar.Destroy;
begin
  for var Icon in FIcons do Icon.Free;
  FBuffer.Free;
  inherited;
end;

procedure TWlxToolbar.SetDark(AValue: Boolean);
var
  I: Integer;
  Name: string;
begin
  if (FDark = AValue) and Assigned(FIcons[0]) then Exit;
  FDark := AValue;
  FBufferValid := False;
  for I := 0 to High(FIcons) do
  begin
    FreeAndNil(FIcons[I]);
    if ICON_COMMANDS[I] < 0 then Continue;
    Name := 'PDF_CMD_' + IntToStr(ICON_COMMANDS[I]);
    if FDark then Name := Name + '_DARK';
    FIcons[I] := TPngImage.Create;
    FIcons[I].LoadFromResourceName(HInstance, Name);
  end;
end;

function TWlxToolbar.Height(ADpi: Integer): Integer;
begin
  Result := MulDiv(36, ADpi, 96);
end;

function TWlxToolbar.ButtonWidth(AIndex, ADpi: Integer): Integer;
begin
  if AIndex = 4 then Result := MulDiv(48, ADpi, 96)
  else Result := MulDiv(30, ADpi, 96);
end;

function TWlxToolbar.HitTest(X, Y, ADpi: Integer): Integer;
var
  I, Left: Integer;
begin
  Result := -1;
  if (Y < 0) or (Y >= Height(ADpi)) then Exit;
  Left := MulDiv(4, ADpi, 96);
  for I := 0 to High(FIcons) do
  begin
    if (X >= Left) and (X < Left + ButtonWidth(I, ADpi)) then Exit(I);
    Inc(Left, ButtonWidth(I, ADpi));
  end;
end;

procedure TWlxToolbar.Draw(DC: HDC; const ABounds: TRect; ADpi, APage, APageCount, AZoom, AHot: Integer;
  AFit: TPdfFit);
var
  Width, BarHeight: Integer;
begin
  Width := ABounds.Width;
  BarHeight := Min(ABounds.Height, Height(ADpi));
  if (Width <= 0) or (BarHeight <= 0) then Exit;
  if (FBuffer.Width <> Width) or (FBuffer.Height <> BarHeight) then
  begin
    FBuffer.SetSize(Width, BarHeight);
    FBufferValid := False;
  end;
  if not FBufferValid or (FBufferDpi <> ADpi) or (FBufferPage <> APage) or
    (FBufferPageCount <> APageCount) or (FBufferZoom <> AZoom) or (FBufferHot <> AHot) or (FBufferFit <> AFit) then
  begin
    DrawContent(FBuffer.Canvas.Handle, Rect(0, 0, Width, BarHeight), ADpi,
      APage, APageCount, AZoom, AHot, AFit);
    FBufferDpi := ADpi;
    FBufferPage := APage;
    FBufferPageCount := APageCount;
    FBufferZoom := AZoom;
    FBufferHot := AHot;
    FBufferFit := AFit;
    FBufferValid := True;
  end;
  BitBlt(DC, ABounds.Left, ABounds.Top, Width, BarHeight, FBuffer.Canvas.Handle, 0, 0, SRCCOPY);
end;

procedure TWlxToolbar.DrawContent(DC: HDC; const ABounds: TRect; ADpi, APage, APageCount, AZoom, AHot: Integer;
  AFit: TPdfFit);
var
  Canvas: TCanvas;
  R, TextRect: TRect;
  I, Left, IconSize, X, Y, SavedDC: Integer;
  Text: string;
  procedure DrawLabel(const AText: string; var ARect: TRect; AFlags: UINT);
  begin
    SetBkMode(DC, TRANSPARENT);
    if FDark then SetTextColor(DC, RGB(235, 235, 235))
    else SetTextColor(DC, RGB(32, 32, 32));
    DrawText(DC, PChar(AText), -1, ARect, AFlags or DT_NOPREFIX);
  end;
begin
  SavedDC := SaveDC(DC);
  Canvas := TCanvas.Create;
  try
    Canvas.Handle := DC;
    R := ABounds;
    R.Bottom := Min(R.Bottom, R.Top + Height(ADpi));
    if FDark then
    begin
      Canvas.Brush.Color := RGB(48, 48, 48);
      Canvas.Font.Color := RGB(235, 235, 235);
    end
    else
    begin
      Canvas.Brush.Color := RGB(240, 240, 240);
      Canvas.Font.Color := RGB(32, 32, 32);
    end;
    Canvas.FillRect(R);
    Canvas.Font.Name := 'Segoe UI';
    Canvas.Font.Height := -MulDiv(13, ADpi, 96);
    SelectObject(DC, Canvas.Font.Handle);
    SetBkMode(DC, TRANSPARENT);
    Left := R.Left + MulDiv(4, ADpi, 96);
    IconSize := MulDiv(16, ADpi, 96);
    for I := 0 to High(FIcons) do
    begin
      TextRect := Rect(Left, R.Top + MulDiv(3, ADpi, 96), Left + ButtonWidth(I, ADpi),
        R.Bottom - MulDiv(3, ADpi, 96));
      if TextRect.Right > R.Right then Break;
      if (I = AHot) or ((I = 5) and (AFit = pfPage)) or ((I = 6) and (AFit = pfWidth)) then
      begin
        if FDark then Canvas.Brush.Color := RGB(70, 70, 70)
        else Canvas.Brush.Color := RGB(218, 228, 240);
        Canvas.FillRect(TextRect);
      end;
      if Assigned(FIcons[I]) then
      begin
        X := TextRect.Left + (TextRect.Width - IconSize) div 2;
        Y := TextRect.Top + (TextRect.Height - IconSize) div 2;
        Canvas.StretchDraw(Rect(X, Y, X + IconSize, Y + IconSize), FIcons[I]);
      end
      else
        DrawLabel('100%', TextRect, DT_CENTER or DT_VCENTER or DT_SINGLELINE);
      Inc(Left, ButtonWidth(I, ADpi));
    end;
    if APageCount > 0 then Text := Format('%d / %d    %d%%', [APage + 1, APageCount, AZoom])
    else Text := '';
    TextRect := Rect(Left + MulDiv(8, ADpi, 96), R.Top, R.Right - MulDiv(8, ADpi, 96), R.Bottom);
    if TextRect.Width >= Canvas.TextWidth(Text) then
      DrawLabel(Text, TextRect, DT_RIGHT or DT_VCENTER or DT_SINGLELINE);
  finally
    Canvas.Handle := 0;
    if SavedDC <> 0 then RestoreDC(DC, SavedDC);
    Canvas.Free;
  end;
end;

end.
