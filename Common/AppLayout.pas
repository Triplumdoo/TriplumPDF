unit AppLayout;

interface

uses
  System.IniFiles, Vcl.Forms, Vcl.Controls, Vcl.ExtCtrls, Vcl.ComCtrls;

type
  /// <summary>Captures the initial layout before preferences are restored.</summary>
  TLayoutDefaults = class
  private
    FIni: TMemIniFile;
  public
    /// <summary>Creates an in-memory layout store.</summary>
    constructor Create;
    /// <summary>Releases the layout store.</summary>
    destructor Destroy; override;
    /// <summary>Provides the store for the layout save and restore procedures.</summary>
    property Ini: TMemIniFile read FIni;
  end;

/// <summary>Saves normal window bounds, DPI and maximized state.</summary>
procedure SaveLayout(AForm: TForm; AIni: TCustomIniFile);
/// <summary>Restores window bounds within an available monitor.</summary>
procedure RestoreLayout(AForm: TForm; AIni: TCustomIniFile);
/// <summary>Saves a named control's dimensions and visibility.</summary>
procedure SaveControlLayout(AForm: TForm; AControl: TControl; AIni: TCustomIniFile);
/// <summary>Restores a named control's dimensions and visibility.</summary>
procedure RestoreControlLayout(AForm: TForm; AControl: TControl; AIni: TCustomIniFile);
/// <summary>Saves the pane resized by a splitter.</summary>
procedure SaveSplitterLayout(AForm: TForm; ASplitter: TSplitter; APane: TControl; AIni: TCustomIniFile);
/// <summary>Restores the pane resized by a splitter.</summary>
procedure RestoreSplitterLayout(AForm: TForm; ASplitter: TSplitter; APane: TControl; AIni: TCustomIniFile);
/// <summary>Saves list view column widths, visibility and display order.</summary>
procedure SaveColumnsLayout(AForm: TForm; AList: TListView; AIni: TCustomIniFile);
/// <summary>Restores matching list view columns by unique caption.</summary>
procedure RestoreColumnsLayout(AForm: TForm; AList: TListView; AIni: TCustomIniFile);
/// <summary>Saves the active page by component name.</summary>
procedure SavePagesLayout(AForm: TForm; APages: TPageControl; AIni: TCustomIniFile);
/// <summary>Restores the active page when it still exists.</summary>
procedure RestorePagesLayout(AForm: TForm; APages: TPageControl; AIni: TCustomIniFile);
/// <summary>Deletes only the specified form's saved layout sections.</summary>
procedure ResetLayout(AForm: TForm; AIni: TCustomIniFile);

implementation

uses
  Winapi.Windows, Winapi.CommCtrl, System.Types, System.Math, System.SysUtils, System.Classes;

function ControlSection(AForm: TForm; AControl: TControl): string;
begin
  if (AForm.Name = '') or (AControl.Name = '') then
    raise EArgumentException.Create('Layout controls and forms must have names');
  Result := 'Layout.' + AForm.Name + '.' + AControl.Name;
end;

function ScaleDimension(AValue, AOldDPI, ANewDPI: Integer): Integer;
begin
  Result := MulDiv(AValue, Max(1, ANewDPI), Max(1, AOldDPI));
end;

constructor TLayoutDefaults.Create;
begin
  inherited Create;
  FIni := TMemIniFile.Create('');
end;

destructor TLayoutDefaults.Destroy;
begin
  FIni.Free;
  inherited;
end;

procedure SaveLayout(AForm: TForm; AIni: TCustomIniFile);
var
  Area: TRect;
  Key: string;
  Placement: TWindowPlacement;
begin
  Placement := Default(TWindowPlacement);
  Placement.Length := SizeOf(Placement);
  if not GetWindowPlacement(AForm.Handle, @Placement) then
    Exit;
  Area := Placement.rcNormalPosition;
  OffsetRect(Area, AForm.Monitor.WorkareaRect.Left - AForm.Monitor.Left,
    AForm.Monitor.WorkareaRect.Top - AForm.Monitor.Top);
  Key := 'Window.' + AForm.Name;
  AIni.WriteInteger(Key, 'Left', Area.Left);
  AIni.WriteInteger(Key, 'Top', Area.Top);
  AIni.WriteInteger(Key, 'Width', Area.Width);
  AIni.WriteInteger(Key, 'Height', Area.Height);
  AIni.WriteInteger(Key, 'DPI', AForm.CurrentPPI);
  AIni.WriteBool(Key, 'Maximized', (AForm.WindowState = wsMaximized) or
    ((Placement.Flags and WPF_RESTORETOMAXIMIZED) <> 0));
