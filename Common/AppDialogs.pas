unit AppDialogs;

interface

uses
  System.SysUtils, Vcl.Forms, Vcl.StdCtrls;

type
  TSaveChangesResult = (scrSave, scrDiscard, scrCancel);

/// <summary>Applies the standard dialog button height.</summary>
procedure ConfigureDialogButton(AButton: TCustomButton; APPI: Integer);
/// <summary>Applies standard icons, sizing and placement to a dialog action pair.</summary>
procedure ConfigureDialogActions(AForm: TCustomForm; APrimary, ACancel: TButton);
/// <summary>Removes common credential forms before text is displayed, copied or logged.</summary>
function SanitizeDialogDetails(const ADetails: string): string;
/// <summary>Shows a localized informational message.</summary>
procedure ShowInfo(AOwner: TCustomForm; const ALanguageCode, AMessage: string);
/// <summary>Shows a localized warning.</summary>
procedure ShowWarning(AOwner: TCustomForm; const ALanguageCode, AMessage: string);
/// <summary>Shows an error, optionally with sanitized technical details.</summary>
procedure ShowError(AOwner: TCustomForm; const ALanguageCode, AMessage: string;
  const ADetails: string = '');
/// <summary>Asks for confirmation and returns True only for an explicit Yes.</summary>
function Confirm(AOwner: TCustomForm; const ALanguageCode, AMessage: string): Boolean;
/// <summary>Asks for destructive confirmation with No selected by default.</summary>
function ConfirmDelete(AOwner: TCustomForm; const ALanguageCode, AMessage: string): Boolean;
/// <summary>Distinguishes saving, discarding and cancelling without a destructive default.</summary>
function ConfirmSaveChanges(AOwner: TCustomForm; const ALanguageCode, AMessage: string): TSaveChangesResult;
/// <summary>Shows and logs an unexpected exception after removing sensitive values.</summary>
procedure ShowException(AOwner: TCustomForm; const ALanguageCode: string; AException: Exception;
  const AContext: string = '');

implementation

uses
  Winapi.Windows, System.Classes, System.RegularExpressions, System.Types, System.UITypes, System.Math,
  Vcl.Controls, Vcl.ExtCtrls, Vcl.Graphics, Vcl.Clipbrd, Vcl.ImgList,
  AppLogging, AppIcons, AppLocalization;

type
  TDialogKind = (dkInfo, dkWarning, dkError, dkConfirm, dkDelete, dkSaveChanges);

  TAppDialogForm = class(TForm)
  private
    FCollapsedHeight: Integer;
    FDetailsMemo: TMemo;
    FDetailsButton: TButton;
    FCopyButton: TButton;
    FShowDetailsText: string;
    FHideDetailsText: string;
    procedure CopyDetails(Sender: TObject);
    procedure ToggleDetails(Sender: TObject);
  public
    constructor CreateDialog(AOwner: TCustomForm; const ALanguageCode, AMessage,
      ADetails: string; AKind: TDialogKind);
  end;

const
  DIALOG_BUTTON_HEIGHT = 26;
  REDACTED_TEXT = '[REDACTED]';

procedure ConfigureDialogButton(AButton: TCustomButton; APPI: Integer);
begin
  AButton.Height := MulDiv(DIALOG_BUTTON_HEIGHT, APPI, 96);
  ApplyDisabledCommandImages(AButton);
end;

procedure ConfigureDialogActions(AForm: TCustomForm; APrimary, ACancel: TButton);
var
  Images: TImageList;
  ButtonWidth, Gap, Margin: Integer;
