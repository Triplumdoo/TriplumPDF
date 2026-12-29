unit PdfRenderService;

interface

uses System.Classes, System.SysUtils, System.SyncObjs, System.Types, System.Generics.Collections;

type
  TPdfFit = (pfZoom, pfPage, pfWidth);
  TPdfCharacter = record
    Bounds: TRect;
    Text: string;
  end;
  TPdfMatch = record
    Page, Start, Length: Integer;
  end;

  TPdfNavigationGate = record
  private
    FLastSubmit, FFirstDeferred, FDue: UInt64;
  public
    function Request(ANow: UInt64): Boolean;
    function TakeDue(ANow: UInt64): Boolean;
    procedure Cancel;
  end;

  TPdfRequest = record
    Serial: Int64;
    FileName, Password, Query: string;
    Page, Rotation, ViewWidth, ViewHeight, Zoom, SearchDirection, SearchStart, SearchFlags: Integer;
    Fit: TPdfFit;
    CopyPage: Boolean;
  end;

  TPdfResult = record
    Serial: Int64;
    Page, PageCount, Width, Height, ErrorCode, MatchStart, MatchLength, ZoomPercent, Rotation: Integer;
    MatchNumber, MatchCount: Integer;
    Pixels: TBytes;
    Characters: TArray<TPdfCharacter>;
    Matches: TArray<TPdfMatch>;
    Error: string;
  end;

  TPdfRenderService = class(TThread)
  private
    FLock: TCriticalSection;
    FWake: TEvent;
    FRequest: TPdfRequest;
    FResult: TPdfResult;
    FPending, FReady: Boolean;
    function IsSearchCancelled: Boolean;
  protected
    procedure Execute; override;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Submit(const ARequest: TPdfRequest);
    function TakeResult(out AResult: TPdfResult): Boolean;
  end;

implementation

uses Winapi.Windows, System.IOUtils, System.Math, PdfiumApi;

var
  PdfiumLock: TCriticalSection;
  SharedEngine: TPdfium;

function PdfiumPath: string;
var
  AppDir, ProjectDir: string;
  ModuleName: array[0..32767] of Char;
begin
  SetString(AppDir, ModuleName, GetModuleFileName(HInstance, ModuleName, Length(ModuleName)));
  AppDir := ExtractFileDir(AppDir);
  Result := TPath.Combine(AppDir, 'pdfium.dll');
  if FileExists(Result) then
    Exit;
  ProjectDir := TPath.GetFullPath(TPath.Combine(AppDir, '..\..'));
  if FileExists(TPath.Combine(ProjectDir, 'TriplumPDF.dproj')) then
    Result := TPath.Combine(ProjectDir, 'Dependencies\Pdfium\x64\bin\pdfium.dll');
end;

type
  TDocumentState = class
    Engine: TPdfium;
    Stream: TFileStream;
    Access: TPdfFileAccess;
    Document: TPdfHandle;
    FileName, Password: string;
    Cache: TDictionary<string, TBytes>;
    CacheOrder: TList<string>;
    CacheBytes: Int64;
    SearchQuery: string;
    SearchFlags: Integer;
    Matches: TList<TPdfMatch>;
    constructor Create;
    destructor Destroy; override;
    procedure Close;
    procedure Render(const ARequest: TPdfRequest; out AResult: TPdfResult; const ACancelled: TFunc<Boolean>);
  end;

function ReadBlock(AParam: Pointer; APosition: Cardinal; ABuffer: PByte; ASize: Cardinal): Integer; cdecl;
var
  Stream: TFileStream;
begin
  Result := 0;
  try
    Stream := TFileStream(AParam);
    Stream.Position := APosition;
    if Stream.Read(ABuffer^, ASize) = Integer(ASize) then
      Result := 1;
  except
    Result := 0;
  end;
end;

const
  NAVIGATION_INTERVAL_MS = 100;
  NAVIGATION_DELAY_MS = 65;
  NAVIGATION_MAX_DELAY_MS = 160;

function TPdfNavigationGate.Request(ANow: UInt64): Boolean;
begin
  Result := (FDue = 0) and ((FLastSubmit = 0) or (ANow - FLastSubmit >= NAVIGATION_INTERVAL_MS));
  if Result then
  begin
    FLastSubmit := ANow;
    Exit;
  end;
  if FDue = 0 then
    FFirstDeferred := ANow;
  FDue := ANow + NAVIGATION_DELAY_MS;
  if FDue > FFirstDeferred + NAVIGATION_MAX_DELAY_MS then
    FDue := FFirstDeferred + NAVIGATION_MAX_DELAY_MS;
end;

