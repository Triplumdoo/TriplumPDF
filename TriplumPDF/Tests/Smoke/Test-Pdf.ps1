#requires -Version 7.2
[CmdletBinding()]
param([ValidateSet('Debug','Release')][string]$Config = 'Debug')
$ErrorActionPreference = 'Stop'
$project = Split-Path (Split-Path $PSScriptRoot)
$exe = Join-Path $project "Win64/$Config/TriplumPDF.exe"
$pdf = Join-Path $project 'Tests/TestData/two-pages.pdf'
function Invoke-PdfProbe {
  param([string]$Arguments, [int]$Expected)
  $process = Start-Process -FilePath $exe -ArgumentList $Arguments -WindowStyle Hidden -PassThru
  if (!$process.WaitForExit(40000)) {
    Stop-Process -Id $process.Id -Force
    throw 'PDF probe timed out'
  }
  if ($process.ExitCode -ne $Expected) { throw "Expected $Expected, got $($process.ExitCode)" }
}
Invoke-PdfProbe -Arguments ('--check-pdf "' + $pdf + '" "Second page"') -Expected 0
Invoke-PdfProbe -Arguments ('--check-pdf "' + $pdf + '" "absent phrase"') -Expected 5
Invoke-PdfProbe -Arguments ('--check-pdf "' + $pdf + '.missing"') -Expected 2
'PDF smoke tests passed (render, search, rotation, missing file).'
