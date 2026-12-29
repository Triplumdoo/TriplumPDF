unit AppLocalization;

interface

uses
  System.Classes, System.JSON;

type
  TAppLanguage = class
  private
    FEnglish, FSelected: TJSONObject;
    FCode: string;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Select(const ACode: string);
    function Text(const AKey: string): string;
    property Code: string read FCode;
  end;

/// <summary>Returns a shared translation with English fallback.</summary>
function CommonText(const ALanguageCode, AKey: string): string;
/// <summary>Lists compiled common languages and their native names in matching order.</summary>
procedure GetCommonLanguages(ACodes, ANames: TStrings);

implementation

uses
  Winapi.Windows, System.SysUtils, System.IOUtils, System.SyncObjs,
  System.Generics.Collections;

{$R AppLanguages.res}

var
  CommonLanguages: TObjectDictionary<string, TJSONObject>;
  LanguageLock: TCriticalSection;

function ValidCode(const ACode: string): Boolean;
begin
  Result := (Length(ACode) = 2) and CharInSet(ACode[1], ['a'..'z']) and
    CharInSet(ACode[2], ['a'..'z']);
end;

function ReadResourceJson(const AName: string): TJSONObject;
var
  Stream: TResourceStream;
  Bytes: TBytes;
  Value: TJSONValue;
begin
  Result := nil;
  if FindResource(HInstance, PChar(AName), RT_RCDATA) = 0 then Exit;
  Stream := TResourceStream.Create(HInstance, AName, RT_RCDATA);
  try
    SetLength(Bytes, Stream.Size);
    if Length(Bytes) > 0 then Stream.ReadBuffer(Bytes[0], Length(Bytes));
  finally
    Stream.Free;
  end;
  Value := TJSONObject.ParseJSONValue(Bytes, 0);
  if Value is TJSONObject then Result := TJSONObject(Value)
  else Value.Free;
end;

function CommonLanguage(const ACode: string): TJSONObject;
var
  Code: string;
begin
  Code := LowerCase(ACode);
  if not ValidCode(Code) then Exit(nil);
  LanguageLock.Acquire;
  try
    if not CommonLanguages.TryGetValue(Code, Result) then
    begin
      Result := ReadResourceJson('COMMON_LANG_' + UpperCase(Code));
      CommonLanguages.Add(Code, Result);
    end;
  finally
    LanguageLock.Release;
  end;
end;

function JsonText(AJson: TJSONObject; const AKey: string; out AText: string): Boolean;
var
  Value: TJSONValue;
begin
  Result := False;
  if AJson = nil then Exit;
  Value := AJson.Values[AKey];
  if Value is TJSONString then
  begin
    AText := Value.Value;
    Result := True;
  end;
end;

function CommonText(const ALanguageCode, AKey: string): string;
begin
  if JsonText(CommonLanguage(ALanguageCode), AKey, Result) then Exit;
  if JsonText(CommonLanguage('en'), AKey, Result) then Exit;
  Result := AKey;
end;

function CollectCommonLanguage(AModule: HMODULE; AType, AName: PChar; AParam: NativeInt): BOOL; stdcall;
var
  Name: string;
begin
  Result := True;
  if NativeUInt(AName) <= $FFFF then Exit;
  Name := string(AName);
  if (Length(Name) = 14) and (Copy(Name, 1, 12) = 'COMMON_LANG_') then
    TStringList(Pointer(AParam)).Add(LowerCase(Copy(Name, 13, 2)));
end;

procedure GetCommonLanguages(ACodes, ANames: TStrings);
var
  Codes: TStringList;
  Code: string;
begin
  Codes := TStringList.Create;
  try
    Codes.Sorted := True;
    Codes.Duplicates := dupIgnore;
    EnumResourceNamesW(HInstance, RT_RCDATA, @CollectCommonLanguage, NativeInt(Codes));
    ACodes.Clear;
    ANames.Clear;
    if Codes.IndexOf('en') >= 0 then
    begin
      ACodes.Add('en');
      ANames.Add(CommonText('en', 'Language.Name'));
    end;
    for Code in Codes do
      if Code <> 'en' then
      begin
        ACodes.Add(Code);
        ANames.Add(CommonText(Code, 'Language.Name'));
      end;
  finally
    Codes.Free;
  end;
end;

function ReadProjectLanguage(const ACode: string): TJSONObject;
var
  Bytes: TBytes;
  Value: TJSONValue;
  Path: string;
begin
  Result := ReadResourceJson('LANG_' + UpperCase(ACode));
  if (Result <> nil) or not ValidCode(ACode) then Exit;
  Path := TPath.Combine(TPath.Combine(ExtractFilePath(ParamStr(0)), 'Languages'), ACode + '.json');
  if not TFile.Exists(Path) then Exit;
  Bytes := TFile.ReadAllBytes(Path);
  Value := TJSONObject.ParseJSONValue(Bytes, 0);
  if Value is TJSONObject then Result := TJSONObject(Value)
  else Value.Free;
end;

constructor TAppLanguage.Create;
begin
  inherited;
  FEnglish := ReadProjectLanguage('en');
  if FEnglish = nil then
    raise EConvertError.Create('Invalid English project resources');
  Select('');
end;

destructor TAppLanguage.Destroy;
begin
  FSelected.Free;
  FEnglish.Free;
  inherited;
end;

procedure TAppLanguage.Select(const ACode: string);
var
  Requested: string;
  Locale: array[0..LOCALE_NAME_MAX_LENGTH] of Char;
begin
  Requested := LowerCase(ACode);
  if Requested = '' then
    if LCIDToLocaleName(GetUserDefaultUILanguage, Locale, Length(Locale), 0) > 0 then
      Requested := LowerCase(Copy(string(Locale), 1, 2));
  if not ValidCode(Requested) then Requested := 'en';
  FreeAndNil(FSelected);
  if Requested <> 'en' then FSelected := ReadProjectLanguage(Requested);
  if (Requested <> 'en') and (FSelected = nil) and (CommonLanguage(Requested) = nil) then
    Requested := 'en';
  FCode := Requested;
end;

function TAppLanguage.Text(const AKey: string): string;
begin
  if JsonText(FSelected, AKey, Result) then Exit;
  if (FCode = 'en') and JsonText(FEnglish, AKey, Result) then Exit;
  if JsonText(CommonLanguage(FCode), AKey, Result) then Exit;
  if JsonText(FEnglish, AKey, Result) then Exit;
  Result := CommonText('en', AKey);
end;

initialization
  LanguageLock := TCriticalSection.Create;
  CommonLanguages := TObjectDictionary<string, TJSONObject>.Create([doOwnsValues]);

finalization
  CommonLanguages.Free;
  LanguageLock.Free;

end.
