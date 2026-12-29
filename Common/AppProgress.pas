unit AppProgress;

interface

uses
  System.SysUtils, System.SyncObjs, Vcl.Forms, AppProgressCore;

type
  TProgressOutcome = AppProgressCore.TProgressOutcome;
  TProgressSnapshot = AppProgressCore.TProgressSnapshot;
  TProgressExecution = AppProgressCore.TProgressExecution;
  EProgressCancelled = AppProgressCore.EProgressCancelled;
  TProgressContext = AppProgressCore.TProgressContext;
  TProgressWorkProc = AppProgressCore.TProgressWorkProc;

const
  poCompleted = AppProgressCore.poCompleted;
  poCancelled = AppProgressCore.poCancelled;
  poFailed = AppProgressCore.poFailed;

/// <summary>Runs work on a background thread and keeps all VCL access on the main thread.</summary>
function ExecuteProgress(AOwner: TCustomForm; const ALanguageCode, ACaption: string;
  const AWork: TProgressWorkProc; ACanCancel: Boolean = True;
  AShowDelayMilliseconds: Cardinal = 500): TProgressExecution;

implementation

uses
  System.Classes, System.Diagnostics, System.Math, System.Types,
  System.UITypes, Winapi.Windows,
  Vcl.Controls, Vcl.StdCtrls, Vcl.ExtCtrls, Vcl.ComCtrls, AppLocalization;

type
  TProgressForm = class(TForm)
  private
    FCanCancel: Boolean;
    FCancelled: Boolean;
    FCaptionText: string;
    FContext: TProgressContext;
    FDelayMilliseconds: Cardinal;
    FLanguageCode: string;
    FDoneEvent: TEvent;
    FErrorClassName: string;
    FErrorMessage: string;
    FMessageLabel: TLabel;
    FProgressBar: TProgressBar;
    FStatusLabel: TLabel;
    FCancelButton: TButton;
    FStopwatch: TStopwatch;
    FThread: TThread;
    FTimer: TTimer;
    FWork: TProgressWorkProc;
    procedure CancelClick(Sender: TObject);
    procedure TimerTick(Sender: TObject);
    procedure WorkerExecute;
    procedure UpdateDisplay(const ASnapshot: TProgressSnapshot);
  protected
    procedure DoClose(var Action: TCloseAction); override;
  public
    constructor CreateProgress(AOwner: TCustomForm; const ALanguageCode, ACaption: string;
      const AWork: TProgressWorkProc; ACanCancel: Boolean; AShowDelayMilliseconds: Cardinal);
    destructor Destroy; override;
    function Execute: TProgressExecution;
  end;

constructor TProgressForm.CreateProgress(AOwner: TCustomForm; const ALanguageCode,
  ACaption: string; const AWork: TProgressWorkProc; ACanCancel: Boolean;
  AShowDelayMilliseconds: Cardinal);
begin
  inherited CreateNew(AOwner);
  FCanCancel := ACanCancel;
  FCaptionText := ACaption;
  FDelayMilliseconds := AShowDelayMilliseconds;
  FLanguageCode := ALanguageCode;
  FWork := AWork;
  FContext := TProgressContext.Create;
  FDoneEvent := TEvent.Create(nil, True, False, '');

  BorderIcons := [biSystemMenu];
  BorderStyle := bsDialog;
  Caption := ACaption;
  ClientWidth := ScaleValue(520);
  ClientHeight := ScaleValue(160);
  Font.Assign(Screen.MessageFont);
  Position := poOwnerFormCenter;
  if AOwner = nil then
    Position := poScreenCenter;
  AlphaBlend := True;
  AlphaBlendValue := 0;

  FMessageLabel := TLabel.Create(Self);
  FMessageLabel.Parent := Self;
  FMessageLabel.Align := alTop;
  FMessageLabel.AlignWithMargins := True;
  FMessageLabel.Margins.SetBounds(20, 18, 20, 8);
  FMessageLabel.AutoSize := True;
  FMessageLabel.Caption := '';

  FProgressBar := TProgressBar.Create(Self);
  FProgressBar.Parent := Self;
  FProgressBar.Align := alTop;
  FProgressBar.AlignWithMargins := True;
  FProgressBar.Margins.SetBounds(20, 8, 20, 8);
  FProgressBar.Height := ScaleValue(22);

  FStatusLabel := TLabel.Create(Self);
  FStatusLabel.Parent := Self;
  FStatusLabel.Align := alTop;
  FStatusLabel.AlignWithMargins := True;
  FStatusLabel.Margins.SetBounds(20, 4, 20, 4);
  FStatusLabel.AutoSize := True;

  FCancelButton := TButton.Create(Self);
  FCancelButton.Parent := Self;
  FCancelButton.Anchors := [akRight, akBottom];
  FCancelButton.SetBounds(ClientWidth - ScaleValue(120), ClientHeight - ScaleValue(44),
    ScaleValue(100), ScaleValue(30));
  FCancelButton.Caption := CommonText(ALanguageCode, 'Progress.Cancel');
  FCancelButton.Cancel := True;
  FCancelButton.Visible := FCanCancel;
  FCancelButton.OnClick := CancelClick;

  FTimer := TTimer.Create(Self);
  FTimer.Enabled := False;
  FTimer.Interval := 50;
  FTimer.OnTimer := TimerTick;
