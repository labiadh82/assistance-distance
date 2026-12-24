# Usage : construire.ps1 <dossier de l'application> <dossier de sortie>
param([string]$App, [string]$Sortie)
$ErrorActionPreference = 'Stop'
$id = Get-Content "$PSScriptRoot/identite.json" -Raw -Encoding utf8 | ConvertFrom-Json
$makeappx = Get-ChildItem "${env:ProgramFiles(x86)}\Windows Kits\10\bin\10.*\x64\makeappx.exe" | Sort-Object { [version]$_.Directory.Parent.Name } | Select-Object -Last 1
New-Item -ItemType Directory -Force $Sortie | Out-Null
foreach ($p in $id.paquets) {
  $dossier = Join-Path $env:RUNNER_TEMP $p.fichier
  Copy-Item $App $dossier -Recurse
  Copy-Item "$PSScriptRoot/images" $dossier -Recurse
  Set-Content (Join-Path $dossier $p.marqueur) 'oui'
  $m = Get-Content "$PSScriptRoot/AppxManifest.xml" -Raw -Encoding utf8
  $valeurs = @{ NOM_PAQUET = $p.nom_paquet; EDITEUR = $id.editeur; VERSION = $id.version; NOM_AFFICHE = $p.nom_affiche; NOM_EDITEUR = $id.nom_editeur; DESCRIPTION = $p.description }
  foreach ($k in $valeurs.Keys) { $m = $m.Replace("@$k@", [Security.SecurityElement]::Escape($valeurs[$k])) }
  [IO.File]::WriteAllText((Join-Path $dossier 'AppxManifest.xml'), $m)
  & $makeappx.FullName pack /o /d $dossier /p (Join-Path $Sortie "$($p.fichier)-$($id.version).msix")
  if ($LASTEXITCODE) { throw "makeappx : $LASTEXITCODE" }
}
