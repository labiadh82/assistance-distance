# Signe un fichier AAB pour Google Play avec une cle creee et gardee sur ce PC (magasin de certificats Windows).
param([Parameter(Mandatory)][string]$Entree, [Parameter(Mandatory)][string]$Sortie, [string]$Certificat)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Security, System.IO.Compression, System.IO.Compression.FileSystem
$sujet = 'CN=Aidorix envoi Google Play, O=Aidorix, C=TN'
$cert = Get-ChildItem Cert:\CurrentUser\My | Where-Object { $_.Subject -eq $sujet -and $_.HasPrivateKey } | Sort-Object NotBefore | Select-Object -First 1
if (-not $cert) {
    $cert = New-SelfSignedCertificate -Subject $sujet -CertStoreLocation Cert:\CurrentUser\My -KeyAlgorithm RSA -KeyLength 2048 -HashAlgorithm SHA256 -KeyExportPolicy Exportable -KeySpec Signature -Provider 'Microsoft Enhanced RSA and AES Cryptographic Provider' -NotAfter (Get-Date).AddYears(30) -Type Custom
    Write-Output 'Cle creee sur ce PC.'
} else { Write-Output 'Cle deja presente sur ce PC.' }
$utf8 = New-Object Text.UTF8Encoding $false
$sha = [Security.Cryptography.SHA256]::Create()
function Empreinte([byte[]]$o) { [Convert]::ToBase64String($sha.ComputeHash($o)) }
# Une ligne de manifeste JAR ne depasse pas 72 octets, fin de ligne comprise.
function Ligne([string]$t) {
    $r = New-Object Text.StringBuilder; $max = 70
    while ($t.Length -gt $max) { [void]$r.Append($t.Substring(0, $max) + "`r`n "); $t = $t.Substring($max); $max = 69 }
    [void]$r.Append($t + "`r`n"); $r.ToString()
}
$source = [IO.Compression.ZipFile]::OpenRead($Entree)
try {
    $garder = @($source.Entries | Where-Object { $_.Name -and $_.FullName -notmatch '^META-INF/([^/]+\.(SF|RSA|DSA|EC)|MANIFEST\.MF)$' })
    $tete = "Manifest-Version: 1.0`r`nCreated-By: Aidorix`r`n`r`n"
    $mf = New-Object Text.StringBuilder; $sf = New-Object Text.StringBuilder; [void]$mf.Append($tete)
    foreach ($e in $garder) {
        if ($e.FullName -match '[^\x20-\x7e]') { throw "Nom de fichier non prevu : $($e.FullName)" }
        $f = $e.Open(); try { $d = [Convert]::ToBase64String($sha.ComputeHash($f)) } finally { $f.Dispose() }
        $s = (Ligne "Name: $($e.FullName)") + (Ligne "SHA-256-Digest: $d") + "`r`n"
        [void]$mf.Append($s)
        [void]$sf.Append((Ligne "Name: $($e.FullName)") + (Ligne "SHA-256-Digest: $(Empreinte $utf8.GetBytes($s))") + "`r`n")
    }
    $manifeste = $utf8.GetBytes($mf.ToString())
    $signature = $utf8.GetBytes("Signature-Version: 1.0`r`nCreated-By: Aidorix`r`n" + (Ligne "SHA-256-Digest-Manifest: $(Empreinte $manifeste)") + (Ligne "SHA-256-Digest-Manifest-Main-Attributes: $(Empreinte $utf8.GetBytes($tete))") + "`r`n" + $sf.ToString())
    $cms = New-Object Security.Cryptography.Pkcs.SignedCms((New-Object Security.Cryptography.Pkcs.ContentInfo(, $signature)), $true)
    $qui = New-Object Security.Cryptography.Pkcs.CmsSigner($cert)
    $qui.DigestAlgorithm = New-Object Security.Cryptography.Oid '2.16.840.1.101.3.4.2.1'
    $qui.IncludeOption = 'EndCertOnly'
    $cms.ComputeSignature($qui, $true)
    if (Test-Path -LiteralPath $Sortie) { Remove-Item -LiteralPath $Sortie -Force }
    $cible = [IO.Compression.ZipFile]::Open($Sortie, 'Create')
    try {
        foreach ($p in @(@('META-INF/MANIFEST.MF', $manifeste), @('META-INF/AIDORIX.SF', $signature), @('META-INF/AIDORIX.RSA', $cms.Encode()))) {
            $w = $cible.CreateEntry($p[0]).Open(); try { $w.Write($p[1], 0, $p[1].Length) } finally { $w.Dispose() }
        }
        foreach ($e in $garder) {
            $f = $e.Open(); $w = $cible.CreateEntry($e.FullName, 'Optimal').Open()
            try { $f.CopyTo($w) } finally { $w.Dispose(); $f.Dispose() }
        }
    } finally { $cible.Dispose() }
} finally { $source.Dispose() }
if ($Certificat) {
    [IO.File]::WriteAllText($Certificat, "-----BEGIN CERTIFICATE-----`r`n" + [Convert]::ToBase64String($cert.RawData, 'InsertLineBreaks') + "`r`n-----END CERTIFICATE-----`r`n")
}
Write-Output ('SIGNE : ' + (Split-Path $Sortie -Leaf) + ', ' + (Get-Item -LiteralPath $Sortie).Length + ' octets')
