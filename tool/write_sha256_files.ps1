param(
  [Parameter(Mandatory = $true, ValueFromRemainingArguments = $true)]
  [string[]]$Files
)

$ErrorActionPreference = "Stop"

foreach ($file in $Files) {
  if (-not (Test-Path -LiteralPath $file -PathType Leaf)) {
    throw "Missing file for checksum generation: $file"
  }

  $path = (Get-Item -LiteralPath $file).FullName
  $checksum = (Get-FileHash -Algorithm SHA256 -LiteralPath $path).Hash.ToLowerInvariant()
  $checksumPath = "$path.sha256"
  $fileName = [IO.Path]::GetFileName($path)
  [IO.File]::WriteAllText($checksumPath, "$checksum  $fileName`n", [Text.Encoding]::ASCII)
  Write-Host "Wrote $checksumPath"
}
