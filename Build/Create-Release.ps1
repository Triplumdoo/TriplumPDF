#requires -Version 7.2
[CmdletBinding()]
param(
    [Parameter(Mandatory,Position=0)][string]$Project,
    [string]$Root=(Split-Path $PSScriptRoot),
    [string]$Ide,
    [ValidateSet('Win32','Win64')][string]$Platform='Win64',
    [string]$OutputDirectory,
    [string[]]$RuntimeFile=@(),
    [switch]$IncludeUpdater,
    [string]$InstallerCompiler,
    [ValidateSet('Auto','FrameworkDependent','SelfContained','Both')][string]$Runtime='Auto',
    [switch]$Visible
)
$ErrorActionPreference='Stop'
$build=& "$PSScriptRoot\Build-Project.ps1" -Root $Root -Project $Project -Ide $Ide -Platform $Platform -Config Release -Visible:$Visible
$exe=Get-Item -LiteralPath $build.Exe
$version=$exe.VersionInfo.FileVersion
if(!$version -or $version -notmatch '^\d+\.\d+\.\d+\.\d+$'){throw "Missing four-part EXE version. No release created. $($exe.FullName)"}
$name=$build.Project
$base="$name-$version-$($Platform.ToLowerInvariant())"
if(!$OutputDirectory){$OutputDirectory=Join-Path $build.Source 'Distribution'}
if(Test-Path -LiteralPath "$($build.Source)\RADWinUI.json"){
    & "$PSScriptRoot\RADWinUI\New-Packages.ps1" -Build $build -OutputDirectory $OutputDirectory -Runtime $Runtime -InstallerCompiler $InstallerCompiler -RuntimeFile $RuntimeFile -IncludeUpdater:$IncludeUpdater -Root $Root
    return
}
if($Runtime -ne 'Auto'){throw '-Runtime requires a RADWinUI.json profile'}
$zip=Join-Path $OutputDirectory "Portable\$base-portable.zip"
$setup=Join-Path $OutputDirectory "Setup\$base-setup.exe"
if((Test-Path -LiteralPath $zip) -or ($InstallerCompiler -and (Test-Path -LiteralPath $setup))){throw 'Release already exists. Choose another folder or version.'}
$payload=Join-Path ([IO.Path]::GetTempPath()) ("TriplumPackage\"+[guid]::NewGuid().ToString('N')+"\$name")
$null=[IO.Directory]::CreateDirectory($payload)
Copy-Item -LiteralPath $exe.FullName -Destination $payload
foreach($folder in 'Help','Languages','Licenses'){
    $source=Join-Path $build.Source $folder
    if(!(Test-Path -LiteralPath $source)){continue}
    foreach($item in Get-ChildItem -LiteralPath $source -Recurse -File){
        if($item.Extension -notin '.html','.htm','.css','.png','.jpg','.jpeg','.json','.svg','.webp','.js','.woff2','.txt'){continue}
        $to=Join-Path $payload ([IO.Path]::GetRelativePath($build.Source,$item.FullName))
        $null=[IO.Directory]::CreateDirectory((Split-Path $to))
        [IO.File]::Copy($item.FullName,$to)
    }
}
$publishedCss=Join-Path (Split-Path $build.PublishedExe) 'Help\Styles\help.css'
if(Test-Path -LiteralPath $publishedCss){
    $styleDir=Join-Path $payload 'Help\Styles'
    $null=[IO.Directory]::CreateDirectory($styleDir)
    [IO.File]::Copy($publishedCss,(Join-Path $styleDir 'help.css'),$true)
}
$loader=Join-Path (Split-Path $build.PublishedExe) 'WebView2Loader.dll'
if(!(Test-Path -LiteralPath $loader)){$loader=Join-Path $build.Source "Dependencies\$Platform\WebView2Loader.dll"}
if(Test-Path -LiteralPath $loader){Copy-Item -LiteralPath $loader -Destination $payload}
elseif(Test-Path -Path "$($build.Source)\Dependencies\Win*\WebView2Loader.dll"){throw "Missing $Platform loader"}
if($name -ceq 'SQLFormater'){
    & (Join-Path $build.Source 'Publish-Assets.ps1') -Destination $payload -SourceDirectory (Split-Path $build.PublishedExe)
}
if($IncludeUpdater){
    $helper=Join-Path $Root 'Common\Apply-AppUpdate.ps1'
    Copy-Item -LiteralPath $helper -Destination $payload
}
foreach($path in $RuntimeFile){
    $dependency=Get-Item -LiteralPath $path
    if($dependency.Extension -notin '.dll','.bpl','.dat','.pak'){throw "Unsupported runtime file: $path"}
    [IO.File]::Copy($dependency.FullName,(Join-Path $payload $dependency.Name))
}
$null=[IO.Directory]::CreateDirectory((Split-Path $zip))
[IO.Compression.ZipFile]::CreateFromDirectory($payload,$zip,[IO.Compression.CompressionLevel]::Optimal,$true)
$archive=[IO.Compression.ZipFile]::OpenRead($zip)
try{
    $entry=$archive.GetEntry("$name/$name.exe")
    if(!$entry -or $entry.Length -ne $exe.Length){throw 'Invalid EXE in ZIP'}
}finally{$archive.Dispose()}
if($InstallerCompiler){
    $iss=Join-Path $build.Source "Installer\$name.iss"
    if(!(Test-Path -LiteralPath $iss)){throw "Portable created: $zip. Missing installer script: $iss"}
    $null=[IO.Directory]::CreateDirectory((Split-Path $setup))
    & $InstallerCompiler "/DPayloadDir=$payload" "/DAppVersion=$version" "/O$(Split-Path $setup)" "/F$base-setup" $iss | Out-Host
    if($LASTEXITCODE -or !(Test-Path -LiteralPath $setup)){throw "Inno Setup failed. Portable: $zip"}
}else{$setup=$null}
[IO.File]::WriteAllText((Join-Path (Split-Path (Split-Path $payload)) '.triplum-complete'),"$name $version")
try {
    & "$PSScriptRoot\Remove-CompletedTemp.ps1" -Kind Package | Out-Null
} catch { Write-Warning "Temporary cleanup failed: $($_.Exception.Message)" }
[pscustomobject]@{Project=$name;Version=$version;Portable=$zip;Setup=$setup;Build=$build}