end;

procedure RestoreLayout(AForm: TForm; AIni: TCustomIniFile);
var
  Key: string;
  X, Y, W, H, DPI: Integer;
  Area: TRect;
  Monitor: TMonitor;
begin
  Key := 'Window.' + AForm.Name;
  if not AIni.ValueExists(Key, 'Width') then
    Exit;
  X := AIni.ReadInteger(Key, 'Left', 0);
  Y := AIni.ReadInteger(Key, 'Top', 0);
  Monitor := Screen.MonitorFromPoint(Point(X, Y), mdNearest);
  Area := Monitor.WorkareaRect;
  DPI := AIni.ReadInteger(Key, 'DPI', 96);
  W := EnsureRange(ScaleDimension(AIni.ReadInteger(Key, 'Width', AForm.Width),
    DPI, Monitor.PixelsPerInch), Min(320, Area.Width), Area.Width);
  H := EnsureRange(ScaleDimension(AIni.ReadInteger(Key, 'Height', AForm.Height),
    DPI, Monitor.PixelsPerInch), Min(200, Area.Height), Area.Height);
  AForm.WindowState := wsNormal;
  AForm.Position := poDesigned;
  AForm.SetBounds(EnsureRange(X, Area.Left, Area.Right - W),
    EnsureRange(Y, Area.Top, Area.Bottom - H), W, H);
  if AIni.ReadBool(Key, 'Maximized', False) then
    AForm.WindowState := wsMaximized;
end;

procedure SaveControlLayout(AForm: TForm; AControl: TControl; AIni: TCustomIniFile);
var
  Key: string;
begin
  Key := ControlSection(AForm, AControl);
  AIni.WriteInteger(Key, 'Width', AControl.Width);
  AIni.WriteInteger(Key, 'Height', AControl.Height);
  AIni.WriteInteger(Key, 'DPI', AForm.CurrentPPI);
  AIni.WriteBool(Key, 'Visible', AControl.Visible);
end;

procedure RestoreControlLayout(AForm: TForm; AControl: TControl; AIni: TCustomIniFile);
var
  Key: string;
  DPI, W, H: Integer;
begin
  Key := ControlSection(AForm, AControl);
  if not AIni.ValueExists(Key, 'Width') then
    Exit;
  DPI := AIni.ReadInteger(Key, 'DPI', 96);
  W := Max(1, ScaleDimension(AIni.ReadInteger(Key, 'Width', AControl.Width), DPI, AForm.CurrentPPI));
  H := Max(1, ScaleDimension(AIni.ReadInteger(Key, 'Height', AControl.Height), DPI, AForm.CurrentPPI));
  case AControl.Align of
    alLeft, alRight: AControl.Width := W;
    alTop, alBottom: AControl.Height := H;
  else
    AControl.SetBounds(AControl.Left, AControl.Top, W, H);
  end;
  AControl.Visible := AIni.ReadBool(Key, 'Visible', AControl.Visible);
end;

procedure SaveSplitterLayout(AForm: TForm; ASplitter: TSplitter; APane: TControl; AIni: TCustomIniFile);
begin
  if ASplitter.Parent <> APane.Parent then
    raise EArgumentException.Create('Splitter and pane must share a parent');
  SaveControlLayout(AForm, APane, AIni);
end;

procedure RestoreSplitterLayout(AForm: TForm; ASplitter: TSplitter; APane: TControl; AIni: TCustomIniFile);
begin
  if ASplitter.Parent <> APane.Parent then
    raise EArgumentException.Create('Splitter and pane must share a parent');
  RestoreControlLayout(AForm, APane, AIni);
end;

procedure SaveColumnsLayout(AForm: TForm; AList: TListView; AIni: TCustomIniFile);
var
  Key: string;
  Order: TArray<Integer>;
  I: Integer;
