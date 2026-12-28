# Attend l'application Android telechargee depuis GitHub, la verifie et la range sous un nom simple.
$ErrorActionPreference = 'Stop'
$lien = 'https://github.com/labiadh82/assistance-distance/actions/runs/52309497860/artifacts/18056856355'
$somme = '0b33762f85a8ac25247b48a96d756331699ff79591cb1bf516f1a2ef4fb10a2b'
$racine = Split-Path -Parent $PSScriptRoot
$dest = Join-Path $env:TEMP 'aidorix-sans-signature.aab'
$final = Join-Path $racine 'Aidorix-Assistance-Google-Play.aab'
$dl = $null
try { $dl = (New-Object -ComObject Shell.Application).Namespace('shell:Downloads').Self.Path } catch {}
if (-not $dl) { $dl = Join-Path $env:USERPROFILE 'Downloads' }
$apk = '4f0e752481883a4d63ad4d3edfeec5ba3c9644b9747c2e44182861f6485cb625'
$lieux = @($dl, (Join-Path $env:USERPROFILE 'Downloads'), [Environment]::GetFolderPath('Desktop')) | Select-Object -Unique
$vus = @{}
function Chercher {
    foreach ($f in (Get-ChildItem -Path $lieux -File -ErrorAction SilentlyContinue | Where-Object { $_.Name -match '\.(zip|aab)$' -and $_.Length -gt 40MB -and $_.Length -lt 60MB })) {
        $k = $f.FullName + $f.Length; if ($vus[$k]) { continue }
        try { $h = (Get-FileHash -LiteralPath $f.FullName -Algorithm SHA256).Hash } catch { continue }
        if ($h -eq $somme -or $h -eq $apk) { return $f.FullName }
        $vus[$k] = $h
    }
}
$zip = Chercher
if (-not $zip) {
    Start-Process $lien
    for ($i = 0; $i -lt 600 -and -not $zip; $i++) {
        Start-Sleep -Seconds 3
        if ($i % 5 -eq 0) {
            $c = Get-ChildItem -Path $lieux -File -ErrorAction SilentlyContinue | Where-Object { $_.Name -match '\.(crdownload|part|partial)$' } | Sort-Object LastWriteTime -Descending | Select-Object -First 1
            if ($c) { [Console]::Error.WriteLine('  telechargement en cours : ' + [int]($c.Length / 1MB) + ' Mo sur 50') } else { [Console]::Error.WriteLine('  en attente du fichier (google-play-assistance)...') }
        }
        $zip = Chercher
    }
}
if (-not $zip) {
    Write-Output 'ECHEC : fichier non trouve dans Telechargements.'
    Get-ChildItem -Path $lieux -File -ErrorAction SilentlyContinue | Where-Object { $_.Name -match 'google-play' } | ForEach-Object { Write-Output ('  vu : ' + $_.Name + ' ' + $_.Length) }
    exit 1
}
if ($zip -like '*.aab') { Copy-Item -LiteralPath $zip -Destination $dest -Force } else {
Add-Type -AssemblyName System.IO.Compression.FileSystem
$z = [IO.Compression.ZipFile]::OpenRead($zip)
try {
    $e = @($z.Entries | Where-Object { $_.Name -like '*.aab' })
    if ($e.Count -ne 1) { Write-Output 'ECHEC : contenu inattendu.'; exit 1 }
    [IO.Compression.ZipFileExtensions]::ExtractToFile($e[0], $dest, $true)
} finally { $z.Dispose() }
}
[Console]::Error.WriteLine('  signature en cours, une a deux minutes...')
& (Join-Path $PSScriptRoot 'signer-aab.ps1') -Entree $dest -Sortie $final -Certificat (Join-Path $racine 'certificat-envoi-google-play.pem')
Remove-Item -LiteralPath $dest -Force
Write-Output ('OK : Aidorix-Assistance-Google-Play.aab, ' + (Get-Item -LiteralPath $final).Length + ' octets')
Start-Process explorer.exe ('/select,"' + $final + '"')
