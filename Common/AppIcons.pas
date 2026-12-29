unit AppIcons;

interface

uses
  Vcl.ImgList, Vcl.Graphics, Vcl.StdCtrls;

function DisabledCommandImages(ASource: TCustomImageList): TCustomImageList;
procedure ApplyDisabledCommandImages(AButton: TCustomButton);
procedure LoadCommandIcon(AImages: TCustomImageList; const AName: string);
procedure LoadCommandPicture(APicture: TPicture; const AName: string);

implementation

{$R AppCommandIcons.res}

uses
  Winapi.Windows, System.Classes, System.Math, Vcl.Imaging.pngimage, Vcl.Themes, Vcl.Buttons, Vcl.Controls;

type
  TDisabledCommandImages = class(Vcl.Controls.TImageList)
  private
    FSource: TCustomImageList;
    FIndex: Integer;
    FChange: TChangeLink;
    procedure SourceChanged(Sender: TObject);
  protected
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
  public
    constructor CreateFor(ASource: TCustomImageList; AIndex: Integer = -1);
    destructor Destroy; override;
    property Source: TCustomImageList read FSource;
  end;
procedure BuildDisabledCommandImages(ASource, ATarget: TCustomImageList);
type
  TPixelRow = array[0..32767] of TRGBQuad;
  PPixelRow = ^TPixelRow;
var
  Surfaces: array[0..1] of Vcl.Graphics.TBitmap;
  Image: Vcl.Graphics.TBitmap;
  B, W, D: PPixelRow;
  Alpha, Tone, X, Y, I: Integer;
begin
  ATarget.Clear;
  ATarget.Width := ASource.Width;
  ATarget.Height := ASource.Height;
  Surfaces[0] := Vcl.Graphics.TBitmap.Create;
  Surfaces[1] := Vcl.Graphics.TBitmap.Create;
  Image := Vcl.Graphics.TBitmap.Create;
  try
    Surfaces[0].PixelFormat := pf32bit;
    Surfaces[1].PixelFormat := pf32bit;
    Image.PixelFormat := pf32bit;
    Surfaces[0].SetSize(ASource.Width, ASource.Height);
    Surfaces[1].SetSize(Surfaces[0].Width, Surfaces[0].Height);
    Image.SetSize(Surfaces[0].Width, Surfaces[0].Height);
    if GetRValue(ColorToRGB(StyleServices.GetSystemColor(clBtnFace))) < 128 then
      Tone := 150
    else
      Tone := 145;
    for I := 0 to ASource.Count - 1 do
    begin
      Surfaces[0].Canvas.Brush.Color := clBlack;
      Surfaces[0].Canvas.FillRect(Rect(0, 0, Surfaces[0].Width, Surfaces[0].Height));
      Surfaces[1].Canvas.Brush.Color := clWhite;
      Surfaces[1].Canvas.FillRect(Rect(0, 0, Surfaces[1].Width, Surfaces[1].Height));
      ASource.Draw(Surfaces[0].Canvas, 0, 0, I, True);
      ASource.Draw(Surfaces[1].Canvas, 0, 0, I, True);
      Image.AlphaFormat := afPremultiplied;
      for Y := 0 to Image.Height - 1 do
      begin
        B := Surfaces[0].ScanLine[Y];
        W := Surfaces[1].ScanLine[Y];
        D := Image.ScanLine[Y];
        for X := 0 to Image.Width - 1 do
        begin
          Alpha := 255 - (Integer(W[X].rgbRed) - Integer(B[X].rgbRed));
          Alpha := EnsureRange(Alpha, 0, 255);
          D[X].rgbRed := Tone * Alpha div 255;
          D[X].rgbGreen := Tone * Alpha div 255;
          D[X].rgbBlue := Tone * Alpha div 255;
          D[X].rgbReserved := Alpha;
        end;
      end;
      ATarget.Add(Image, nil);
    end;
  finally
    Image.Free;
    Surfaces[1].Free;
    Surfaces[0].Free;
  end;
end;

constructor TDisabledCommandImages.CreateFor(ASource: TCustomImageList; AIndex: Integer);
begin
  if Assigned(ASource.Owner) then
    inherited Create(ASource.Owner)
  else
    inherited Create(ASource);
  ColorDepth := cd32Bit;
  FSource := ASource;
  FIndex := AIndex;
  FSource.FreeNotification(Self);
  FChange := TChangeLink.Create;
  FChange.OnChange := SourceChanged;
  FSource.RegisterChanges(FChange);
  SourceChanged(Self);
end;

