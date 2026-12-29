#requires -Version 7.2
[CmdletBinding()]
param(
  [Parameter(Mandatory)][string]$Project,
  [string]$Root=(Split-Path $PSScriptRoot),
  [switch]$ReportOnly
)
$ErrorActionPreference='Stop'
$Root=(Resolve-Path -LiteralPath $Root).Path
$projectFile=(Resolve-Path -LiteralPath $Project).Path
$dpr=if([IO.Path]::GetExtension($projectFile) -eq '.dpr'){$projectFile}else{[IO.Path]::ChangeExtension($projectFile,'.dpr')}
$base=Split-Path $dpr
$issues=[Collections.Generic.List[string]]::new()
function Get-SourceText([string]$Path) {
  $text=[IO.File]::ReadAllText($Path)
  # Remove comments and string literals only outside uses clauses in the caller.
  return [regex]::Replace($text,"(?s)\{(?!\$).*?\}|\(\*.*?\*\)|//[^\r\n]*",' ')
}
function Get-ConditionalSource([string]$Text, [hashtable]$Symbols) {
  $stack=[Collections.Generic.Stack[object]]::new()
  $active=$true
  $result=[Text.StringBuilder]::new()
  $position=0
  foreach($directive in [regex]::Matches($Text,'(?is)\{\$\s*(IFDEF|IFNDEF|IFOPT|IF|ELSEIF|ELSE|ENDIF|IFEND)\b([^}]*?)\}')) {
    if($active){[void]$result.Append($Text.Substring($position,$directive.Index-$position))}
    $kind=$directive.Groups[1].Value.ToUpperInvariant()
    $argument=$directive.Groups[2].Value.Trim()
    if($kind -in 'IFDEF','IFNDEF','IF','IFOPT') {
      $value=$null
      if($kind -in 'IFDEF','IFNDEF' -and $Symbols.ContainsKey($argument)) {
        $value=[bool]$Symbols[$argument]
        if($kind -eq 'IFNDEF'){$value=!$value}
      } elseif($kind -eq 'IF' -and $argument -match '^\s*(not\s+)?defined\s*\(\s*(\w+)\s*\)\s*$' -and $Symbols.ContainsKey($Matches[2])) {
        $value=[bool]$Symbols[$Matches[2]]
        if($Matches[1]){$value=!$value}
      }
      $stack.Push(@{Parent=$active;Value=$value;ElseSeen=$false})
      if($null -ne $value){$active=$active -and $value}
    } elseif($kind -in 'ELSE','ELSEIF') {
      if(!$stack.Count){throw 'Unbalanced conditional directive'}
      $frame=$stack.Peek()
      if($kind -eq 'ELSEIF'){$frame.Value=$null}
      $frame.ElseSeen=$true
      $active=$frame.Parent
      if($null -ne $frame.Value){$active=$active -and !$frame.Value}
    } else {
      if(!$stack.Count){throw 'Unbalanced conditional directive'}
      $active=$stack.Pop().Parent
    }
    $position=$directive.Index+$directive.Length
  }
  if($stack.Count){throw 'Unbalanced conditional directive'}
  if($active){[void]$result.Append($Text.Substring($position))}
  return $result.ToString()
}

function Get-UsesEntries([string]$Path, [hashtable]$Symbols) {
  $text=Get-SourceText $Path
  if($null -ne $Symbols){$text=Get-ConditionalSource $text $Symbols}
  $text=[regex]::Replace($text,'(?s)\{\$.*?\}',' ')
  foreach($match in [regex]::Matches($text,'(?is)\buses\s+([^;]+);')) {
    foreach($entry in $match.Groups[1].Value.Split(',')) {
      $m=[regex]::Match($entry.Trim(),"(?is)^([a-z_][a-z0-9_.]*)(?:\s+in\s+'((?:''|[^'])*)')?")
      if($m.Success){[pscustomobject]@{Name=$m.Groups[1].Value;Path=$m.Groups[2].Value.Replace("''","'")}}
    }
  }
}
# Vendored units outside the target project are not internal dependencies.
$index=@{}
Get-ChildItem -LiteralPath $Root -Recurse -File -Filter *.pas |
  Where-Object {$_.FullName -notmatch '\\(?:\.git|__history|__recovery|Win32|Win64|dcu|Distribution|Backup|New_[^\\]+|Templates|ThirdParty)\\'} |
  ForEach-Object {
    if(!$index.ContainsKey($_.BaseName)){$index[$_.BaseName]=[Collections.Generic.List[string]]::new()}
    $index[$_.BaseName].Add($_.FullName)
  }
