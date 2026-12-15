param(
    [Parameter(Mandatory)][string]$Launcher,
    [Parameter(Mandatory)][string]$PublicCertificate,
    [switch]$VerifyOnly
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
$exe = Get-Item -LiteralPath $Launcher
if ($exe.Name -cne 'flora_no_pili_plus.exe' -or $exe.PSIsContainer) { throw 'Expected the Flora Windows launcher' }
$publicPath = (Get-Item -LiteralPath $PublicCertificate).FullName
$cert = [Security.Cryptography.X509Certificates.X509Certificate2]::new($publicPath)
try {
    if ($cert.Subject -cne 'CN=FloraNoPiliPlus Windows Test Code Signing') { throw 'Unexpected test signing identity' }
    if (-not $VerifyOnly) {
        $current = Get-AuthenticodeSignature -LiteralPath $exe.FullName
        if ($current.Status -ne 'NotSigned') { throw 'Refusing to replace an existing Authenticode signature' }
        $private = Get-Item -LiteralPath ("Cert:\CurrentUser\My\$($cert.Thumbprint)")
        if (-not $private.HasPrivateKey) { throw 'The Windows certificate store has no private key for the pinned certificate' }
        Set-AuthenticodeSignature -LiteralPath $exe.FullName -Certificate $private `
            -HashAlgorithm SHA256 -IncludeChain Signer | Out-Null
    }
    $signature = Get-AuthenticodeSignature -LiteralPath $exe.FullName
    if (-not $signature.SignerCertificate -or $signature.SignerCertificate.Thumbprint -cne $cert.Thumbprint -or
        $signature.Status -in 'NotSigned', 'HashMismatch', 'NotSupportedFileFormat', 'Incompatible') {
        throw "Windows did not return the expected signature: $($signature.Status)"
    }
    # Query the platform's embedded-signature policy without changing any certificate stores.
    Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;

public static class FloraWinTrust {
    [StructLayout(LayoutKind.Sequential)]
    private struct FileInfo {
        public uint Size;
        public IntPtr FilePath, Handle, Subject;
    }
    [StructLayout(LayoutKind.Sequential)]
    private struct TrustData {
        public uint Size;
        public IntPtr PolicyCallbackData, SipClientData;
        public uint UiChoice, RevocationChecks, UnionChoice;
        public IntPtr File;
        public uint StateAction;
        public IntPtr StateData, UrlReference;
        public uint ProviderFlags, UiContext;
        public IntPtr SignatureSettings;
    }
    [DllImport("wintrust.dll", ExactSpelling = true)]
    private static extern uint WinVerifyTrust(IntPtr window, ref Guid policy, ref TrustData data);

    public static string Verify(string filename) {
        var policy = new Guid("00aac56b-cd44-11d0-8cc2-00c04fc295ee");
        IntPtr path = Marshal.StringToHGlobalUni(filename);
        IntPtr dataFile = Marshal.AllocHGlobal(Marshal.SizeOf(typeof(FileInfo)));
        try {
            var info = new FileInfo { Size = (uint)Marshal.SizeOf(typeof(FileInfo)), FilePath = path };
            Marshal.StructureToPtr(info, dataFile, false);
            var data = new TrustData {
                Size = (uint)Marshal.SizeOf(typeof(TrustData)), UiChoice = 2, UnionChoice = 1,
                File = dataFile, ProviderFlags = 0x1000
            };
            return WinVerifyTrust(new IntPtr(-1), ref policy, ref data).ToString("X8");
        } finally {
            Marshal.FreeHGlobal(dataFile);
            Marshal.FreeHGlobal(path);
        }
    }
}
'@
    $winTrust = [FloraWinTrust]::Verify($exe.FullName)
    if ($winTrust -notin '00000000', '800B0109') {
        throw "WinVerifyTrust rejected the executable for a reason other than the self-signed root: 0x$winTrust"
    }
    # Verify that the signer binds this executable's contents. A changed copy must fail the same policy with a bad digest.
    $scratch = Join-Path ([IO.Path]::GetTempPath()) ('flora-invalid-digest-' + [guid]::NewGuid().ToString('N') + '.exe')
    try {
        [IO.File]::Copy($exe.FullName, $scratch, $false)
        $stream = [IO.File]::Open($scratch, [IO.FileMode]::Open, [IO.FileAccess]::ReadWrite)
        try {
            # Offset 0x02 in the DOS header is part of the hashed region, yet does not affect Win32 PE identification.
            $stream.Position = 2
            $old = $stream.ReadByte()
            if ($old -lt 0) { throw 'Truncated executable' }
            $stream.Position = 2
            $stream.WriteByte([byte]($old -bxor 1))
        } finally { $stream.Dispose() }
        $changedTrust = [FloraWinTrust]::Verify($scratch)
        if ($changedTrust -ne '80096010') { throw "Negative digest check failed: 0x$changedTrust" }
    } finally {
        if ([IO.File]::Exists($scratch)) { [IO.File]::Delete($scratch) }
    }
    [pscustomobject]@{
        subject = $signature.SignerCertificate.Subject
        certificateSha256 = (Get-FileHash -LiteralPath $publicPath -Algorithm SHA256).Hash.ToLowerInvariant()
        signedLauncherSha256 = (Get-FileHash -LiteralPath $exe.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
        authenticodeStatus = [string]$signature.Status
        winVerifyTrust = "0x$winTrust"
        changedFileWinVerifyTrust = "0x$changedTrust"
        timestamped = [bool]$signature.TimeStamperCertificate
    } | ConvertTo-Json -Compress
} finally { $cert.Dispose() }
