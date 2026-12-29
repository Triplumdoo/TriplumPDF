unit AppHelp;

interface

uses
  System.Classes;

type
  THelpTheme = (htSystem, htLight, htDark);

/// <summary>Resolve a local help topic, falling back to English and then the index.</summary>
function HelpTopicPath(const AFolder, ALanguage, ATopic: string): string;
/// <summary>Find local HTML pages containing all of the search text.</summary>
procedure SearchLocalHelp(const AFolder, ALanguage, AQuery: string; AResults: TStrings);
/// <summary>Open the local guide in the system browser.</summary>
function OpenLocalHelp(const ALanguage: string): Boolean;
/// <summary>Show contextual help; fall back to the system browser if WebView2 is unavailable.</summary>
function ShowLocalHelp(AOwner: TComponent; const ALanguage: string; const ATopic: string = 'index';
  ATheme: THelpTheme = htSystem; AUseWebView: Boolean = True): Boolean;

{$IFDEF APPHELP_PROBE}
/// <summary>Exercise embedded help navigation without opening an external browser.</summary>
function ProbeHelpNavigation: Boolean;
{$ENDIF}

implementation

uses
  Winapi.Windows, Winapi.Messages, Winapi.ShellAPI, Winapi.ActiveX, System.SysUtils, System.IOUtils, System.RegularExpressions,
  System.NetEncoding, System.StrUtils, System.JSON, AppHelpCore
{$IFNDEF APPHELP_NO_WEBVIEW2}
  , Winapi.WebView2, Vcl.Forms, Vcl.Controls, Vcl.Graphics, Vcl.StdCtrls, Vcl.ExtCtrls, Vcl.Edge
{$ENDIF}
  , AppLocalization;

function HelpTopicPath(const AFolder, ALanguage, ATopic: string): string;
begin
  Result := AppHelpCore.HelpTopicPath(AFolder, ALanguage, ATopic);
end;

procedure SearchLocalHelp(const AFolder, ALanguage, AQuery: string; AResults: TStrings);
begin
  AppHelpCore.SearchLocalHelp(AFolder, ALanguage, AQuery, AResults);
end;

function HelpPageTitle(const APath: string): string;
var
  Match: TMatch;
begin
  Result := TPath.GetFileNameWithoutExtension(APath);
  try
    Match := TRegEx.Match(TFile.ReadAllText(APath, TEncoding.UTF8),
      '<title[^>]*>([\s\S]*?)</title>', [roIgnoreCase]);
    if Match.Success then
    begin
      Result := TNetEncoding.HTML.Decode(Trim(Match.Groups[1].Value));
      if Pos(' | ', Result) > 0 then Result := Copy(Result, 1, Pos(' | ', Result) - 1);
    end;
  except
    on E: EInOutError do ;
    on E: EFileStreamError do ;
  end;
end;

function HelpFolder: string;
begin
  Result := TPath.Combine(ExtractFilePath(ParamStr(0)), 'Help');
end;

function OpenPage(const APath: string): Boolean;
begin
  Result := (APath <> '') and TFile.Exists(APath) and
    (NativeInt(ShellExecute(0, 'open', PChar(APath), nil, nil, SW_SHOWNORMAL)) > 32);
end;

function OpenLocalHelp(const ALanguage: string): Boolean;
begin
  Result := OpenPage(HelpTopicPath(HelpFolder, ALanguage, 'index'));
end;

{$IFNDEF APPHELP_NO_WEBVIEW2}
function UrlCreateFromPathW(pszPath: PWideChar; pszUrl: PWideChar; var pcchUrl: DWORD; dwFlags: DWORD): HRESULT;
  stdcall; external 'shlwapi.dll';
function PathCreateFromUrlW(pszUrl: PWideChar; pszPath: PWideChar; var pcchPath: DWORD; dwFlags: DWORD): HRESULT;
  stdcall; external 'shlwapi.dll';

function PageUrl(const APath: string): string;
var
  Buffer: array[0..32767] of WideChar;
  Size: DWORD;
begin
  Result := '';
  Size := Length(Buffer);
  if Succeeded(UrlCreateFromPathW(PWideChar(APath), @Buffer[0], Size, 0)) then
    Result := PWideChar(@Buffer[0]);
