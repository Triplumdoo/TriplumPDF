#requires -Version 7.2
[CmdletBinding(SupportsShouldProcess)]
param(
    [ValidateSet('Package','Sandbox')][string[]]$Kind=@('Package','Sandbox'),
    [string]$TempRoot=([IO.Path]::GetTempPath()),
    [ValidateRange(24,8760)][int]$RetentionHours=48,
    [string]$LegacyPackageRoot,
    [switch]$Preview
)
$ErrorActionPreference='Stop'
$cutoff=[DateTime]::UtcNow.AddHours(-$RetentionHours)
$root=[IO.Path]::GetFullPath($TempRoot)
$published=@()
if($LegacyPackageRoot){
    $published=@(foreach($project in Get-ChildItem -LiteralPath $LegacyPackageRoot -Directory){
        $distribution=Join-Path $project.FullName 'Distribution'
        if(Test-Path -LiteralPath $distribution -PathType Container){
            Get-ChildItem -LiteralPath $distribution -Filter '*.zip' -File -Recurse
        }
    })
}
function Test-PublishedPackage([string]$Path){
    $payloads=@(Get-ChildItem -LiteralPath $Path -Directory -Force)
    if(!$payloads.Count){return $false}
    foreach($payload in $payloads){
        $stagedZip=Join-Path $payload.FullName 'portable.zip'
        if(Test-Path -LiteralPath $stagedZip -PathType Leaf){
            $stagedHash=(Get-FileHash -LiteralPath $stagedZip).Hash
            $matches=@($published | Where-Object {$_.Length -eq (Get-Item -LiteralPath $stagedZip).Length})
            $publishedZip=$matches | Where-Object {(Get-FileHash -LiteralPath $_.FullName).Hash -eq $stagedHash} | Select-Object -First 1
            if(!$publishedZip){return $false}
            $setup=Join-Path $payload.FullName 'setup.exe'
            if(Test-Path -LiteralPath $setup -PathType Leaf){
                $setupName=$publishedZip.Name -replace '-portable\.zip$','-setup.exe'
                $publishedSetup=Join-Path (Join-Path (Split-Path $publishedZip.DirectoryName) 'Setup') $setupName
                if(!(Test-Path -LiteralPath $publishedSetup -PathType Leaf) -or
                   (Get-FileHash -LiteralPath $setup).Hash -ne (Get-FileHash -LiteralPath $publishedSetup).Hash){return $false}
            }
            continue
        }
        $files=@(Get-ChildItem -LiteralPath $payload.FullName -File -Recurse -Force)
        if(!$files.Count -or ($files | Where-Object {$_.Attributes -band [IO.FileAttributes]::ReparsePoint})){return $false}
        $exe=Join-Path $payload.FullName ($payload.Name+'.exe')
        if(!(Test-Path -LiteralPath $exe -PathType Leaf)){return $false}
        $candidates=@($published | Where-Object Name -Like ($payload.Name+'-*.zip'))
        $matched=$false
        foreach($zip in $candidates){
            $archive=[IO.Compression.ZipFile]::OpenRead($zip.FullName)
            try{
                $same=$true
                foreach($file in $files){
                    $entryName=$payload.Name+'/'+[IO.Path]::GetRelativePath($payload.FullName,$file.FullName).Replace([IO.Path]::DirectorySeparatorChar,'/')
                    $entry=$archive.GetEntry($entryName)
                    if(!$entry -or $entry.Length -ne $file.Length){$same=$false;break}
                    $stream=$entry.Open()
                    try{$hash=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($stream))}
                    finally{$stream.Dispose()}
                    if($hash -ne (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash){$same=$false;break}
                }
                if($same){$matched=$true;break}
            }finally{$archive.Dispose()}
        }
        if(!$matched){return $false}
    }
    return $true
}
foreach($type in $Kind){
    $parent=[IO.Path]::GetFullPath((Join-Path $root "Triplum$type"))
    if(!(Test-Path -LiteralPath $parent -PathType Container)){continue}
    $parentItem=Get-Item -LiteralPath $parent -Force
    if($parentItem.Attributes -band [IO.FileAttributes]::ReparsePoint){throw "Linked temp root: $parent"}
    foreach($item in Get-ChildItem -LiteralPath $parent -Directory -Force){
        if($item.Name -notmatch '^[0-9a-fA-F]{32}$' -or
           $item.Attributes -band [IO.FileAttributes]::ReparsePoint -or
           $item.LastWriteTimeUtc -gt $cutoff){continue}
        $path=[IO.Path]::GetFullPath($item.FullName)
        if([IO.Path]::GetDirectoryName($path) -ine $parent){throw "Unexpected temp path: $path"}
        $marker=Join-Path $path '.triplum-complete'
        $complete=Test-Path -LiteralPath $marker -PathType Leaf
        if($complete -and $type -eq 'Sandbox'){
            $reports=[IO.File]::ReadAllText($marker)
            $complete=!!($reports -and (Test-Path -LiteralPath (Join-Path $reports 'done.txt') -PathType Leaf))
        }
        if(!$complete -and $LegacyPackageRoot -and $type -eq 'Package'){
            $complete=Test-PublishedPackage $path
        }
        if(!$complete){continue}
        if($Preview){
            [pscustomobject]@{Kind=$type;Path=$path;Status='Eligible'}
            continue
        }
        if($PSCmdlet.ShouldProcess($path,'Delete completed temporary tree')){
            [IO.Directory]::Delete($path,$true)
            [pscustomobject]@{Kind=$type;Path=$path;Status='Deleted'}
        }
    }
}
