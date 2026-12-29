unit PdfZoom;

interface

function NormalizeZoomStep(AStep: Integer): Integer;
function NextZoomLevel(AZoom, AStep, ADirection: Integer): Integer;

implementation

uses System.Math;

function NormalizeZoomStep(AStep: Integer): Integer;
begin
  case AStep of
    5, 10, 25, 50: Result := AStep;
  else
    Result := 25;
  end;
end;

function NextZoomLevel(AZoom, AStep, ADirection: Integer): Integer;
var
  Level, Step: Integer;
begin
  Step := NormalizeZoomStep(AStep);
  AZoom := EnsureRange(AZoom, 25, 400);
  if ADirection > 0 then
  begin
    Result := 400;
    for Level := -15 to 60 do
      if (100 + Level * Step > AZoom) and (100 + Level * Step >= 25) then
      begin
        Result := Min(400, 100 + Level * Step);
        Exit;
      end;
  end
  else if ADirection < 0 then
  begin
    Result := 25;
    for Level := 60 downto -15 do
      if (100 + Level * Step < AZoom) and (100 + Level * Step <= 400) then
      begin
        Result := Max(25, 100 + Level * Step);
        Exit;
      end;
  end
  else
    Result := AZoom;
end;

end.
