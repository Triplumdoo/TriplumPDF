program TriplumPDF;

uses
  System.SysUtils, System.IOUtils, Vcl.Forms,
  Main in 'Forms\Main.pas' {MainForm},
  PdfProbe in 'Tests\Integration\PdfProbe.pas',
  PdfPassword in 'Forms\PdfPassword.pas',
  Settings in 'Forms\Settings.pas' {SettingsForm},
  PdfiumApi in 'Core\PdfiumApi.pas',
  PdfRenderService in 'Core\PdfRenderService.pas',
  PdfHighlights in 'Core\PdfHighlights.pas',
  PdfZoom in 'Core\PdfZoom.pas',
  PdfView in 'Controls\PdfView.pas',
  AppMainForm in '..\Common\AppMainForm.pas' {AppMainForm},
  AppSettingsForm in '..\Common\AppSettingsForm.pas' {AppSettingsForm},
  AppSettingsPage in '..\Common\AppSettingsPage.pas' {AppSettingsPage},
  AppAppearancePage in '..\Common\AppAppearancePage.pas' {AppAppearancePage},
  AppLoggingPage in '..\Common\AppLoggingPage.pas' {AppLoggingPage},
  AppContext in '..\Common\AppContext.pas',
  AppAbout in '..\Common\AppAbout.pas' {AboutForm},
  AppSettings in '..\Common\AppSettings.pas',
  AppVersion in '..\Common\AppVersion.pas',
  AppThemes in '..\Common\AppThemes.pas',
  AppLayout in '..\Common\AppLayout.pas',
  AppLocalization in '..\Common\AppLocalization.pas',
  AppIcons in '..\Common\AppIcons.pas',
  AppLogging in '..\Common\AppLogging.pas',
  AppDialogs in '..\Common\AppDialogs.pas',
  AppProgressCore in '..\Common\AppProgressCore.pas',
  AppProgress in '..\Common\AppProgress.pas',
  AppHelpCore in '..\Common\AppHelpCore.pas',
  AppHelp in '..\Common\AppHelp.pas';

{$R *.res}
{$R Languages.res}

begin
  if SameText(ParamStr(1), '--diagnose-pdf') then
  begin
    if not (ParamCount in [3, 4]) then Halt(1);
    Halt(DiagnosePdf(ParamStr(2), ParamStr(3), ParamStr(4)));
  end;
  if SameText(ParamStr(1), '--check-pdf') then
  begin
    if not (ParamCount in [2, 3]) then Halt(1);
    Halt(CheckPdf(ParamStr(2), ParamStr(3)));
  end;
  Application.Initialize;
  Application.MainFormOnTaskbar := True;
  Application.Title := 'TriplumPDF';
  InitializeApplicationSettings;
  try
    ConfigureLog(TPath.Combine(ExtractFileDir(SettingsPath(ParamStr(0), DetectAppMode(ParamStr(0)))), 'Logs'),
      Preferences.ReadBool('Logging', 'Enabled', False), Preferences.ReadInteger('Logging', 'Days', 30));
    Application.CreateForm(TMainForm, MainForm);
    Application.Run;
  finally
    FinalizeApplicationSettings;
  end;
end.






