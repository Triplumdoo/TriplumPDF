unit PdfPassword;

interface

function PromptPdfPassword(out APassword: string): Boolean;

implementation

uses System.Classes, System.UITypes, Vcl.Forms, Vcl.Controls, Vcl.StdCtrls, AppContext;

function PromptPdfPassword(out APassword: string): Boolean;
var
  Dialog: TForm;
  LabelControl: TLabel;
  Edit: TEdit;
  AcceptButton, CancelButton: TButton;
begin
  APassword := '';
  Dialog := TForm.CreateNew(nil);
  try
    Dialog.Caption := Language.Text('Password');
    Dialog.BorderStyle := bsDialog;
    Dialog.Position := poScreenCenter;
    Dialog.ClientWidth := 320;
    Dialog.ClientHeight := 112;
    LabelControl := TLabel.Create(Dialog);
    LabelControl.Parent := Dialog;
    LabelControl.SetBounds(12, 12, 290, 20);
    LabelControl.Caption := Language.Text('PdfPassword');
    Edit := TEdit.Create(Dialog);
    Edit.Parent := Dialog;
    Edit.SetBounds(12, 34, 296, 24);
    Edit.PasswordChar := '*';
    AcceptButton := TButton.Create(Dialog);
    AcceptButton.Parent := Dialog;
    AcceptButton.SetBounds(136, 72, 80, 26);
    AcceptButton.Caption := 'OK';
    AcceptButton.ModalResult := mrOk;
    AcceptButton.Default := True;
    CancelButton := TButton.Create(Dialog);
    CancelButton.Parent := Dialog;
    CancelButton.SetBounds(228, 72, 80, 26);
    CancelButton.Caption := Language.Text('Cancel');
    CancelButton.ModalResult := mrCancel;
    CancelButton.Cancel := True;
    Dialog.ActiveControl := Edit;
    Result := Dialog.ShowModal = mrOk;
    if Result then
      APassword := Edit.Text;
    Edit.Clear;
  finally
    Dialog.Free;
  end;
end;

end.
