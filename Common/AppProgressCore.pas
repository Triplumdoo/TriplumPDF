unit AppProgressCore;

interface

uses System.SysUtils, System.SyncObjs;

type
  TProgressOutcome = (poCompleted, poCancelled, poFailed);

  TProgressSnapshot = record
    MessageText: string;
    ProcessedCount: Int64;
    TotalCount: Int64;
    IsIndeterminate: Boolean;
    IsCancellationRequested: Boolean;
  end;

  TProgressExecution = record
    Outcome: TProgressOutcome;
    ErrorClassName: string;
    ErrorMessage: string;
    ElapsedMilliseconds: Int64;
  end;

  EProgressCancelled = class(Exception);

  TProgressContext = class
  private
    FLock: TCriticalSection;
    FMessageText: string;
    FProcessedCount: Int64;
    FTotalCount: Int64;
    FIsIndeterminate: Boolean;
    FCancellationRequested: Integer;
  public
    constructor Create;
    destructor Destroy; override;
    /// <summary>Reports a known amount of completed work. Values are normalized to the valid range.</summary>
    procedure ReportProgress(AProcessedCount, ATotalCount: Int64; const AMessageText: string = '');
    /// <summary>Reports work whose total size is not known.</summary>
    procedure ReportIndeterminate(const AMessageText: string = '');
    /// <summary>Requests cooperative cancellation. The worker remains responsible for stopping safely.</summary>
    procedure RequestCancellation;
    /// <summary>Returns True after cancellation has been requested.</summary>
    function IsCancellationRequested: Boolean;
    /// <summary>Raises EProgressCancelled when cancellation has been requested.</summary>
    procedure CheckCancellation;
    /// <summary>Returns a thread-safe copy of the current progress state.</summary>
    function Snapshot: TProgressSnapshot;
  end;

  TProgressWorkProc = reference to procedure(AContext: TProgressContext);

implementation

uses System.Math;

constructor TProgressContext.Create;
begin
  inherited Create;
  FLock := TCriticalSection.Create;
  FIsIndeterminate := True;
end;

destructor TProgressContext.Destroy;
begin
  FLock.Free;
  inherited Destroy;
end;

procedure TProgressContext.ReportProgress(AProcessedCount, ATotalCount: Int64;
  const AMessageText: string);
begin
  FLock.Acquire;
  try
    FTotalCount := Max(Int64(0), ATotalCount);
    FProcessedCount := EnsureRange(AProcessedCount, Int64(0), FTotalCount);
    FMessageText := AMessageText;
    FIsIndeterminate := FTotalCount = 0;
  finally
    FLock.Release;
  end;
end;

procedure TProgressContext.ReportIndeterminate(const AMessageText: string);
begin
  FLock.Acquire;
  try
    FMessageText := AMessageText;
    FProcessedCount := 0;
    FTotalCount := 0;
    FIsIndeterminate := True;
  finally
    FLock.Release;
  end;
end;

procedure TProgressContext.RequestCancellation;
begin
  TInterlocked.Exchange(FCancellationRequested, 1);
end;

function TProgressContext.IsCancellationRequested: Boolean;
begin
  Result := TInterlocked.CompareExchange(FCancellationRequested, 0, 0) <> 0;
end;

procedure TProgressContext.CheckCancellation;
begin
  if IsCancellationRequested then
    raise EProgressCancelled.Create('The operation was cancelled.');
end;

function TProgressContext.Snapshot: TProgressSnapshot;
begin
  FLock.Acquire;
  try
    Result.MessageText := FMessageText;
    Result.ProcessedCount := FProcessedCount;
    Result.TotalCount := FTotalCount;
    Result.IsIndeterminate := FIsIndeterminate;
  finally
    FLock.Release;
  end;
  Result.IsCancellationRequested := IsCancellationRequested;
end;

end.
