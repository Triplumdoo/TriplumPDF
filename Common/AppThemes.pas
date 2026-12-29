unit AppThemes;

interface

uses
  System.Classes;

var
  DeferSettingsTheme: Boolean = False;

/// <summary>Resolves a theme against available VCL styles.</summary>
function ResolveTheme(const AStyle: string; AWindowsLight: Boolean; AAvailable: TStrings): string;
/// <summary>Applies a style or follows the Windows application theme when empty.</summary>
procedure ApplyTheme(const AStyle: string);

implementation

uses
  System.SysUtils, Winapi.Windows, System.Win.Registry, Vcl.Themes, Vcl.Styles;

function ResolveTheme(const AStyle: string; AWindowsLight: Boolean; AAvailable: TStrings): string;
begin
  Result := 'Windows';
  if AStyle <> '' then
  begin
    if SameText(AStyle, 'Windows10 SlateGray') then
    begin
      if AAvailable.IndexOf('Windows10 Dark') >= 0 then
        Result := 'Windows10 Dark';
    end
    else if AAvailable.IndexOf(AStyle) >= 0 then
      Result := AStyle;
  end
  else if not AWindowsLight then
  begin
    if AAvailable.IndexOf('Windows10 Dark') >= 0 then
      Result := 'Windows10 Dark';
  end;
end;

function WindowsAppsUseLightTheme: Boolean;
var
  Reg: TRegistry;
begin
  Result := True;
  Reg := TRegistry.Create(KEY_READ);
  try
    Reg.RootKey := HKEY_CURRENT_USER;
    try
      if Reg.OpenKeyReadOnly('Software\Microsoft\Windows\CurrentVersion\Themes\Personalize') and
        Reg.ValueExists('AppsUseLightTheme') and (Reg.GetDataType('AppsUseLightTheme') = rdInteger) then
        Result := Reg.ReadInteger('AppsUseLightTheme') <> 0;
    except
      on E: ERegistryException do
        Result := True;
    end;
  finally
    Reg.Free;
  end;
end;

procedure ApplyTheme(const AStyle: string);
var
  Available: TStringList;
  Style: string;
begin
  Available := TStringList.Create;
  try
    Available.CaseSensitive := False;
    for Style in TStyleManager.StyleNames do
      Available.Add(Style);
    Style := ResolveTheme(AStyle, WindowsAppsUseLightTheme, Available);
    if not TStyleManager.TrySetStyle(Style, False) then
      TStyleManager.TrySetStyle('Windows', False);
  finally
    Available.Free;
  end;
end;

end.
