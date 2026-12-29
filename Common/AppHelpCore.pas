unit AppHelpCore;

interface

uses System.Classes;

function HelpTopicPath(const AFolder, ALanguage, ATopic: string): string;
procedure SearchLocalHelp(const AFolder, ALanguage, AQuery: string; AResults: TStrings);
function OpenHelpPage(const APath: string): Boolean;

implementation

uses System.SysUtils, System.IOUtils, System.RegularExpressions, System.NetEncoding,
  System.StrUtils, Winapi.Windows, Winapi.ShellAPI;

function HelpLanguage(const ACode: string): string;
begin
  Result := LowerCase(ACode);
  if (Length(Result) <> 2) or not CharInSet(Result[1], ['a'..'z']) or
    not CharInSet(Result[2], ['a'..'z']) then Result := 'en';
end;

function HelpTopicPath(const AFolder, ALanguage, ATopic: string): string;
var
  Language, Topic, Candidate: string;
begin
  Result := '';
  Language := HelpLanguage(ALanguage);
  Topic := ATopic;
  if not TRegEx.IsMatch(Topic, '^[a-zA-Z0-9_-]+$') then
    Topic := 'index';
  Candidate := TPath.Combine(TPath.Combine(AFolder, Language), Topic + '.html');
  if TFile.Exists(Candidate) then Exit(Candidate);
  Candidate := TPath.Combine(TPath.Combine(AFolder, 'en'), Topic + '.html');
  if TFile.Exists(Candidate) then Exit(Candidate);
  Candidate := TPath.Combine(TPath.Combine(AFolder, Language), 'index.html');
  if TFile.Exists(Candidate) then Exit(Candidate);
  Candidate := TPath.Combine(TPath.Combine(AFolder, 'en'), 'index.html');
  if TFile.Exists(Candidate) then Result := Candidate;
end;

procedure SearchLocalHelp(const AFolder, ALanguage, AQuery: string; AResults: TStrings);
var
  Folder, FileName, Content: string;
begin
  AResults.Clear;

  Folder := TPath.Combine(AFolder, HelpLanguage(ALanguage));
  if not TFile.Exists(TPath.Combine(Folder, 'index.html')) then
    Folder := TPath.Combine(AFolder, 'en');
  if not TDirectory.Exists(Folder) then Exit;
  for FileName in TDirectory.GetFiles(Folder, '*.html') do
  begin
    Content := TFile.ReadAllText(FileName, TEncoding.UTF8);
    Content := TRegEx.Replace(Content, '<(script|style)\b[^>]*>[\s\S]*?</\1\s*>', '', [roIgnoreCase]);
    Content := TRegEx.Replace(Content, '<nav\b[^>]*>[\s\S]*?</nav\s*>', '', [roIgnoreCase]);
    Content := TNetEncoding.HTML.Decode(TRegEx.Replace(Content, '<[^>]+>', ' '));
    if (Trim(AQuery) = '') or ContainsText(Content, Trim(AQuery)) then
      AResults.Add(FileName);
  end;
end;

function OpenHelpPage(const APath: string): Boolean;
begin
  Result := (APath <> '') and TFile.Exists(APath) and
    (NativeInt(ShellExecute(0, 'open', PChar(APath), nil, nil, SW_SHOWNORMAL)) > 32);
end;

end.