begin
  Images := TImageList.Create(AForm);
  Images.Width := MulDiv(16, AForm.CurrentPPI, 96);
  Images.Height := Images.Width;
  Images.ColorDepth := cd32Bit;
  LoadCommandIcon(Images, 'STD_CMD_OK');
  LoadCommandIcon(Images, 'STD_CMD_CANCEL');
  APrimary.Images := Images;
  APrimary.ImageIndex := 0;
  ACancel.Images := Images;
  ACancel.ImageIndex := 1;
  ButtonWidth := MulDiv(88, AForm.CurrentPPI, 96);
  Gap := MulDiv(8, AForm.CurrentPPI, 96);
  Margin := MulDiv(16, AForm.CurrentPPI, 96);
  ConfigureDialogButton(APrimary, AForm.CurrentPPI);
  ConfigureDialogButton(ACancel, AForm.CurrentPPI);
  APrimary.Width := ButtonWidth;
  ACancel.Width := ButtonWidth;
  ACancel.Left := AForm.ClientWidth - Margin - ButtonWidth;
  APrimary.Left := ACancel.Left - Gap - ButtonWidth;
  APrimary.Top := AForm.ClientHeight - Margin - APrimary.Height;
  ACancel.Top := APrimary.Top;
end;

function SanitizeDialogDetails(const ADetails: string): string;
begin
  Result := ADetails;
  Result := TRegEx.Replace(Result,
    '(?i)\b(password|pwd|passphrase|token|access[_ -]?token|api[_ -]?key|secret|client[_ -]?secret)' +
    '(\s*[=:]\s*)("[^"]*"|''[^'']*''|[^;\s,\r\n]+)', '$1$2' + REDACTED_TEXT);
  Result := TRegEx.Replace(Result, '(?i)\b(authorization\s*:\s*(?:bearer|basic)\s+)[^\s,;\r\n]+',
    '$1' + REDACTED_TEXT);
  Result := TRegEx.Replace(Result, '(?i)(://[^:/\s]+:)[^@/\s]+(@)', '$1' + REDACTED_TEXT + '$2');
end;

procedure TAppDialogForm.CopyDetails(Sender: TObject);
begin
  Clipboard.AsText := FDetailsMemo.Text;
end;

procedure TAppDialogForm.ToggleDetails(Sender: TObject);
begin
  FDetailsMemo.Visible := not FDetailsMemo.Visible;
  FCopyButton.Visible := FDetailsMemo.Visible;
  if FDetailsMemo.Visible then
  begin
    FDetailsButton.Caption := FHideDetailsText;
    ClientHeight := FCollapsedHeight + ScaleValue(190);
  end
  else
  begin
    FDetailsButton.Caption := FShowDetailsText;
    ClientHeight := FCollapsedHeight;
  end;
end;

constructor TAppDialogForm.CreateDialog(AOwner: TCustomForm; const ALanguageCode,
  AMessage, ADetails: string; AKind: TDialogKind);
var
  ButtonPanel: TPanel;
  MessageLabel: TLabel;
  KindImage: TImage;
  KindIcon: string;
  TextRect: TRect;
  ContentWidth, TextHeight, Padding, IconSize, TextInset: Integer;
  Buttons: array[0..2] of TButton;
  ButtonCount, ButtonIndex, ButtonRight: Integer;

  function ButtonWidth(const ACaption: string): Integer;
  begin
    Result := Max(ScaleValue(64),
      Canvas.TextWidth(StringReplace(ACaption, '&', '', [rfReplaceAll])) + ScaleValue(24));
  end;

  function AddButton(const ACaption: string; AModalResult: TModalResult;
    ADefault, ACancel: Boolean): TButton;
  begin
    Result := TButton.Create(Self);
    Result.Parent := ButtonPanel;
    Result.Width := ButtonWidth(ACaption);
    Result.Top := ScaleValue(8);
    Buttons[ButtonCount] := Result;
    Inc(ButtonCount);
    ConfigureDialogButton(Result, CurrentPPI);
    Result.Caption := ACaption;
    Result.ModalResult := AModalResult;
    Result.Default := ADefault;
    Result.Cancel := ACancel;
  end;