function TPdfNavigationGate.TakeDue(ANow: UInt64): Boolean;
begin
  Result := (FDue <> 0) and (ANow >= FDue);
  if Result then
  begin
    FLastSubmit := ANow;
    Cancel;
  end;
end;

procedure TPdfNavigationGate.Cancel;
begin
  FDue := 0;
  FFirstDeferred := 0;
end;


constructor TDocumentState.Create;
begin
  inherited;
  Cache := TDictionary<string, TBytes>.Create;
  CacheOrder := TList<string>.Create;
  Matches := TList<TPdfMatch>.Create;
end;

procedure TDocumentState.Close;
begin
  if Document <> nil then
  begin
    Engine.CloseDocument(Document);
    Document := nil;
  end;
  FreeAndNil(Stream);
  FileName := '';
  Password := '';
  Cache.Clear;
  CacheOrder.Clear;
  CacheBytes := 0;
  SearchQuery := '';
  Matches.Clear;
end;

destructor TDocumentState.Destroy;
begin
  Close;
  Cache.Free;
  CacheOrder.Free;
  Matches.Free;
  inherited;
end;

procedure TDocumentState.Render(const ARequest: TPdfRequest; out AResult: TPdfResult;
  const ACancelled: TFunc<Boolean>);
var
  Page, Bitmap, TextPage, Search: TPdfHandle;
  Scale, PageW, PageH, Temp: Double;
  Width, Height, Count, Index, X1, Y1, X2, Y2, MatchIndex: Integer;
  Match: TPdfMatch;
  L, R, B, T: Double;
  Code: Cardinal;
  Key: string;
  PasswordUtf8: UTF8String;
