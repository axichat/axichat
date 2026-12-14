$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$tool = Split-Path -Parent $PSScriptRoot
$errors = $null
$script = [Management.Automation.Language.Parser]::ParseFile(
  "$tool/release_windows.ps1", [ref]$null, [ref]$errors)
if ($errors) { throw ($errors -join "`n") }
foreach ($node in $script.EndBlock.Statements) {
  if ($node -is [Management.Automation.Language.FunctionDefinitionAst] -or
      ($node -is [Management.Automation.Language.AssignmentStatementAst] -and
      $node.Left.Extent.Text -in '$files','$required','$crt')) {
    . ([scriptblock]::Create($node.Extent.Text))
  }
}
function Invoke-Tool([string]$File, [string[]]$Arguments) {
  if ($File -ne '7z.exe' -or $Arguments[0] -ne 't') { throw "Unexpected command $File" }
}
function Expect-Failure([scriptblock]$Command, [string]$Message) {
  try { & $Command }
  catch {
    if ($_.Exception.Message -like "*$Message*") { return }
    throw
  }
  throw "Expected failure containing $Message"
}

$originalTemp = $env:TEMP
$tmp = Join-Path ([IO.Path]::GetTempPath()) "desktop release $([guid]::NewGuid())"
New-Item -ItemType Directory -Path $tmp | Out-Null
Push-Location -LiteralPath $tmp
try {
  $env:TEMP = $tmp
  if ($PSVersionTable.PSEdition -eq 'Desktop') {
    $sid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
    $Action = 'setup'
    Assert-PrivateRoot "$tmp\private" $sid
    $Action = 'verify'
    Assert-PrivateRoot "$tmp\private" $sid
    Expect-Failure { Assert-PrivateRoot $tmp $sid } 'Untrusted build directory'
  }
  $info = @{version='1.2.3+4'; app='fixture'; shorebird_flutter='9.8.6'; flutter='9.8.7'}
  $manifest = "$tmp/manifest.json"
  $receipt = "$tmp/packaged.sha256"
  $bundle = "$tmp/bundle"
  $installer = "$tmp/$($files[1])"
  $zip = "$tmp/$($files[0])"
  $runner = "$bundle/Axichat.exe"
  $old = "$tmp/old.exe"
  foreach ($name in $required + $crt) {
    New-Item -ItemType File -Path "$bundle/$name" -Force -Value 'fixture' | Out-Null
  }
  Remove-Item -LiteralPath $runner
  Add-Type -TypeDefinition '[assembly: System.Reflection.AssemblyInformationalVersion("1.2.3+4")] public class Current {}' -OutputAssembly $runner
  Add-Type -TypeDefinition '[assembly: System.Reflection.AssemblyInformationalVersion("1.2.3+3")] public class Previous {}' -OutputAssembly $old
  Copy-Item -LiteralPath $runner -Destination $installer
  '{"release_type":"windows","release_version":"1.2.3+4","app_id":"fixture","flutter_version":"9.8.6"}' | Set-Content $manifest
  Assert-Release
  Add-Type -AssemblyName System.IO.Compression.FileSystem
  function Write-Fixture {
    [IO.File]::Delete($zip)
    [IO.Compression.ZipFile]::CreateFromDirectory($bundle, $zip)
    & "$tool/write_sha256_files.ps1" -Files $files | Out-Null
  }
  Write-Fixture
  Assert-Packages $tmp
  Expect-Failure { Assert-ReleaseHashes $tmp } 'Missing or empty file'
  Get-ReleaseHashes $tmp | Set-Content -LiteralPath $receipt -Encoding ASCII
  Assert-ReleaseHashes $tmp
  $kit = "$tmp/kit"
  $results = "$kit/windows"
  $pending = "$tmp/pending"
  New-Item -ItemType Directory -Path $kit,$pending | Out-Null
  Copy-Item -Path "$tmp/axichat-windows*" -Destination $pending
  Add-Content -LiteralPath "$pending/$($files[1])" -Value 'changed'
  Expect-Failure {
    function Copy-Item { throw 'Transfer interrupted' }
    Copy-Packages $pending
  } 'Transfer interrupted'
  Assert-ReleaseHashes $tmp
  Copy-Item -LiteralPath $installer -Destination $pending -Force
  Copy-Packages $pending
  Assert-ReleaseHashes $results
  Copy-Item -LiteralPath $old -Destination $installer -Force
  Write-Fixture
  Expect-Failure { Assert-ReleaseHashes $tmp } 'changed after packaging'
  Expect-Failure { Assert-Packages $tmp } 'expected 1.2.3+4'
  Copy-Item -LiteralPath $runner -Destination $installer -Force
  Copy-Item -LiteralPath $old -Destination $runner -Force
  Write-Fixture
  Expect-Failure { Assert-Packages $tmp } 'expected 1.2.3+4'
  Copy-Item -LiteralPath $installer -Destination $runner -Force
  Remove-Item -LiteralPath "$bundle/vcruntime140.dll"
  Write-Fixture
  Expect-Failure { Assert-Packages $tmp } 'Missing or empty ZIP entry: vcruntime140.dll'
  Write-Host 'Windows package fixture checks passed.'
} finally {
  Pop-Location
  $env:TEMP = $originalTemp
  Remove-Item -LiteralPath $tmp -Recurse -Force
}
