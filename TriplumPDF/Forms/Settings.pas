unit Settings;

interface

uses System.Classes, Vcl.StdCtrls, AppSettingsForm, AppSettingsPage;

type
  TSettingsForm = class(TAppSettingsForm)
  protected
    procedure RegisterPages; override;
  end;

  TViewerSettingsPage = class(TAppSettingsPage)
  private
    FShowPageNumber: TCheckBox;
    FZoomStepLabel: TLabel;
    FZoomStep: TComboBox;
    procedure ValueChanged(Sender: TObject);
  public
    constructor Create(AOwner: TComponent); override;
    procedure RefreshLanguage; override;
    procedure LoadValues; override;
    procedure ApplyValues; override;
    procedure RestoreDefaults; override;
  end;

implementation

uses AppContext, PdfZoom;

{$R *.dfm}

procedure TSettingsForm.RegisterPages;
begin
  inherited;
  AddPage('PdfViewer', TViewerSettingsPage);
end;

constructor TViewerSettingsPage.Create(AOwner: TComponent);
begin
  inherited CreateNew(AOwner);
  FShowPageNumber := TCheckBox.Create(Self);
  FShowPageNumber.Parent := Self;
  FShowPageNumber.SetBounds(ScaleValue(16), ScaleValue(16), ScaleValue(360), ScaleValue(24));
  FShowPageNumber.OnClick := ValueChanged;
  FZoomStepLabel := TLabel.Create(Self);
  FZoomStepLabel.Parent := Self;
  FZoomStepLabel.SetBounds(ScaleValue(16), ScaleValue(55), ScaleValue(200), ScaleValue(20));
  FZoomStep := TComboBox.Create(Self);
  FZoomStep.Parent := Self;
  FZoomStep.Style := csDropDownList;
  FZoomStep.SetBounds(ScaleValue(220), ScaleValue(50), ScaleValue(90), ScaleValue(24));
  FZoomStep.Items.Add('5%');
  FZoomStep.Items.Add('10%');
  FZoomStep.Items.Add('25%');
  FZoomStep.Items.Add('50%');
  FZoomStep.OnChange := ValueChanged;
  FZoomStepLabel.FocusControl := FZoomStep;
end;

procedure TViewerSettingsPage.ValueChanged(Sender: TObject);
begin
  Changed(Sender);
end;

procedure TViewerSettingsPage.RefreshLanguage;
begin
  FShowPageNumber.Caption := Language.Text('ShowPageNumber');
  FZoomStepLabel.Caption := Language.Text('ZoomStep');
end;

procedure TViewerSettingsPage.LoadValues;
begin
  RefreshLanguage;
  FShowPageNumber.Checked := Preferences.ReadBool('Appearance', 'ShowPageNumber', False);
  case NormalizeZoomStep(Preferences.ReadInteger('PDF', 'ZoomStep', 25)) of
    5: FZoomStep.ItemIndex := 0;
    10: FZoomStep.ItemIndex := 1;
    50: FZoomStep.ItemIndex := 3;
  else
    FZoomStep.ItemIndex := 2;
  end;
end;

procedure TViewerSettingsPage.ApplyValues;
begin
  Preferences.WriteBool('Appearance', 'ShowPageNumber', FShowPageNumber.Checked);
  case FZoomStep.ItemIndex of
    0: Preferences.WriteInteger('PDF', 'ZoomStep', 5);
    1: Preferences.WriteInteger('PDF', 'ZoomStep', 10);
    3: Preferences.WriteInteger('PDF', 'ZoomStep', 50);
  else
    Preferences.WriteInteger('PDF', 'ZoomStep', 25);
  end;
end;

procedure TViewerSettingsPage.RestoreDefaults;
begin
  FShowPageNumber.Checked := False;
  FZoomStep.ItemIndex := 2;
  Changed(Self);
end;

end.
