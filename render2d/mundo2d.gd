class_name Mundo2D
extends Node2D
## O mundo 2D do jogo: a ilha da região, a grade (casa sob o mouse e selecionada), os inimigos, os heróis, as ajudas
## de posicionamento, o combate (núcleo, projéteis, invocações), os efeitos dos gatilhos e a câmera 2D. Só lê o estado e os eventos da simulação; quem liga tudo é a cena do jogo (`Game`).
##
## As regras da ilha vêm de `data/cenario2d/<conjunto>.json`; conjunto sem arte própria usa o Valcoroa.

const REGRAS_PADRAO := "res://data/cenario2d/valcoroa.json"
## Camada dos textos dos gatilhos: acima do mundo (canvas 0) e abaixo da interface do jogo (`Game.UI_LAYER`).
const TEXTO_LAYER := 1

var map: SimMap
var dados: ExpansionData
var regras: Dictionary
var ilha: IlhaView
var grade: GradeView
var inimigos: InimigosView
var torres: TorresView
var ajudas: AjudasView
var combate: CombateView
var gatilhos: GatilhosView
var camera: Camera2D
## Camada por cima de tudo (barras de vida, nuvens, feixes).
var fx: Node2D


func setup(p_map: SimMap) -> void:
	map = p_map
	dados = ExpansionData.game_data()
	regras = JSON.parse_string(FileAccess.get_file_as_string(_regras_do_conjunto()))
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	# fundo (o vazio em volta da ilha), atrás de todo o canvas
	var fundo_layer := CanvasLayer.new()
	fundo_layer.layer = -1
	var fundo := ColorRect.new()
	fundo.color = Color(regras["vazio"])
	fundo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fundo.set_anchors_preset(Control.PRESET_FULL_RECT)
	fundo_layer.add_child(fundo)
	add_child(fundo_layer)

	ilha = IlhaView.new()
	add_child(ilha)
	ilha.montar(map, dados, regras)
	grade = GradeView.new()
	grade.name = "Grade"
	grade.z_index = -1
	add_child(grade)
	grade.setup(map)
	fx = Node2D.new()
	fx.name = "Efeitos"
	fx.z_index = 100
	add_child(fx)
	inimigos = InimigosView.new()
	add_child(inimigos)
	inimigos.setup(ilha.mundo, fx, ilha.layout.nucleo)
	torres = TorresView.new()
	add_child(torres)
	torres.setup(ilha.mundo)
	ajudas = AjudasView.new()
	ajudas.name = "Ajudas"
	ajudas.z_index = -1
	add_child(ajudas)
	move_child(ajudas, grade.get_index() + 1)
	ajudas.setup(TowerData.game_data(), torres)
	combate = CombateView.new()
	combate.name = "Combate"
	combate.z_index = -1
	add_child(combate)
	move_child(combate, ajudas.get_index() + 1)
	combate.setup(map, ilha.altura_nucleo())
	gatilhos = GatilhosView.new()
	gatilhos.name = "Gatilhos"
	gatilhos.z_index = -1
	add_child(gatilhos)
	move_child(gatilhos, combate.get_index() + 1)
	gatilhos.setup(map, TowerData.game_data(), torres, ilha.altura_nucleo(), TEXTO_LAYER)
	camera = Camera2D.new()
	add_child(camera)
	camera.make_current()


func _regras_do_conjunto() -> String:
	var caminho := "res://data/cenario2d/%s.json" % DataLoader.set_id()
	return caminho if FileAccess.file_exists(caminho) else REGRAS_PADRAO


## Chame a cada quadro, antes de desenhar: refaz a ilha se um pedaço abriu. True no quadro em que mudou.
func refresh(delta: float) -> bool:
	if not grade.refresh(delta):
		return false
	ilha.montar(map, dados, regras)
	return true


func handle_events(state: RunState, events: Array) -> void:
	inimigos.handle_events(events)
	torres.handle_events(events)
	combate.handle_events(events)
	gatilhos.handle_events(state, events)


## `alpha`: fração do tick para interpolar; `delta`: segundos do quadro (0 com o jogo congelado).
func draw(state: RunState, alpha: float, delta: float) -> void:
	inimigos.draw(state, alpha, delta)
	torres.draw(state, delta * 1000.0)
	combate.draw(state, alpha, delta * 1000.0)
	gatilhos.draw(state, delta * 1000.0)
	ajudas.show_range(_torre_na_casa(state, grade.selected_cell), state)


func _torre_na_casa(state: RunState, cell: Variant) -> Tower:
	if cell == null:
		return null
	for t: Tower in state.towers:
		if t.x == cell.x and t.y == cell.y:
			return t
	return null


## Leva a vista da `CameraModel` (pixels da vista, casa de 96x48 no zoom 1) para a câmera 2D.
func apply_view(view: CameraModel.View) -> void:
	camera.position = IlhaLayout.da_vista(view.center)
	camera.zoom = Vector2.ONE * view.zoom * IlhaLayout.VISTA_POR_ARTE


## O que a câmera deve mostrar, em pixels da vista (`CameraModel`): a ilha inteira (com o castelo e as peças
## altas) e, se houver, as casas dos pedaços oferecidos (`extra`, `ExpansionData.Opening`).
func view_bounds(extra: Array = []) -> Rect2:
	var r := ilha.limites()
	for room: ExpansionData.Opening in extra:
		for cell: Vector2i in room.cells:
			r = r.merge(Rect2(IlhaLayout.para_tela(Vector2(cell)) - Vector2(24, 12), Vector2(48, 24)))
	var origem := IlhaLayout.para_tela(Vector2.ZERO)
	return Rect2((r.position - origem) * IlhaLayout.VISTA_POR_ARTE, r.size * IlhaLayout.VISTA_POR_ARTE)


func cell_at_screen(screen_pos: Vector2) -> Variant:
	return grade.cell_at_screen(screen_pos)


func screen_of_cell(cell: Vector2i) -> Vector2:
	return grade.screen_of_cell(cell)
