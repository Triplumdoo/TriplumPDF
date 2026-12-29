unit AppContext;

interface

uses System.IniFiles, AppLocalization;

procedure InitializeApplicationSettings;
procedure FinalizeApplicationSettings;
function Preferences: TMemIniFile;
function Language: TAppLanguage;

implementation

uses System.SysUtils, AppSettings, AppThemes;

var
  FPreferences: TMemIniFile;
  FLanguage: TAppLanguage;

procedure InitializeApplicationSettings;
begin
  if Assigned(FPreferences) then
    raise EInvalidOp.Create('Settings already initialized');
  FPreferences := OpenSettings(DetectAppMode(ParamStr(0)));
  try
    FLanguage := TAppLanguage.Create;
    FLanguage.Select(FPreferences.ReadString('General', 'Language', ''));
    ApplyTheme(FPreferences.ReadString('Appearance', 'Style', ''));
  except
    FreeAndNil(FLanguage);
    FreeAndNil(FPreferences);
    raise;
  end;
end;

procedure FinalizeApplicationSettings;
begin
  FreeAndNil(FLanguage);
  FreeAndNil(FPreferences);
end;

function Preferences: TMemIniFile;
begin
  Result := FPreferences;
end;

function Language: TAppLanguage;
begin
  Result := FLanguage;
end;

end.