begin
  Key := ControlSection(AForm, AList);
  AIni.EraseSection(Key);
  SetLength(Order, AList.Columns.Count);
  if Length(Order) = 0 then
    Exit;
  if SendMessage(AList.Handle, LVM_GETCOLUMNORDERARRAY, Length(Order), LPARAM(@Order[0])) = 0 then
    Exit;
  AIni.WriteInteger(Key, 'Count', Length(Order));
  AIni.WriteInteger(Key, 'DPI', AForm.CurrentPPI);
  for I := 0 to High(Order) do
  begin
    AIni.WriteString(Key, 'Order' + IntToStr(I), AList.Columns[Order[I]].Caption);
    AIni.WriteString(Key, 'Caption' + IntToStr(I), AList.Columns[I].Caption);
    AIni.WriteInteger(Key, 'Width' + IntToStr(I), AList.Columns[I].Width);
  end;
end;

procedure RestoreColumnsLayout(AForm: TForm; AList: TListView; AIni: TCustomIniFile);
var
  Key, Caption: string;
  Order: TArray<Integer>;
  Used: TArray<Boolean>;
  I, J, N, Count, DPI, W: Integer;
begin
  Key := ControlSection(AForm, AList);
  if not AIni.ValueExists(Key, 'Count') then
    Exit;
  Count := EnsureRange(AIni.ReadInteger(Key, 'Count', 0), 0, 4096);
  DPI := AIni.ReadInteger(Key, 'DPI', 96);
  SetLength(Order, AList.Columns.Count);
  SetLength(Used, AList.Columns.Count);
  N := 0;
  for I := 0 to Count - 1 do
  begin
    Caption := AIni.ReadString(Key, 'Caption' + IntToStr(I), '');
    for J := 0 to AList.Columns.Count - 1 do
      if (Caption <> '') and (AList.Columns[J].Caption = Caption) then
      begin
        W := AIni.ReadInteger(Key, 'Width' + IntToStr(I), AList.Columns[J].Width);
        AList.Columns[J].Width := Max(0, ScaleDimension(W, DPI, AForm.CurrentPPI));
        Break;
      end;
  end;
  for I := 0 to Count - 1 do
  begin
    Caption := AIni.ReadString(Key, 'Order' + IntToStr(I), '');
    for J := 0 to AList.Columns.Count - 1 do
      if not Used[J] and (Caption <> '') and (AList.Columns[J].Caption = Caption) then
      begin
        Order[N] := J;
        Used[J] := True;
        Inc(N);
        Break;
      end;
  end;
  for J := 0 to High(Used) do
    if not Used[J] then
    begin
      Order[N] := J;
      Inc(N);
    end;
  if Length(Order) > 0 then
    SendMessage(AList.Handle, LVM_SETCOLUMNORDERARRAY, Length(Order), LPARAM(@Order[0]));
end;

procedure SavePagesLayout(AForm: TForm; APages: TPageControl; AIni: TCustomIniFile);
var
  Key: string;
begin
  Key := ControlSection(AForm, APages);
  if Assigned(APages.ActivePage) then
    AIni.WriteString(Key, 'ActivePage', APages.ActivePage.Name)
  else
    AIni.DeleteKey(Key, 'ActivePage');
end;

procedure RestorePagesLayout(AForm: TForm; APages: TPageControl; AIni: TCustomIniFile);
var
  Key, PageName: string;
  I: Integer;
begin
  Key := ControlSection(AForm, APages);
  PageName := AIni.ReadString(Key, 'ActivePage', '');
  for I := 0 to APages.PageCount - 1 do
    if (PageName <> '') and (APages.Pages[I].Name = PageName) and APages.Pages[I].TabVisible then
    begin
      APages.ActivePage := APages.Pages[I];
      Exit;
    end;
end;

procedure ResetLayout(AForm: TForm; AIni: TCustomIniFile);
var
  Sections: TStringList;
  Prefix: string;
  I: Integer;
begin
  if AForm.Name = '' then
    raise EArgumentException.Create('Layout form must have a name');
  AIni.EraseSection('Window.' + AForm.Name);
  Prefix := 'Layout.' + AForm.Name + '.';
  Sections := TStringList.Create;
  try
    AIni.ReadSections(Sections);
    for I := 0 to Sections.Count - 1 do
      if SameText(Copy(Sections[I], 1, Length(Prefix)), Prefix) then
        AIni.EraseSection(Sections[I]);
  finally
    Sections.Free;
  end;
end;

end.