begin
  if (FileName <> ARequest.FileName) or (Password <> ARequest.Password) then
  begin
    Close;
    if ARequest.FileName = '' then
      Exit;
    Stream := TFileStream.Create(ARequest.FileName, fmOpenRead or fmShareDenyNone);
    if Stream.Size > High(Cardinal) then
      raise Exception.Create('PDF exceeds the supported 4 GB file size.');
    Access.FileLen := Stream.Size;
    Access.GetBlock := ReadBlock;
    Access.Param := Stream;
    PasswordUtf8 := UTF8Encode(ARequest.Password);
    Document := Engine.LoadDocument(@Access, PAnsiChar(PasswordUtf8));
    if Document = nil then
    begin
      AResult.ErrorCode := Engine.LastError();
      raise Exception.Create('Cannot open PDF document.');
    end;
    FileName := ARequest.FileName;
    Password := ARequest.Password;
  end;
  AResult.PageCount := Engine.PageCount(Document);
  if AResult.PageCount <= 0 then
    raise Exception.Create('PDF contains no pages.');
  AResult.Page := EnsureRange(ARequest.Page, 0, AResult.PageCount - 1);
  AResult.Rotation := ARequest.Rotation;
  if (ARequest.Query <> '') and (ARequest.SearchDirection <> 0) then
  begin
    if (SearchQuery <> ARequest.Query) or (SearchFlags <> ARequest.SearchFlags) then
    begin
      SearchQuery := '';
      Matches.Clear;
      for Index := 0 to AResult.PageCount - 1 do
      begin
        if Assigned(ACancelled) and ACancelled() then
          raise EAbort.Create('Search cancelled.');
        Page := Engine.LoadPage(Document, Index);
        if Page = nil then
          Continue;
      try
        TextPage := Engine.TextLoad(Page);
        if TextPage <> nil then
        try
          Search := Engine.FindStart(TextPage, PWideChar(ARequest.Query), ARequest.SearchFlags, 0);
          if Search <> nil then
          try
            while Engine.FindNext(Search) <> 0 do
            begin
              Match.Page := Index;
              Match.Start := Engine.FindIndex(Search);
              Match.Length := Engine.FindLength(Search);
              Matches.Add(Match);
            end;
          finally
            Engine.FindClose(Search);
          end;
        finally
          Engine.TextClose(TextPage);
        end;
      finally
        Engine.ClosePage(Page);
      end;
      end;
      SearchQuery := ARequest.Query;
      SearchFlags := ARequest.SearchFlags;
    end;
    AResult.MatchCount := Matches.Count;
    MatchIndex := -1;
    if ARequest.SearchDirection > 0 then
    begin
      for Index := 0 to Matches.Count - 1 do
        if (Matches[Index].Page > AResult.Page) or
          ((Matches[Index].Page = AResult.Page) and (Matches[Index].Start >= ARequest.SearchStart)) then
        begin
          MatchIndex := Index;
          Break;
        end;
      if (MatchIndex < 0) and (Matches.Count > 0) then
        MatchIndex := 0;
    end
    else
    begin
      for Index := Matches.Count - 1 downto 0 do
        if (Matches[Index].Page < AResult.Page) or
          ((Matches[Index].Page = AResult.Page) and (Matches[Index].Start <= ARequest.SearchStart)) then
        begin
          MatchIndex := Index;
          Break;
        end;
      if (MatchIndex < 0) and (Matches.Count > 0) then
        MatchIndex := Matches.Count - 1;
    end;
    if MatchIndex >= 0 then
    begin
      Match := Matches[MatchIndex];
      AResult.Page := Match.Page;
      AResult.MatchStart := Match.Start;
      AResult.MatchLength := Match.Length;
      AResult.MatchNumber := MatchIndex + 1;
    end;
  end;
  if (SearchQuery <> '') and (SearchQuery = ARequest.Query) then
  begin
    Count := 0;
    for Index := 0 to Matches.Count - 1 do
    begin
      Match := Matches[Index];
      if Match.Page > AResult.Page then
        Break;
      if Match.Page = AResult.Page then
        Inc(Count);
    end;
    SetLength(AResult.Matches, Count);
    Count := 0;
    for Index := 0 to Matches.Count - 1 do
    begin
      Match := Matches[Index];
      if Match.Page > AResult.Page then
        Break;
      if Match.Page = AResult.Page then
      begin
        AResult.Matches[Count] := Match;
        Inc(Count);
      end;
    end;
  end;
  Page := Engine.LoadPage(Document, AResult.Page);
  if Page = nil then
    raise Exception.Create('Cannot load PDF page.');
  try
    PageW := Engine.PageWidth(Page);
    PageH := Engine.PageHeight(Page);
    if (PageW <= 0) or (PageH <= 0) then
      raise Exception.Create('Invalid PDF page dimensions.');
    if Odd(ARequest.Rotation) then
    begin
      Temp := PageW;
      PageW := PageH;
      PageH := Temp;
    end;
    case ARequest.Fit of
      pfPage: Scale := Min(Max(1, ARequest.ViewWidth) / PageW, Max(1, ARequest.ViewHeight) / PageH);
      pfWidth: Scale := Max(1, ARequest.ViewWidth) / PageW;
    else
      Scale := ARequest.Zoom / 100 * 96 / 72;
    end;
    Scale := Min(Scale, Min(8192 / PageW, 8192 / PageH));
    Scale := Min(Scale, Sqrt(32000000 / (PageW * PageH)));
    AResult.ZoomPercent := Max(1, Round(Scale * 72 / 96 * 100));
    Width := Max(1, Round(PageW * Scale));
    Height := Max(1, Round(PageH * Scale));
    AResult.Width := Width;
    AResult.Height := Height;
    if ARequest.CopyPage and ((Engine.Permissions(Document) and $10) <> 0) then
    begin
      TextPage := Engine.TextLoad(Page);
      if TextPage <> nil then
      try
        Count := Engine.TextCount(TextPage);
        SetLength(AResult.Characters, Count);
        for Index := 0 to Count - 1 do
        begin
          Code := Engine.TextUnicode(TextPage, Index);
          if (Code > 0) and (Code <= $FFFF) and not ((Code >= $D800) and (Code <= $DFFF)) then
            AResult.Characters[Index].Text := WideChar(Code)
          else if (Code >= $10000) and (Code <= $10FFFF) then
          begin
            Dec(Code, $10000);
            AResult.Characters[Index].Text := WideChar($D800 + (Code shr 10)) + WideChar($DC00 + (Code and $3FF));
          end;
          if Engine.CharBox(TextPage, Index, L, R, B, T) <> 0 then
            if (Engine.PageToDevice(Page, 0, 0, Width, Height, ARequest.Rotation, L, T, X1, Y1) <> 0) and
              (Engine.PageToDevice(Page, 0, 0, Width, Height, ARequest.Rotation, R, B, X2, Y2) <> 0) then
              AResult.Characters[Index].Bounds := Rect(Min(X1, X2), Min(Y1, Y2), Max(X1, X2), Max(Y1, Y2));
        end;
      finally
        Engine.TextClose(TextPage);
      end;
    end;
    Key := Format('%d:%d:%d:%d', [AResult.Page, ARequest.Rotation, Width, Height]);
    if Cache.TryGetValue(Key, AResult.Pixels) then
    begin
      CacheOrder.Remove(Key);
      CacheOrder.Add(Key);
      Exit;
    end;
    SetLength(AResult.Pixels, NativeInt(Width) * Height * 4);
    Bitmap := Engine.BitmapCreate(Width, Height, 4, @AResult.Pixels[0], Width * 4);
    if Bitmap = nil then
      raise Exception.Create('Cannot allocate PDF bitmap.');
    try
      Engine.BitmapFill(Bitmap, 0, 0, Width, Height, $FFFFFFFF);
      Engine.RenderPage(Bitmap, Page, 0, 0, Width, Height, ARequest.Rotation, 1);
    finally
      Engine.BitmapDestroy(Bitmap);
    end;
    while (CacheOrder.Count > 0) and (CacheBytes + Length(AResult.Pixels) > 64 * 1024 * 1024) do
    begin
      Dec(CacheBytes, Length(Cache[CacheOrder[0]]));
      Cache.Remove(CacheOrder[0]);
      CacheOrder.Delete(0);
    end;
    if Length(AResult.Pixels) <= 64 * 1024 * 1024 then
    begin
      Cache.Add(Key, AResult.Pixels);
      CacheOrder.Add(Key);
      Inc(CacheBytes, Length(AResult.Pixels));
    end;
  finally
    Engine.ClosePage(Page);
  end;
