unit AppSettingsForm;

interface

uses System.Classes, Vcl.Forms, Vcl.Controls, Vcl.StdCtrls, Vcl.ExtCtrls, Vcl.ImgList, Vcl.Buttons,
  AppSettingsPage;

type
  TAppSettingsForm = class(TForm)
    Navigation: TListBox;
    PagePanel: TPanel;
    ButtonPanel: TPanel;
    DefaultsButton: TBitBtn;
    OKButton: TBitBtn;
    ApplyButton: TBitBtn;
    CancelButton: TBitBtn;
    procedure NavigationChange(Sender: TObject);
    procedure ApplyClick(Sender: TObject);
    procedure DefaultsClick(Sender: TObject);
  private
    FPages: TList;
    FPageKeys: TStringList;
    FLoaded: Boolean;
    FDirty: Boolean;
    FButtonImages: TImageList;
    procedure LoadIcons;
    procedure RefreshLanguage;
    procedure LayoutButtons(Sender: TObject);
    procedure PageChanged(Sender: TObject);
    procedure ShowPage(AIndex: Integer);
  protected
    procedure RegisterPages; virtual;
    procedure AddPage(const ATitleKey: string; AClass: TAppSettingsPageClass);
    procedure DoCreate; override;
    function ApplyPages: Boolean;
  public
    function CloseQuery: Boolean; override;
    destructor Destroy; override;
  end;

implementation

uses Winapi.Windows, AppContext, AppAppearancePage, AppLoggingPage, AppIcons, AppDialogs, Vcl.Graphics, AppLocalization;

{$R *.dfm}

type
  TGeneralSettingsPage = class(TAppSettingsPage)
  private
    RememberLayout: TCheckBox;
    EscapeClosesApp: TCheckBox;
    procedure ValueChanged(Sender: TObject);
  public
    constructor Create(AOwner: TComponent); override;
    procedure RefreshLanguage; override;
    procedure LoadValues; override;
    procedure ApplyValues; override;
    procedure RestoreDefaults; override;
  end;

constructor TGeneralSettingsPage.Create(AOwner: TComponent);
begin
  inherited CreateNew(AOwner);
  RememberLayout := TCheckBox.Create(Self);
  RememberLayout.Parent := Self;
  RememberLayout.SetBounds(16, 16, 300, 24);
  RememberLayout.OnClick := ValueChanged;
  EscapeClosesApp := TCheckBox.Create(Self);
  EscapeClosesApp.Parent := Self;
  EscapeClosesApp.SetBounds(16, 48, 360, 24);
  EscapeClosesApp.OnClick := ValueChanged;
end;

procedure TGeneralSettingsPage.ValueChanged(Sender: TObject);
begin
  Changed(Sender);
end;

procedure TGeneralSettingsPage.RefreshLanguage;
begin
  RememberLayout.Caption := CommonText(Language.Code, 'Settings.RestoreLayout');

  RememberLayout.Width := 360;
  EscapeClosesApp.Caption := CommonText(Language.Code, 'Settings.EscapeCloses');

end;

procedure TGeneralSettingsPage.LoadValues;
begin
  RefreshLanguage;
  RememberLayout.Checked := Preferences.ReadBool('General', 'RestoreMainLayout', True);
  EscapeClosesApp.Checked := Preferences.ReadBool('General', 'EscapeClosesApp', False);
end;

procedure TGeneralSettingsPage.ApplyValues;
begin
  Preferences.WriteBool('General', 'RestoreMainLayout', RememberLayout.Checked);
  Preferences.WriteBool('General', 'EscapeClosesApp', EscapeClosesApp.Checked);
end;

procedure TGeneralSettingsPage.RestoreDefaults;
begin
  RememberLayout.Checked := True;
  EscapeClosesApp.Checked := False;
  Changed(Self);
end;


var
  LastSettingsPageKey: string;

function SettingsPageTitle(const AKey: string): string;
begin
  Result := Language.Text(AKey);
end;

procedure TAppSettingsForm.DoCreate;
begin
  inherited;
  FPages := TList.Create;
  FPageKeys := TStringList.Create;
  FButtonImages := TImageList.Create(Self);
  FButtonImages.Width := 16;
  FButtonImages.Height := 16;
  FButtonImages.ColorDepth := cd32Bit;
  ButtonPanel.OnResize := LayoutButtons;
  LayoutButtons(ButtonPanel);
  LoadIcons;
  DefaultsButton.Images := FButtonImages; DefaultsButton.ImageIndex := 0;
  OKButton.Images := FButtonImages; OKButton.ImageIndex := 1;
  ApplyButton.Images := FButtonImages; ApplyButton.ImageIndex := 2;
  CancelButton.Images := FButtonImages; CancelButton.ImageIndex := 3;
  RegisterPages;
  Navigation.Visible := FPages.Count > 1;
  if FPages.Count > 0 then
  begin
    if FPageKeys.IndexOf(LastSettingsPageKey) >= 0 then
      ShowPage(FPageKeys.IndexOf(LastSettingsPageKey))
    else ShowPage(0);
  end;
  RefreshLanguage;
  ApplyButton.Enabled := False;
  FLoaded := True;
end;