# Include the project directory even when the generator uses a temporary name.
Get-ChildItem -LiteralPath $base -Recurse -File -Filter *.pas |
  Where-Object {$_.FullName -notmatch '\\(?:Win32|Win64|dcu|__history|__recovery)\\'} |
  ForEach-Object {
    if(!$index.ContainsKey($_.BaseName)){$index[$_.BaseName]=[Collections.Generic.List[string]]::new()}
    if(!$index[$_.BaseName].Contains($_.FullName)){$index[$_.BaseName].Add($_.FullName)}
  }
$listed=@{}
foreach($entry in Get-UsesEntries $dpr) {
  if($entry.Path) {
    $path=[IO.Path]::GetFullPath((Join-Path $base $entry.Path))
    if(!(Test-Path -LiteralPath $path -PathType Leaf)){$issues.Add("Missing path: $($entry.Name) -> $path");continue}
    if($listed.ContainsKey($entry.Name)){$issues.Add("Duplicate DPR unit: $($entry.Name)")}
    if([IO.Path]::GetFileNameWithoutExtension($path) -ne $entry.Name){$issues.Add("Unit name and path differ: $($entry.Name) -> $path")}
    $listed[$entry.Name]=$path
  } elseif($index.ContainsKey($entry.Name)) {
    $issues.Add("Internal unit without in path: $($entry.Name)")
  }
}
foreach($name in @($listed.Keys)) {
  foreach($dep in Get-UsesEntries $listed[$name]) {
    if($listed.ContainsKey($dep.Name)){continue}
    if($index.ContainsKey($dep.Name)){$issues.Add("Missing DPR unit: $($dep.Name) (used by $name)")}
  }
}
$projectXml=[IO.Path]::ChangeExtension($dpr,'.dproj')
if(Test-Path -LiteralPath $projectXml) {
  [xml]$xml=Get-Content -LiteralPath $projectXml -Raw
  foreach($node in $xml.SelectNodes("//*[local-name()='DCC_UnitSearchPath']")) {
    foreach($part in $node.InnerText.Split(';')) {
      if(!$part -or $part.Contains('$(')){continue}
      $candidate=[IO.Path]::GetFullPath((Join-Path $base $part))
      if($candidate.StartsWith($Root+'\',[StringComparison]::OrdinalIgnoreCase) -or $candidate -eq $Root) {
        $issues.Add("Internal Unit Search Path: $part")
      }
    }
  }
}
# Check standard Windows configuration symbols when the DPR has conditional references.
if((Get-SourceText $dpr) -match '(?i)\{\$\s*IF(?:DEF|NDEF|\s)') {
  foreach($platform in 'Win32','Win64') {
    foreach($config in 'Debug','Release') {
      $symbols=@{WIN32=($platform -eq 'Win32');WIN64=($platform -eq 'Win64');
        CPUX86=($platform -eq 'Win32');CPUX64=($platform -eq 'Win64');
        DEBUG=($config -eq 'Debug');RELEASE=($config -eq 'Release');MSWINDOWS=$true;WINDOWS=$true}
      $active=@{}
      foreach($entry in Get-UsesEntries $dpr $symbols) {
        if($entry.Path){$active[$entry.Name]=[IO.Path]::GetFullPath((Join-Path $base $entry.Path))}
      }
      foreach($name in $active.Keys) {
        if(!(Test-Path -LiteralPath $active[$name] -PathType Leaf)){continue}
        foreach($dep in Get-UsesEntries $active[$name] $symbols) {
          if(($index.ContainsKey($dep.Name) -or $listed.ContainsKey($dep.Name)) -and !$active.ContainsKey($dep.Name)){
            $issues.Add("Inactive DPR unit: $($dep.Name) used by $name in $platform $config")
          }
        }
      }
    }
  }
}
$issues | ForEach-Object {Write-Output $_}
if($issues.Count -and !$ReportOnly){throw "Dependency check failed: $($issues.Count) issue(s)"}
[pscustomobject]@{Project=$dpr;Issues=$issues.Count;InternalUnits=$listed.Count;Mode='Static union of conditional branches'}


