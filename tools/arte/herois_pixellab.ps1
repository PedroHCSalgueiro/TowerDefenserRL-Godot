# Copia a arte dos heróis do PixelLab para o jogo (assets/herois/<id>/).
#
# Para cada herói de data/sets/<região>/towers.json, pega em Arte\pixellab\<região>\personagens a pasta <id>_vN
# mais nova (sem "antigo") que tenha um ataque em 8 direções, e copia:
#   Idle/rotations/<dir>.png                    -> assets/herois/<id>/parado/<dir>.png
#   Idle/animations/<ataque>/<dir>/frame_*.png  -> assets/herois/<id>/ataque/<dir>/frame_*.png
# O ataque é a animação "ataque*" com as 8 direções; se houver mais de uma, a mais nova.
# Para forçar uma escolha, use $Fixos (ex.: @{ tritao = 'tritao_v3/ataque' }).
# Rode de novo quando refizer um herói; depois importe: $g --headless --path . --import
param(
    [string]$Arte = 'E:\Programacao\Jogos\TD RogueLite\Arte\pixellab',
    [string[]]$Regioes = @('valcoroa', 'costarubra', 'forjaferro', 'cripta', 'panteao')
)
$ErrorActionPreference = 'Stop'
$raiz = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$destino = Join-Path $raiz 'assets\herois'
$direcoes = 'east', 'south-east', 'south', 'south-west', 'west', 'north-west', 'north', 'north-east'
$Fixos = @{}

function Ataque-Completo($pasta) {
    $anims = Get-ChildItem (Join-Path $pasta 'Idle\animations') -Directory -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -like 'ataque*' } |
        Where-Object { $a = $_.FullName; @($direcoes | Where-Object { (Get-ChildItem (Join-Path $a $_) -Filter 'frame_*.png' -ErrorAction SilentlyContinue).Count -gt 0 }).Count -eq 8 } |
        Sort-Object LastWriteTime -Descending
    if ($anims) { return $anims[0] }
    return $null
}

foreach ($r in $Regioes) {
    $torres = Get-Content (Join-Path $raiz "data\sets\$r\towers.json") -Raw | ConvertFrom-Json
    $ids = if ($torres.types) { $torres.types.PSObject.Properties.Name } else { $torres.PSObject.Properties.Name }
    foreach ($id in $ids) {
        $pasta = $null; $ataque = $null
        if ($Fixos.ContainsKey($id)) {
            $p, $a = $Fixos[$id].Split('/')
            $pasta = Get-Item (Join-Path $Arte "$r\personagens\$p")
            $ataque = Get-Item (Join-Path $pasta.FullName "Idle\animations\$a")
        } else {
            $candidatas = Get-ChildItem (Join-Path $Arte "$r\personagens") -Directory |
                Where-Object { $_.Name -match "^$id`_v\d+[a-z]?$" } | Sort-Object LastWriteTime -Descending
            foreach ($c in $candidatas) {
                $ataque = Ataque-Completo $c.FullName
                if ($ataque) { $pasta = $c; break }
            }
        }
        if (-not $pasta) { Write-Warning "$r/$id sem pasta com ataque em 8 direções"; continue }
        $saida = Join-Path $destino $id
        if (Test-Path $saida) { Remove-Item $saida -Recurse -Force }
        New-Item -ItemType Directory -Force (Join-Path $saida 'parado') | Out-Null
        $quadros = 0
        foreach ($d in $direcoes) {
            Copy-Item (Join-Path $pasta.FullName "Idle\rotations\$d.png") (Join-Path $saida "parado\$d.png")
            $dest = Join-Path $saida "ataque\$d"
            New-Item -ItemType Directory -Force $dest | Out-Null
            $fs = Get-ChildItem (Join-Path $ataque.FullName $d) -Filter 'frame_*.png' | Sort-Object Name
            $fs | Copy-Item -Destination $dest
            $quadros = $fs.Count
        }
        "{0,-10} {1,-8} <- {2}/{3} ({4} quadros)" -f $r, $id, $pasta.Name, $ataque.Name, $quadros
    }
}