procedure TAppSettingsForm.LayoutButtons(Sender: TObject);
var
  Gap, Margin, X: Integer;
begin
  Gap := MulDiv(8, CurrentPPI, 96);
  Margin := MulDiv(14, CurrentPPI, 96);
  DefaultsButton.Left := Navigation.Left;
  X := ButtonPanel.ClientWidth - Margin;
  CancelButton.Left := X - CancelButton.Width;
  ApplyButton.Left := CancelButton.Left - Gap - ApplyButton.Width;
  OKButton.Left := ApplyButton.Left - Gap - OKButton.Width;
end;

procedure TAppSettingsForm.RefreshLanguage;
var
  I, SelectedPage: Integer;
begin
  SelectedPage := Navigation.ItemIndex;
  Caption := Language.Text('Settings');
  DefaultsButton.Caption := Language.Text('Defaults');
  OKButton.Caption := Language.Text('OK');
  ApplyButton.Caption := Language.Text('Apply');
  CancelButton.Caption := Language.Text('Cancel');
  for I := 0 to FPages.Count - 1 do
  begin
    Navigation.Items[I] := SettingsPageTitle(FPageKeys[I]);
    TAppSettingsPage(FPages[I]).RefreshLanguage;
  end;
  Navigation.ItemIndex := SelectedPage;
  ConfigureDialogButton(DefaultsButton, CurrentPPI);
  ConfigureDialogButton(OKButton, CurrentPPI);
  ConfigureDialogButton(ApplyButton, CurrentPPI);
  ConfigureDialogButton(CancelButton, CurrentPPI);
end;

procedure TAppSettingsForm.LoadIcons;
begin
  FButtonImages.Clear;
  LoadCommandIcon(FButtonImages, 'STD_CMD_DEFAULTS');
  LoadCommandIcon(FButtonImages, 'STD_CMD_OK');
  LoadCommandIcon(FButtonImages, 'STD_CMD_APPLY');
  LoadCommandIcon(FButtonImages, 'STD_CMD_CANCEL');
end;

destructor TAppSettingsForm.Destroy;
begin
  FPageKeys.Free;
  FPages.Free;
  inherited;
end;

procedure TAppSettingsForm.RegisterPages;
begin
  AddPage('General', TGeneralSettingsPage);
  AddPage('Appearance', TAppAppearancePage);
  AddPage('LoggingTitle', TAppLoggingPage);
end;

procedure TAppSettingsForm.AddPage(const ATitleKey: string; AClass: TAppSettingsPageClass);
var
  Page: TAppSettingsPage;
begin
  Page := AClass.Create(Self);
  Page.BorderStyle := bsNone;
  Page.Parent := PagePanel;
  Page.Align := alClient;
  Page.Visible := False;
  Page.LoadValues;
  Page.OnChanged := PageChanged;
  FPages.Add(Page);
  FPageKeys.Add(ATitleKey);
  Navigation.Items.Add(SettingsPageTitle(ATitleKey));
end;

procedure TAppSettingsForm.ShowPage(AIndex: Integer);
var
  I: Integer;
begin
  if (AIndex < 0) or (AIndex >= FPages.Count) then Exit;
  for I := 0 to FPages.Count - 1 do
    TAppSettingsPage(FPages[I]).Visible := I = AIndex;
  Navigation.ItemIndex := AIndex;
  LastSettingsPageKey := FPageKeys[AIndex];
end;

procedure TAppSettingsForm.NavigationChange(Sender: TObject);
begin
  ShowPage(Navigation.ItemIndex);
end;

procedure TAppSettingsForm.PageChanged(Sender: TObject);
begin
  if FLoaded then
  begin
    FDirty := True;
    ApplyButton.Enabled := True;
  end;
end;

function TAppSettingsForm.ApplyPages: Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := 0 to FPages.Count - 1 do
    if not TAppSettingsPage(FPages[I]).Validate then
    begin
      ShowPage(I);
      Exit;
    end;
  for I := 0 to FPages.Count - 1 do TAppSettingsPage(FPages[I]).ApplyValues;
  Preferences.UpdateFile;
  RefreshLanguage;
  LoadIcons;
  FDirty := False;
  ApplyButton.Enabled := False;
  Result := True;
end;

function TAppSettingsForm.CloseQuery: Boolean;
var
  Choice: TSaveChangesResult;
  Prompt: string;
begin
  Result := inherited CloseQuery;
  if not Result or not FDirty or (ModalResult = mrOk) then Exit;
  Prompt := CommonText(Language.Code, 'Settings.ApplyPending');
  Choice := ConfirmSaveChanges(Self, Language.Code, Prompt);
  case Choice of
    scrSave: Result := ApplyPages;
    scrDiscard: Result := True;
    scrCancel: Result := False;
  end;
end;

procedure TAppSettingsForm.ApplyClick(Sender: TObject);
begin
  if ApplyPages and (Sender = OKButton) then ModalResult := mrOk;
end;

procedure TAppSettingsForm.DefaultsClick(Sender: TObject);
begin
  if (Navigation.ItemIndex >= 0) and (Navigation.ItemIndex < FPages.Count) then
    TAppSettingsPage(FPages[Navigation.ItemIndex]).RestoreDefaults;
end;

end.

