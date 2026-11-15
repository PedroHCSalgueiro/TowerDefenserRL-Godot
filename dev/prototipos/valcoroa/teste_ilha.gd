extends Node2D
## Teste da ilha 2D do Valcoroa (Passo 7 da docs/receita-de-cena.md): o mapa de verdade (`data/expansion.json`) com a
## base e os pedaços de `aberturas`, vestido por `IlhaView` com as regras de `data/cenario2d/valcoroa.json`, e alguns
## heróis parados para conferir a escala e a ordem de desenho. O jogo não muda.
##
## Teclas: N abre o próximo pedaço de `proximas`; +/- mudam o zoom; setas movem a câmera.
## Na linha de comando (depois de `--`): --camadas=saia,marco,atras,frente,entrada,detalhes (só essas aparecem),
## --sem-herois, --zoom=1.0, --abrir=0:direita:s,0:direita:u, --foco=x,y (casa relativa ao canto da base)

const REGRAS := "res://data/cenario2d/valcoroa.json"

@export var aberturas: PackedStringArray = ["0:direita:s", "0:direita:u"]
@export var proximas: PackedStringArray = ["0:cima:reto", "0:direita:degrau", "0:baixo:zigue", "0:direita:s~"]
## Heróis de referência: [pasta, casa x, casa y] relativas ao canto (0, 0) da base; só entram em casa de construir.
const HEROIS := [
	["sir-aldric", 1, 3], ["lyra", 3, 6], ["tomas", 5, 5], ["brom", 7, 4],
	["sir-aldric", 14, 4], ["lyra", 19, 6], ["tomas", 25, 3], ["brom", 29, 7],
]

var regras: Dictionary
var dados: ExpansionData
var map: SimMap
var vista: IlhaView
var camera: Camera2D
var _herois := true
var _foco := Vector2(INF, INF)
var _proxima := 0


func _ready() -> void:
	regras = JSON.parse_string(FileAccess.get_file_as_string(REGRAS))
	RenderingServer.set_default_clear_color(Color(regras["vazio"]))
	var zoom := 1.0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--abrir="):
			aberturas = a.trim_prefix("--abrir=").split(",", false)
		elif a == "--sem-herois":
			_herois = false
		elif a.begins_with("--foco="):
			var f := a.trim_prefix("--foco=").split(",")
			_foco = Vector2(float(f[0]), float(f[1]))
		elif a.begins_with("--zoom="):
			zoom = float(a.trim_prefix("--zoom="))
	dados = ExpansionData.game_data()
	map = dados.build_map()
	for id in aberturas:
		if not Expansion.apply(map, null, dados, id):
			push_warning("abertura impossível: %s" % id)
	vista = IlhaView.new()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--camadas="):
			vista.so_camadas = a.trim_prefix("--camadas=").split(",", false)
	add_child(vista)
	camera = Camera2D.new()
	camera.zoom = Vector2(zoom, zoom)
	add_child(camera)
	_montar()


func _montar() -> void:
	vista.montar(map, dados, regras)
	for n in vista.mundo.get_children():
		if n.name.begins_with("Heroi"):
			n.free()
	if _herois:
		_por_herois()
	# câmera no meio da ilha (sem contar a altura do castelo)
	var mn := Vector2(INF, INF)
	var mx := Vector2(-INF, -INF)
	for c: Vector2i in vista.layout.ilha:
		var p := IlhaLayout.para_tela(Vector2(c))
		mn = mn.min(p)
		mx = mx.max(p)
	camera.position = ((mn + mx) * 0.5 - Vector2(0, 60)).round()
	if _foco.x != INF:
		camera.position = IlhaLayout.para_tela(Vector2(vista.layout.origem) + _foco).round()


func _por_herois() -> void:
	var o := vista.layout.origem
	for i in HEROIS.size():
		var e: Array = HEROIS[i]
		var casa := o + Vector2i(int(e[1]), int(e[2]))
		if not map.can_place_tower(casa):
			continue
		var pasta := "res://assets/personagens/%s/pixel/" % e[0]
		var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(pasta + "meta.json"))
		var folha: Texture2D = load(pasta + "Idle.png")
		var cel := int(info["cell"])
		var quadros := SpriteFrames.new()
		quadros.set_animation_speed("default", 8)
		for f in int(info["cols"]):
			var a := AtlasTexture.new()
			a.atlas = folha
			a.region = Rect2(f * cel, cel, cel, cel)
			quadros.add_frame("default", a)
		var s := AnimatedSprite2D.new()
		s.name = "Heroi%d" % i
		s.sprite_frames = quadros
		s.autoplay = "default"
		s.centered = false
		s.offset = -Vector2(roundf(float(info["anchor"][0])), roundf(float(info["anchor"][1])))
		s.position = IlhaLayout.para_tela(Vector2(casa)).round()
		vista.mundo.add_child(s)


func _unhandled_input(ev: InputEvent) -> void:
	if not (ev is InputEventKey and ev.pressed):
		return
	match (ev as InputEventKey).keycode:
		KEY_N:
			while _proxima < proximas.size():
				var id := proximas[_proxima]
				_proxima += 1
				if Expansion.apply(map, null, dados, id):
					_montar()
					break
		KEY_EQUAL, KEY_KP_ADD:
			camera.zoom *= 2.0
		KEY_MINUS, KEY_KP_SUBTRACT:
			camera.zoom *= 0.5
		KEY_LEFT:
			camera.position.x -= 96
		KEY_RIGHT:
			camera.position.x += 96
		KEY_UP:
			camera.position.y -= 96
		KEY_DOWN:
			camera.position.y += 96
