#requires -Version 7.2
[CmdletBinding()]
param(
  [string]$CommonDirectory = (Join-Path (Split-Path $PSScriptRoot) 'Common'),
  [string]$ResourceCompiler
)

$ErrorActionPreference = 'Stop'
if (!$ResourceCompiler) {
  $studio = if ($env:BDS) { $env:BDS } else { Join-Path ${env:ProgramFiles(x86)} 'Embarcadero\Studio\37.0' }
  $ResourceCompiler = Join-Path $studio 'bin\brcc32.exe'
}
$common = (Resolve-Path -LiteralPath $CommonDirectory).Path
$files = @(Get-ChildItem -LiteralPath (Join-Path $common 'Languages') -Filter '*.json' -File | Sort-Object Name)
if ('en' -notin $files.BaseName -or 'sr' -notin $files.BaseName) {
  throw 'Common languages must include en.json and sr.json.'
}
if (!(Test-Path -LiteralPath $ResourceCompiler -PathType Leaf)) {
  throw 'Specify the full path to brcc32.exe with -ResourceCompiler.'
}
$utf8 = [Text.UTF8Encoding]::new($false, $true)
$lines = foreach ($file in $files) {
  if ($file.BaseName -cnotmatch '^[a-z]{2}$') { throw "Invalid language code: $($file.Name)" }
  $json = $utf8.GetString([IO.File]::ReadAllBytes($file.FullName)) | ConvertFrom-Json -AsHashtable
  if (!$json['Language.Name']) { throw "Missing Language.Name: $($file.Name)" }
  'COMMON_LANG_{0} RCDATA "Languages\{1}"' -f $file.BaseName.ToUpperInvariant(), $file.Name
}
$rc = Join-Path $common 'AppLanguages.rc'
[IO.File]::WriteAllLines($rc, [string[]]$lines, [Text.Encoding]::ASCII)
Push-Location -LiteralPath $common
try {
  & $ResourceCompiler AppLanguages.rc | Out-Host
  if ($LASTEXITCODE -or !(Test-Path -LiteralPath 'AppLanguages.res')) { throw 'Common language resource compilation failed.' }
} finally {
  Pop-Location
}
