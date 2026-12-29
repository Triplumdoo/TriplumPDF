unit AppVersion;

interface

function ApplicationVersion: string;
function ApplicationArchitecture: string;

implementation

uses
  Winapi.Windows, System.SysUtils;

function ApplicationVersion: string;
var
  InfoSize, ValueSize: DWORD;
  Handle: DWORD;
  Info: TBytes;
  FixedInfo: PVSFixedFileInfo;
begin
  Result := '';
  InfoSize := GetFileVersionInfoSize(PChar(ParamStr(0)), Handle);
  if InfoSize = 0 then Exit;
  SetLength(Info, InfoSize);
  if not GetFileVersionInfo(PChar(ParamStr(0)), Handle, InfoSize,
    Pointer(Info)) then Exit;
  if VerQueryValue(Pointer(Info), '\', Pointer(FixedInfo), ValueSize) and
    (ValueSize >= SizeOf(TVSFixedFileInfo)) then
    Result := Format('%d.%d.%d.%d', [
      HiWord(FixedInfo.dwFileVersionMS), LoWord(FixedInfo.dwFileVersionMS),
      HiWord(FixedInfo.dwFileVersionLS), LoWord(FixedInfo.dwFileVersionLS)]);
end;

function ApplicationArchitecture: string;
begin
  Result := IntToStr(SizeOf(Pointer) * 8) + '-bit';
end;

end.
