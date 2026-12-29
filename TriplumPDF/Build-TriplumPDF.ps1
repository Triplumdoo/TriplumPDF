#requires -Version 7.2
[CmdletBinding()]
param(
  [ValidateSet('Debug','Release')][string]$Config = 'Debug',
  [switch]$Package
)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$project = Split-Path $MyInvocation.MyCommand.Path
$dll = Join-Path $project 'Dependencies/Pdfium/x64/bin/pdfium.dll'
if (!(Test-Path -LiteralPath $dll)) { throw "Missing PDFium: $dll" }
if ($Package) {
  & "$root/Build/Create-Release.ps1" -Project TriplumPDF -RuntimeFile $dll
} else {
  $build = & "$root/Build/Build-Project.ps1" -Project TriplumPDF -Platform Win64 -Config $Config
  Copy-Item -LiteralPath $dll -Destination (Split-Path $build.PublishedExe) -Force
  $build
}
