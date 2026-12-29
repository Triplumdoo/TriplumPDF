#requires -Version 7.2
[CmdletBinding()]
param(
  [ValidateSet('Debug','Release')][string]$Config = 'Debug',
  [switch]$Package
)
$ErrorActionPreference = 'Stop'
$project = Split-Path $PSScriptRoot
$root = Split-Path $project
if ($Package) { $Config = 'Release' }
$build = & "$root/Build/Build-Project.ps1" -Project "$PSScriptRoot/TriplumPDFWlx.dproj" -Platform Win64 -Config $Config
$output = Split-Path $build.PublishedExe
$plugin = Join-Path $output 'TriplumPDF.wlx64'
$pdfium = Join-Path $project 'Dependencies/Pdfium/x64/bin/pdfium.dll'
Copy-Item -LiteralPath $build.PublishedExe -Destination $plugin -Force
Copy-Item -LiteralPath $pdfium -Destination $output -Force
if ($Package) {
  $distribution = Join-Path $project 'Distribution/WLX64'
  $null = [IO.Directory]::CreateDirectory($distribution)
  $zip = Join-Path $distribution "TriplumPDF-$($build.Version)-wlx64.zip"
  if (Test-Path -LiteralPath $zip) { throw "Package already exists: $zip" }
  $stage = Join-Path $output ('Package-' + [guid]::NewGuid().ToString('N'))
  try {
    $null = [IO.Directory]::CreateDirectory($stage)
    Copy-Item -LiteralPath $plugin, $pdfium -Destination $stage
    Copy-Item -LiteralPath "$project/Licenses" -Destination $stage -Recurse
    Copy-Item -LiteralPath "$PSScriptRoot/README.md" -Destination $stage
    $manifest = [IO.File]::ReadAllText("$PSScriptRoot/pluginst.inf.in").Replace('__VERSION__', $build.Version)
    $manifest = $manifest -replace '\r?\n', "`r`n"
    [IO.File]::WriteAllText((Join-Path $stage 'pluginst.inf'), $manifest, [Text.Encoding]::ASCII)
    Compress-Archive -Path "$stage/*" -DestinationPath $zip
  } finally {
    if ((Split-Path $stage -Parent) -eq $output -and (Test-Path -LiteralPath $stage)) {
      Remove-Item -LiteralPath $stage -Recurse -Force
    }
  }
  $zip
}
$plugin
