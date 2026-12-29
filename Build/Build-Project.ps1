#requires -Version 7.2
[CmdletBinding()]
param(
    [Parameter(Mandatory,Position=0)][string]$Project,
    [ValidateSet('Win32','Win64')][string]$Platform='Win64',
    [ValidateSet('Debug','Release')][string]$Config='Debug',
    [string]$Root=(Split-Path $PSScriptRoot),
    [string]$Ide,
    [ValidateRange(1,3600)][int]$TimeoutSec=180,
    [switch]$Visible
)
$ErrorActionPreference='Stop'
$timer=[Diagnostics.Stopwatch]::StartNew()
$Root=(Get-Item -LiteralPath $Root).FullName
$Platform=if($Platform -eq 'Win64'){'Win64'}else{'Win32'}
$Config=if($Config -eq 'Debug'){'Debug'}else{'Release'}
if(Test-Path -LiteralPath $Project -PathType Leaf){
    $file=Get-Item -LiteralPath $Project
}else{
    $name=[IO.Path]::GetFileNameWithoutExtension($Project)
    $matchesFound=@(Get-ChildItem -LiteralPath $Root -Filter *.dproj -File -Recurse |
        Where-Object {$_.BaseName -eq $name -and $_.FullName -notmatch '\\(__history|__recovery|Backup|Distribution|Win32|Win64)\\'})
    if($matchesFound.Count -ne 1){throw "Expected one project for $Project, found $($matchesFound.Count). Supply full path."}
    $file=$matchesFound[0]
}
if($file.Extension -ne '.dproj'){throw 'Expected a .dproj file'}
if((Get-Content -LiteralPath $file.FullName -Raw) -match '<TriplumDependencies>Explicit</TriplumDependencies>'){
    & "$PSScriptRoot\Test-ProjectDependencies.ps1" -Project $file.FullName -Root $Root | Out-Null
}
$profilePath=Join-Path $file.DirectoryName 'RADWinUI.json'
$isWinUI=Test-Path -LiteralPath $profilePath -PathType Leaf
if($isWinUI){
    if($Platform -ne 'Win64'){throw 'RADWinUI requires Win64'}
    $framework=& "$PSScriptRoot\RADWinUI\Get-Framework.ps1"
}
$relative=[IO.Path]::GetRelativePath($Root,$file.FullName)
if($relative.StartsWith('..') -or [IO.Path]::IsPathRooted($relative)){throw 'Project must be inside Root'}
if(!$Ide){
    $candidates=@("${env:ProgramFiles(x86)}\Embarcadero\Studio\37.0\bin\bds.exe")
    if($env:BDS){$candidates=@((Join-Path $env:BDS 'bin\bds.exe'))+$candidates}
    $candidates+=@(Get-ChildItem "${env:ProgramFiles(x86)}\Embarcadero\Studio\*\bin\bds.exe" -ErrorAction SilentlyContinue | Sort-Object FullName -Descending | ForEach-Object FullName)
    $Ide=$candidates | Where-Object {$_ -and [IO.File]::Exists($_)} | Select-Object -First 1
}
if(!$Ide -or !(Test-Path -LiteralPath $Ide -PathType Leaf)){throw 'Delphi IDE not found. Use -Ide with full path to bds.exe.'}
$Ide=(Get-Item -LiteralPath $Ide).FullName
$ledger=Join-Path $file.DirectoryName 'Version.json'
$lock=[IO.FileStream]::new($ledger+'.lock',[IO.FileMode]::OpenOrCreate,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None,4096,[IO.FileOptions]::DeleteOnClose)
try {
$original=[IO.File]::ReadAllText($ledger)
$v=ConvertFrom-Json -InputObject $original -AsHashtable
foreach($k in 'Major','Minor','Release','Build'){
    if($v[$k] -isnot [long] -or $v[$k] -lt 0 -or $v[$k] -gt 65535){throw "Invalid $k in $ledger"}
}
if($v.Build -eq 65535){throw "Build overflow in $ledger"}
$v.Build++
$version=$v.Major,$v.Minor,$v.Release,$v.Build -join '.'
# Build in the original project directory. Restore temporary IDE metadata on exit.
$target=$file.FullName
$dir=$file.DirectoryName
$restoreFiles=@{}
function Save-BuildFile([string]$Path){
    $full=[IO.Path]::GetFullPath($Path)
    if(!$restoreFiles.ContainsKey($full)){
        $restoreFiles[$full]=[IO.File]::ReadAllBytes($full)
    }
}
Save-BuildFile $target
$projectRes=[IO.Path]::ChangeExtension($target,'.res')
if([IO.File]::Exists($projectRes)){Save-BuildFile $projectRes}
try {
if(Test-Path -LiteralPath (Join-Path $Root 'Common\Languages')){
    & "$PSScriptRoot\Build-CommonLanguages.ps1" -CommonDirectory (Join-Path $Root 'Common') `
        -ResourceCompiler (Join-Path (Split-Path $Ide) 'brcc32.exe')
}
[xml]$xml=Get-Content -LiteralPath $target -Raw
$outputExtension=if($xml.Project.PropertyGroup[0].AppType -eq 'Library'){'.dll'}else{'.exe'}
$platforms=@($xml.SelectNodes("//*[local-name()='Platform' and @value]") | Where-Object InnerText -eq 'True' | ForEach-Object {$_.GetAttribute('value')})
if($platforms.Count -and $Platform -notin $platforms){throw "$($file.Name): $Platform disabled"}
foreach($key in 'Platform','Config'){
    $node=$xml.SelectSingleNode("/*/*[local-name()='PropertyGroup']/*[local-name()='$key']")
    if(!$node){throw "Missing $key in $target"}
    $node.InnerText=if($key -eq 'Config'){$Config}else{$Platform}
}
$events=@($xml.SelectNodes("//*[local-name()='Exec' or local-name()='PreBuildEvent' or local-name()='PostBuildEvent']") | Where-Object {$_.InnerText.Trim() -or $_.HasAttributes})
if($isWinUI){
    $pre='if not exist "$(RADWinUIRoot)\scripts\RADWinUI-PreBuild.cmd" (echo RADWinUI : error RW1002 : RADWinUI was not found. Set the RADWINUI_ROOT environment variable to the RADWinUI folder, then build again. & exit 1) else call "$(RADWinUIRoot)\scripts\RADWinUI-PreBuild.cmd" "$(MSBuildProjectDirectory)"'
    $post='call "$(MSBuildProjectDirectory)\..\Build\RADWinUI\Deploy.cmd" "$(RADWinUIRoot)" "$(MSBuildProjectDirectory)\$(DCC_ExeOutput)" "$(MSBuildProjectDirectory)"'
    if($events.Count -ne 2 -or $events[0].LocalName -ne 'PreBuildEvent' -or $events[0].InnerText -cne $pre -or
       $events[1].LocalName -ne 'PostBuildEvent' -or $events[1].InnerText -cne $post){throw 'Unexpected RADWinUI build events'}
    foreach($property in $xml.SelectNodes("//*[local-name()='RADWinUIRoot']")){$property.InnerText=$framework}
    $events[1].InnerText=$post.Replace('$(MSBuildProjectDirectory)\..\Build',$PSScriptRoot)

}elseif($events.Count){throw 'Review custom build events before automation.'}
foreach($node in $xml.SelectNodes("//*[local-name()='DCC_ExeOutput' or local-name()='DCC_DcuOutput']")){
    $node.InnerText=if($node.LocalName -eq 'DCC_ExeOutput'){'.\$(Platform)\$(Config)'}else{'.\$(Platform)\$(Config)\dcu'}
}
if(!$xml.Project.ProjectExtensions.BorlandProject){throw "Incomplete DPROJ. Save a full project in Delphi before unattended build: $target"}
function Set-PropertyValue($group,$name,$value){
    $n=$group.SelectSingleNode("*[local-name()='$name']")
    if(!$n){$n=$group.AppendChild($xml.CreateElement($name,$group.NamespaceURI))}
    $n.InnerText=$value
}
$hasKeys=$null -ne $xml.SelectSingleNode("//*[local-name()='VerInfo_Keys']")
foreach($g in $xml.Project.PropertyGroup){
    if($g -eq $xml.Project.PropertyGroup[0] -or $g.VerInfo_Keys -or $g.VerInfo_IncludeVerInfo -or $g.SanitizedProjectName -or $g.VerInfo_Locale){
        if(!$g.VerInfo_Keys -and $g -ne $xml.Project.PropertyGroup[0] -and $hasKeys){continue}
        $keys=@(([string]$g.VerInfo_Keys -split ';') | Where-Object {$_ -and $_ -notmatch '^(FileVersion|ProductVersion)='})
        Set-PropertyValue $g VerInfo_Keys (($keys+@("FileVersion=$version","ProductVersion=$version")) -join ';')
        Set-PropertyValue $g VerInfo_IncludeVerInfo true
    }
}
foreach($n in $xml.SelectNodes("//*[local-name()='VerInfo_AutoIncVersion']")){$n.InnerText='false'}
# Some inherited forms require the IDE designer to be bypassed during direct builds.
# Opt in per project and preserve the interactive project metadata.
if($xml.Project.PropertyGroup[0].TriplumStageWithoutDesigner -eq 'true'){
    foreach($reference in $xml.SelectNodes("//*[local-name()='DCCReference']")){
        $include=$reference.GetAttribute('Include')
        if($include -match '^(?!\.\.[\\/])(?![A-Za-z]:)[^\\/].*\.pas$'){
            $formPath=Join-Path $dir ([IO.Path]::ChangeExtension($include,'.dfm'))
            if((Test-Path -LiteralPath $formPath) -and
                [IO.File]::ReadAllText($formPath) -match '^\s*inherited\b'){
                $unitPath=Join-Path $dir $include
                $unitText=[IO.File]::ReadAllText($unitPath)
                $resourceName=[IO.Path]::GetFileName($formPath)
                $unitText=$unitText.Replace('{$R *.dfm}',('{$R '+[char]39+$resourceName+[char]39+'}'))
                Save-BuildFile $unitPath
                [IO.File]::WriteAllText($unitPath,$unitText,[Text.UTF8Encoding]::new($true))
            }
        }
        foreach($node in @($reference.ChildNodes)){
            if($node.LocalName -in 'Form','FormType'){[void]$reference.RemoveChild($node)}
        }
    }
    $programText=[IO.File]::ReadAllText($target.Replace('.dproj','.dpr'))
    $programText=[regex]::Replace($programText,"(\bin\s+'[^']+')\s*\{\w+\}",'$1')
    Save-BuildFile ($target.Replace('.dproj','.dpr'))
    [IO.File]::WriteAllText($target.Replace('.dproj','.dpr'),$programText,[Text.UTF8Encoding]::new($true))
}
# Avoid loading the DelphiEditor designer in the build.
# An inherited form also uses an explicit DFM resource name in the temporary unit.
# Keep the original project metadata intact for interactive development.
if($file.BaseName -ceq 'DelphiEditor' -and $xml.Project.PropertyGroup[0].ProjectGuid -eq '{F33DDABC-9212-4BC0-B317-70379EEBC379}'){
    $mainRelative=if(Test-Path -LiteralPath (Join-Path $dir 'Forms\Main.pas')){'Forms\Main.pas'}else{'Main.pas'}
    $mainRef=$xml.SelectSingleNode("//*[local-name()='DCCReference' and @Include='$mainRelative']")
    if($mainRef){
        foreach($node in @($mainRef.ChildNodes)){
            if($node.LocalName -in 'Form','FormType'){[void]$mainRef.RemoveChild($node)}
        }
    }
    $mainUnit=Join-Path $dir $mainRelative
    $mainText=[IO.File]::ReadAllText($mainUnit)
    if([IO.File]::ReadAllText(([IO.Path]::ChangeExtension($mainUnit,'.dfm'))) -match '^\s*inherited\b'){
        $mainText=$mainText.Replace('{$R *.dfm}','{$R ''Main.dfm''}')
        Save-BuildFile $mainUnit
    [IO.File]::WriteAllText($mainUnit,$mainText,[Text.UTF8Encoding]::new($false))
    }
    $program=Join-Path $dir 'DelphiEditor.dpr'
    $programText=[IO.File]::ReadAllText($program)
    $programText=$programText.Replace("Main in '$mainRelative' {MainForm}","Main in '$mainRelative'")
    Save-BuildFile $program
    [IO.File]::WriteAllText($program,$programText,[Text.UTF8Encoding]::new($false))
}
# SQLReplace uses SynEdit, which may be unavailable to the IDE designer.
# Suppress designer loading only in the temporary metadata.
if($file.BaseName -ceq 'SQLReplace' -and $xml.Project.PropertyGroup[0].ProjectGuid -eq '{768E6899-C69C-4E4D-A149-205567819EDB}'){
    foreach($reference in $xml.SelectNodes("//*[local-name()='DCCReference']")){
        foreach($node in @($reference.ChildNodes)){
            if($node.LocalName -in 'Form','FormType'){[void]$reference.RemoveChild($node)}
        }
    }
    $program=Join-Path $dir 'SQLReplace.dpr'
    $programText=[IO.File]::ReadAllText($program)
    $programText=$programText.Replace("Main in 'Forms\Main.pas' {MainForm}","Main in 'Forms\Main.pas'")
    Save-BuildFile $program
    [IO.File]::WriteAllText($program,$programText,[Text.UTF8Encoding]::new($true))
    $mainUnit=Join-Path $dir 'Forms\Main.pas'
    $mainText=[IO.File]::ReadAllText($mainUnit).Replace('{$R *.dfm}','{$R ''Main.dfm''}')
    Save-BuildFile $mainUnit
    [IO.File]::WriteAllText($mainUnit,$mainText,[Text.UTF8Encoding]::new($true))
}
# VirtualTree and SynEdit may be unavailable to the IDE designer.
# Keep form metadata in the source project and suppress it during the build.
if($file.BaseName -ceq 'TUpitAnalyzer' -and $xml.Project.PropertyGroup[0].ProjectGuid -eq '{23EE107C-BE57-4D6C-B8C7-5A2FF41B5849}'){
    foreach($reference in $xml.SelectNodes("//*[local-name()='DCCReference']")){
        foreach($node in @($reference.ChildNodes)){
            if($node.LocalName -in 'Form','FormType'){[void]$reference.RemoveChild($node)}
        }
    }
    $program=Join-Path $dir 'TUpitAnalyzer.dpr'
    $programText=[IO.File]::ReadAllText($program)
    $programText=$programText.Replace("Main in 'Forms\Main.pas' {MainForm}","Main in 'Forms\Main.pas'")
    Save-BuildFile $program
    [IO.File]::WriteAllText($program,$programText,[Text.UTF8Encoding]::new($true))
    $mainUnit=Join-Path $dir 'Forms\Main.pas'
    $mainText=[IO.File]::ReadAllText($mainUnit).Replace('{$R *.dfm}','{$R ''Main.dfm''}')
    Save-BuildFile $mainUnit
    [IO.File]::WriteAllText($mainUnit,$mainText,[Text.UTF8Encoding]::new($true))
}
$xml.Save($target)
$rcTool=Join-Path (Split-Path $Ide) 'brcc32.exe'
$resources=@(Get-ChildItem -LiteralPath $dir -File -Filter *.rc)
if(Test-Path -LiteralPath "$dir\Resources"){$resources+=@(Get-ChildItem -LiteralPath "$dir\Resources" -File -Filter *.rc)}
foreach($rc in $resources){
    $res=[IO.Path]::ChangeExtension($rc.FullName,'.res')
    if(Test-Path -LiteralPath $res){
        Save-BuildFile $res
        [IO.File]::Delete($res)
    }
    $rcLog=$rc.FullName+'.log'
    Push-Location -LiteralPath $rc.DirectoryName
    try{
        & $rcTool $rc.Name *> $rcLog
        if($LASTEXITCODE -or !(Test-Path -LiteralPath $res)){throw "RC failed: $rcLog $(Get-Content -LiteralPath $rcLog -Tail 3)"}
    }finally{Pop-Location}
}
$log=[IO.Path]::ChangeExtension($target,'.err')
if(Test-Path -LiteralPath $log){[IO.File]::Delete($log)}
if(!('TriplumBuildDesktopV2' -as [type])){
Add-Type @'
using System;
using System.Runtime.InteropServices;
using System.Text;
public class TriplumBuildDesktopV2 {
public delegate bool Callback(IntPtr h,int arg);
[DllImport("user32.dll")] static extern bool EnumChildWindows(IntPtr p,Callback cb,int arg);
[DllImport("user32.dll")] static extern int GetWindowThreadProcessId(IntPtr h,out int pid);
[DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
[DllImport("user32.dll",CharSet=CharSet.Unicode)] static extern int GetWindowText(IntPtr h,StringBuilder s,int len);
[DllImport("user32.dll",CharSet=CharSet.Unicode)] static extern int GetClassName(IntPtr h,StringBuilder s,int len);
static string Title(IntPtr h){var s=new StringBuilder(512);GetWindowText(h,s,512);return s.ToString();}
static string Class(IntPtr h){var s=new StringBuilder(128);GetClassName(h,s,128);return s.ToString();}
[DllImport("user32.dll")] static extern bool PostMessage(IntPtr h,uint msg,IntPtr w,IntPtr l);

[DllImport("user32.dll",CharSet=CharSet.Unicode,SetLastError=true)] static extern IntPtr CreateDesktop(string name,IntPtr dev,IntPtr mode,int flags,int access,IntPtr sa);
[DllImport("user32.dll")] public static extern bool CloseDesktop(IntPtr d);
[DllImport("user32.dll")] static extern bool EnumDesktopWindows(IntPtr d,Callback cb,int arg);
[StructLayout(LayoutKind.Sequential,CharSet=CharSet.Unicode)]
struct Startup {
 public int size; public string reserved,desktop,title;
 public int x,y,w,h,cx,cy,fill,flags;
 public short show,cb;
 public IntPtr extra,input,output,error;
}
[StructLayout(LayoutKind.Sequential)] struct PI {public IntPtr process,thread; public int pid,tid;}
[DllImport("kernel32.dll",CharSet=CharSet.Unicode,SetLastError=true)]
static extern bool CreateProcess(string app,StringBuilder args,IntPtr a,IntPtr b,bool inherit,int flags,IntPtr env,string dir,ref Startup si,out PI pi);
[DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);
public static IntPtr CreateIsolated(string name){
 var d=CreateDesktop(name,IntPtr.Zero,IntPtr.Zero,0,0xc3,IntPtr.Zero);
 if(d==IntPtr.Zero)throw new System.ComponentModel.Win32Exception();
 return d;
}
public static System.Diagnostics.Process Start(string name,string ide,string file,string dir){
 var si=new Startup{size=Marshal.SizeOf<Startup>(),desktop=name,flags=1,show=0};
 PI pi;
 if(!CreateProcess(ide,new StringBuilder("\""+ide+"\" -b -ns \""+file+"\""),IntPtr.Zero,IntPtr.Zero,false,0,IntPtr.Zero,dir,ref si,out pi))throw new System.ComponentModel.Win32Exception();
 try{var p=System.Diagnostics.Process.GetProcessById(pi.pid);var h=p.Handle;return p;}
 finally{CloseHandle(pi.thread);CloseHandle(pi.process);}
}
public static string Describe(IntPtr desk,int id){
var lines=new System.Collections.Generic.List<string>();
EnumDesktopWindows(desk,(h,i)=>{int pid;GetWindowThreadProcessId(h,out pid);
if(pid==id)lines.Add(Class(h)+": "+Title(h));return true;},0);
return String.Join(" | ",lines);
}
[DllImport("user32.dll")] static extern bool IsWindowEnabled(IntPtr h);
public static bool CloseBuildProgress(IntPtr desk,int id){
IntPtr button=IntPtr.Zero;
EnumDesktopWindows(desk,(h,i)=>{
int pid;GetWindowThreadProcessId(h,out pid);
if(pid!=id || !IsWindowVisible(h) || Class(h)!="TProgressForm" || Title(h)!="Build")return true;
bool autoClose=false;IntPtr ok=IntPtr.Zero;
EnumChildWindows(h,(c,j)=>{
if(Class(c)=="TCheckBox" && Title(c)=="&Automatically close on successful compile")autoClose=true;
if(Class(c)=="TButton" && Title(c)=="OK" && IsWindowEnabled(c) && IsWindowVisible(c))ok=c;
return true;},0);
if(autoClose && ok!=IntPtr.Zero)button=ok;
return true;},0);
return button!=IntPtr.Zero && PostMessage(button,0xf5,IntPtr.Zero,IntPtr.Zero);
}
public static string Check(IntPtr desk,int id,string project,bool probe,bool generated){
IntPtr dialog=IntPtr.Zero,no=IntPtr.Zero;
int buttons=0;bool built=false,yes=false,cancel=false;
EnumDesktopWindows(desk,(h,i)=>{int pid;GetWindowThreadProcessId(h,out pid);
if(pid!=id || !IsWindowVisible(h))return true;
string title=Title(h);
if(Class(h)=="TAppBuilder" && title.StartsWith(project+" - ") && ((title.EndsWith(" - "+project+".dproj [Built]") || ((project=="DelphiEditor" || project=="EditorFeaturesProbe" || (project=="Excel2Database" && probe)) && title.EndsWith(" - "+project+".dproj"))) || ((generated || (project=="Excel2Database" && probe && title.StartsWith(project+" - "))) && title.EndsWith(" - Main [Built]"))))built=true;
if(Class(h)=="TMessageForm" && title=="Confirm"){
dialog=h;
EnumChildWindows(h,(c,j)=>{
if(Class(c)=="TButton"){
buttons++;
switch(Title(c)){case "&No":no=c;break;case "&Yes":yes=true;break;case "Cancel":cancel=true;break;}
}return true;},0);
}return true;},0);
if(dialog==IntPtr.Zero)return "";
int owner;
GetWindowThreadProcessId(no,out owner);
if(probe && (project=="JobTests" || project=="UnitProbe" || project=="EditorFeaturesProbe" || project=="ImportProbe" || project=="ImportTests" || project=="AppHelpNavigationProbe" || project=="Excel2Database" || project=="DelphiEditor" || generated) && built && buttons==3 && yes && cancel && owner==id && Title(no)=="&No" && PostMessage(no,0xf5,IntPtr.Zero,IntPtr.Zero))return "No";
return "Confirm";
}
}
'@
}
$probe=($file.BaseName -ceq 'UnitProbe' -and $xml.Project.PropertyGroup[0].ProjectGuid -eq '{031A5C45-52BE-43AD-AC18-F88E1C308A95}') -or ($file.BaseName -ceq 'EditorFeaturesProbe' -and $xml.Project.PropertyGroup[0].ProjectGuid -eq '{59A32248-A09F-489F-BA1B-34F4089FA5CD}')
$importProbe=($file.BaseName -ceq 'ImportProbe' -and $xml.Project.PropertyGroup[0].ProjectGuid -eq '{1CDECC10-729E-402F-93B7-3023FC4D5709}' -and
    $xml.Project.PropertyGroup[0].MainSource -eq 'ImportProbe.dpr')
$helpProbe=($file.BaseName -ceq 'AppHelpNavigationProbe' -and
    $xml.Project.PropertyGroup[0].ProjectGuid -eq '{6203E529-5DAB-4960-8ABE-2444E2BE1DCA}' -and
    $xml.Project.PropertyGroup[0].MainSource -ceq 'AppHelpNavigationProbe.dpr')
$excelProbe=($file.BaseName -ceq 'Excel2Database' -and
    $xml.Project.PropertyGroup[0].ProjectGuid -eq '{5AA7A50F-6B16-4C90-AA44-A0D8B748FD9B}' -and
    $xml.Project.PropertyGroup[0].MainSource -ceq 'Excel2Database.dpr')
$importTests=($file.BaseName -ceq 'ImportTests' -and
    $xml.Project.PropertyGroup[0].ProjectGuid -eq '{BD74D400-90B7-43CC-8E09-97C97EB00925}' -and
    $xml.Project.PropertyGroup[0].MainSource -ceq 'ImportTests.dpr')
$jobTests=($file.BaseName -ceq 'JobTests' -and $xml.Project.PropertyGroup[0].ProjectGuid -eq '{C7847045-2052-47CE-9495-D61A95E99252}' -and $xml.Project.PropertyGroup[0].MainSource -ceq 'JobTests.dpr')
$probe=$probe -or $jobTests -or $importProbe -or $importTests -or $helpProbe -or $excelProbe
$generated=$xml.Project.PropertyGroup[0].TriplumTemplate -ceq 'VCL1' -and
    $xml.Project.PropertyGroup[0].MainSource -ceq ($file.BaseName+'.dpr') -and
    $xml.Project.PropertyGroup[0].ProjectName.InnerText -ceq $file.BaseName
$generated=$generated -or $isWinUI
$answered=$false
$completedBuild=$false
$desk=[IntPtr]::Zero
$proc=$null
$ideTimer=[Diagnostics.Stopwatch]::StartNew()
try{
    if($Visible){
        $proc=Start-Process -FilePath $Ide -ArgumentList ('-b -ns "'+$file.Name+'"') -WorkingDirectory $dir -WindowStyle Normal -PassThru
    }else{
        $desktopName='TriplumBuild'+[guid]::NewGuid().ToString('N')
        $desk=[TriplumBuildDesktopV2]::CreateIsolated($desktopName)
        $proc=[TriplumBuildDesktopV2]::Start($desktopName,$Ide,$file.Name,$dir)
    }
    while(!$proc.WaitForExit(150)){
        if($ideTimer.Elapsed.TotalSeconds -ge $TimeoutSec){
            $detail=if($desk -ne [IntPtr]::Zero){[TriplumBuildDesktopV2]::Describe($desk,$proc.Id)}else{""}
            throw "Timeout after $TimeoutSec seconds, PID $($proc.Id). Check $log. $detail Version unchanged."
        }
        if($Visible){continue}
        # The build IDE may remain open after a successful compile.
        $stagedExe=Join-Path $dir "$Platform\$Config\$($file.BaseName)$outputExtension"
        if((Test-Path -LiteralPath $log) -and (Test-Path -LiteralPath $stagedExe) -and
            (Select-String -LiteralPath $log -Pattern '^Success\s*$' -Quiet)){
            $completedBuild=$true
            break
        }
        if([TriplumBuildDesktopV2]::CloseBuildProgress($desk,$proc.Id)){
            Start-Sleep -Milliseconds 500
            continue
        }
        $ok=($probe -or $generated -or $file.BaseName -ceq 'DelphiEditor') -and !$answered -and (Test-Path -LiteralPath $log) -and (Select-String -LiteralPath $log -Pattern '^(Success|Failed)\s*$' -Quiet)
        $state=[TriplumBuildDesktopV2]::Check($desk,$proc.Id,$file.BaseName,$ok,$generated)
        if($state -eq 'No'){
            $answered=$true
            Write-Verbose 'Declined saving the temporary metadata.'
            continue
        }
        if($state -eq 'Confirm' -and (Test-Path -LiteralPath $log) -and
            (Select-String -LiteralPath $log -Pattern '^Failed\s*$' -Quiet)){
            throw "Build failed. $log $(Get-Content -LiteralPath $log -Tail 5) Version unchanged."
        }
        if($state -eq 'Confirm' -and !$probe -and !$generated){
            throw "Blocked by IDE confirmation. Retry with -Visible. Check $log. Version unchanged."
        }
    }
    $exitCode=if($completedBuild){0}else{$proc.ExitCode}
}finally{
    $ideTimer.Stop()
    try{
        if(!$Visible -and $proc -and !$proc.HasExited){
            $proc.Kill()
            if(!$proc.WaitForExit(5000)){throw "Failed to stop isolated IDE PID $($proc.Id)"}
        }
    }finally{
        if($proc){$proc.Dispose()}
        if($desk -ne [IntPtr]::Zero -and ![TriplumBuildDesktopV2]::CloseDesktop($desk)){
            Write-Warning "Cannot close desktop handle $desktopName"
        }
    }
}
if(!(Test-Path -LiteralPath $log)){throw "No IDE log: $log (exit $exitCode)"}
$report=Get-Content -LiteralPath $log -Raw
$errors=([regex]::Matches($report,'(?im)^\s*(?:\[[^\]\r\n]*\b(?:Fatal Error|Error)\]|(?:Fatal Error|Error)\s+[A-Z]\d{4})')).Count
$warnings=([regex]::Matches($report,'(?im)^\s*(?:\[[^\]\r\n]*\bWarning\]|Warning\s+[A-Z]\d{4})')).Count
$hints=([regex]::Matches($report,'(?im)^\s*(?:\[[^\]\r\n]*\bHint\]|Hint\s+[A-Z]\d{4})')).Count
if($exitCode -ne 0 -or $errors -or $report -notmatch '(?m)^Success\s*$'){
    throw "Build failed: errors=$errors warnings=$warnings hints=$hints. $log $(Get-Content -LiteralPath $log -Tail 4)"
}
$exe=Get-Item -LiteralPath (Join-Path $dir "$Platform\$Config\$($file.BaseName)$outputExtension")
$reader=[IO.BinaryReader]::new([IO.File]::OpenRead($exe.FullName))
try{
    if($reader.ReadUInt16() -ne 0x5a4d){throw 'Missing MZ header'}
    $reader.BaseStream.Position=60
    $reader.BaseStream.Position=$reader.ReadUInt32()
    if($reader.ReadUInt32() -ne 0x4550){throw 'Invalid PE signature'}
    $machine=$reader.ReadUInt16()
}finally{$reader.Dispose()}
if(($Platform -eq 'Win64' -and $machine -ne 0x8664) -or ($Platform -eq 'Win32' -and $machine -ne 332)){throw "Wrong architecture: $log"}
$info=[Diagnostics.FileVersionInfo]::GetVersionInfo($exe.FullName)
$numeric=$info.FileMajorPart,$info.FileMinorPart,$info.FileBuildPart,$info.FilePrivatePart -join '.'
if($numeric -ne $version -or $info.FileVersion -ne $version -or $info.ProductVersion -ne $version){
    throw "Expected $version, got $numeric / $($info.FileVersion) / $($info.ProductVersion) in $($exe.FullName)"
}
if([IO.File]::ReadAllText($ledger) -cne $original){throw "Version changed externally: $ledger"}
$mainSource=[string]$xml.Project.PropertyGroup[0].MainSource
$mainSourcePath=[IO.Path]::GetFullPath((Join-Path $file.DirectoryName $mainSource))
$projectDirectory=$file.DirectoryName.TrimEnd('\')+'\'
if(!$mainSourcePath.StartsWith($projectDirectory,[StringComparison]::OrdinalIgnoreCase) -or
    [IO.Path]::GetExtension($mainSourcePath) -ine '.dpr'){
    throw "Invalid MainSource: $mainSource"
}
$dprText=[IO.File]::ReadAllText($mainSourcePath)
# The compiler writes directly to the standard output directory.
$publishDir=Join-Path $file.DirectoryName "$Platform\$Config"
$published=$exe.FullName
# AppHelp requires the native loader next to the executable.
if($dprText -match "(?i)\bAppHelp\s+in\s+'"){
    $loader=Join-Path $file.DirectoryName "Dependencies\$Platform\WebView2Loader.dll"
    if(!(Test-Path -LiteralPath $loader -PathType Leaf)){
        $loader=Join-Path $Root "Common\Dependencies\WebView2\$Platform\WebView2Loader.dll"
    }
    if(!(Test-Path -LiteralPath $loader -PathType Leaf)){throw "Missing WebView2 loader: $loader"}
    foreach($output in @($publishDir)){
        [IO.File]::Copy($loader,(Join-Path $output 'WebView2Loader.dll'),$true)
    }
}
# Publish local help alongside the verified executable when the project provides it.
$helpSource=Join-Path $file.DirectoryName 'Help'
if(Test-Path -LiteralPath $helpSource -PathType Container){
    foreach($asset in Get-ChildItem -LiteralPath $helpSource -Recurse -File){
        if($asset.Attributes -band [IO.FileAttributes]::ReparsePoint){throw "Unexpected help link: $($asset.FullName)"}
        if($asset.Extension -notin '.html','.htm','.css','.png','.jpg','.jpeg','.svg','.webp','.js','.woff2'){continue}
        $destination=Join-Path (Join-Path $publishDir 'Help') ([IO.Path]::GetRelativePath($helpSource,$asset.FullName))
        $null=[IO.Directory]::CreateDirectory((Split-Path $destination))
        [IO.File]::Copy($asset.FullName,$destination,$true)
    }
    $standardCss=Join-Path $Root 'Common\Help\Styles\help.css'
    $publishedStyles=Join-Path $publishDir 'Help\Styles'
    $null=[IO.Directory]::CreateDirectory($publishedStyles)
    [IO.File]::Copy($standardCss,(Join-Path $publishedStyles 'help.css'),$true)
}
if($file.BaseName -ceq 'SQLFormater'){
    if($Platform -ne 'Win64'){throw 'SQLFormater host currently supports Win64 only.'}
    & (Join-Path $file.DirectoryName 'Publish-Assets.ps1') -Destination $publishDir
}
$tmp=$ledger+'.'+[guid]::NewGuid().ToString('N')
try{
    [IO.File]::WriteAllText($tmp,($v | ConvertTo-Json)+[Environment]::NewLine)
    [IO.File]::Move($tmp,$ledger,$true)
}finally{[IO.File]::Delete($tmp)}
[pscustomobject]@{Version=$version;Project=$file.BaseName;Platform=$Platform;Config=$Config;Errors=$errors;Warnings=$warnings;Hints=$hints;Seconds=[math]::Round($timer.Elapsed.TotalSeconds,2);Exe=$exe.FullName;PublishedExe=$published;Log=$log;Source=$file.DirectoryName;Resources=$resources.Count;Visible=[bool]$Visible;IdeSeconds=[math]::Round($ideTimer.Elapsed.TotalSeconds,2);ProbeSaveDeclined=($probe -and $answered);TemplateSaveDeclined=($generated -and $answered)}
}finally{
    foreach($path in $restoreFiles.Keys){
        [IO.File]::WriteAllBytes($path,$restoreFiles[$path])
    }
}
}finally{$lock.Dispose()}

