param([string]$Runner = (Join-Path $PSScriptRoot '../windows/runner'))

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$resourceScript = (Get-Item -LiteralPath (Join-Path $Runner 'Runner.rc')).FullName
$runnerIcon = (Get-Item -LiteralPath (Join-Path $Runner 'resources/app_icon.ico')).FullName
$sourceIcon = (Get-Item -LiteralPath (Join-Path $PSScriptRoot '../assets/images/logo/ico/app_icon.ico')).FullName
$sourceHash = (Get-FileHash -LiteralPath $sourceIcon).Hash
$rc = [IO.File]::ReadAllText($resourceScript)
if ($rc -notmatch '(?m)^\s*IDI_APP_ICON\s+ICON\s+"resources\\+app_icon\.ico"\s*$') {
    throw 'Windows runner icon declaration changed; update the branding step before building'
}
$brand = 'Flora' + [char]0x306E + 'PiliPlus'
$metadata = [ordered]@{
    CompanyName = 'QcxFlora'
    FileDescription = $brand
    ProductName = $brand
    LegalCopyright = "${brand} contributors"
}
foreach ($field in $metadata.Keys) {
    $regex = [regex]::new('(?m)^([ \t]*VALUE[ \t]+"' + $field + '",[ \t]*)[^\r\n]+(?=\r?$)')
    if ($regex.Matches($rc).Count -ne 1) { throw "Expected one $field in Runner.rc" }
    $rc = $regex.Replace($rc, '${1}"' + $metadata[$field] + '" "\0"', 1)
}
[IO.File]::WriteAllText($resourceScript, $rc, [Text.UTF8Encoding]::new($false))
[IO.File]::Copy($sourceIcon, $runnerIcon, $true)
if ((Get-FileHash -LiteralPath $runnerIcon).Hash -ne $sourceHash) {
    throw 'Native icon differs from the packaged tray icon'
}
Write-Host "Applied Flora icon and product metadata to native Windows runner. ICO SHA-256: $sourceHash"
