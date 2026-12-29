library TriplumPDFWlx;

uses
  Winapi.Windows, System.SysUtils, System.Math,
  WlxViewer in 'WlxViewer.pas',
  WlxToolbar in 'WlxToolbar.pas',
  PdfiumApi in '..\Core\PdfiumApi.pas',
  PdfRenderService in '..\Core\PdfRenderService.pas',
  PdfHighlights in '..\Core\PdfHighlights.pas',
  PdfZoom in '..\Core\PdfZoom.pas';

{$R *.res}
{$R Password.res}
{$R ..\Icons.res}

function ListLoadW(ParentWin: HWND; FileToLoad: PWideChar; ShowFlags: Integer): HWND; stdcall;
var
  Viewer: TWlxViewer;
begin
  Result := 0;
  if FileToLoad = nil then Exit;
  try
    Viewer := TWlxViewer.Create(ParentWin, FileToLoad, ShowFlags);
    Result := Viewer.Window;
  except
    Result := 0;
  end;
end;

function ListLoadNextW(ParentWin, ListWin: HWND; FileToLoad: PWideChar; ShowFlags: Integer): Integer; stdcall;
var
  Viewer: TWlxViewer;
begin
  Result := 1;
  if FileToLoad = nil then Exit;
  Viewer := ViewerFromWindow(ListWin);
  if Viewer = nil then Exit;
  try
    if GetParent(ListWin) <> ParentWin then
      SetParent(ListWin, ParentWin);
    if Viewer.Load(FileToLoad, ShowFlags) then Result := 0;
  except
    Result := 1;
  end;
end;

procedure ListCloseWindow(ListWin: HWND); stdcall;
var
  Viewer: TWlxViewer;
begin
  Viewer := ViewerFromWindow(ListWin);
  if Viewer <> nil then
    try
      Viewer.Free;
    except
      // Exceptions must not cross the plugin boundary.
    end;
end;

procedure ListGetDetectString(DetectString: PAnsiChar; MaxLen: Integer); stdcall;
const
  Detection: AnsiString = 'EXT="PDF"';
var
  Count: Integer;
begin
  if (DetectString = nil) or (MaxLen <= 0) then Exit;
  Count := Min(Length(Detection), MaxLen - 1);
  Move(PAnsiChar(Detection)^, DetectString^, Count);
  DetectString[Count] := #0;
end;

function ListSearchTextW(ListWin: HWND; SearchString: PWideChar; SearchParameter: Integer): Integer; stdcall;
var
  Viewer: TWlxViewer;
begin
  Result := 1;
  Viewer := ViewerFromWindow(ListWin);
  if (Viewer = nil) or (SearchString = nil) then Exit;
  try
    Result := Viewer.Search(SearchString, SearchParameter);
  except
    Result := 1;
  end;
end;

function ListSendCommand(ListWin: HWND; Command, Parameter: Integer): Integer; stdcall;
var
  Viewer: TWlxViewer;
begin
  Result := 1;
  Viewer := ViewerFromWindow(ListWin);
  if Viewer = nil then Exit;
  try
    Result := Viewer.Command(Command, Parameter);
  except
    Result := 1;
  end;
end;

exports
  ListLoadW, ListLoadNextW, ListCloseWindow, ListGetDetectString, ListSearchTextW, ListSendCommand;

begin
end.
