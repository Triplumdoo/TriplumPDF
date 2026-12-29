#ifndef PayloadDir
  #error PayloadDir is required
#endif
#ifndef AppVersion
  #error AppVersion is required
#endif
[Setup]
AppId=Triplum.TriplumPDF
AppName=TriplumPDF
AppVersion={#AppVersion}
DefaultDirName={localappdata}\Programs\Triplum\TriplumPDF
DefaultGroupName=TriplumPDF
OutputBaseFilename=TriplumPDF-setup
#ifdef IsolatedTest
PrivilegesRequired=lowest
Uninstallable=no
#else
PrivilegesRequired=lowest
#endif
UninstallDisplayIcon={app}\TriplumPDF.exe
ChangesAssociations=yes
[Files]
Source: "{#PayloadDir}\*"; DestDir: "{app}"; Flags: recursesubdirs createallsubdirs ignoreversion
Source: "installed.flag"; DestDir: "{app}"; Flags: ignoreversion
#ifndef IsolatedTest
Source: "..\Images\PdfDocument.ico"; DestDir: "{app}"; Flags: ignoreversion
[Registry]
Root: HKCU; Subkey: "Software\Classes\TriplumPDF.Document"; ValueType: string; ValueData: "PDF document"; Flags: uninsdeletekey
Root: HKCU; Subkey: "Software\Classes\TriplumPDF.Document\DefaultIcon"; ValueType: string; ValueData: """{app}\PdfDocument.ico"",0"
Root: HKCU; Subkey: "Software\Classes\TriplumPDF.Document\shell\open\command"; ValueType: string; ValueData: """{app}\TriplumPDF.exe"" ""%1"""
Root: HKCU; Subkey: "Software\Classes\.pdf\OpenWithProgids"; ValueType: string; ValueName: "TriplumPDF.Document"; ValueData: ""; Flags: uninsdeletevalue
Root: HKCU; Subkey: "Software\Triplum\TriplumPDF\Capabilities"; ValueType: string; ValueName: "ApplicationName"; ValueData: "TriplumPDF"; Flags: uninsdeletekey
Root: HKCU; Subkey: "Software\Triplum\TriplumPDF\Capabilities"; ValueType: string; ValueName: "ApplicationDescription"; ValueData: "TriplumPDF document viewer"
Root: HKCU; Subkey: "Software\Triplum\TriplumPDF\Capabilities\FileAssociations"; ValueType: string; ValueName: ".pdf"; ValueData: "TriplumPDF.Document"
Root: HKCU; Subkey: "Software\RegisteredApplications"; ValueType: string; ValueName: "TriplumPDF"; ValueData: "Software\Triplum\TriplumPDF\Capabilities"; Flags: uninsdeletevalue
[Tasks]
Name: desktopicon; Description: "Desktop shortcut"; Flags: unchecked
[Icons]
Name: "{group}\TriplumPDF"; Filename: "{app}\TriplumPDF.exe"
Name: "{autodesktop}\TriplumPDF"; Filename: "{app}\TriplumPDF.exe"; Tasks: desktopicon
#endif
