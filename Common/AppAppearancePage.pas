unit AppAppearancePage;

interface

uses System.Classes, Vcl.Forms, Vcl.StdCtrls, AppSettingsPage;

type
  TAppAppearancePage = class(TAppSettingsPage)
    LanguageLabel: TLabel;
    LanguageCombo: TComboBox;
    ThemeLabel: TLabel;
    ThemeCombo: TComboBox;
    ToolbarCheck: TCheckBox;
    StatusBarCheck: TCheckBox;
    ResetLayoutButton: TButton;
    procedure ResetLayoutClick(Sender: TObject);
    procedure SelectionChanged(Sender: TObject);
  private
    FResetLayout: Boolean;
    function MainWindow: TForm;
  public
    procedure RefreshLanguage; override;
    procedure LoadValues; override;
    procedure ApplyValues; override;
    procedure RestoreDefaults; override;
  end;

implementation

uses Vcl.Themes, AppContext, AppThemes, AppLocalization, AppMainForm;

{$R *.dfm}

function TAppAppearancePage.MainWindow: TForm;
begin
  Result := nil;
  if (Owner <> nil) and (Owner.Owner is TAppMainForm) then
    Result := TAppMainForm(Owner.Owner);
end;

procedure TAppAppearancePage.LoadValues;
var
  Style: string;
  Codes: TStringList;
begin
  RefreshLanguage;
  Codes := TStringList.Create;
  try
    GetCommonLanguages(Codes, LanguageCombo.Items);
    LanguageCombo.ItemIndex := Codes.IndexOf(Language.Code);
    if LanguageCombo.ItemIndex < 0 then LanguageCombo.ItemIndex := 0;
  finally
    Codes.Free;
  end;
  ThemeCombo.Items.Clear;
  ThemeCombo.Items.Add(Language.Text('Auto'));
  for Style in TStyleManager.StyleNames do ThemeCombo.Items.Add(Style);
  ThemeCombo.ItemIndex := ThemeCombo.Items.IndexOf(Preferences.ReadString('Appearance', 'Style', ''));
  if ThemeCombo.ItemIndex < 0 then ThemeCombo.ItemIndex := 0;
  if MainWindow is TAppMainForm then
  begin
    ToolbarCheck.Enabled := TAppMainForm(MainWindow).ActToolbar.Enabled;
    ToolbarCheck.Checked := TAppMainForm(MainWindow).MainToolBar.Visible;
    StatusBarCheck.Checked := TAppMainForm(MainWindow).MainStatusBar.Visible;
  end
  else
  begin
    ToolbarCheck.Checked := Preferences.ReadBool('Appearance', 'ShowToolbar', True);
    StatusBarCheck.Checked := Preferences.ReadBool('Appearance', 'ShowStatusBar', True);
  end;
  FResetLayout := False;
end;

procedure TAppAppearancePage.RefreshLanguage;
var
  SelectedTheme: Integer;
begin
  LanguageLabel.Caption := Language.Text('Language');
  ThemeLabel.Caption := Language.Text('Theme');
  LayoutFields([LanguageLabel, ThemeLabel], [LanguageCombo, ThemeCombo]);
  ToolbarCheck.Left := LanguageCombo.Left;
  StatusBarCheck.Left := LanguageCombo.Left;
  ResetLayoutButton.Left := LanguageCombo.Left;
  ToolbarCheck.Caption := CommonText(Language.Code, 'Toolbar');
  StatusBarCheck.Caption := CommonText(Language.Code, 'StatusBar');
  ResetLayoutButton.Caption := CommonText(Language.Code, 'Layout');
  if ThemeCombo.Items.Count > 0 then
  begin
    SelectedTheme := ThemeCombo.ItemIndex;
    ThemeCombo.Items[0] := Language.Text('Auto');
    ThemeCombo.ItemIndex := SelectedTheme;
  end;
end;

procedure TAppAppearancePage.SelectionChanged(Sender: TObject);
begin
  Changed(Sender);
end;

procedure TAppAppearancePage.ResetLayoutClick(Sender: TObject);
begin
  FResetLayout := True;
  ToolbarCheck.Checked := ToolbarCheck.Enabled;
  StatusBarCheck.Checked := True;
  Changed(Self);
end;

procedure TAppAppearancePage.ApplyValues;
var
  Code, Style: string;
  Codes, Names: TStringList;
begin
  Code := 'en';
  Codes := TStringList.Create;
  Names := TStringList.Create;
  try
    GetCommonLanguages(Codes, Names);
    if (LanguageCombo.ItemIndex >= 0) and (LanguageCombo.ItemIndex < Codes.Count) then
      Code := Codes[LanguageCombo.ItemIndex];
  finally
    Names.Free;
    Codes.Free;
  end;
  Style := '';
  if ThemeCombo.ItemIndex > 0 then Style := ThemeCombo.Text;
  Preferences.WriteString('General', 'Language', Code);
  Preferences.WriteString('Appearance', 'Style', Style);
  Language.Select(Code);
  if not DeferSettingsTheme then
    ApplyTheme(Style);
  if MainWindow is TAppMainForm then
  begin
    if FResetLayout then TAppMainForm(MainWindow).ActResetLayout.Execute;
    TAppMainForm(MainWindow).ApplyBarVisibility(ToolbarCheck.Checked, StatusBarCheck.Checked);
  end;
  FResetLayout := False;
end;

procedure TAppAppearancePage.RestoreDefaults;
begin
  LanguageCombo.ItemIndex := 0;
  ThemeCombo.ItemIndex := 0;
  ToolbarCheck.Checked := ToolbarCheck.Enabled;
  StatusBarCheck.Checked := True;
  FResetLayout := False;
  Changed(Self);
end;

end.
