# TriplumPDF WLX64

Unicode Lister dodatak za Total Commander x64. Koristi isti PDFium render servis kao TriplumPDF EXE.

## Instalacija

Otvori WLX64 ZIP tasterom Enter u Total Commander-u i potvrdi ponuđenu instalaciju. Paket sadrži `pluginst.inf` u korenu. Total Commander predlaže folder TriplumPDF i registruje Lister dodatak.

Za ručnu instalaciju raspakuj paket u stalan folder. U Configuration > Options > Plugins > Lister plugins > Configure dodaj `TriplumPDF.wlx64`. Po potrebi ga pomeri iznad drugih PDF dodataka. `pdfium.dll` mora biti u istom folderu. F3 otvara Lister, a Ctrl+Q prikazuje dokument u Quick View panelu.

Toolbar je dostupan u Lister i Quick View prikazu. Sadrži navigaciju, zumiranje, 100%, Fit Page, Fit Width i rotaciju. Broj strane i zoom se prikazuju kada ima dovoljno prostora.

Podržani su Unicode nazivi, promena fajla, zumiranje Ctrl + točkić, skrolovanje, Page Up/Down, izbor i kopiranje teksta, pretraga i PDF lozinke. Pretraga boji sve pogotke na prikazanoj stranici, a aktivni pogodak je tamniji. Skenirani dokument bez tekstualnog sloja nema tekst za pretragu. Lozinka se ne čuva.

## Build i provera

Iz foldera projekta pokreni

```powershell
.\Wlx\Build-TriplumPDFWlx.ps1 -Config Debug
.\Wlx\Build-TriplumPDFWlx.ps1 -Package
python Tests/Smoke/Test-Wlx.py --config Release
python Tests/Smoke/Test-WlxPackage.py Distribution/WLX64/TriplumPDF-<verzija>-wlx64.zip
```

Build pravi DLL i kopiju sa nastavkom `.wlx64` uz PDFium. Paket je u Distribution/WLX64. Skripta za proveru koristi skrivene probne prozore i ne menja podešavanja Total Commander-a.

## Ugovor i ograničenja

Izvozi prate [WLX SDK](https://github.com/ghisler/WLX-SDK). Svaka instanca ima sopstveni dokument i keš. PDFium pozivi su serijalizovani u okviru modula. Zatvaranje čeka završetak aktivnog PDFium poziva. Pretraga preko Lister-a čeka rezultat najviše 15 sekundi. Pravi F3 i Ctrl+Q u Total Commander-u zahtevaju korisničku proveru.
