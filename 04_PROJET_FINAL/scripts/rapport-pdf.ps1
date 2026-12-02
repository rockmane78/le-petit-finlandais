# Genere RAPPORT.pdf a partir de RAPPORT.md (schemas Mermaid compris).
# A lancer sous Windows (PowerShell), depuis n'importe quel dossier :
#   powershell -ExecutionPolicy Bypass -File 04_PROJET_FINAL\scripts\rapport-pdf.ps1
#
# Principe : le Markdown est insere dans scripts/rapport-modele.html, qui le met en
# forme (marked) et dessine les schemas (mermaid) ; Microsoft Edge, lance sans
# fenetre, imprime ensuite la page en PDF. Il faut un acces Internet (les deux
# bibliotheques sont chargees depuis le CDN jsDelivr).

$ErrorActionPreference = 'Stop'

$projet  = Split-Path -Parent $PSScriptRoot           # 04_PROJET_FINAL
$md      = Join-Path $projet 'RAPPORT.md'
$modele  = Join-Path $PSScriptRoot 'rapport-modele.html'
$html    = Join-Path $projet '.rapport-impression.html'  # fichier temporaire, a cote des captures
$pdf     = Join-Path $projet 'RAPPORT.pdf'

$edge = @(
    "${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe",
    "$env:ProgramFiles\Microsoft\Edge\Application\msedge.exe"
) | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $edge) { throw "Microsoft Edge introuvable." }

# Le Markdown est place dans une balise <script type="text/markdown"> :
# on neutralise une eventuelle balise fermante </script> dans le texte.
$texte = [IO.File]::ReadAllText($md, [Text.Encoding]::UTF8) -replace '</script', '<\/script'
$page  = [IO.File]::ReadAllText($modele, [Text.Encoding]::UTF8).Replace('%%RAPPORT_MD%%', $texte)
[IO.File]::WriteAllText($html, $page, (New-Object Text.UTF8Encoding $false))

Remove-Item $pdf -ErrorAction SilentlyContinue
$profil = Join-Path $env:TEMP ("rapport-pdf-edge-" + [guid]::NewGuid())
try {
    $uri = ([Uri]$html).AbsoluteUri
    # Edge ecrit "N bytes written to file" sur la sortie d'erreur : ce n'est pas une erreur
    $ErrorActionPreference = 'Continue'
    & $edge --headless=new --disable-gpu --no-first-run --user-data-dir="$profil" `
        --run-all-compositor-stages-before-draw --virtual-time-budget=20000 `
        --no-pdf-header-footer --print-to-pdf="$pdf" $uri 2>&1 | Out-Null
    $ErrorActionPreference = 'Stop'
    # Edge rend la main avant d'avoir fini d'ecrire : on attend le fichier
    for ($i = 0; $i -lt 60 -and -not (Test-Path $pdf); $i++) { Start-Sleep -Milliseconds 500 }
} finally {
    Remove-Item $html -ErrorAction SilentlyContinue
    Remove-Item $profil -Recurse -Force -ErrorAction SilentlyContinue
}

if (-not (Test-Path $pdf)) { throw "Le PDF n'a pas ete genere." }
Write-Output "PDF genere : $pdf ($([math]::Round((Get-Item $pdf).Length / 1KB)) Ko)"
