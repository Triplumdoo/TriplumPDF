# TriplumPDF 1.0

## 1.0.0.8 — Application icon

The black-and-white application icon has been replaced with the White-Red variant.
The PDF document icon remains unchanged.

- TriplumPDF-1.0.0.8-win64-setup.exe
  D6FC9761186D2C08A30035FCF0B8E30E5F9C7F0B614ABD55A48D3CEBEE88EC0A
- TriplumPDF-1.0.0.8-win64-portable.zip
  32F63474E10C4642426FFE7454431054C8AFDAA2C3EEBD9FE23545AE202166BB

## 1.0.0.5 — PDF icon

The approved icon with three red Triplum dots is used in the main window and
when Setup registers the PDF file association.

- TriplumPDF-1.0.0.5-win64-setup.exe
  A5F004B00386416C3DD79DE9BBCEC961E4690D0D3109B762FC6BA155A40694FB
- TriplumPDF-1.0.0.5-win64-portable.zip
  4FCD145C9DFB5770F0729A87584885F538386EF0395F65E632C1130B14D63BD8

## 1.0.0.2 — Windows x64 Setup

The default folder is %LOCALAPPDATA%\Programs\Triplum\TriplumPDF.
During an upgrade, Inno Setup may suggest the previously used path.
Setup registers TriplumPDF as a PDF handler and installs its PDF icon.
The user selects the default application in Windows Settings.

- TriplumPDF-1.0.0.2-win64-setup.exe
  C1096852D7769A512F08F6DBC3D5CBE2209B9655C8B069C6A0B2F38F03EA5395
- TriplumPDF-1.0.0.2-win64-portable.zip
  ED5DA6A52DD7CBBB436DB6D339635CE63FF9062261D0A7DE2AD23FE866763CD8

The first final Windows x64 release. The executable version is 1.0.0.1.

## Features

- Portable VCL viewer with PDFium rendering and Direct2D display.
- WLX64 plugin for F3 and Ctrl+Q in Total Commander x64.
- Navigation, zoom, Fit Page, Fit Width, rotation and highlighted search results.
- Text selection and copying, light and dark themes, and encrypted PDF support.
- Asynchronous rendering, bounded caching and coalescing of rapid page changes.

## Installation

For the portable version, extract the entire ZIP and run TriplumPDF.exe.
Keep PDFium and the accompanying files beside the executable.

For WLX64, open the ZIP with Enter in Total Commander and confirm installation.
If another PDF plugin is selected for F3, move TriplumPDF above it.

## Limitations

Scanned PDFs without a text layer have no searchable text. Copying depends on
document permissions. WLX64 requires Total Commander x64. Local help may use
WebView2, with a fallback to the system browser.

## SHA-256

- TriplumPDF-1.0.0.1-win64-portable.zip
  9A733BEF1503A52B042C69B004C898452DE4743C04FEA94C764605A77549B407
- TriplumPDF-1.0.0.1-wlx64.zip
  8CDB8BBDA6085532DBEA4E7611C488BFD3EA7F94CA0CDB56BE076E8F65273005