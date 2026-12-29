unit AppMainForm;

interface

uses
  Winapi.Messages, System.SysUtils, System.Classes, System.Actions, Vcl.Forms, Vcl.Controls, Vcl.ExtCtrls, Vcl.Menus,
  Vcl.ActnList, Vcl.ComCtrls, Vcl.ToolWin, Vcl.ImgList, AppLayout, AppSettingsForm;

type
  TAppMainForm = class(TForm)
    MainMenu: TMainMenu;
    MenuFile: TMenuItem;
    MenuExit: TMenuItem;
    MenuEdit: TMenuItem;
    MenuView: TMenuItem;
    MenuToolbar: TMenuItem;
    MenuStatusBar: TMenuItem;
    MenuResetLayout: TMenuItem;
    MenuTools: TMenuItem;
    MenuSettings: TMenuItem;
    MenuHelp: TMenuItem;
    MenuGuide: TMenuItem;
    MenuAbout: TMenuItem;
    Commands: TActionList;
    ActExit: TAction;
    ActToolbar: TAction;
    ActStatusBar: TAction;
    ActResetLayout: TAction;
    ActSettings: TAction;
    ActHelp: TAction;
    ActAbout: TAction;
    CommandImages: TImageList;
    MainToolBar: TToolBar;
    SettingsButton: TToolButton;
    MainStatusBar: TStatusBar;
    ClientPanel: TPanel;
    procedure StandardCommand(Sender: TObject);
  private
    FDefaults: TLayoutDefaults;
    FPreviousException: TExceptionEvent;
    FExceptionInstalled: Boolean;
    procedure HandleException(Sender: TObject; E: Exception);
    procedure RefreshMenus;
    procedure LoadIcons;
    procedure CMDialogKey(var Message: TWMKeyDown); message CM_DIALOGKEY;
  protected
    procedure DoCreate; override;
    procedure DoClose(var Action: TCloseAction); override;
    procedure InitializeApplication; virtual;
    procedure ConfigureToolbar; virtual;
    procedure AddToolCommand(AAction: TBasicAction);
    procedure AddToolSeparator;
    procedure UpdateActionHint(AAction: TCustomAction);
    procedure LoadApplicationState; virtual;
    procedure SaveApplicationState; virtual;
    procedure RefreshPreferences; virtual;
    function CreateSettingsForm: TAppSettingsForm; virtual;
    procedure OpenSettings; virtual;
  public
    function IsShortCut(var Message: TWMKey): Boolean; override;
    procedure ApplyBarVisibility(AToolbar, AStatusBar: Boolean);
    destructor Destroy; override;
  end;

implementation

uses
  Winapi.Windows, Vcl.Graphics, Vcl.Themes, AppContext, AppIcons, AppAbout,
  AppDialogs, AppHelp, AppVersion, AppThemes;

{$R *.dfm}

function TAppMainForm.IsShortCut(var Message: TWMKey): Boolean;
var
  Key: SmallInt;
  NeedsShift: Boolean;
begin
  Key := VkKeyScanEx(',', GetKeyboardLayout(0));
  NeedsShift := (Key and $100) <> 0;
  if (Key <> -1) and (Application.MainForm = Self) and ActSettings.Enabled and
    (GetKeyState(VK_CONTROL) < 0) and (GetKeyState(VK_MENU) >= 0) and
    ((GetKeyState(VK_SHIFT) < 0) = NeedsShift) and
    (Message.CharCode = Word(Key and $FF)) then
  begin
    Result := ActSettings.Execute;
    Exit;
  end;
  Result := inherited IsShortCut(Message);
end;
procedure TAppMainForm.CMDialogKey(var Message: TWMKeyDown);
begin
  if (Message.CharCode = VK_ESCAPE) and (GetKeyState(VK_CONTROL) >= 0) and
    (GetKeyState(VK_SHIFT) >= 0) and (GetKeyState(VK_MENU) >= 0) then
  begin
    if (Application.MainForm = Self) and Assigned(Preferences()) and
      Preferences.ReadBool('General', 'EscapeClosesApp', False) then
    begin
      Close;
      Message.Result := 1;
      Exit;
    end;
  end;
  inherited;
end;

