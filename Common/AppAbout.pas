unit AppAbout;

interface

uses
  Winapi.Windows, System.SysUtils, System.Classes, Vcl.Graphics,
  Vcl.Controls, Vcl.Forms, Vcl.StdCtrls, Vcl.ExtCtrls,
  Vcl.Imaging.pngimage;

type
  TAboutForm = class(TForm)
    AppImage: TImage;
    AppNameLabel: TLabel;
    VersionLabel: TLabel;
    DescriptionLabel: TLabel;
    CompanyLabel: TLabel;
    LicenseLabel: TLabel;
    Separator: TBevel;
    OkButton: TButton;
    procedure FormCreate(Sender: TObject);
  private
    function ApplicationVersion: string;
    procedure LoadApplicationImage;
  public
    class procedure Execute(AOwner: TComponent; const AApplicationName,
      ADescription: string; const ALicense: string = 'Freeware'); static;
  end;

implementation

{$R *.dfm}

function TAboutForm.ApplicationVersion: string;
var
  InfoSize, ValueSize: DWORD;
  Handle: DWORD;
  Info: TBytes;
  FixedInfo: PVSFixedFileInfo;
begin
  Result := '';
  InfoSize := GetFileVersionInfoSize(PChar(Application.ExeName), Handle);
  if InfoSize = 0 then Exit;
  SetLength(Info, InfoSize);
  if not GetFileVersionInfo(PChar(Application.ExeName), Handle, InfoSize,
    Pointer(Info)) then Exit;
  if VerQueryValue(Pointer(Info), '\', Pointer(FixedInfo), ValueSize) and
    (ValueSize >= SizeOf(TVSFixedFileInfo)) then
    Result := Format('%d.%d.%d.%d', [
      HiWord(FixedInfo.dwFileVersionMS), LoWord(FixedInfo.dwFileVersionMS),
      HiWord(FixedInfo.dwFileVersionLS), LoWord(FixedInfo.dwFileVersionLS)]);
end;

class procedure TAboutForm.Execute(AOwner: TComponent;
  const AApplicationName, ADescription, ALicense: string);
begin
  with TAboutForm.Create(AOwner) do
  try
    Caption := 'About ' + AApplicationName;
    AppNameLabel.Caption := AApplicationName;
    DescriptionLabel.Caption := ADescription;
    LicenseLabel.Caption := ALicense;
    ShowModal;
  finally
    Free;
  end;
end;

procedure TAboutForm.FormCreate(Sender: TObject);
var Version: string;
begin
  LoadApplicationImage;
  Version := ApplicationVersion;
  if Version = '' then
    VersionLabel.Caption := 'Version information unavailable'
  else
    VersionLabel.Caption := 'Version ' + Version;
end;

procedure TAboutForm.LoadApplicationImage;
var
  ResourceStream: TResourceStream;
  Png: TPngImage;
begin
  ResourceStream := TResourceStream.Create(HInstance, 'APP_ICON_PNG', RT_RCDATA);
  Png := TPngImage.Create;
  try
    Png.LoadFromStream(ResourceStream);
    AppImage.Picture.Assign(Png);
  finally
    Png.Free;
    ResourceStream.Free;
  end;
end;

end.
