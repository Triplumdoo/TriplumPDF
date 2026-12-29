# Testing

The synthetic two-pages.pdf contains two pages of different sizes and text for
searching.

After .\Build-TriplumPDF.ps1, run .\Tests\Smoke\Test-Pdf.ps1. Use -Config
Release for a Release build. The test uses the published executable and its
PDFium DLL to check rendering, search, rotation and missing files.

Manually check text selection and copying, scrolling, zoom, Fit Page and Fit
Width, DPI and theme changes, Esc, encrypted PDFs and damaged documents.
The headless tests below measure performance.

On Windows, run python Tests/Smoke/Test-MouseWheel.py after a Debug build to
check wheel navigation and scrolling on enlarged pages. The test uses a
separate desktop and a temporary copy of the application. It also checks the
search count, next and previous matches, and wraparound navigation.

## Headless phase 1 verification

After a Debug or Release build, run from the project folder:

~~~powershell
python Tests/Smoke/Test-Phase1.py --config Release
python Tests/Smoke/Test-Package.py Distribution/Portable/TriplumPDF-<version>-win64-portable.zip
~~~

The first test runs the executable without a window and checks Unicode paths,
image-only documents, 100 pages, encrypted documents, incorrect passwords,
damaged and missing files. It also checks search, rotation, zoom and 120 rapid
requests per document. Use --report <path>.json to save measurements.
The second test extracts the ZIP, compares SHA-256 hashes of the executable
and PDFium, and repeats the first test from the package.

first_ms measures the time from request submission to the first worker-thread
render. sequence_ms measures 12 consecutive renders. process_ms includes
process startup and shutdown. Memory covers the entire process during the test.
These measurements exclude time to the first visible VCL frame.

Synthetic PDFs are included. Regenerating them requires Python, reportlab and
Pillow. The synthetic document password is passed only to the test process.

Regression tests check merging character highlights by line, normal and active
match colors, next-match navigation and retaining highlights after rotation.
The WLX ABI test is in Tests/Smoke/Test-Wlx.py. Its smoke test sends toolbar
hover and leave messages through a hidden host. Visually check for flicker
in Total Commander.

## Extended verification

The extended test generates temporary PDFs with 1,000 text pages and 20 image
pages, checks search on the last page and tests truncated files.

~~~powershell
python Tests/Smoke/Test-Extended.py --config Release
python Tests/Smoke/Test-Wlx.py --config Release
~~~

The WLX test checks resizing, themes, repeated opening and closing, and GDI,
USER and process handle counts. Navigation tests cover coalescing of rapid
requests, maximum wait time and cancellation. Wheel tests cover the first and
last pages and Page Up/Down messages. The executable test uses a separate
desktop to check scrolling, zoom and search.