end;

constructor TPdfRenderService.Create;
begin
  inherited Create(False);
  FreeOnTerminate := False;
  FLock := TCriticalSection.Create;
  FWake := TEvent.Create(nil, False, False, '');
end;

destructor TPdfRenderService.Destroy;
begin
  Terminate;
  FWake.SetEvent;
  WaitFor;
  FWake.Free;
  FLock.Free;
  inherited;
end;

procedure TPdfRenderService.Submit(const ARequest: TPdfRequest);
begin
  FLock.Acquire;
  try
    FRequest := ARequest;
    FPending := True;
    FReady := False;
  finally
    FLock.Release;
  end;
  FWake.SetEvent;
end;

function TPdfRenderService.IsSearchCancelled: Boolean;
begin
  FLock.Acquire;
  try
    Result := FPending or Terminated;
  finally
    FLock.Release;
  end;
end;

function TPdfRenderService.TakeResult(out AResult: TPdfResult): Boolean;
begin
  FLock.Acquire;
  try
    Result := FReady;
    if Result then
    begin
      AResult := FResult;
      FResult := Default(TPdfResult);
      FReady := False;
    end;
  finally
    FLock.Release;
  end;
end;

procedure TPdfRenderService.Execute;
var
  Request: TPdfRequest;
  Response, Prefetched: TPdfResult;
  State: TDocumentState;
  HasRequest, HasPending: Boolean;
  Neighbor: TPdfRequest;
  Direction: Integer;
begin
  State := TDocumentState.Create;
  try
    while not Terminated do
    begin
      FWake.WaitFor(INFINITE);
      if Terminated then
        Break;
      FLock.Acquire;
      try
        HasRequest := FPending;
        Request := FRequest;
        FPending := False;
      finally
        FLock.Release;
      end;
      if not HasRequest then
        Continue;
      Response := Default(TPdfResult);
      Response.Serial := Request.Serial;
      try
        PdfiumLock.Acquire;
        try
          if SharedEngine = nil then
            SharedEngine := TPdfium.Create(PdfiumPath);
          State.Engine := SharedEngine;
          State.Render(Request, Response,
            function: Boolean
            begin
              Result := IsSearchCancelled;
            end);
        finally
          PdfiumLock.Release;
        end;
      except
        on E: Exception do
          Response.Error := E.Message;
      end;
      FLock.Acquire;
      try
        if not FPending then
        begin
          FResult := Response;
          FReady := True;
        end;
      finally
        FLock.Release;
      end;
      if Request.CopyPage and (Response.Error = '') and (Response.PageCount > 0) then
        for Direction := 1 downto -1 do
        begin
          if Direction = 0 then
            Continue;
          FLock.Acquire;
          try
            HasPending := FPending or Terminated;
          finally
            FLock.Release;
          end;
          if HasPending then
            Break;
          Neighbor := Request;
          Neighbor.Page := Response.Page + Direction;
          if (Neighbor.Page < 0) or (Neighbor.Page >= Response.PageCount) then
            Continue;
          Neighbor.CopyPage := False;
          Neighbor.SearchDirection := 0;
          try
            Prefetched := Default(TPdfResult);
            PdfiumLock.Acquire;
            try
              State.Render(Neighbor, Prefetched, nil);
            finally
              PdfiumLock.Release;
            end;
          except
            // Prefetch failures are reported if the page is requested.
          end;
          Prefetched := Default(TPdfResult);
        end;
    end;
  finally
    PdfiumLock.Acquire;
    try
      State.Free;
    finally
      PdfiumLock.Release;
    end;
  end;
end;

initialization
  PdfiumLock := TCriticalSection.Create;

finalization
  SharedEngine.Free;
  PdfiumLock.Free;

end.