end;


type
  THelpForm = class(TForm)
  private
    FEdge: TEdgeBrowser;
    FSearch: TEdit;
    FResults: TListBox;
    FPages: TStringList;
    FFolder, FLanguage, FPage: string;
    FTheme: THelpTheme;
    FFailed, FInitialPending: Boolean;
{$IFDEF APPHELP_PROBE}
    FProbeTimer: TTimer;
    FProbeNavigations, FProbeTicks: Integer;
    FProbeSelected: Boolean;
    procedure ProbeTick(Sender: TObject);
{$ENDIF}
    procedure StartNavigation(var Msg: TMessage); message WM_APP + 42;
    procedure SearchChanged(Sender: TObject);
    procedure ResultSelected(Sender: TObject);
    procedure Created(Sender: TCustomEdgeBrowser; AResult: HResult);
    procedure NavigationStarting(Sender: TCustomEdgeBrowser; Args: TNavigationStartingEventArgs);
    procedure SyncNavigatorFont(Sender: TCustomEdgeBrowser; AResult: HResult; const AResultObjectAsJson: string);
    procedure NavigationCompleted(Sender: TCustomEdgeBrowser; IsSuccess: Boolean;
      WebErrorStatus: COREWEBVIEW2_WEB_ERROR_STATUS);
    procedure Navigate(const APath: string);
  protected
    procedure DoShow; override;
  public
    constructor CreateHelp(AOwner: TComponent; const ALanguage, APage: string; ATheme: THelpTheme);
    destructor Destroy; override;
    property Failed: Boolean read FFailed;
  end;

constructor THelpForm.CreateHelp(AOwner: TComponent; const ALanguage, APage: string; ATheme: THelpTheme);
var
  Sidebar: TPanel;
begin
  inherited CreateNew(AOwner);
  FPages := TStringList.Create;
  FFolder := HelpFolder;
  FLanguage := ALanguage;
  FPage := APage;
  FTheme := ATheme;
  Caption := CommonText(ALanguage, 'Help.Title');
  Width := 900;
  Height := 620;
  Position := poOwnerFormCenter;
  Sidebar := TPanel.Create(Self);
  Sidebar.Parent := Self;
  Sidebar.Align := alLeft;
  Sidebar.Width := 220;
  FSearch := TEdit.Create(Self);
  FSearch.Parent := Sidebar;
  FSearch.Font.Name := 'Segoe UI';
  FSearch.Font.Height := -MulDiv(14, CurrentPPI, 96);
  FSearch.Align := alTop;
  FSearch.TextHint := CommonText(ALanguage, 'Help.Search');
  FResults := TListBox.Create(Self);
  FResults.Parent := Sidebar;
  FResults.Font.Assign(FSearch.Font);
  FResults.Align := alClient;
  FResults.OnClick := ResultSelected;
  FSearch.OnChange := SearchChanged;
  FEdge := TEdgeBrowser.Create(Self);
  FEdge.Parent := Self;
  FEdge.Align := alClient;
  FEdge.OnCreateWebViewCompleted := Created;
  FEdge.OnNavigationStarting := NavigationStarting;
  FEdge.OnNavigationCompleted := NavigationCompleted;
  FEdge.OnExecuteScript := SyncNavigatorFont;
  SearchChanged(Self);
end;

destructor THelpForm.Destroy;
begin
  if Assigned(FEdge) then
  begin
    // WebView callbacks can arrive while the form is being destroyed.
    FEdge.OnCreateWebViewCompleted := nil;
    FEdge.OnNavigationStarting := nil;
    FEdge.OnNavigationCompleted := nil;
    FEdge.OnExecuteScript := nil;
    FreeAndNil(FEdge);
  end;
  FreeAndNil(FPages);
  inherited;
end;

procedure THelpForm.DoShow;
begin
  inherited;
  try
    FEdge.CreateWebView;
  except
    on E: Exception do
    begin
      FFailed := True;
      ModalResult := mrCancel;
    end;
  end;
end;

procedure THelpForm.SearchChanged(Sender: TObject);
var
  Pages: TStringList;
  Page: string;