procedure TAppMainForm.DoCreate;
begin
  inherited;
  FDefaults := TLayoutDefaults.Create;
  SaveLayout(Self, FDefaults.Ini);
  SaveControlLayout(Self, MainStatusBar, FDefaults.Ini);
  FPreviousException := Application.OnException;
  Application.OnException := HandleException;
  FExceptionInstalled := True;
  MainToolBar.DisabledImages := DisabledCommandImages(CommandImages);
  InitializeApplication;
  ConfigureToolbar;
  SaveControlLayout(Self, MainToolBar, FDefaults.Ini);
  LoadApplicationState;
  if Preferences.ValueExists('Appearance', 'ShowToolbar') then
    MainToolBar.Visible := Preferences.ReadBool('Appearance', 'ShowToolbar', MainToolBar.Visible);
  if Preferences.ValueExists('Appearance', 'ShowStatusBar') then
    MainStatusBar.Visible := Preferences.ReadBool('Appearance', 'ShowStatusBar', MainStatusBar.Visible);
  if not ActToolbar.Enabled then MainToolBar.Visible := False;
  RefreshPreferences;
end;

procedure TAppMainForm.ApplyBarVisibility(AToolbar, AStatusBar: Boolean);
begin
  MainToolBar.Visible := AToolbar and ActToolbar.Enabled;
  MainStatusBar.Visible := AStatusBar;
  ActToolbar.Checked := MainToolBar.Visible;
  ActStatusBar.Checked := MainStatusBar.Visible;
  Preferences.WriteBool('Appearance', 'ShowToolbar', MainToolBar.Visible);
  Preferences.WriteBool('Appearance', 'ShowStatusBar', MainStatusBar.Visible);
end;

procedure TAppMainForm.ConfigureToolbar;
begin
  ActToolbar.Enabled := MainToolBar.ButtonCount > 1;
  MainToolBar.Visible := ActToolbar.Enabled;
end;

procedure TAppMainForm.AddToolCommand(AAction: TBasicAction);
var
  Button: TToolButton;
begin
  Button := TToolButton.Create(Self);
  Button.Left := SettingsButton.Left;
  Button.Parent := MainToolBar;
  Button.Action := AAction;
end;

procedure TAppMainForm.AddToolSeparator;
var
  Button: TToolButton;
begin
  Button := TToolButton.Create(Self);
  Button.Left := SettingsButton.Left;
  Button.Parent := MainToolBar;
  Button.Style := tbsSeparator;
  Button.Width := ScaleValue(8);
end;

procedure TAppMainForm.UpdateActionHint(AAction: TCustomAction);
begin
  // VCL adds the shortcut when Application.HintShortCuts is enabled.
  AAction.Hint := StringReplace(AAction.Caption, '&', '', [rfReplaceAll]);
end;

procedure TAppMainForm.InitializeApplication;
begin
  Caption := Application.Title;
end;

procedure TAppMainForm.LoadApplicationState;
begin
  if not Preferences.ReadBool('General', 'RestoreMainLayout', True) then Exit;
  RestoreLayout(Self, Preferences);
  RestoreControlLayout(Self, MainToolBar, Preferences);
  RestoreControlLayout(Self, MainStatusBar, Preferences);
end;

procedure TAppMainForm.SaveApplicationState;
begin
  SaveLayout(Self, Preferences);
  SaveControlLayout(Self, MainToolBar, Preferences);
  SaveControlLayout(Self, MainStatusBar, Preferences);
  Preferences.UpdateFile;
end;

procedure TAppMainForm.DoClose(var Action: TCloseAction);
begin
  inherited;
  if Action <> caNone then
    SaveApplicationState;
end;

destructor TAppMainForm.Destroy;
begin
  if FExceptionInstalled then
    Application.OnException := FPreviousException;
  FDefaults.Free;
  inherited;
end;

procedure TAppMainForm.HandleException(Sender: TObject; E: Exception);
begin
  ShowException(Self, Language.Code, E);
  MainStatusBar.SimpleText := Language.Text('Error');
end;

procedure TAppMainForm.LoadIcons;
begin
  CommandImages.Clear;
  LoadCommandIcon(CommandImages, 'STD_CMD_SETTINGS');
  LoadCommandIcon(CommandImages, 'STD_CMD_HELP');
  LoadCommandIcon(CommandImages, 'STD_CMD_ABOUT');
  LoadCommandIcon(CommandImages, 'STD_CMD_EXIT');
