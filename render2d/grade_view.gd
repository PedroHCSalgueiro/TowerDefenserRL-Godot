class_name GradeView
extends Node2D
## A grade do jogo no mundo 2D: a casa sob o mouse (losango verde se dá para construir, vermelho se não) e a casa
## selecionada (contorno). Só lê o mapa; a casa sob um ponto da tela sai da transformação da câmera 2D.
##
## `refresh` avisa quando o mapa mudou (pedaço aberto), para quem desenha a ilha refazê-la. Na escolha da parede, os
## pedaços oferecidos aparecem como chão fantasma na cor da opção, pulsando, e o caminho novo em vermelho (`_fantasmas`,
## por cima das peças da moldura, que ficam no caminho dos pedaços novos).

var map: SimMap
var hovered_cell: Variant = null
var selected_cell: Variant = null
var _hover: Variant = null
var _hover_valid := false
var _drawn_revision := -1
var _hover_cfg: Dictionary
var _sel_cfg: Dictionary
var _exp_cfg: Dictionary
var _fantasmas: Node2D
var _ghost_key := ""
## [cor, opacidade base, casas (Array[Vector2i])] de cada grupo do chão fantasma
var _grupos: Array = []
var _elapsed := 0.0


func setup(p_map: SimMap) -> void:
	map = p_map
	_drawn_revision = map.revision
	_hover_cfg = RenderConfig.data()["hover"]
	_sel_cfg = RenderConfig.data()["selection"]
	_exp_cfg = RenderConfig.data()["expansion"]
	_fantasmas = Node2D.new()
	_fantasmas.name = "PedacosOferecidos"
	_fantasmas.z_as_relative = false
	_fantasmas.z_index = 90
	_fantasmas.draw.connect(_desenhar_fantasmas)
	add_child(_fantasmas)


## Casa (Vector2i) sob um ponto da tela, ou null fora do mapa.
func cell_at_screen(screen_pos: Vector2) -> Variant:
	var cell := IlhaLayout.casa_da_tela(get_canvas_transform().affine_inverse() * screen_pos)
	return cell if map.is_inside(cell) else null


## Ponto da tela no centro da casa.
func screen_of_cell(cell: Vector2i) -> Vector2:
	return get_canvas_transform() * IlhaLayout.para_tela(Vector2(cell))


## Atualiza a casa sob o mouse. `screen_pos` null = mouse fora do jogo (sobre a interface).
func update_hover(screen_pos: Variant) -> void:
	hovered_cell = cell_at_screen(screen_pos) if screen_pos != null else null


## Realça a casa: verde se dá para construir, vermelho se não.
func show_hover(cell: Variant, valid: bool) -> void:
	if cell == _hover and valid == _hover_valid:
		return
	_hover = cell
	_hover_valid = valid
	queue_redraw()


func select(cell: Variant) -> void:
	if cell == selected_cell:
		return
	selected_cell = cell
	queue_redraw()


## Pedaços oferecidos na escolha da parede (`ExpansionData.Opening`): chão fantasma na cor de cada opção; `hovered`
## (índice da opção sob o mouse, -1 = nenhuma) fica mais forte e as outras mais fracas. Lista vazia apaga.
func show_candidates(rooms: Array, hovered: int) -> void:
	var ids: Array = rooms.map(func(r: ExpansionData.Opening) -> String: return r.id)
	var key := "%s|%d" % [",".join(ids), hovered]
	if key == _ghost_key:
		return
	_ghost_key = key
	_grupos.clear()
	for i in rooms.size():
		var room: ExpansionData.Opening = rooms[i]
		var alpha := float(_exp_cfg["alpha"])
		if hovered == i:
			alpha = float(_exp_cfg["hoverAlpha"])
		elif hovered >= 0:
			alpha *= 0.4
		var chao: Array = room.cells.filter(func(c: Vector2i) -> bool: return not map.is_open(c))
		_grupos.append([ExpansionScreenUi.option_color(i), alpha, chao])
		_grupos.append([RenderConfig.color(_exp_cfg["entranceColor"]), minf(1.0, alpha + 0.25), room.path_cells])
	_fantasmas.queue_redraw()


## Chame a cada quadro: pulsa o chão fantasma; true no quadro em que o mapa mudou (pedaço aberto).
func refresh(delta: float) -> bool:
	_elapsed += delta
	if not _grupos.is_empty():
		_fantasmas.queue_redraw()
	if map.revision == _drawn_revision:
		return false
	_drawn_revision = map.revision
	return true


## Bloco de casas que a câmera deve mostrar: as abertas e, se houver, as `extra` (pedaços oferecidos).
func view_cells(extra: Array = []) -> Rect2i:
	var lo := Vector2i(map.width, map.height)
	var hi := Vector2i(-1, -1)
	for y in map.height:
		for x in map.width:
			if map.is_open(Vector2i(x, y)):
				lo = Vector2i(mini(lo.x, x), mini(lo.y, y))
				hi = Vector2i(maxi(hi.x, x), maxi(hi.y, y))
	for room: ExpansionData.Opening in extra:
		for cell in room.cells:
			lo = Vector2i(mini(lo.x, cell.x), mini(lo.y, cell.y))
			hi = Vector2i(maxi(hi.x, cell.x), maxi(hi.y, cell.y))
	return Rect2i(lo, hi - lo + Vector2i.ONE)


## Os 4 cantos do losango da casa, em pixels da arte (encolhido por `fator`).
static func losango(cell: Vector2i, fator: float = 1.0) -> PackedVector2Array:
	var c := IlhaLayout.para_tela(Vector2(cell))
	var w := 24.0 * fator
	var h := 12.0 * fator
	return PackedVector2Array([c + Vector2(0, -h), c + Vector2(w, 0), c + Vector2(0, h), c + Vector2(-w, 0)])


func _desenhar_fantasmas() -> void:
	var pulso := 0.75 + 0.25 * sin(_elapsed * TAU / float(_exp_cfg["pulseSeconds"]))
	for g: Array in _grupos:
		var cor: Color = g[0]
		cor.a = float(g[1]) * pulso
		for c: Vector2i in g[2]:
			_fantasmas.draw_colored_polygon(losango(c, 0.92), cor)


func _draw() -> void:
	if _hover != null:
		var cor := RenderConfig.color(_hover_cfg["buildableColor"] if _hover_valid else _hover_cfg["blockedColor"], _hover_cfg["alpha"])
		draw_colored_polygon(losango(_hover, 0.96), cor)
	if selected_cell != null:
		var pts := losango(selected_cell)
		pts.append(pts[0])
		draw_polyline(pts, RenderConfig.color(_sel_cfg["color"]), float(_sel_cfg["lineWidth"]) * 0.5)
