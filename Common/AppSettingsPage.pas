unit AppSettingsPage;

interface

uses System.Classes, Vcl.Forms, Vcl.Controls, Vcl.StdCtrls;

type
  TAppSettingsPage = class(TForm)
  private
    FOnChanged: TNotifyEvent;
  protected
    procedure Changed(Sender: TObject);
    procedure LayoutFields(const ALabels: array of TLabel; const AFields: array of TWinControl);
  public
    procedure RefreshLanguage; virtual;
    procedure LoadValues; virtual;
    function Validate: Boolean; virtual;
    procedure ApplyValues; virtual;
    procedure RestoreDefaults; virtual;
    property OnChanged: TNotifyEvent read FOnChanged write FOnChanged;
  end;
  TAppSettingsPageClass = class of TAppSettingsPage;

implementation

uses System.Math, Winapi.Windows;

{$R *.dfm}

procedure TAppSettingsPage.Changed(Sender: TObject);
begin
  if Assigned(FOnChanged) then FOnChanged(Self);
end;

procedure TAppSettingsPage.LayoutFields(const ALabels: array of TLabel; const AFields: array of TWinControl);
var
  I, FieldLeft, Gap: Integer;
begin
  if Length(ALabels) <> Length(AFields) then Exit;
  Gap := MulDiv(8, CurrentPPI, 96);
  FieldLeft := MulDiv(124, CurrentPPI, 96);
  for I := 0 to High(ALabels) do
    FieldLeft := Max(FieldLeft, ALabels[I].Left + ALabels[I].Width + Gap);
  for I := 0 to High(ALabels) do
  begin
    AFields[I].Left := FieldLeft;
    ALabels[I].Top := AFields[I].Top + (AFields[I].Height - ALabels[I].Height) div 2;
  end;
end;

procedure TAppSettingsPage.RefreshLanguage;
begin
end;

procedure TAppSettingsPage.LoadValues;
begin
end;

function TAppSettingsPage.Validate: Boolean;
begin
  Result := True;
end;

procedure TAppSettingsPage.ApplyValues;
begin
end;

procedure TAppSettingsPage.RestoreDefaults;
begin
end;

end.