begin
  Pages := TStringList.Create;
  try
    try
      SearchLocalHelp(FFolder, FLanguage, FSearch.Text, Pages);
    except
      on E: EInOutError do Pages.Clear;
      on E: EFileStreamError do Pages.Clear;
    end;
    FResults.Items.BeginUpdate;
    try
      FResults.Clear;
      FPages.Assign(Pages);
      for Page in Pages do
        FResults.Items.Add(HelpPageTitle(Page));
    finally
      FResults.Items.EndUpdate;
    end;
    FResults.Hint := Pages.Text;
  finally
    Pages.Free;
  end;
end;

procedure THelpForm.ResultSelected(Sender: TObject);
begin
  if (FResults.ItemIndex >= 0) and (FResults.ItemIndex < FPages.Count) then
    Navigate(FPages[FResults.ItemIndex]);
end;

procedure THelpForm.Navigate(const APath: string);
var
  Url: string;
begin
  Url := PageUrl(APath);
  if (Url = '') or not FEdge.Navigate(Url) then
  begin
    if FInitialPending then
    begin
      FFailed := True;
      ModalResult := mrCancel;
    end;
  end;
end;

procedure THelpForm.Created(Sender: TCustomEdgeBrowser; AResult: HResult);
begin
  if AResult < 0 then
  begin
    FFailed := True;
    ModalResult := mrCancel;
  end
  else
  begin
    // VCL registers navigation events after the creation callback returns.
    PostMessage(Handle, WM_APP + 42, 0, 0);
  end;
end;

procedure THelpForm.StartNavigation(var Msg: TMessage);
begin
  FInitialPending := True;
  Navigate(FPage);
end;

procedure THelpForm.NavigationStarting(Sender: TCustomEdgeBrowser; Args: TNavigationStartingEventArgs);
var
  Uri: PWideChar;
  Buffer: array[0..32767] of WideChar;
  Size: DWORD;
  Root, Path: string;
begin
  Uri := nil;
  if not Succeeded(Args.ArgsInterface.Get_uri(Uri)) then
  begin
    Args.ArgsInterface.Set_Cancel(1);
    Exit;
  end;
  try
    if SameText(string(Uri), 'about:blank') then Exit;
    Size := Length(Buffer);
    if not Succeeded(PathCreateFromUrlW(Uri, @Buffer[0], Size, 0)) then
    begin
      Args.ArgsInterface.Set_Cancel(1);
      Exit;
    end;
    Path := TPath.GetFullPath(string(PWideChar(@Buffer[0])));
    Root := IncludeTrailingPathDelimiter(TPath.GetFullPath(FFolder));
    if not SameText(Copy(Path, 1, Length(Root)), Root) then Args.ArgsInterface.Set_Cancel(1);
  finally
    CoTaskMemFree(Uri);
  end;
end;

procedure THelpForm.SyncNavigatorFont(Sender: TCustomEdgeBrowser; AResult: HResult;
  const AResultObjectAsJson: string);
var
  Value: TJSONValue;
  Family, SizeValue: TJSONValue;
  FontName: string;
  FontPixels, Separator: Integer;
