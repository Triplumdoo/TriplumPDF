unit PdfHighlights;

interface

uses Winapi.Windows, System.Types, Vcl.Graphics, PdfRenderService;

procedure DrawPdfHighlight(ADC: HDC; ATile: TBitmap; const ACharacters: TArray<TPdfCharacter>;
  AStart, ALength: Integer; AColor: TColor; AVerticalText: Boolean; AOffsetX, AOffsetY: Integer);

implementation

uses System.Math;

procedure DrawPdfHighlight(ADC: HDC; ATile: TBitmap; const ACharacters: TArray<TPdfCharacter>;
  AStart, ALength: Integer; AColor: TColor; AVerticalText: Boolean; AOffsetX, AOffsetY: Integer);
var
  I, Last, Overlap: Integer;
  Area, Next, Painted: TRect;
  procedure DrawArea;
  begin
    if not IsRectEmpty(Area) then
    begin
      Painted := Area;
      InflateRect(Painted, 1, 1);
      OffsetRect(Painted, AOffsetX, AOffsetY);
      StretchBlt(ADC, Painted.Left, Painted.Top, Painted.Width, Painted.Height,
        ATile.Canvas.Handle, 0, 0, 1, 1, SRCAND);
    end;
  end;
begin
  if (AStart < 0) or (ALength <= 0) or (AStart >= Length(ACharacters)) then
    Exit;
  Last := AStart + Min(ALength, Length(ACharacters) - AStart) - 1;
  ATile.Canvas.Brush.Color := AColor;
  ATile.Canvas.FillRect(Rect(0, 0, 1, 1));
  Area := Rect(0, 0, 0, 0);
  for I := AStart to Last do
  begin
    Next := ACharacters[I].Bounds;
    if IsRectEmpty(Next) then
      Continue;
    if IsRectEmpty(Area) then
      Area := Next
    else
    begin
      if AVerticalText then
        Overlap := Min(Area.Right, Next.Right) - Max(Area.Left, Next.Left)
      else
        Overlap := Min(Area.Bottom, Next.Bottom) - Max(Area.Top, Next.Top);
      if (AVerticalText and (Overlap * 2 >= Min(Area.Width, Next.Width))) or
        (not AVerticalText and (Overlap * 2 >= Min(Area.Height, Next.Height))) then
        UnionRect(Area, Area, Next)
      else
      begin
        DrawArea;
        Area := Next;
      end;
    end;
  end;
  DrawArea;
end;

end.