begin
  inherited CreateNew(AOwner);
  BorderIcons := [biSystemMenu];
  BorderStyle := bsDialog;
  Caption := Application.Title;
  Font.Assign(Screen.MessageFont);
  Position := poOwnerFormCenter;
  if AOwner = nil then
    Position := poScreenCenter;
  Canvas.Font.Assign(Font);
  Padding := ScaleValue(16);
  IconSize := ScaleValue(32);
  TextInset := Padding + IconSize + ScaleValue(12);
  TextRect := Rect(0, 0, ScaleValue(440), 0);
  DrawText(Canvas.Handle, PChar(AMessage), -1, TextRect,
    DT_CALCRECT or DT_WORDBREAK or DT_NOPREFIX);
  ContentWidth := Max(ScaleValue(300), TextRect.Width + TextInset + Padding);
  if (AKind = dkSaveChanges) or (ADetails <> '') then
    ContentWidth := Max(ContentWidth, ScaleValue(420));
  ContentWidth := Min(ContentWidth, ScaleValue(520));
  TextRect := Rect(0, 0, ContentWidth - TextInset - Padding, 0);
  DrawText(Canvas.Handle, PChar(AMessage), -1, TextRect,
    DT_CALCRECT or DT_WORDBREAK or DT_NOPREFIX);
  TextHeight := Max(TextRect.Height, Canvas.TextHeight('Ag'));
  ClientWidth := ContentWidth;
  ClientHeight := ScaleValue(16 + 12 + 42) + Max(TextHeight, IconSize);
  KeyPreview := True;

  case AKind of
    dkInfo: KindIcon := 'STD_MSG_INFO';
    dkWarning: KindIcon := 'STD_MSG_WARNING';
    dkError: KindIcon := 'STD_MSG_ERROR';
  else
    KindIcon := 'STD_MSG_QUESTION';
  end;
  KindImage := TImage.Create(Self);
  KindImage.Parent := Self;
  KindImage.SetBounds(Padding, Padding + (Max(TextHeight, IconSize) - IconSize) div 2,
    IconSize, IconSize);
  KindImage.Stretch := True;
  KindImage.Proportional := True;
  LoadCommandPicture(KindImage.Picture, KindIcon);

  MessageLabel := TLabel.Create(Self);
  MessageLabel.Parent := Self;
  MessageLabel.AutoSize := False;
  MessageLabel.SetBounds(TextInset, Padding, ContentWidth - TextInset - Padding,
    Max(TextHeight, IconSize));
  MessageLabel.Layout := tlCenter;
  MessageLabel.ShowAccelChar := False;
  MessageLabel.WordWrap := True;
  MessageLabel.Caption := AMessage;

  ButtonPanel := TPanel.Create(Self);
  ButtonPanel.Parent := Self;
  ButtonPanel.Align := alBottom;
  ButtonPanel.BevelOuter := bvNone;
  ButtonPanel.Height := ScaleValue(42);

  ButtonCount := 0;
  case AKind of
    dkConfirm:
      begin
        AddButton(CommonText(ALanguageCode, 'Dialog.No'), mrNo, False, True);
        AddButton(CommonText(ALanguageCode, 'Dialog.Yes'), mrYes, True, False);
      end;
    dkDelete:
      begin
        AddButton(CommonText(ALanguageCode, 'Dialog.No'), mrNo, True, True);
        AddButton(CommonText(ALanguageCode, 'Dialog.Delete'), mrYes, False, False);
      end;
    dkSaveChanges:
      begin
        AddButton(CommonText(ALanguageCode, 'Dialog.Cancel'), mrCancel, True, True);
        AddButton(CommonText(ALanguageCode, 'Dialog.Discard'), mrNo, False, False);
        AddButton(CommonText(ALanguageCode, 'Dialog.Save'), mrYes, False, False);
      end;
  else
    AddButton('OK', mrOk, True, True);
  end;

  ButtonRight := ButtonPanel.ClientWidth - ScaleValue(16);
  for ButtonIndex := ButtonCount - 1 downto 0 do
  begin
    Buttons[ButtonIndex].Left := ButtonRight - Buttons[ButtonIndex].Width;
    ButtonRight := Buttons[ButtonIndex].Left - ScaleValue(8);
  end;

  if ADetails <> '' then
  begin
    FShowDetailsText := CommonText(ALanguageCode, 'Dialog.Details');
    FHideDetailsText := CommonText(ALanguageCode, 'Dialog.HideDetails');
    FDetailsButton := TButton.Create(Self);
    FDetailsButton.Parent := ButtonPanel;
    FDetailsButton.SetBounds(ScaleValue(16), ScaleValue(8),
      Max(ButtonWidth(FShowDetailsText), ButtonWidth(FHideDetailsText)), ScaleValue(26));
    ConfigureDialogButton(FDetailsButton, CurrentPPI);
    FDetailsButton.Caption := FShowDetailsText;
    FDetailsButton.OnClick := ToggleDetails;

    FCopyButton := TButton.Create(Self);
    FCopyButton.Parent := ButtonPanel;
    FCopyButton.Caption := CommonText(ALanguageCode, 'Dialog.CopyDetails');
    FCopyButton.SetBounds(FDetailsButton.BoundsRect.Right + ScaleValue(8), ScaleValue(8),
      ButtonWidth(FCopyButton.Caption), ScaleValue(26));
    ConfigureDialogButton(FCopyButton, CurrentPPI);
    FCopyButton.Visible := False;
    FCopyButton.OnClick := CopyDetails;

    FDetailsMemo := TMemo.Create(Self);
    FDetailsMemo.Parent := Self;
    FDetailsMemo.Align := alBottom;
    FDetailsMemo.AlignWithMargins := True;
    FDetailsMemo.Margins.SetBounds(20, 8, 20, 8);
    FDetailsMemo.Height := ScaleValue(174);
    FDetailsMemo.ReadOnly := True;
    FDetailsMemo.ScrollBars := ssBoth;
    FDetailsMemo.WordWrap := False;
    FDetailsMemo.Text := ADetails;
    FDetailsMemo.Visible := False;
    ButtonPanel.BringToFront;
  end;

  FCollapsedHeight := ClientHeight;
