class_name GroundProjection
extends RefCounted
## Ponte entre a grade da simulação e a "vista" da câmera (substitui o `iso.ts` do Phaser). A casa (x, y) da
## simulação é o ponto (x, y) do chão, com o centro da casa em coordenadas inteiras e a casa ocupando ±0,5.
##
## A projeção é a 2:1 do Phaser, vista de um azimute de 45° e elevação de 30°: a casa vira o losango de 96×48 no
## zoom 1 (48×24 pixels da arte no pixel 2x, a casa do `TileMapLayer` do mundo 2D). A casa (0,0) fica no topo do
## losango do mapa, `x` cresce para baixo e à direita e `y` para baixo e à esquerda.
##
## A "vista" da `CameraModel` é esse plano em pixels: `view_px(x, y)`. O mundo 2D converte para o pixel da arte
## com `IlhaLayout.da_vista`.

## Elevação e azimute da vista, em graus. Os sprites dos heróis são renderizados no mesmo ângulo
## (`Arte/ferramentas/render_pixel.py`, ELEVATION).
const ELEVATION_DEG := 30.0
const AZIMUTH_DEG := 45.0
## Pixels da vista por casa (no chão). 48·√2 dá a casa de 96×48 no zoom 1.
const PX_PER_UNIT := 67.882251


static func elevation() -> float:
	return deg_to_rad(ELEVATION_DEG)


static func azimuth() -> float:
	return deg_to_rad(AZIMUTH_DEG)


## Ponto do chão (x, y; em casas) → ponto do plano da vista, em pixels (direita, baixo).
static func view_px(gx: float, gz: float) -> Vector2:
	var u := (gx * cos(azimuth()) - gz * sin(azimuth()))
	var v := (gx * sin(azimuth()) + gz * cos(azimuth())) * sin(elevation())
	return Vector2(u, v) * PX_PER_UNIT


## Plano da vista (pixels) → ponto do chão (x, y), inverso de `view_px`.
static func ground_from_view(px: Vector2) -> Vector2:
	var u := px.x / PX_PER_UNIT
	var v := px.y / (PX_PER_UNIT * sin(elevation()))
	# u = gx·cos(a) − gz·sin(a);  v = gx·sin(a) + gz·cos(a)  →  rotação inversa.
	return Vector2(u * cos(azimuth()) + v * sin(azimuth()), -u * sin(azimuth()) + v * cos(azimuth()))


## Retângulo do mapa na vista (pixels): a caixa dos quatro cantos do chão do mapa.
static func map_view_bounds(width: int, height: int) -> Rect2:
	return cells_view_bounds(Rect2i(0, 0, width, height))


## Retângulo de um bloco de casas na vista (pixels): a área aberta do mapa que cresce.
static func cells_view_bounds(cells: Rect2i) -> Rect2:
	var x0 := float(cells.position.x) - 0.5
	var y0 := float(cells.position.y) - 0.5
	var x1 := float(cells.end.x) - 0.5
	var y1 := float(cells.end.y) - 0.5
	var corners := [view_px(x0, y0), view_px(x1, y0), view_px(x1, y1), view_px(x0, y1)]
	var min_p: Vector2 = corners[0]
	var max_p: Vector2 = corners[0]
	for c: Vector2 in corners:
		min_p = Vector2(minf(min_p.x, c.x), minf(min_p.y, c.y))
		max_p = Vector2(maxf(max_p.x, c.x), maxf(max_p.y, c.y))
	return Rect2(min_p, max_p - min_p)
