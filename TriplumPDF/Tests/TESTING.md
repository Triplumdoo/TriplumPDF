# Testiranje

Sintetički two-pages.pdf sadrži dve stranice različitih dimenzija i tekst za pretragu.

Posle .\Build-TriplumPDF.ps1 pokreni .\Tests\Smoke\Test-Pdf.ps1. Za Release koristi -Config Release. Proba koristi objavljeni EXE i njegov PDFium DLL. Proverava renderovanje, pretragu, rotaciju i nedostajući fajl.

Ručno proveriti izbor i kopiranje teksta, skrolovanje, zum, Fit Page i Fit Width, promenu DPI-ja i teme, Esc, šifrovane i oštećene dokumente. Performanse se mere headless probama ispod.

Na Windows-u se navigacija točkićem i skrolovanje uvećane stranice proveravaju pomoću python Tests/Smoke/Test-MouseWheel.py posle Debug builda. Proba koristi zaseban desktop i privremenu kopiju aplikacije.

Ista proba proverava brojač pretrage, sledeći i prethodni pogodak i kružnu navigaciju između stranica.

## Headless provera faze 1

Posle Debug ili Release builda pokreni iz foldera projekta

```powershell
python Tests/Smoke/Test-Phase1.py --config Release
python Tests/Smoke/Test-Package.py Distribution/Portable/TriplumPDF-<verzija>-win64-portable.zip
```

Prva proba pokreće EXE bez prozora i proverava Unicode putanju, dokument sa slikom bez teksta, 100 stranica, šifrovan dokument, pogrešnu lozinku, oštećen i nedostajući fajl. Proverava i pretragu, rotaciju, promenu zuma i 120 brzih zahteva po dokumentu. `--report putanja.json` čuva merenja. Druga proba raspakuje ZIP u privremeni folder, poredi SHA-256 EXE-a i PDFium-a i ponavlja prvu probu iz paketa.

`first_ms` meri vreme od predaje zahteva do prvog rendera u radnoj niti. `sequence_ms` meri 12 uzastopnih rendera. `process_ms` uključuje pokretanje i završavanje headless procesa. Memorija obuhvata ceo proces tokom probe. Ova merenja ne obuhvataju vreme do prvog vidljivog VCL kadra.

Sintetički PDF-ovi su uključeni u repozitorijum. Za ponovno generisanje novih testnih podataka potrebni su Python, reportlab i Pillow. Lozinka sintetičkog dokumenta prosleđuje se samo probnom procesu.

Regresione probe proveravaju spajanje znakova u oznaku po redu, boje običnog i fokusiranog pogotka, prelazak na sledeći pogodak i zadržavanje oznaka posle rotacije. WLX ABI proba je u Tests/Smoke/Test-Wlx.py.

WLX smoke proba salje poruke prelaska kursora i napustanja toolbara kroz skriveni host. Vizuelno proveriti odsustvo treperenja u Total Commander-u.

Proširena proba generiše privremene PDF-ove sa 1.000 tekstualnih stranica i 20 slikovnih stranica, proverava pretragu poslednje stranice i skraćene datoteke. Pokretanje iz foldera projekta

```powershell
python Tests/Smoke/Test-Extended.py --config Release
python Tests/Smoke/Test-Wlx.py --config Release
```

WLX proba proverava promenu veličine i teme, ponovljeno otvaranje i zatvaranje i broj GDI, USER i procesnih handle-ova.

Navigacija proverava objedinjavanje brzih zahteva, maksimalno čekanje i otkazivanje.
WLX proba šalje točkić na prvoj i poslednjoj strani i niz Page Up/Down poruka.
EXE proba koristi zaseban desktop i proverava skrolovanje, zum i pretragu.
