unit PdfView;

interface

uses System.Classes, System.Types, Vcl.Controls, Vcl.Graphics, PdfRenderService;

type
  TPdfView = class(TCustomControl)
  private
    FBitmap: TBitmap;
    FHighlightTile: TBitmap;
    FCharacters: TArray<TPdfCharacter>;
    FMatches: TArray<TPdfMatch>;
    FFocusStart, FFocusLength: Integer;
    FVerticalText: Boolean;
    FAnchor, FCaret: Integer;
    function CharacterAt(X, Y: Integer): Integer;
    procedure DrawHighlight(AStart, ALength: Integer; AColor: TColor);
  protected
    procedure Paint; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure SetPage(const APage: TPdfResult);
    procedure Clear;
    procedure SelectRange(AStart, ALength: Integer);
    procedure SetHighlights(const AMatches: TArray<TPdfMatch>; AFocusStart: Integer);
    function SelectedText: string;
  end;

implementation

uses Winapi.Windows, System.SysUtils, System.Math, Vcl.Direct2D, PdfHighlights;

constructor TPdfView.Create(AOwner: TComponent);
begin
  inherited;
  FBitmap := Vcl.Graphics.TBitmap.Create;
  FBitmap.PixelFormat := pf32bit;
  FHighlightTile := Vcl.Graphics.TBitmap.Create;
  FHighlightTile.SetSize(1, 1);
  DoubleBuffered := False;
  TabStop := True;
  FAnchor := -1;
  FCaret := -1;
  FFocusStart := -1;
  FFocusLength := 0;
  ControlStyle := ControlStyle + [csOpaque];
end;

destructor TPdfView.Destroy;
begin
  FBitmap.Free;
  FHighlightTile.Free;
  inherited;
end;

procedure TPdfView.Clear;
begin
  FBitmap.SetSize(0, 0);
  FCharacters := nil;
  FMatches := nil;
  FFocusStart := -1;
  FFocusLength := 0;
  FAnchor := -1;
  FCaret := -1;
  Visible := False;
  SetBounds(0, 0, 0, 0);
  Invalidate;
end;

procedure TPdfView.SetPage(const APage: TPdfResult);
var
  Y: Integer;
begin
  if (APage.Width <= 0) or (APage.Height <= 0) or
    (Length(APage.Pixels) <> Int64(APage.Width) * APage.Height * 4) then
    Exit;
  FBitmap.SetSize(APage.Width, APage.Height);
  for Y := 0 to APage.Height - 1 do
    Move(APage.Pixels[NativeInt(Y) * APage.Width * 4], FBitmap.ScanLine[Y]^, APage.Width * 4);
  SetBounds(Left, Top, APage.Width, APage.Height);
  FCharacters := APage.Characters;
  FVerticalText := Odd(APage.Rotation);
  FMatches := APage.Matches;
  FFocusStart := -1;
  FFocusLength := 0;
  FAnchor := -1;
  FCaret := -1;
  Visible := True;
  Invalidate;
end;

procedure TPdfView.SetHighlights(const AMatches: TArray<TPdfMatch>; AFocusStart: Integer);
begin
  FMatches := AMatches;
  FFocusStart := AFocusStart;
  FFocusLength := 0;
  for var Match in FMatches do
    if Match.Start = FFocusStart then
    begin
      FFocusLength := Match.Length;
      Break;
    end;
  Invalidate;
end;

procedure TPdfView.DrawHighlight(AStart, ALength: Integer; AColor: TColor);
begin
  DrawPdfHighlight(Canvas.Handle, FHighlightTile, FCharacters, AStart, ALength, AColor, FVerticalText, 0, 0);
end;

procedure TPdfView.Paint;
var
  DirectCanvas: TDirect2DCanvas;
begin
  if FBitmap.Empty or (FBitmap.Width < ClientWidth) or (FBitmap.Height < ClientHeight) then
  begin
    Canvas.Brush.Color := clWhite;
    Canvas.FillRect(ClientRect);
  end;
  if FBitmap.Empty then
    Exit;
  if TDirect2DCanvas.Supported then
  begin
    DirectCanvas := TDirect2DCanvas.Create(Canvas, ClientRect);
    try
      DirectCanvas.BeginDraw;
      try
        DirectCanvas.Draw(0, 0, FBitmap);
      finally
        DirectCanvas.EndDraw;
      end;
    finally
      DirectCanvas.Free;
    end;
  end
  else
    Canvas.Draw(0, 0, FBitmap);
  for var Match in FMatches do
    if Match.Start <> FFocusStart then
      DrawHighlight(Match.Start, Match.Length, RGB(255, 235, 140));
  for var Match in FMatches do
    if Match.Start = FFocusStart then
      DrawHighlight(Match.Start, Match.Length, RGB(255, 185, 65));
  if (FAnchor >= 0) and (FCaret >= 0) and
    ((Min(FAnchor, FCaret) <> FFocusStart) or (Abs(FCaret - FAnchor) + 1 <> FFocusLength)) then
  begin
    DrawHighlight(Min(FAnchor, FCaret), Abs(FCaret - FAnchor) + 1, RGB(175, 215, 255));
  end;
end;

function TPdfView.CharacterAt(X, Y: Integer): Integer;
var
  Distance, Best: Int64;
  R: TRect;
begin
  Result := -1;
  Best := High(Int64);
  for var I := 0 to High(FCharacters) do
  begin
    R := FCharacters[I].Bounds;
    if IsRectEmpty(R) then
      Continue;
    Distance := Sqr(Int64((R.Left + R.Right) div 2 - X)) + Sqr(Int64((R.Top + R.Bottom) div 2 - Y));
    if Distance < Best then
    begin
      Best := Distance;
      Result := I;
    end;
  end;
end;

procedure TPdfView.SelectRange(AStart, ALength: Integer);
begin
  if (AStart < 0) or (ALength <= 0) or (AStart >= Length(FCharacters)) then
  begin
    FAnchor := -1;
    FCaret := -1;
  end
  else
  begin
    FAnchor := AStart;
    FCaret := Min(High(FCharacters), AStart + ALength - 1);
  end;
  Invalidate;
end;

function TPdfView.SelectedText: string;
begin
  Result := '';
  if (FAnchor < 0) or (FCaret < 0) then
    Exit;
  for var I := Min(FAnchor, FCaret) to Min(High(FCharacters), Max(FAnchor, FCaret)) do
    Result := Result + FCharacters[I].Text;
end;

procedure TPdfView.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  inherited;
  if Button = mbLeft then
  begin
    SetFocus;
    FAnchor := CharacterAt(X, Y);
    FCaret := FAnchor;
    MouseCapture := True;
    Invalidate;
  end;
end;

procedure TPdfView.MouseMove(Shift: TShiftState; X, Y: Integer);
begin
  inherited;
  if MouseCapture and (ssLeft in Shift) then
  begin
    FCaret := CharacterAt(X, Y);
    Invalidate;
  end;
end;

procedure TPdfView.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  inherited;
  if Button = mbLeft then
    MouseCapture := False;
end;

procedure TPdfView.KeyDown(var Key: Word; Shift: TShiftState);
begin
  if (Key = Ord('A')) and (ssCtrl in Shift) then
  begin
    SelectRange(0, Length(FCharacters));
    Key := 0;
  end;
  inherited;
end;

end.