end;

destructor TProgressForm.Destroy;
begin
  FContext.RequestCancellation;
  if FThread <> nil then
  begin
    FThread.WaitFor;
    FThread.Free;
  end;
  FDoneEvent.Free;
  FContext.Free;
  inherited Destroy;
end;

procedure TProgressForm.CancelClick(Sender: TObject);
begin
  if not FCanCancel then
    Exit;
  FContext.RequestCancellation;
  FCancelButton.Enabled := False;
  FCancelButton.Caption := CommonText(FLanguageCode, 'Progress.Cancelling');
end;

procedure TProgressForm.DoClose(var Action: TCloseAction);
begin
  if FDoneEvent.WaitFor(0) <> wrSignaled then
  begin
    if FCanCancel then
      CancelClick(Self);
    Action := caNone;
    Exit;
  end;
  inherited DoClose(Action);
end;

procedure TProgressForm.WorkerExecute;
begin
  try
    FWork(FContext);
  except
    on E: EProgressCancelled do
      FCancelled := True;
    on E: Exception do
    begin
      FErrorClassName := E.ClassName;
      FErrorMessage := E.Message;
    end;
  end;
  FDoneEvent.SetEvent;
end;

procedure TProgressForm.UpdateDisplay(const ASnapshot: TProgressSnapshot);
var
  ElapsedSeconds: Double;
  Percent: Integer;
  RemainingSeconds: Double;
  StatusText: string;
begin
  if (ASnapshot.MessageText <> '') and (ASnapshot.MessageText <> FCaptionText) then
    FMessageLabel.Caption := ASnapshot.MessageText
  else
    FMessageLabel.Caption := '';

  if ASnapshot.IsIndeterminate then
    FProgressBar.Style := pbstMarquee
  else
  begin
    FProgressBar.Style := pbstNormal;
    Percent := Round(ASnapshot.ProcessedCount * 100 / ASnapshot.TotalCount);
    FProgressBar.Position := EnsureRange(Percent, 0, 100);
  end;

  ElapsedSeconds := FStopwatch.Elapsed.TotalSeconds;
  StatusText := Format('%.1f s', [ElapsedSeconds]);
  if not ASnapshot.IsIndeterminate then
  begin
    Percent := Round(ASnapshot.ProcessedCount * 100 / ASnapshot.TotalCount);
    StatusText := Format('%d / %d  (%d%%)   %s', [ASnapshot.ProcessedCount,
      ASnapshot.TotalCount, EnsureRange(Percent, 0, 100), StatusText]);
    if (ASnapshot.ProcessedCount > 0) and (ASnapshot.ProcessedCount < ASnapshot.TotalCount) then
    begin
      RemainingSeconds := ElapsedSeconds *
        (ASnapshot.TotalCount - ASnapshot.ProcessedCount) / ASnapshot.ProcessedCount;
      StatusText := StatusText + Format('   ~ %.1f s', [RemainingSeconds]);
    end;
  end;
  FStatusLabel.Caption := StatusText;
end;

procedure TProgressForm.TimerTick(Sender: TObject);
var
  CurrentSnapshot: TProgressSnapshot;
begin
  CurrentSnapshot := FContext.Snapshot;
  UpdateDisplay(CurrentSnapshot);
  if (AlphaBlendValue = 0) and
    (FStopwatch.ElapsedMilliseconds >= FDelayMilliseconds) then
    AlphaBlendValue := 255;

  if FDoneEvent.WaitFor(0) = wrSignaled then
  begin
    FTimer.Enabled := False;
    ModalResult := mrOk;
  end;
end;

function TProgressForm.Execute: TProgressExecution;
begin
  if not Assigned(FWork) then
    raise EArgumentNilException.Create('AWork');
  FStopwatch := TStopwatch.StartNew;
  FThread := TThread.CreateAnonymousThread(WorkerExecute);
  FThread.FreeOnTerminate := False;
  FThread.Start;
  FTimer.Enabled := True;
  ShowModal;
  FThread.WaitFor;
  FStopwatch.Stop;

  Result.ElapsedMilliseconds := FStopwatch.ElapsedMilliseconds;
  Result.ErrorClassName := FErrorClassName;
  Result.ErrorMessage := FErrorMessage;
  if FErrorClassName <> '' then
    Result.Outcome := poFailed
  else if FCancelled then
    Result.Outcome := poCancelled
  else
    Result.Outcome := poCompleted;
end;

function ExecuteProgress(AOwner: TCustomForm; const ALanguageCode, ACaption: string;
  const AWork: TProgressWorkProc; ACanCancel: Boolean;
  AShowDelayMilliseconds: Cardinal): TProgressExecution;
var
  ProgressForm: TProgressForm;
begin
  ProgressForm := TProgressForm.CreateProgress(AOwner, ALanguageCode, ACaption,
    AWork, ACanCancel, AShowDelayMilliseconds);
  try
    Result := ProgressForm.Execute;
  finally
    ProgressForm.Free;
  end;
end;

end.
