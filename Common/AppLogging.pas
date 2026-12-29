unit AppLogging;

interface

type
  TLogLevel = (llDebug, llInfo, llWarning, llError, llFatal);

procedure ConfigureLog(const AFolder: string; AEnabled: Boolean; ADays: Integer);
procedure LogEvent(ALevel: TLogLevel; const ASafeMessage: string);

implementation

uses
  System.SysUtils, System.IOUtils, System.SyncObjs, System.Math, System.DateUtils;

var
  Lock: TCriticalSection;
  Folder, Prefix: string;
  Enabled: Boolean;

procedure ConfigureLog(const AFolder: string; AEnabled: Boolean; ADays: Integer);
var
  Path, Stamp: string;
  Day: TDateTime;
begin
  Lock.Acquire;
  try
    Enabled := AEnabled;
    Folder := AFolder;
    Prefix := TPath.GetFileNameWithoutExtension(ParamStr(0)) + '_';
    if not Enabled then
      Exit;
    try
      TDirectory.CreateDirectory(Folder);
      for Path in TDirectory.GetFiles(Folder, Prefix + '????-??-??.log') do
      begin
        Stamp := Copy(ExtractFileName(Path), Length(Prefix) + 1, 10);
        if TryISO8601ToDate(Stamp + 'T00:00:00Z', Day, True) and
          (ExtractFileName(Path) = Prefix + FormatDateTime('yyyy-mm-dd', Day) + '.log') and
          (Day < Date - Max(1, ADays)) then
          TFile.Delete(Path);
      end;
    except
      on E: Exception do
        Enabled := False;
    end;
  finally
    Lock.Release;
  end;
end;

procedure LogEvent(ALevel: TLogLevel; const ASafeMessage: string);
const
  LEVEL_NAMES: array[TLogLevel] of string = ('DEBUG','INFO','WARNING','ERROR','FATAL');
var
  Stamp: TDateTime;
begin
  {$IFNDEF DEBUG}
  if ALevel = llDebug then
    Exit;
  {$ENDIF}
  Lock.Acquire;
  try
    if not Enabled then
      Exit;
    try
      Stamp := Now;
      TFile.AppendAllText(TPath.Combine(Folder, Prefix + FormatDateTime('yyyy-mm-dd', Stamp) + '.log'),
        FormatDateTime('yyyy-mm-dd hh:nn:ss.zzz', Stamp) + ' [' + LEVEL_NAMES[ALevel] +
        '] ' + ASafeMessage.Replace(#13, ' ').Replace(#10, ' ') + sLineBreak, TEncoding.UTF8);
    except
      on E: Exception do
        Enabled := False;
    end;
  finally
    Lock.Release;
  end;
end;

initialization
  Lock := TCriticalSection.Create;
finalization
  Lock.Free;
end.