end;

procedure TAppMainForm.RefreshMenus;
var
  I: Integer;
begin
  for I := 0 to MainMenu.Items.Count - 1 do
  begin
    MainMenu.Items[I].ImageIndex := -1;
    if MainMenu.Items[I] <> MenuSettings then
    begin
      MainMenu.Items[I].Visible := False;
      for var J := 0 to MainMenu.Items[I].Count - 1 do
        if MainMenu.Items[I].Items[J].Visible then
        begin
          MainMenu.Items[I].Visible := True;
          Break;
        end;
    end;
  end;
end;

procedure TAppMainForm.RefreshPreferences;
begin
  LoadIcons;
  MenuFile.Caption := Language.Text('File');
  MenuEdit.Caption := Language.Text('Edit');
  MenuView.Caption := Language.Text('View');
  MenuTools.Caption := Language.Text('Tools');
  MenuHelp.Caption := Language.Text('Help');
  ActExit.Caption := Language.Text('Exit');
  ActSettings.Caption := Language.Text('Settings');
  ActHelp.Caption := Language.Text('Guide');
  ActAbout.Caption := Language.Text('About');
  ActToolbar.Caption := Language.Text('Toolbar');
  ActStatusBar.Caption := Language.Text('StatusBar');
  ActResetLayout.Caption := Language.Text('Layout');
  ActToolbar.Checked := MainToolBar.Visible;
  ActStatusBar.Checked := MainStatusBar.Visible;
  for var I := 0 to Commands.ActionCount - 1 do
    if Commands.Actions[I] is TCustomAction then UpdateActionHint(TCustomAction(Commands.Actions[I]));
  RefreshMenus;
end;

function TAppMainForm.CreateSettingsForm: TAppSettingsForm;
begin
  Result := TAppSettingsForm.Create(Self);
end;

procedure TAppMainForm.OpenSettings;
var
  Settings: TAppSettingsForm;
  PreviousStyle, NewStyle: string;
  WasDeferred: Boolean;
begin
  PreviousStyle := Preferences.ReadString('Appearance', 'Style', '');
  WasDeferred := DeferSettingsTheme;
  DeferSettingsTheme := True;
  try
    Settings := CreateSettingsForm;
    try
      Settings.ShowModal;
    finally
      Settings.Free;
    end;
  finally
    DeferSettingsTheme := WasDeferred;
  end;
  NewStyle := Preferences.ReadString('Appearance', 'Style', '');
  // Changing styles can recreate window handles. Wait until the modal form is destroyed.
  if not WasDeferred and (NewStyle <> PreviousStyle) then
    ApplyTheme(NewStyle);
  RefreshPreferences;
end;

procedure TAppMainForm.StandardCommand(Sender: TObject);
var
  Theme: THelpTheme;
begin
  if Sender = ActExit then Close
  else if Sender = ActSettings then OpenSettings
  else if Sender = ActAbout then TAboutForm.Execute(Self, Application.Title, Application.Title)
  else if Sender = ActToolbar then
  begin
    ApplyBarVisibility(not MainToolBar.Visible, MainStatusBar.Visible);
  end
  else if Sender = ActStatusBar then
  begin
    ApplyBarVisibility(MainToolBar.Visible, not MainStatusBar.Visible);
  end
  else if Sender = ActResetLayout then
  begin
    if Confirm(Self, Language.Code, Language.Text('ConfirmResetLayout')) then
    begin
      RestoreLayout(Self, FDefaults.Ini);
      RestoreControlLayout(Self, MainToolBar, FDefaults.Ini);
      RestoreControlLayout(Self, MainStatusBar, FDefaults.Ini);
      ResetLayout(Self, Preferences);
      ApplyBarVisibility(MainToolBar.Visible, MainStatusBar.Visible);
    end;
  end
  else if Sender = ActHelp then
  begin
    if GetRValue(ColorToRGB(StyleServices.GetStyleColor(scWindow))) < 128 then
      Theme := htDark
    else Theme := htLight;
    ShowLocalHelp(Self, Language.Code, 'index', Theme);
  end;
end;

end.







