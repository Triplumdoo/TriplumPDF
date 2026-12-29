unit PdfProbe;

interface

function CheckPdf(const AFileName, AQuery: string): Integer;
function DiagnosePdf(const AFileName, AReportFile, AAlternateFile: string): Integer;

implementation

uses Winapi.Windows, Winapi.PsAPI, System.SysUtils, System.Types, System.Diagnostics, System.IOUtils,
  Vcl.Graphics, PdfRenderService, PdfZoom, PdfHighlights;

procedure CheckHighlights;
var
  Bitmap, Tile: TBitmap;
  Characters: TArray<TPdfCharacter>;
begin
  Bitmap := TBitmap.Create;
  Tile := TBitmap.Create;
  try
    Bitmap.SetSize(60, 50);
    Bitmap.Canvas.Brush.Color := clWhite;
    Bitmap.Canvas.FillRect(Rect(0, 0, 60, 50));
    Tile.SetSize(1, 1);
    SetLength(Characters, 4);
    Characters[0].Bounds := Rect(5, 5, 10, 15);
    Characters[1].Bounds := Rect(11, 5, 16, 15);
    Characters[2].Bounds := Rect(5, 25, 10, 35);
    Characters[3].Bounds := Rect(30, 5, 40, 15);
    DrawPdfHighlight(Bitmap.Canvas.Handle, Tile, Characters, 0, 3, RGB(255, 235, 140), False, 2, 2);
    DrawPdfHighlight(Bitmap.Canvas.Handle, Tile, Characters, 3, 1, RGB(255, 185, 65), False, 2, 2);
    if (Bitmap.Canvas.Pixels[12, 12] <> TColor(RGB(255, 235, 140))) or
      (Bitmap.Canvas.Pixels[10, 32] <> TColor(RGB(255, 235, 140))) or
      (Bitmap.Canvas.Pixels[37, 12] <> TColor(RGB(255, 185, 65))) or
      (Bitmap.Canvas.Pixels[10, 22] <> clWhite) then
      raise Exception.Create('Highlight rendering check failed');
  finally
    Tile.Free;
    Bitmap.Free;
  end;
end;

procedure CheckNavigation;
var
  Gate: TPdfNavigationGate;
begin
  Gate := Default(TPdfNavigationGate);
  if not Gate.Request(1000) or Gate.Request(1010) or Gate.Request(1040) or
    Gate.TakeDue(1104) or not Gate.TakeDue(1105) then
    raise Exception.Create('Navigation coalescing failed');
  if Gate.Request(1110) or Gate.Request(1170) or Gate.Request(1230) or
    Gate.TakeDue(1269) or not Gate.TakeDue(1270) then
    raise Exception.Create('Navigation maximum delay failed');
  if Gate.Request(1280) then raise Exception.Create('Navigation delay failed');
  Gate.Cancel;
  if Gate.TakeDue(2000) or not Gate.Request(2000) then
    raise Exception.Create('Navigation cancellation failed');
end;

procedure CheckZoomLevels;
begin
  if (NextZoomLevel(83, 25, 1) <> 100) or
    (NextZoomLevel(117, 25, -1) <> 100) or
    (NextZoomLevel(100, 10, 1) <> 110) or
    (NextZoomLevel(100, 5, -1) <> 95) or
    (NextZoomLevel(25, 50, -1) <> 25) or
    (NextZoomLevel(400, 50, 1) <> 400) or
    (NormalizeZoomStep(17) <> 25) then
    raise Exception.Create('Zoom level check failed');
end;

function DiagnosePdf(const AFileName, AReportFile, AAlternateFile: string): Integer;
var
  Service: TPdfRenderService;
  Request: TPdfRequest;
  Response: TPdfResult;
  Timer: TStopwatch;
  Counters: TProcessMemoryCountersEx;
  FirstMs, SequenceMs: Int64;
  I: Integer;
  procedure AwaitPage;
  var
    WaitTimer: TStopwatch;
  begin
    WaitTimer := TStopwatch.StartNew;
    while WaitTimer.ElapsedMilliseconds < 60000 do
    begin
      if Service.TakeResult(Response) and (Response.Serial = Request.Serial) then
      begin
        if Response.Error <> '' then
          raise Exception.Create(Response.Error);
        if (Response.PageCount < 1) or (Response.Width < 1) or (Response.Height < 1) or
          (Length(Response.Pixels) <> Int64(Response.Width) * Response.Height * 4) then
          raise Exception.Create('Invalid render');
        Exit;
      end;
      Sleep(1);
    end;
    raise Exception.Create('Render timed out');
  end;
