class_name AjudasView
extends Node2D
## Ajudas de posicionamento no mundo 2D: só desenham, não implementam regras.
##
## - herói fantasma na casa sob o mouse enquanto um herói está na mão (verde se serve, vermelho se não) com o alcance;
## - alcance do herói selecionado e do herói sob o mouse (com as vizinhas afetadas contornadas);
## - setas das ligações que o herói na mão vai ter naquela casa e o contorno das casas vizinhas.
##
## O alcance é um círculo no chão (raio em casas), que na tela vira uma elipse 2:1.

## Pixels da arte por "pixel do Phaser" (os tamanhos de `render.json`).
const PX := TorresView.ARTE_POR_UNIDADE * RenderConfig.PX_TO_UNIT
## Meia largura e meia altura, em pixels da arte, de um círculo de raio 1 casa no chão.
const RAIO_X := 24.0 * 1.4142136
const RAIO_Y := 12.0 * 1.4142136
const PONTOS_ELIPSE := 48

var _towers: TowerData
var _torres: TorresView
var _cfg: Dictionary
var _fill: Color
var _line: Color
## [centro (casa), raio (casas)] dos alcances a desenhar
var _alcances: Array = []
## [casa, cor] dos contornos
var _contornos: Array = []
## [de (pixel da arte), para, cor]
var _setas_lista: Array = []
var _setas: Node2D
var _fantasma: Node2D
var _fantasma_tipo := ""
var _chave := ""
var _sel: Array = []
var _hover: Array = []
var _info: Array = []


func setup(towers: TowerData, torres: TorresView) -> void:
	_towers = towers
	_torres = torres
	_cfg = RenderConfig.data()
	var range_cfg: Dictionary = _cfg["towers"]["range"]
	_fill = RenderConfig.color(range_cfg["fillColor"], range_cfg["fillAlpha"])
	_line = RenderConfig.color(range_cfg["lineColor"], range_cfg["lineAlpha"])
	_setas = Node2D.new()
	_setas.name = "Setas"
	_setas.z_index = 120
	_setas.z_as_relative = false
	_setas.draw.connect(_desenhar_setas)
	add_child(_setas)


## Herói fantasma (tipo, casa, serve?); tipo "" ou casa null esconde.
func draw_ghost(tower_type: String, cell: Variant, valid: bool) -> void:
	var show := tower_type != "" and cell != null
	if tower_type != _fantasma_tipo:
		if _fantasma != null:
			_fantasma.queue_free()
			_fantasma = null
		_fantasma_tipo = tower_type
		if tower_type != "":
			_fantasma = _torres.novo_fantasma(tower_type)
	if _fantasma != null:
		_fantasma.visible = show
	_hover = []
	if show:
		var tint := RenderConfig.color(_cfg["hover"]["buildableColor" if valid else "blockedColor"])
		var c := Color.WHITE.lerp(tint, 0.45)
		c.a = float(_cfg["carry"]["alpha"])
		_fantasma.modulate = c
		_fantasma.position = IlhaLayout.para_tela(Vector2(cell)).round()
		_hover = [[Vector2(cell), _towers.get_type(tower_type).range]]
	_marcar()


## Alcance do herói selecionado (null esconde); com `state`, o alcance de agora (bônus do Atirador).
func show_range(tower: Tower, state: Object) -> void:
	_sel = []
	if tower != null:
		var type := _towers.get_type(tower.type)
		var r := ClassBonuses.tower_range(ClassData.game_data(), state, type, tower) if state != null else type.range
		_sel = [[Vector2(tower.x, tower.y), r]]
	_marcar()


## Alcance e vizinhas afetadas do herói sob o mouse (`hover_tower`, null esconde) e/ou a prévia das ligações do
## herói na mão (`links`, null esconde): setas + contorno das casas vizinhas.
func draw_info(hover_tower: Tower, neighbors: Array, links: TriggerLinks) -> void:
	_info = []
	_contornos.clear()
	_setas_lista.clear()
	if hover_tower != null:
		_info = [[Vector2(hover_tower.x, hover_tower.y), _towers.get_type(hover_tower.type).range]]
		var info_cfg: Dictionary = _cfg["hoverInfo"]
		var cor := RenderConfig.color(info_cfg["neighborColor"], info_cfg["neighborAlpha"])
		for n: Tower in neighbors:
			_contornos.append([Vector2i(n.x, n.y), cor])
	if links != null:
		var cfg: Dictionary = _cfg["linkPreview"]
		var cor_casa := RenderConfig.color(cfg["cellColor"], cfg["cellAlpha"])
		for cell in links.neighbor_cells:
			_contornos.append([Vector2i(cell.x, cell.y), cor_casa])
		var lift := Vector2(0, float(cfg["arrowLift"]) * PX * 2.0)
		for link in links.links:
			var cor := RenderConfig.color(cfg["colors"][link.kind], cfg["arrowAlpha"])
			_setas_lista.append([IlhaLayout.para_tela(Vector2(link.from.x, link.from.y)) - lift,
					IlhaLayout.para_tela(Vector2(link.to.x, link.to.y)) - lift, cor])
	_marcar()


## Redesenha só quando algo mudou.
func _marcar() -> void:
	var chave := var_to_str([_sel, _hover, _info, _contornos, _setas_lista])
	if chave == _chave:
		return
	_chave = chave
	_alcances = _sel + _hover + _info
	queue_redraw()
	_setas.queue_redraw()


func _draw() -> void:
	for a: Array in _alcances:
		var pts := elipse(IlhaLayout.para_tela(a[0]), float(a[1]))
		draw_colored_polygon(pts, _fill)
		pts.append(pts[0])
		draw_polyline(pts, _line, 1.0)
	for c: Array in _contornos:
		var pts := GradeView.losango(c[0], 0.9)
		pts.append(pts[0])
		draw_polyline(pts, c[1], 1.5)


## Pontos da elipse de um círculo de `raio` casas no chão, com centro no pixel `centro`.
static func elipse(centro: Vector2, raio: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in PONTOS_ELIPSE:
		var a := TAU * i / PONTOS_ELIPSE
		pts.append(centro + Vector2(cos(a) * RAIO_X, sin(a) * RAIO_Y) * raio)
	return pts


func _desenhar_setas() -> void:
	var cfg: Dictionary = _cfg["linkPreview"]
	var inset := float(cfg["arrowInset"]) * PX * 1.4
	var w := float(cfg["arrowLineWidth"]) * PX * 0.9
	var head_len := float(cfg["arrowHeadLength"]) * PX * 1.4
	var head_w := float(cfg["arrowHeadWidth"]) * PX * 1.4
	for s: Array in _setas_lista:
		var de: Vector2 = s[0]
		var para: Vector2 = s[1]
		var d := para - de
		if d.length() < 1.0:
			continue
		d = d.normalized()
		var a := de + d * inset
		var b := para - d * inset
		var lado := Vector2(-d.y, d.x)
		var pescoco := b - d * head_len
		_setas.draw_colored_polygon(PackedVector2Array([a - lado * w, a + lado * w, pescoco + lado * w, pescoco - lado * w]), s[2])
		_setas.draw_colored_polygon(PackedVector2Array([pescoco + lado * head_w, pescoco - lado * head_w, b]), s[2])
