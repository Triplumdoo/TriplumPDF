# TriplumPDF WLX64

Unicode Lister plugin for Total Commander x64. It uses the same PDFium render
service as the TriplumPDF executable.

## Installation

Open the WLX64 ZIP with Enter in Total Commander and confirm installation.
The package contains pluginst.inf in its root. Total Commander suggests the
TriplumPDF folder and registers the Lister plugin.

For manual installation, extract the package to a permanent folder. In
Configuration > Options > Plugins > Lister plugins > Configure, add
TriplumPDF.wlx64. Move it above other PDF plugins if needed. Keep pdfium.dll
beside it. F3 opens Lister and Ctrl+Q opens Quick View.

## Features

The Lister and Quick View toolbar provides navigation, zoom, 100%, Fit Page,
Fit Width and rotation. Page number and zoom are shown when space permits.

Unicode filenames, switching files, Ctrl+wheel zoom, scrolling, Page Up/Down,
text selection and copying, search and PDF passwords are supported. Search
highlights all matches on the displayed page, with a darker active match.
Scanned documents without a text layer cannot be searched. Passwords are not saved.

## Build and verification

From the project folder:

~~~powershell
.\Wlx\Build-TriplumPDFWlx.ps1 -Config Debug
.\Wlx\Build-TriplumPDFWlx.ps1 -Package
python Tests/Smoke/Test-Wlx.py --config Release
python Tests/Smoke/Test-WlxPackage.py Distribution/WLX64/TriplumPDF-<version>-wlx64.zip
~~~

The build creates a DLL and a .wlx64 copy with PDFium. The package is written
to Distribution/WLX64. Verification uses hidden test windows and does not
change Total Commander settings.

## ABI and limitations

Exports follow the [WLX SDK](https://github.com/ghisler/WLX-SDK). Each instance
has its own document and cache. PDFium calls are serialized within the module.
Closing waits for the active PDFium call to finish. Lister search waits up to
15 seconds for a result. F3 and Ctrl+Q behavior should be checked in Total Commander.