begin
  Result := 1;
  Service := nil;
  try
    try
      Service := TPdfRenderService.Create;
      CheckNavigation;
      CheckZoomLevels;
      CheckHighlights;
      Request := Default(TPdfRequest);
      Request.FileName := ExpandFileName(AFileName);
      Request.Password := GetEnvironmentVariable('TRIPLUMPDF_TEST_PASSWORD');
      Request.Fit := pfPage;
      Request.ViewWidth := 1200;
      Request.ViewHeight := 900;
      Request.Zoom := 100;
      Request.CopyPage := True;
      Request.Serial := 1;
      Timer := TStopwatch.StartNew;
      Service.Submit(Request);
      AwaitPage;
      FirstMs := Timer.ElapsedMilliseconds;
      Timer := TStopwatch.StartNew;
      for I := 1 to 12 do
      begin
        Request.Page := I mod Response.PageCount;
        Request.Rotation := I mod 4;
        Request.Fit := TPdfFit(I mod 3);
        Request.Zoom := 75 + I * 10;
        Inc(Request.Serial);
        Service.Submit(Request);
        AwaitPage;
      end;
      SequenceMs := Timer.ElapsedMilliseconds;
      Request.Fit := pfPage;
      Request.Rotation := 0;
      for I := 1 to 120 do
      begin
        if (AAlternateFile <> '') and (Request.Password = '') and Odd(I) then
          Request.FileName := ExpandFileName(AAlternateFile)
        else
          Request.FileName := ExpandFileName(AFileName);
        Request.Page := 0;
        Request.Zoom := 50 + I mod 200;
        Inc(Request.Serial);
        Service.Submit(Request);
      end;
      AwaitPage;
      FillChar(Counters, SizeOf(Counters), 0);
      Counters.cb := SizeOf(Counters);
      if not GetProcessMemoryInfo(GetCurrentProcess, @Counters, SizeOf(Counters)) then
        raise Exception.Create('Memory measurement failed');
      TFile.WriteAllText(AReportFile, Format(
        '{"first_ms":%d,"sequence_ms":%d,"peak_working_set_bytes":%d,"private_bytes":%d,"pages":%d,"stress_requests":120}',
        [FirstMs, SequenceMs, UInt64(Counters.PeakWorkingSetSize), UInt64(Counters.PrivateUsage),
         Response.PageCount]), TEncoding.UTF8);
      Result := 0;
    except
      on E: Exception do
      begin
        // Do not write exception messages that may contain document data.
        TFile.WriteAllText(AReportFile, E.ClassName + ': ' + E.Message, TEncoding.UTF8);
        Result := 1;
      end;
    end;
  finally
    Service.Free;
  end;
end;

function CheckPdf(const AFileName, AQuery: string): Integer;
var
  Service: TPdfRenderService;
  Request: TPdfRequest;
  Response: TPdfResult;
  ExpectedNumber, MatchCount: Integer;
  Match: TPdfMatch;
  Timer: TStopwatch;
  function AwaitResult: Boolean;
  begin
    Result := False;
    Timer := TStopwatch.StartNew;
    while Timer.ElapsedMilliseconds < 30000 do
    begin
      if Service.TakeResult(Response) then
        Exit(Response.Error = '');
      Sleep(10);
    end;
  end;
begin
  if not FileExists(AFileName) then
    Exit(2);
  Result := 5;
  Service := TPdfRenderService.Create;
  try
    Request := Default(TPdfRequest);
    Request.FileName := ExpandFileName(AFileName);
    Request.Fit := pfPage;
    Request.ViewWidth := 800;
    Request.ViewHeight := 600;
    Request.Zoom := 100;
    Request.CopyPage := True;
    Request.Serial := 1;
    Service.Submit(Request);
    if not AwaitResult then
      Exit;
    if (Response.PageCount <= 0) or (Response.Width <= 0) or (Response.Height <= 0) or
      (Length(Response.Pixels) <> Int64(Response.Width) * Response.Height * 4) then
      Exit;
    if AQuery <> '' then
    begin
      Request.Query := AQuery;
      Request.SearchDirection := 1;
      Inc(Request.Serial);
      Service.Submit(Request);
      if not AwaitResult or (Response.MatchLength <= 0) or (Response.MatchCount <= 0) then
        Exit;
      MatchCount := Response.MatchCount;
      for Match in Response.Matches do
        if (Match.Page <> Response.Page) or (Match.Length <= 0) then Exit;
      if Length(Response.Matches) = 0 then Exit;
      if MatchCount > 1 then
      begin
        ExpectedNumber := (Response.MatchNumber mod MatchCount) + 1;
        Request.Page := Response.Page;
        Request.SearchStart := Response.MatchStart + Response.MatchLength;
        Inc(Request.Serial);
        Service.Submit(Request);
        if not AwaitResult or (Response.MatchNumber <> ExpectedNumber) or (Length(Response.Matches) = 0) then
          Exit;
      end;
    end;
    Request.Page := Response.Page;
    Request.SearchDirection := 0;
    Request.Rotation := 1;
    Inc(Request.Serial);
    Service.Submit(Request);
    if AwaitResult and ((AQuery = '') or (Length(Response.Matches) > 0)) and
      (Length(Response.Pixels) = Int64(Response.Width) * Response.Height * 4) and
      (Response.Width > 0) and (Response.Height > 0) then
      Result := 0;
  finally
    Service.Free;
  end;
end;

end.
