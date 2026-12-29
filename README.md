# TriplumPDF

A Windows PDF viewer built with Delphi VCL and PDFium. Includes a standalone
viewer and a 64-bit Total Commander WLX plugin.

## Build

Install Delphi 13 (RAD Studio) with Win64 support. Open
`TriplumPDF/TriplumPDF.dproj` and build Win64. The PDFium DLL is in
`TriplumPDF/Dependencies/Pdfium/x64/bin`; place it beside the executable.
The WLX project is in `TriplumPDF/Wlx`.

With PowerShell 7.2 or later, the build helper can also be run from the root

    ./TriplumPDF/Build-TriplumPDF.ps1 -Config Release

## Licensing

Project code is MIT licensed. PDFium and Lucide retain their own licenses.
See `TriplumPDF/Licenses` and `Common/Lucide-LICENSE.txt`.