unit AppSettings;

interface

uses
  System.IniFiles;

type
  TAppMode = (amPortable, amInstalled);

/// <summary>Detects installation mode from the flag beside the executable.</summary>
function DetectAppMode(const AExe: string): TAppMode;
function SettingsPath(const AExe: string; AMode: TAppMode): string;
function OpenSettings(AMode: TAppMode): TMemIniFile;

implementation

uses
  System.SysUtils, System.IOUtils;

function DetectAppMode(const AExe: string): TAppMode;
begin
  if FileExists(ExtractFilePath(ExpandFileName(AExe)) + 'installed.flag') then
    Result := amInstalled
  else
    Result := amPortable;
end;

function SettingsPath(const AExe: string; AMode: TAppMode): string;
var
  Name, Root: string;
begin
  if AMode = amPortable then
    Exit(ChangeFileExt(ExpandFileName(AExe), '.ini'));
  Name := TPath.GetFileNameWithoutExtension(AExe);
  Root := GetEnvironmentVariable('LOCALAPPDATA');
  if Root = '' then
    raise EInOutError.Create('LOCALAPPDATA unavailable');
  Result := TPath.Combine(TPath.Combine(Root, 'Triplum\' + Name), Name + '.ini');
end;

function OpenSettings(AMode: TAppMode): TMemIniFile;
var
  Path: string;
begin
  Path := SettingsPath(ParamStr(0), AMode);
  TDirectory.CreateDirectory(ExtractFileDir(Path));
  Result := TMemIniFile.Create(Path, TEncoding.UTF8);
end;

end.