end;

function ExecuteDialog(AOwner: TCustomForm; const ALanguageCode, AMessage,
  ADetails: string; AKind: TDialogKind): TModalResult;
var
  Dialog: TAppDialogForm;
begin
  Dialog := TAppDialogForm.CreateDialog(AOwner, ALanguageCode, AMessage,
    SanitizeDialogDetails(ADetails), AKind);
  try
    Result := Dialog.ShowModal;
  finally
    Dialog.Free;
  end;
end;

procedure ShowInfo(AOwner: TCustomForm; const ALanguageCode, AMessage: string);
begin
  ExecuteDialog(AOwner, ALanguageCode, AMessage, '', dkInfo);
end;

procedure ShowWarning(AOwner: TCustomForm; const ALanguageCode, AMessage: string);
begin
  ExecuteDialog(AOwner, ALanguageCode, AMessage, '', dkWarning);
end;

procedure ShowError(AOwner: TCustomForm; const ALanguageCode, AMessage, ADetails: string);
begin
  ExecuteDialog(AOwner, ALanguageCode, AMessage, ADetails, dkError);
end;

function Confirm(AOwner: TCustomForm; const ALanguageCode, AMessage: string): Boolean;
begin
  Result := ExecuteDialog(AOwner, ALanguageCode, AMessage, '', dkConfirm) = mrYes;
end;

function ConfirmDelete(AOwner: TCustomForm; const ALanguageCode, AMessage: string): Boolean;
begin
  Result := ExecuteDialog(AOwner, ALanguageCode, AMessage, '', dkDelete) = mrYes;
end;

function ConfirmSaveChanges(AOwner: TCustomForm; const ALanguageCode,
  AMessage: string): TSaveChangesResult;
begin
  case ExecuteDialog(AOwner, ALanguageCode, AMessage, '', dkSaveChanges) of
    mrYes: Result := scrSave;
    mrNo: Result := scrDiscard;
  else
    Result := scrCancel;
  end;
end;

procedure ShowException(AOwner: TCustomForm; const ALanguageCode: string;
  AException: Exception; const AContext: string);
var
  Details: string;
begin
  if AException = nil then
    Exit;
  Details := AException.ClassName + ': ' + AException.Message;
  if AContext <> '' then
    Details := AContext + sLineBreak + Details;
  Details := SanitizeDialogDetails(Details);
  LogEvent(llError, Details);
  ShowError(AOwner, ALanguageCode,
    CommonText(ALanguageCode, 'Dialog.TheOperationCouldNotBeCompleted'), Details);
end;

end.