begin
  if AResult < 0 then Exit;
  Value := TJSONObject.ParseJSONValue(AResultObjectAsJson);
  try
    if not (Value is TJSONObject) then Exit;
    Family := TJSONObject(Value).GetValue('fontFamily');
    SizeValue := TJSONObject(Value).GetValue('fontSize');
    if not (Family is TJSONString) or not (SizeValue is TJSONNumber) then Exit;
    FontName := TJSONString(Family).Value;
    Separator := Pos(',', FontName);
    if Separator > 0 then FontName := Copy(FontName, 1, Separator - 1);
    FontName := Trim(StringReplace(StringReplace(FontName, '"', '', [rfReplaceAll]), #39, '', [rfReplaceAll]));
    FontPixels := Round(TJSONNumber(SizeValue).AsDouble);
    if (FontName = '') or (FontPixels < 8) or (FontPixels > 48) then Exit;
    SendMessage(FResults.Handle, WM_SETREDRAW, 0, 0);
    try
      FSearch.Font.Name := FontName;
      FSearch.Font.Height := -MulDiv(FontPixels, CurrentPPI, 96);
      FResults.Font.Assign(FSearch.Font);
    finally
      SendMessage(FResults.Handle, WM_SETREDRAW, 1, 0);
      RedrawWindow(FResults.Handle, nil, 0, RDW_INVALIDATE or RDW_ERASE or RDW_FRAME or RDW_UPDATENOW);
      FSearch.Invalidate;
    end;
  finally
    Value.Free;
  end;
end;

procedure THelpForm.NavigationCompleted(Sender: TCustomEdgeBrowser; IsSuccess: Boolean;
  WebErrorStatus: COREWEBVIEW2_WEB_ERROR_STATUS);
begin
  if FInitialPending then
  begin
    FInitialPending := False;
    if not IsSuccess then
    begin
      FFailed := True;
      ModalResult := mrCancel;
      Exit;
    end;
  end;
  if not IsSuccess then Exit;
{$IFDEF APPHELP_PROBE}
  if (not FProbeSelected and EndsText('/index.html', FEdge.LocationURL)) or
     (FProbeSelected and EndsText('/settings.html', FEdge.LocationURL)) then
    Inc(FProbeNavigations);
{$ENDIF}
  FEdge.ExecuteScript('(()=>{const s=getComputedStyle(document.body);' +
    'return {fontFamily:s.fontFamily,fontSize:parseFloat(s.fontSize)};})()');
  case FTheme of
    htLight: FEdge.ExecuteScript('document.documentElement.style.setProperty("color-scheme","light","important");document.body.style.setProperty("color-scheme","light","important")');
    htDark: FEdge.ExecuteScript('document.documentElement.style.setProperty("color-scheme","dark","important");document.body.style.setProperty("color-scheme","dark","important")');
  end;
end;
{$IFDEF APPHELP_PROBE}
procedure THelpForm.ProbeTick(Sender: TObject);
var
  I: Integer;
begin
  Inc(FProbeTicks);
  if FProbeTicks > 100 then
  begin
    ModalResult := mrCancel;
    Exit;
  end;
  if (FProbeNavigations > 0) and not FProbeSelected then
  begin
    for I := 0 to FPages.Count - 1 do
      if SameText(TPath.GetFileName(FPages[I]), 'settings.html') then
      begin
        FProbeSelected := True;
        FResults.ItemIndex := I;
        ResultSelected(FResults);
        Exit;
      end;
  end;
  if FProbeSelected and (FProbeNavigations >= 2) and
     (Abs(FResults.Font.Height) = MulDiv(20, CurrentPPI, 96)) and
     (FResults.Font.Name = 'Segoe UI') then ModalResult := mrOk;
end;

function ProbeHelpNavigation: Boolean;
var
  Form: THelpForm;
  Page: string;
begin
  Result := False;
  Page := HelpTopicPath(HelpFolder, 'en', 'index');
  if Page = '' then Exit;
  Form := THelpForm.CreateHelp(nil, 'en', Page, htSystem);
  try
    Form.FProbeTimer := TTimer.Create(Form);
    Form.FProbeTimer.Interval := 200;
    Form.FProbeTimer.OnTimer := Form.ProbeTick;
    Form.ShowModal;
    Result := (Form.ModalResult = mrOk) and not Form.FFailed;
  finally
    Form.Free;
  end;
end;
{$ENDIF}
{$ENDIF}

function ShowLocalHelp(AOwner: TComponent; const ALanguage, ATopic: string;
  ATheme: THelpTheme; AUseWebView: Boolean): Boolean;
var
  Page: string;
{$IFNDEF APPHELP_NO_WEBVIEW2}
  Form: THelpForm;
{$ENDIF}
begin
  Page := HelpTopicPath(HelpFolder, ALanguage, ATopic);
  Result := False;
  if Page = '' then Exit;
{$IFNDEF APPHELP_NO_WEBVIEW2}
  if AUseWebView then
  begin
    try
      Form := THelpForm.CreateHelp(AOwner, ALanguage, Page, ATheme);
      try
        Form.ShowModal;
        if not Form.Failed then Exit(True);
      finally
        Form.Free;
      end;
    except
      on E: Exception do
      begin
        // The installed runtime or loader may be unavailable.
      end;
    end;
  end;
{$ENDIF}
  Result := OpenPage(Page);
end;

end.
