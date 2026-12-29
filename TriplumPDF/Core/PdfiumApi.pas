unit PdfiumApi;

interface

uses Winapi.Windows, System.SysUtils;

type
  TPdfHandle = Pointer;
  TPdfFileAccess = record
    FileLen: Cardinal;
    GetBlock: function(Param: Pointer; Position: Cardinal; Buffer: PByte; Size: Cardinal): Integer; cdecl;
    Param: Pointer;
  end;

  TPdfium = class
  private
    FModule: HMODULE;
    procedure Bind(var ATarget; const AName: AnsiString);
  public
    Init: procedure; cdecl;
    Done: procedure; cdecl;
    LoadDocument: function(AAccess: Pointer; APassword: PAnsiChar): TPdfHandle; cdecl;
    CloseDocument: procedure(ADoc: TPdfHandle); cdecl;
    PageCount: function(ADoc: TPdfHandle): Integer; cdecl;
    Permissions: function(ADoc: TPdfHandle): Cardinal; cdecl;
    LoadPage: function(ADoc: TPdfHandle; AIndex: Integer): TPdfHandle; cdecl;
    ClosePage: procedure(APage: TPdfHandle); cdecl;
    PageWidth: function(APage: TPdfHandle): Double; cdecl;
    PageHeight: function(APage: TPdfHandle): Double; cdecl;
    BitmapCreate: function(AWidth, AHeight, AFormat: Integer; ABuffer: Pointer; AStride: Integer): TPdfHandle; cdecl;
    BitmapDestroy: procedure(ABitmap: TPdfHandle); cdecl;
    BitmapFill: procedure(ABitmap: TPdfHandle; L, T, W, H: Integer; Color: Cardinal); cdecl;
    RenderPage: procedure(ABitmap, APage: TPdfHandle; X, Y, W, H, Rotation, Flags: Integer); cdecl;
    LastError: function: Cardinal; cdecl;
    TextLoad: function(APage: TPdfHandle): TPdfHandle; cdecl;
    TextClose: procedure(AText: TPdfHandle); cdecl;
    TextCount: function(AText: TPdfHandle): Integer; cdecl;
    TextGet: function(AText: TPdfHandle; AStart, ACount: Integer; AResult: PWideChar): Integer; cdecl;
    TextUnicode: function(AText: TPdfHandle; AIndex: Integer): Cardinal; cdecl;
    CharBox: function(AText: TPdfHandle; AIndex: Integer; out L, R, B, T: Double): Integer; cdecl;
    PageToDevice: function(APage: TPdfHandle; X, Y, W, H, Rotation: Integer;
      PageX, PageY: Double; out DeviceX, DeviceY: Integer): Integer; cdecl;
    FindStart: function(AText: TPdfHandle; AFind: PWideChar; Flags: Cardinal; Start: Integer): TPdfHandle; cdecl;
    FindNext: function(AFind: TPdfHandle): Integer; cdecl;
    FindIndex: function(AFind: TPdfHandle): Integer; cdecl;
    FindLength: function(AFind: TPdfHandle): Integer; cdecl;
    FindClose: procedure(AFind: TPdfHandle); cdecl;
    TextRect: function(AText: TPdfHandle; Start, Count: Integer): Integer; cdecl;
    GetRect: function(AText: TPdfHandle; Index: Integer; out L, T, R, B: Double): Integer; cdecl;
    constructor Create(const AFileName: string);
    destructor Destroy; override;
  end;

implementation

procedure TPdfium.Bind(var ATarget; const AName: AnsiString);
begin
  PPointer(@ATarget)^ := GetProcAddress(FModule, PAnsiChar(AName));
  if PPointer(@ATarget)^ = nil then
    raise Exception.Create('Missing PDFium export: ' + string(AName));
end;

constructor TPdfium.Create(const AFileName: string);
begin
  inherited Create;
  FModule := LoadLibraryEx(PChar(AFileName), 0, $00000100 or $00000800);
  if FModule = 0 then
    RaiseLastOSError;
  try
    Bind(Init, 'FPDF_InitLibrary');
    Bind(Done, 'FPDF_DestroyLibrary');
    Bind(LoadDocument, 'FPDF_LoadCustomDocument');
    Bind(CloseDocument, 'FPDF_CloseDocument');
    Bind(PageCount, 'FPDF_GetPageCount');
    Bind(Permissions, 'FPDF_GetDocPermissions');
    Bind(LoadPage, 'FPDF_LoadPage');
    Bind(ClosePage, 'FPDF_ClosePage');
    Bind(PageWidth, 'FPDF_GetPageWidth');
    Bind(PageHeight, 'FPDF_GetPageHeight');
    Bind(BitmapCreate, 'FPDFBitmap_CreateEx');
    Bind(BitmapDestroy, 'FPDFBitmap_Destroy');
    Bind(BitmapFill, 'FPDFBitmap_FillRect');
    Bind(RenderPage, 'FPDF_RenderPageBitmap');
    Bind(LastError, 'FPDF_GetLastError');
    Bind(TextLoad, 'FPDFText_LoadPage');
    Bind(TextClose, 'FPDFText_ClosePage');
    Bind(TextCount, 'FPDFText_CountChars');
    Bind(TextGet, 'FPDFText_GetText');
    Bind(TextUnicode, 'FPDFText_GetUnicode');
    Bind(CharBox, 'FPDFText_GetCharBox');
    Bind(PageToDevice, 'FPDF_PageToDevice');
    Bind(FindStart, 'FPDFText_FindStart');
    Bind(FindNext, 'FPDFText_FindNext');
    Bind(FindIndex, 'FPDFText_GetSchResultIndex');
    Bind(FindLength, 'FPDFText_GetSchCount');
    Bind(FindClose, 'FPDFText_FindClose');
    Bind(TextRect, 'FPDFText_CountRects');
    Bind(GetRect, 'FPDFText_GetRect');
    Init;
  except
    FreeLibrary(FModule);
    FModule := 0;
    raise;
  end;
end;

destructor TPdfium.Destroy;
begin
  if FModule <> 0 then
  begin
    Done;
    FreeLibrary(FModule);
  end;
  inherited;
end;

end.


