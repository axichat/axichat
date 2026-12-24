param(
  [ValidateSet('setup','build','package','verify','publish','help')]
  [string]$Action = 'help'
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
if ($Action -eq 'help') {
  Write-Host '.\release.cmd setup | build | package | verify | publish'
  exit 0
}

function Invoke-Tool([string]$File, [string[]]$Arguments) {
  & $File @Arguments
  if ($LASTEXITCODE -ne 0) { throw "$File failed with exit code $LASTEXITCODE" }
}
function Assert-File([string]$Path) {
  if (!(Test-Path -LiteralPath $Path -PathType Leaf) -or (Get-Item -LiteralPath $Path).Length -eq 0) {
    throw "Missing or empty file: $Path"
  }
}
function Get-Sha([string]$Path) {
  Assert-File $Path
  return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}

$kit = $PSScriptRoot
$info = ConvertFrom-StringData (Get-Content -Raw -LiteralPath "$kit\release.properties")
if ($info.source -notmatch '^[a-f0-9]{64}$' -or $info.version -notmatch '^\d+\.\d+\.\d+\+\d+$' -or
    $info.shorebird_flutter -notmatch '^\d+\.\d+\.\d+$') {
  throw 'Invalid release.properties. Prepare a fresh release kit.'
}
if ((Get-Sha "$kit\source.tar.gz") -ne $info.source) { throw 'Source archive checksum mismatch.' }
if ($env:PROCESSOR_ARCHITECTURE -ne 'AMD64') { throw 'Use x64 Windows and a 64-bit shell.' }

function Assert-PrivateRoot([string]$Path, [string]$Sid) {
  $security = [Security.AccessControl.DirectorySecurity]::new()
  $security.SetSecurityDescriptorSddlForm("O:${Sid}D:P(A;OICI;FA;;;$Sid)(A;OICI;FA;;;SY)(A;OICI;FA;;;BA)")
  if ($Action -eq 'setup') {
    [IO.Directory]::CreateDirectory($Path, $security) | Out-Null
  }
  if (![IO.Directory]::Exists($Path)) { throw 'Run setup to create the private build directory.' }
  $sections = [Security.AccessControl.AccessControlSections]'Owner,Access'
  if (([IO.File]::GetAttributes($Path) -band [IO.FileAttributes]::ReparsePoint) -or
      [IO.Directory]::GetAccessControl($Path).GetSecurityDescriptorSddlForm($sections) -cne
      $security.GetSecurityDescriptorSddlForm($sections)) {
    throw "Untrusted build directory $Path. Choose an unused AXICHAT_BUILD_ROOT and run setup."
  }
}

$sid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
$root = $env:AXICHAT_BUILD_ROOT
if (!$root) { $root = "$env:SystemDrive\ax-$($sid.Split('-')[-1])" }
if ($root -notmatch '^[a-z]:\\[a-z0-9_-]{1,12}$') { throw 'Choose a short local AXICHAT_BUILD_ROOT such as D:\axi' }
Assert-PrivateRoot $root $sid
$work = "$root\$($info.source.Substring(0,12))"
$src = "$work\s"
$env:SOURCE_DATE_EPOCH = $info.epoch
$env:PUB_CACHE = "$root\p"
$env:CARGO_HOME = "$root\c"
$env:CARGO_TARGET_DIR = "$work\t"
$env:RUSTUP_HOME = "$root\r"
$env:NUGET_PACKAGES = "$root\n"
$env:TEMP = "$root\tmp"
$env:TMP = $env:TEMP
$env:GIT_CONFIG_COUNT = '1'
$env:GIT_CONFIG_KEY_0 = 'core.longpaths'
$env:GIT_CONFIG_VALUE_0 = 'true'
$flutter = "$root\f$($info.flutter)"
$shorebird = "$root\b$($info.shorebird)"
$results = "$kit\windows"
$files = @('axichat-windows.zip','axichat-windows-setup.exe')
$receipt = "$src\build\packaged.sha256"
$required = @('Axichat.exe','flutter_windows.dll','WebView2Loader.dll','deltachat_wrap.dll',
  'flutter_inappwebview_windows_plugin.dll','flutter_secure_storage_windows_plugin.dll',
  'pdfium.dll','sqlcipher.dll','data/app.so','data/icudtl.dat','data/flutter_assets/AssetManifest.bin')
$crt = @('msvcp140.dll','vcruntime140.dll','vcruntime140_1.dll')
$manifest = "$src\build\shorebird\release-windows-x64.json"
$bundle = "$src\build\windows\x64\runner\Release"
$runtime = "$work\WebView2.exe"

function Set-ToolPath {
  $env:Path = @(
    "$flutter\bin", "$shorebird\bin", "$env:CARGO_HOME\bin", "$HOME\.cargo\bin",
    "$env:ProgramFiles\Git\cmd", "$env:ProgramFiles\NASM", "$env:LOCALAPPDATA\bin\NASM",
    "$env:LOCALAPPDATA\NuGet",
    'C:\Strawberry\perl\bin', "$env:LOCALAPPDATA\Microsoft\WinGet\Links", "$env:ProgramFiles\7-Zip",
    "${env:ProgramFiles(x86)}\Inno Setup 6", "$env:LOCALAPPDATA\Programs\Inno Setup 6",
    [Environment]::GetEnvironmentVariable('Path','Machine'),
    [Environment]::GetEnvironmentVariable('Path','User'), $env:Path
  ) -join ';'
}

function Install-DesktopTools {
  $tools = [ordered]@{
    'git.exe' = 'Git.Git'; 'rustup.exe' = 'Rustlang.Rustup'; 'perl.exe' = 'StrawberryPerl.StrawberryPerl'
    'nasm.exe' = 'NASM.NASM'; 'nuget.exe' = 'Microsoft.NuGet'; '7z.exe' = '7zip.7zip'; 'ISCC.exe' = 'JRSoftware.InnoSetup'
  }
  $missing = @($tools.Keys | Where-Object { !(Get-Command $_ -ErrorAction SilentlyContinue) })
  $vs = Find-VisualStudio
  $instructions = @{
    'git.exe' = 'Git for Windows https://git-scm.com/download/win'
    'rustup.exe' = 'Rustup x64 MSVC https://rustup.rs/'
    'perl.exe' = 'Strawberry Perl x64 https://strawberryperl.com/'
    'nasm.exe' = 'NASM win64 https://www.nasm.us/pub/nasm/releasebuilds/'
    'nuget.exe' = "Save https://dist.nuget.org/win-x86-commandline/latest/nuget.exe in $env:LOCALAPPDATA\NuGet (create the folder first)."
    '7z.exe' = '7-Zip x64 https://www.7-zip.org/'
    'ISCC.exe' = 'Inno Setup 6 https://jrsoftware.org/isdl.php'
  }
  Write-Host "Checking Windows build tools for $root"
  foreach ($name in $tools.Keys) {
    if ($name -in $missing) { Write-Host "Missing $name - $($instructions[$name])" }
    else { Write-Host "Found $name" }
  }
  if (!$vs) {
    Write-Host 'Install Visual Studio 2022 Community with Desktop development with C++, MSVC x64, CMake and Windows SDK.'
    Write-Host 'https://aka.ms/vs/17/release/vs_community.exe'
  } else { Write-Host "Found Visual Studio at $vs" }
  $systemMissing = @('curl.exe','tar.exe' | Where-Object { !(Get-Command $_ -ErrorAction SilentlyContinue) })
  if ($systemMissing.Count) { Write-Host "Update Windows or add these tools to PATH - $($systemMissing -join ', ')" }
  $winget = Get-Command winget.exe -ErrorAction SilentlyContinue
  if (!$winget) { Write-Host 'WinGet unavailable. Manual installs are supported.' }
  $probe = "$work\symlink-$([guid]::NewGuid())"
  try { Invoke-Tool cmd.exe @('/d','/c','mklink','/D',$probe,$env:TEMP) | Out-Null }
  catch { throw 'Enable Developer Mode for symbolic links, then repeat setup.' }
  [IO.Directory]::Delete($probe)
  if ($systemMissing.Count -or ((!$vs -or $missing.Count) -and !$winget)) {
    throw 'Install the missing tools above, add their folders to PATH if needed, reopen Command Prompt and run release.cmd setup again.'
  }
  if (!$vs -or $missing.Count) { Write-Host 'Installing missing tools with WinGet.' }
  if (!$vs) {
    Invoke-Tool winget.exe @('install','--source','winget','--exact','--id','Microsoft.VisualStudio.2022.Community',
      '--override','--wait --passive --norestart --add Microsoft.VisualStudio.Workload.NativeDesktop --includeRecommended')
  }
  foreach ($name in $missing) {
    $options = @('install','--source','winget','--exact','--id',$tools[$name])
    if ($name -eq 'ISCC.exe') { $options += @('--version','6.7.3') }
    Invoke-Tool winget.exe $options
  }
  Set-ToolPath
  foreach ($tool in $tools.Keys) { Get-Command $tool -ErrorAction Stop | Out-Null }
  foreach ($sdk in @(
    @{Path=$flutter; Repo='flutter/flutter'; Tag=$info.flutter},
    @{Path=$shorebird; Repo='shorebirdtech/shorebird'; Tag="v$($info.shorebird)"}
  )) {
    if (!(Test-Path -LiteralPath $sdk.Path)) {
      Invoke-Tool git.exe @('clone','--depth','1','--branch',$sdk.Tag,"https://github.com/$($sdk.Repo).git",$sdk.Path)
    }
    if ((Invoke-Tool git.exe @('-C',$sdk.Path,'describe','--tags','--exact-match')) -ne $sdk.Tag) {
      throw "Unexpected SDK in $($sdk.Path)"
    }
  }
  Invoke-Tool rustup.exe @('default','stable-x86_64-pc-windows-msvc')
  Invoke-Tool flutter.bat @('precache','--windows')
  Invoke-Tool shorebird.bat @('flutter','precache',"--flutter-version=$($info.shorebird_flutter)")
  Invoke-Tool curl.exe @('-fL','--retry','3','-o',$runtime,'https://go.microsoft.com/fwlink/p/?LinkId=2124703')
  Assert-WebViewInstaller
  Invoke-Tool shorebird.bat @('login','--device')
}

function Find-VisualStudio {
  $locator = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
  if (Test-Path -LiteralPath $locator) {
    Invoke-Tool $locator @('-latest','-products','*','-requires','Microsoft.VisualStudio.Component.VC.Tools.x86.x64',
      'Microsoft.VisualStudio.Component.VC.CMake.Project','-property','installationPath')
  }
}
function Assert-WebViewInstaller {
  if ((Get-Item -LiteralPath $runtime).Length -gt 10MB) {
    throw 'Expected the small WebView2 bootstrapper. Check the Microsoft download link.'
  }
  $signature = Get-AuthenticodeSignature -LiteralPath $runtime
  if ($signature.Status -ne 'Valid' -or $signature.SignerCertificate.Subject -notmatch 'CN=Microsoft Corporation,') {
    throw 'Invalid Microsoft WebView2 installer signature.'
  }
}

function Assert-Version([string]$Path) {
  $version = (Get-Item -LiteralPath $Path).VersionInfo.ProductVersion
  if (([string]$version).TrimEnd() -cne $info.version) { throw "$Path is $version, expected $($info.version)" }
}
function Assert-Release {
  $meta = Get-Content -LiteralPath $manifest -Raw | ConvertFrom-Json
  if ($meta.release_type -ne 'windows' -or $meta.release_version -ne $info.version -or
      $meta.app_id -ne $info.app -or $meta.flutter_version -ne $info.shorebird_flutter) {
    throw 'Shorebird manifest does not match this Windows release.'
  }
  foreach ($file in $required) { Assert-File "$bundle\$file" }
  Assert-Version "$bundle\Axichat.exe"
}
function Get-ReleaseHashes([string]$Dir) {
  foreach ($path in @($manifest, "$bundle\data\app.so", "$bundle\Axichat.exe")) { Get-Sha $path }
  foreach ($file in $files) {
    Get-Sha "$Dir\$file"
    Get-Sha "$Dir\$file.sha256"
  }
}
function Assert-ReleaseHashes([string]$Dir, [string[]]$Recorded) {
  if (!$Recorded) {
    Assert-File $receipt
    $Recorded = Get-Content -LiteralPath $receipt
  }
  if (($Recorded -join ',') -cne ((Get-ReleaseHashes $Dir) -join ',')) {
    throw 'Release files changed after packaging.'
  }
}
function Copy-Packages([string]$Stage) {
  $hashes = Get-ReleaseHashes $Stage
  $transfer = "$kit\.windows-$([guid]::NewGuid())"
  Copy-Item -LiteralPath $Stage -Destination $transfer -Recurse
  Assert-ReleaseHashes $transfer $hashes
  $hashes | Set-Content -LiteralPath "$Stage\packaged.sha256" -Encoding ASCII
  Move-Item -LiteralPath $transfer -Destination $results
  Move-Item -LiteralPath "$Stage\packaged.sha256" -Destination $receipt -Force
}
function Assert-Packages([string]$Dir) {
  foreach ($file in $files) {
    $digest = Get-Sha "$Dir\$file"
    if ((Get-Content -LiteralPath "$Dir\$file.sha256" -Raw) -cne "$digest  $file`n") { throw "Checksum mismatch: $file" }
  }
  Assert-Version "$Dir\$($files[1])"
  $zip = [IO.Path]::Combine($Dir, $files[0])
  Invoke-Tool 7z.exe @('t','-bso0',$zip)
  Add-Type -AssemblyName System.IO.Compression.FileSystem
  $archive = [IO.Compression.ZipFile]::OpenRead($zip)
  $exe = [IO.Path]::Combine($env:TEMP, "axichat-$([guid]::NewGuid()).exe")
  try {
    foreach ($file in $required + $crt) {
      $entry = $archive.GetEntry($file)
      if (!$entry -or !$entry.Length) { throw "Missing or empty ZIP entry: $file" }
    }
    [IO.Compression.ZipFileExtensions]::ExtractToFile($archive.GetEntry('Axichat.exe'), $exe)
    Assert-Version $exe
    $unpacked = ($archive.Entries | Measure-Object -Property Length -Sum).Sum
    Write-Host "ZIP: $((Get-Item -LiteralPath $zip).Length) bytes, unpacked: $unpacked bytes"
    Write-Host "Installer: $((Get-Item -LiteralPath (Join-Path $Dir $files[1])).Length) bytes"
  } finally {
    $archive.Dispose()
    [IO.File]::Delete($exe)
  }
}

Set-ToolPath
if ($Action -eq 'verify') {
  Assert-ReleaseHashes $results
  Assert-Packages $results
  exit 0
}
if ($Action -eq 'setup') {
  New-Item -ItemType Directory -Force -Path $work,$env:TEMP | Out-Null
  Install-DesktopTools
  if (!(Find-VisualStudio)) { throw 'Add Desktop development with C++ in Visual Studio Installer, then repeat setup.' }
  exit 0
}

Assert-File "$shorebird\bin\shorebird.bat"
Assert-File "$flutter\bin\flutter.bat"
if ($Action -eq 'publish') {
  Assert-ReleaseHashes $results
  Assert-Release
  Set-Location -LiteralPath $src
  Invoke-Tool shorebird.bat @('release','--upload-from',$manifest)
  exit 0
}
if (Test-Path -LiteralPath $results) { throw "Move $results aside before generating another set." }
if ($Action -eq 'build') {
  if (Test-Path -LiteralPath $src) {
    $previous = "$work\previous-$([guid]::NewGuid())"
    Write-Host "Preserving the previous build at $previous"
    Move-Item -LiteralPath $src -Destination $previous
  }
  New-Item -ItemType Directory -Path $src | Out-Null
  Invoke-Tool tar.exe @('-xf',"$kit\source.tar.gz",'-C',$src)
  Set-Location -LiteralPath $src
  Invoke-Tool flutter.bat @('pub','get','--enforce-lockfile')
  Invoke-Tool flutter.bat @('gen-l10n')
  Invoke-Tool dart.bat @('run','build_runner','build')
  Invoke-Tool shorebird.bat @('release','windows','--no-upload',"--flutter-version=$($info.shorebird_flutter)",
    '--','--dart-define-from-file=packaging/desktop.json')
}
Assert-Release
Assert-WebViewInstaller
$vs = Find-VisualStudio
if (!$vs) { throw 'Run setup to install Visual Studio.' }
$redist = Get-ChildItem -Path "$vs\VC\Redist\MSVC\*\x64\Microsoft.VC*.CRT" -Directory |
  Sort-Object { [version]$_.Parent.Parent.Name } -Descending | Select-Object -First 1
if (!$redist) { throw 'Visual C++ x64 redistributables are missing.' }
Copy-Item -Path "$($redist.FullName)\*.dll" -Destination $bundle -Force
foreach ($dll in $crt) { Assert-File "$bundle\$dll" }
$stage = "$work\pkg-$([guid]::NewGuid())"
New-Item -ItemType Directory -Path $stage | Out-Null
Set-Location -LiteralPath $bundle
Invoke-Tool 7z.exe @('a','-tzip','-mx=9','-bso0',"$stage\$($files[0])",'.\*')
Set-Location -LiteralPath $src
Invoke-Tool ISCC.exe @("/DAppVersion=$($info.version)","/DAppSourceDir=$bundle","/DAppOutputDir=$stage",
  "/DWebViewInstaller=$runtime",'packaging\windows\axichat.iss')
& "$src\tool\write_sha256_files.ps1" -Files @("$stage\$($files[0])","$stage\$($files[1])")
Assert-Packages $stage
Copy-Packages $stage
Remove-Item -LiteralPath $stage -Recurse -Force
Write-Host "Verified unsigned Windows packages in $results. Test before running .\release.cmd publish."