destructor TDisabledCommandImages.Destroy;
begin
  if Assigned(FSource) and Assigned(FChange) then
    FSource.UnRegisterChanges(FChange);
  FChange.Free;
  inherited;
end;

procedure TDisabledCommandImages.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited;
  if (Operation = opRemove) and (AComponent = FSource) then
    FSource := nil;
end;

procedure TDisabledCommandImages.SourceChanged(Sender: TObject);
var
  Normal, Disabled: Vcl.Controls.TImageList;
begin
  if not Assigned(FSource) then
    Exit;
  if FIndex < 0 then
  begin
    BuildDisabledCommandImages(FSource, Self);
    Exit;
  end;
  if FIndex >= FSource.Count then
    Exit;
  Normal := Vcl.Controls.TImageList.Create(nil);
  Disabled := Vcl.Controls.TImageList.Create(nil);
  try
    Normal.Assign(FSource);
    for var I := Normal.Count - 1 downto 0 do
      if I <> FIndex then
        Normal.Delete(I);
    Disabled.ColorDepth := cd32Bit;
    BuildDisabledCommandImages(Normal, Disabled);
    BeginUpdate;
    try
      Assign(Normal);
      AddImages(Disabled);
    finally
      EndUpdate;
    end;
  finally
    Disabled.Free;
    Normal.Free;
  end;
end;

function DisabledCommandImages(ASource: TCustomImageList): TCustomImageList;
begin
  Result := nil;
  if not Assigned(ASource) then
    Exit;
  if Assigned(ASource.Owner) then
    for var I := 0 to ASource.Owner.ComponentCount - 1 do
      if (ASource.Owner.Components[I] is TDisabledCommandImages) and
        (TDisabledCommandImages(ASource.Owner.Components[I]).Source = ASource) and
        (TDisabledCommandImages(ASource.Owner.Components[I]).FIndex < 0) then
        Exit(TDisabledCommandImages(ASource.Owner.Components[I]));
  Result := TDisabledCommandImages.CreateFor(ASource);
end;

procedure ApplyDisabledCommandImages(AButton: TCustomButton);
var
  Source, Pair: TCustomImageList;
  Index: Integer;
begin
  Source := AButton.Images;
  Index := AButton.ImageIndex;
  if not Assigned(Source) or (Index < 0) then
    Exit;
  if AButton is TBitBtn then
  begin
    // TBitBtn uses DisabledImageIndex from Images, unlike TButton.
    if (Source is TDisabledCommandImages) and (TDisabledCommandImages(Source).FIndex >= 0) then
      Exit;
    Pair := nil;
    if Assigned(Source.Owner) then
      for var I := 0 to Source.Owner.ComponentCount - 1 do
        if (Source.Owner.Components[I] is TDisabledCommandImages) and
          (TDisabledCommandImages(Source.Owner.Components[I]).Source = Source) and
          (TDisabledCommandImages(Source.Owner.Components[I]).FIndex = Index) then
        begin
          Pair := TDisabledCommandImages(Source.Owner.Components[I]);
          Break;
        end;
    if not Assigned(Pair) then
      Pair := TDisabledCommandImages.CreateFor(Source, Index);
    AButton.Images := Pair;
    AButton.ImageIndex := 0;
    AButton.DisabledImageIndex := 1;
  end
  else
  begin
    AButton.DisabledImages := DisabledCommandImages(Source);
    AButton.DisabledImageIndex := Index;
  end;
end;
function LoadCommandPng(const AName: string): TPngImage;
var
  Name: string;
begin
  Name := AName;
  if GetRValue(ColorToRGB(StyleServices.GetSystemColor(clBtnFace))) < 128 then
    Name := Name + '_DARK';
  Result := TPngImage.Create;
  try
    Result.LoadFromResourceName(HInstance, Name);
  except
    Result.Free;
    raise;
  end;
end;

procedure LoadCommandPicture(APicture: TPicture; const AName: string);
var
  Png: TPngImage;
begin
  Png := LoadCommandPng(AName);
  try
    APicture.Assign(Png);
  finally
    Png.Free;
  end;
end;

procedure LoadCommandIcon(AImages: TCustomImageList; const AName: string);
var
  Png: TPngImage;
  Image: Vcl.Graphics.TBitmap;
begin
  Png := LoadCommandPng(AName);
  try
    Image := Vcl.Graphics.TBitmap.Create;
    try
      Image.Assign(Png);
      AImages.Add(Image, nil);
    finally
      Image.Free;
    end;
  finally
    Png.Free;
  end;
end;
end.

