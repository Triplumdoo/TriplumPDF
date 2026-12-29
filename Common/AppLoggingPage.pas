unit AppLoggingPage;

interface

uses System.Classes, Vcl.Forms, Vcl.Controls, Vcl.StdCtrls, Vcl.ExtCtrls, Vcl.ImgList, Vcl.Buttons, AppSettingsPage;

var
  DefaultLoggingEnabled: Boolean = False;

type
  TAppLoggingPage = class(TAppSettingsPage)
    EnabledCheck: TCheckBox;
    DaysLabel: TLabel;
    DaysEdit: TEdit;
    OpenFolderButton: TBitBtn;
    procedure ValueChanged(Sender: TObject);
    procedure OpenFolderClick(Sender: TObject);
  private
    FImages: TImageList;
    procedure LoadIcons;
    procedure LayoutOpenFolderButton;
  public
    procedure RefreshLanguage; override;
    procedure LoadValues; override;
    function Validate: Boolean; override;
    procedure ApplyValues; override;
    procedure RestoreDefaults; override;
    destructor Destroy; override;
  end;

implementation

uses Winapi.Windows, Winapi.ShellAPI, System.SysUtils, System.IOUtils, Vcl.Graphics,
  AppContext, AppSettings, AppLogging, AppDialogs, AppIcons;

{$R *.dfm}

function LogsFolder: string;
begin
  Result := TPath.Combine(ExtractFileDir(SettingsPath(ParamStr(0), DetectAppMode(ParamStr(0)))), 'Logs');
end;

procedure TAppLoggingPage.LoadIcons;
begin
  if FImages = nil then
  begin
    FImages := TImageList.Create(Self);
    FImages.Width := 16;
    FImages.Height := 16;
    FImages.ColorDepth := cd32Bit;
  end;
  FImages.Clear;
  LoadCommandIcon(FImages, 'STD_CMD_LOG_FOLDER');
  OpenFolderButton.Images := FImages;
  OpenFolderButton.ImageIndex := 0;
end;

procedure TAppLoggingPage.LayoutOpenFolderButton;
var
  TextCanvas: TControlCanvas;
  TextWidth: Integer;
begin
  TextCanvas := TControlCanvas.Create;
  try
    TextCanvas.Control := OpenFolderButton;
    TextCanvas.Font.Assign(OpenFolderButton.Font);
    TextWidth := TextCanvas.TextWidth(OpenFolderButton.Caption);
  finally
    TextCanvas.Free;
  end;
  OpenFolderButton.Layout := blGlyphLeft;
  OpenFolderButton.Margin := -1;
  OpenFolderButton.Spacing := MulDiv(4, CurrentPPI, 96);
  OpenFolderButton.Width := TextWidth + MulDiv(16 + 4 + 24, CurrentPPI, 96);
end;

destructor TAppLoggingPage.Destroy;
begin
  if Assigned(OpenFolderButton) then OpenFolderButton.Images := nil;
  inherited;
end;

procedure TAppLoggingPage.LoadValues;
var
  Days: Integer;
begin
  RefreshLanguage;
  Days := Preferences.ReadInteger('Logging', 'Days', 30);
  if (Days < 1) or (Days > 3650) then Days := 30;
  EnabledCheck.Checked := Preferences.ReadBool('Logging', 'Enabled', DefaultLoggingEnabled);
  DaysEdit.Text := IntToStr(Days);
end;

procedure TAppLoggingPage.RefreshLanguage;
begin
  EnabledCheck.Caption := Language.Text('EnableLogging');
  DaysLabel.Caption := Language.Text('Retention');
  LayoutFields([DaysLabel], [DaysEdit]);
  OpenFolderButton.Caption := Language.Text('Logs');
  ConfigureDialogButton(OpenFolderButton, CurrentPPI);
  LoadIcons;
  LayoutOpenFolderButton;
end;

procedure TAppLoggingPage.ValueChanged(Sender: TObject);
begin
  Changed(Sender);
end;

function TAppLoggingPage.Validate: Boolean;
var
  Days: Integer;
begin
  Result := TryStrToInt(DaysEdit.Text, Days);
  if Result then Result := (Days >= 1) and (Days <= 3650);
  if not Result then
  begin
    ShowWarning(Self, Language.Code, Language.Text('Retention'));
    if DaysEdit.CanFocus then DaysEdit.SetFocus;
  end;
end;

procedure TAppLoggingPage.ApplyValues;
begin
  Preferences.WriteBool('Logging', 'Enabled', EnabledCheck.Checked);
  Preferences.WriteInteger('Logging', 'Days', StrToInt(DaysEdit.Text));
  ConfigureLog(LogsFolder, EnabledCheck.Checked, StrToInt(DaysEdit.Text));
end;

procedure TAppLoggingPage.RestoreDefaults;
begin
  EnabledCheck.Checked := DefaultLoggingEnabled;
  DaysEdit.Text := '30';
  Changed(Self);
end;

procedure TAppLoggingPage.OpenFolderClick(Sender: TObject);
var
  Folder: string;
begin
  Folder := LogsFolder;
  try
    TDirectory.CreateDirectory(Folder);
    if NativeInt(ShellExecute(Handle, 'open', PChar(Folder), nil, nil, SW_SHOWNORMAL)) <= 32 then
      ShowError(Self, Language.Code, Language.Text('LogsOpenError'));
  except
    on E: Exception do ShowError(Self, Language.Code, Language.Text('LogsOpenError'), E.Message);
  end;
end;

end.
