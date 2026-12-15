param(
    [Parameter(Mandatory)][string]$Bundle,
    [Parameter(Mandatory)][string]$Zip,
    [string]$ExpectedPublisherSubject
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
Add-Type -AssemblyName System.IO.Compression.FileSystem

function Assert-X64Pe([System.IO.FileInfo]$File) {
    $reader = [System.IO.BinaryReader]::new([System.IO.File]::OpenRead($File.FullName))
    try {
        if ($reader.BaseStream.Length -lt 64 -or $reader.ReadUInt16() -ne 0x5A4D) {
            throw "Missing MZ header in $($File.Name)"
        }
        $reader.BaseStream.Position = 0x3C
        $peOffset = $reader.ReadUInt32()
        if ($peOffset -lt 64 -or $peOffset -gt ($reader.BaseStream.Length - 6)) {
            throw "Invalid PE header offset in $($File.Name)"
        }
        $reader.BaseStream.Position = $peOffset
        if ($reader.ReadUInt32() -ne 0x00004550) { throw "Missing PE signature in $($File.Name)" }
        $machine = $reader.ReadUInt16()
        if ($machine -ne 0x8664) {
            throw ('{0} has PE machine 0x{1:X4}; expected 0x8664 (x64)' -f $File.Name, $machine)
        }
    } finally {
        $reader.Dispose()
    }
}

$root = (Get-Item -LiteralPath $Bundle).FullName
$zipPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Zip)
$apps = @(Get-ChildItem -LiteralPath $root -File -Filter '*.exe')
if ($apps.Count -ne 1 -or $apps[0].Name -ne 'flora_no_pili_plus.exe') {
    throw 'Expected the Flora executable at the bundle root'
}
$launcher = $apps[0].FullName
$brand = 'Flora' + [char]0x306E + 'PiliPlus'
$version = [Diagnostics.FileVersionInfo]::GetVersionInfo($launcher)
if ($version.CompanyName -ne 'QcxFlora' -or $version.ProductName -ne $brand -or $version.FileDescription -ne $brand) {
    throw 'The launcher was built without Flora product metadata'
}
$trayIcon = Join-Path $root 'data/flutter_assets/assets/images/logo/ico/app_icon.ico'
$sourceIcon = Join-Path $PSScriptRoot '../assets/images/logo/ico/app_icon.ico'
if ((Get-FileHash -LiteralPath $trayIcon).Hash -ne (Get-FileHash -LiteralPath $sourceIcon).Hash) {
    throw 'The bundled tray icon does not match the Flora icon'
}
$signature = Get-AuthenticodeSignature -LiteralPath $launcher
if ($ExpectedPublisherSubject) {
    if ($signature.Status -ne 'Valid' -or -not $signature.TimeStamperCertificate -or
        $signature.SignerCertificate.Subject -cne $ExpectedPublisherSubject) {
        throw "Expected a valid, timestamped Authenticode signature from the configured publisher. Status: $($signature.Status)"
    }
    Write-Host "Verified Authenticode publisher: $($signature.SignerCertificate.Subject)"
} else {
    Write-Host "Launcher Authenticode status: $($signature.Status)"
}

# Flutter AOT + plugin DLLs, media_kit's bundled libraries, WebView2 and nativeapi's FFI asset.
$required = @(
    'flutter_windows.dll', 'data/app.so', 'data/icudtl.dat', 'data/flutter_assets/AssetManifest.bin',
    'media_kit_video_plugin.dll', 'media_kit_libs_windows_video_plugin.dll', 'media_kit_native_event_loop.dll', 'libmpv-2.dll',
    'd3dcompiler_47.dll', 'libEGL.dll', 'libGLESv2.dll', 'vk_swiftshader.dll', 'vulkan-1.dll', 'zlib.dll',
    'flutter_inappwebview_windows_plugin.dll', 'WebView2Loader.dll', 'msvcp140.dll', 'vcruntime140.dll', 'vcruntime140_1.dll'
)
foreach ($relative in $required) {
    $file = Get-Item -LiteralPath (Join-Path $root $relative)
    if ($file.PSIsContainer -or $file.Length -eq 0) { throw "Missing or empty bundle file $relative" }
}
if (-not (Get-ChildItem -LiteralPath $root -File | Where-Object Name -Match '^(lib)?cnativeapi\.dll$')) {
    throw 'Missing cnativeapi Windows DLL from the Dart native asset hook'
}

$files = @(Get-ChildItem -LiteralPath $root -Recurse -Force -File)
foreach ($file in $files) {
    # Flutter's Windows AOT snapshot is an ELF .so. Only native Windows binaries are PE.
    if ($file.Extension -in '.exe', '.dll') { Assert-X64Pe $file }
}

$roundTrip = Join-Path ([System.IO.Path]::GetTempPath()) ('flora-zip-' + [guid]::NewGuid())
[System.IO.Compression.ZipFile]::CreateFromDirectory($root, $zipPath, 'Optimal', $false)
try {
    [System.IO.Compression.ZipFile]::ExtractToDirectory($zipPath, $roundTrip)
    $unpackedFiles = @(Get-ChildItem -LiteralPath $roundTrip -Recurse -Force -File)
    if ($unpackedFiles.Count -ne $files.Count) { throw 'ZIP file count differs from the bundle' }
    foreach ($file in $files) {
        $relative = $file.FullName.Substring($root.Length + 1)
        $originalHash = (Get-FileHash -LiteralPath $file.FullName).Hash
        $extractedHash = (Get-FileHash -LiteralPath (Join-Path $roundTrip $relative)).Hash
        if ($originalHash -ne $extractedHash) { throw "ZIP contents differ for $relative" }
    }
} finally {
    if (Test-Path -LiteralPath $roundTrip) { Remove-Item -LiteralPath $roundTrip -Recurse -Force }
}

Write-Host "Verified $($files.Count) ZIP files and x64 PE headers. Extract all files, then run $($apps[0].Name)."
