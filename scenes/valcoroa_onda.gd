extends Node2D
## Valcoroa em 2D com as ondas de verdade (passo 2 do plano dos inimigos): a simulação do jogo roda sozinha na
## ilha do Valcoroa, com alguns heróis no caminho, e os inimigos da Ninhada andam, piscam no dano, morrem
## e sugam a luz do núcleo. Ainda não é o jogo (sem loja, sem interface): é a vitrine do mundo 2D.
##
## O núcleo fica invulnerável (comando de debug) para a vitrine não acabar; recompensa e parede são
## escolhidas sozinhas (primeira opção) e a próxima onda é chamada quando a anterior acaba.
##
## Teclas: Espaço pausa; 1/2/3 velocidade; +/- zoom; setas ou WASD movem a câmera; R recomeça.
## Linha de comando (depois de `--`): --seed=texto, --zoom=2, --onda=N (começa na onda N),
## --tipo=boss (solta 8 inimigos desse tipo espalhados pelo caminho, para conferir a arte), --elite.

const REGRAS := "res://data/cenario2d/valcoroa.json"
## Heróis da vitrine e onde ficam (fração do caminho, da entrada ao núcleo): só na primeira metade, para
## alguns inimigos chegarem ao núcleo.
const HEROIS := [["aldric", 0.12], ["lyra", 0.2], ["tomas", 0.3], ["brom", 0.42]]
const OURO_INICIAL := 2000
## Espera (s) antes de chamar a próxima onda.
const PAUSA_ENTRE_ONDAS := 1.5
const PASSO_CAMERA := 96.0

var runner: SimulationRunner
var map: SimMap
var dados: ExpansionData
var regras: Dictionary
var vista: IlhaView
var camera: Camera2D
var inimigos: InimigosView
var torres: TorresView
var _fx: Node2D
var _hud: Label
var _seed := "vitrine"
var _zoom := 0.0
var _pular_ate := 0
var _tipo := ""
var _elite := false
var _espera := 0.0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seed="):
			_seed = a.trim_prefix("--seed=")
		elif a.begins_with("--zoom="):
			_zoom = float(a.trim_prefix("--zoom="))
		elif a.begins_with("--onda="):
			_pular_ate = int(a.trim_prefix("--onda="))
		elif a.begins_with("--tipo="):
			_tipo = a.trim_prefix("--tipo=")
		elif a == "--elite":
			_elite = true
	GameSets.select("valcoroa")
	regras = JSON.parse_string(FileAccess.get_file_as_string(REGRAS))
	RenderingServer.set_default_clear_color(Color(regras["vazio"]))
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	camera = Camera2D.new()
	add_child(camera)
	var hud := CanvasLayer.new()
	_hud = Label.new()
	_hud.position = Vector2(12, 8)
	_hud.add_theme_color_override("font_outline_color", Color(0.08, 0.05, 0.04))
	_hud.add_theme_constant_override("outline_size", 4)
	hud.add_child(_hud)
	add_child(hud)
	_comecar()


func _comecar() -> void:
	for n in [vista, _fx, inimigos, torres]:
		if n != null:
			n.free()
	dados = ExpansionData.game_data()
	map = dados.build_map()
	runner = SimulationRunner.new(Simulation.create(_seed, GameSystems.create(map)))
	vista = IlhaView.new()
	add_child(vista)
	move_child(vista, 0)
	vista.montar(map, dados, regras)
	_fx = Node2D.new()
	_fx.name = "Efeitos"
	_fx.z_index = 100
	add_child(_fx)
	inimigos = InimigosView.new()
	add_child(inimigos)
	inimigos.setup(vista.mundo, _fx, vista.layout.nucleo)
	torres = TorresView.new()
	add_child(torres)
	torres.setup(vista.mundo)
	var sim := runner.sim
	sim.enqueue({"type": "debugSetNexusInvulnerable", "value": true})
	sim.enqueue({"type": "debugAddGold", "amount": OURO_INICIAL})
	for c: Dictionary in _casas_dos_herois():
		sim.enqueue({"type": "placeTower", "towerType": c["tipo"], "x": c["casa"].x, "y": c["casa"].y})
	if _pular_ate > 1:
		sim.enqueue({"type": "debugSkipToWave", "wave": _pular_ate})
	if _tipo != "":
		sim.enqueue({"type": "debugSpawnEnemies", "count": 8, "enemyType": _tipo, "layout": "spread", "elite": _elite})
	_espera = PAUSA_ENTRE_ONDAS
	_enquadrar()


## Uma casa de construir ao lado do caminho para cada herói, na fração pedida do caminho.
func _casas_dos_herois() -> Array:
	var caminho: Array[Vector2i] = map.entrance_path(0)
	var usadas := {}
	var out := []
	for h: Array in HEROIS:
		var i := clampi(int(caminho.size() * float(h[1])), 0, caminho.size() - 1)
		for v: Vector2i in [Vector2i(0, 1), Vector2i(1, 0), Vector2i(0, -1), Vector2i(-1, 0), Vector2i(1, 1), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1)]:
			var c := caminho[i] + v
			if map.can_place_tower(c) and vista.layout.ilha.has(c) and not usadas.has(c):
				usadas[c] = true
				out.append({"tipo": h[0], "casa": c})
				break
	return out


## Câmera no meio do caminho aberto, no maior zoom inteiro em que ele cabe (ou `--zoom`).
func _enquadrar() -> void:
	var mn := Vector2(INF, INF)
	var mx := Vector2(-INF, -INF)
	for c: Vector2i in map.path_cells:
		var p := IlhaLayout.para_tela(Vector2(c))
		mn = mn.min(p)
		mx = mx.max(p)
	camera.position = ((mn + mx) * 0.5 - Vector2(0, 24)).round()
	var tela := get_viewport_rect().size
	var tam := (mx - mn) + Vector2(160, 200)
	var z := _zoom if _zoom > 0.0 else maxf(1.0, floorf(minf(tela.x / tam.x, tela.y / tam.y)))
	camera.zoom = Vector2(z, z)


func _process(delta: float) -> void:
	var events := runner.update(delta * 1000.0)
	var state: RunState = runner.sim.state
	for e: Dictionary in events:
		if e["type"] == "expansionOpened":
			vista.montar(map, dados, regras)
	_dirigir(state, delta)
	inimigos.handle_events(events)
	torres.handle_events(events)
	inimigos.draw(state, runner.alpha, 0.0 if runner.paused else delta)
	torres.draw(state)
	_hud.text = "Onda %d   %dx%s   inimigos: %d\nEspaço pausa · 1/2/3 velocidade · +/- zoom · setas movem · R recomeça" % [
		WaveState.next_wave_number(state) - 1, runner.clock.speed, "  (pausado)" if runner.paused else "",
		_contar_vivos(state)]


## Escolhe recompensa e parede sozinho e chama a próxima onda quando a anterior acaba.
func _dirigir(state: RunState, delta: float) -> void:
	var sim := runner.sim
	if state.rewards.screen_open():
		sim.enqueue({"type": "chooseReward", "index": 0})
		return
	if state.expansion.screen_open():
		sim.enqueue({"type": "chooseExpansion", "index": 0})
		return
	if state.status != "playing":
		_comecar()
		return
	if not state.waves.active.is_empty() or runner.paused:
		return
	_espera -= delta
	if _espera <= 0.0:
		_espera = PAUSA_ENTRE_ONDAS
		sim.enqueue({"type": "callWave"})


func _contar_vivos(state: RunState) -> int:
	var n := 0
	for e: Enemy in state.enemies.slots:
		if e.active:
			n += 1
	return n


func _unhandled_input(ev: InputEvent) -> void:
	if not (ev is InputEventKey and ev.pressed):
		return
	match (ev as InputEventKey).keycode:
		KEY_SPACE:
			runner.paused = not runner.paused
		KEY_1:
			runner.clock.set_speed(1)
		KEY_2:
			runner.clock.set_speed(2)
		KEY_3:
			runner.clock.set_speed(3)
		KEY_R:
			_comecar()
		KEY_EQUAL, KEY_KP_ADD:
			camera.zoom = (camera.zoom * 2.0).min(Vector2(8, 8))
		KEY_MINUS, KEY_KP_SUBTRACT:
			camera.zoom = (camera.zoom * 0.5).max(Vector2(0.5, 0.5))
		KEY_LEFT, KEY_A:
			camera.position.x -= PASSO_CAMERA / camera.zoom.x
		KEY_RIGHT, KEY_D:
			camera.position.x += PASSO_CAMERA / camera.zoom.x
		KEY_UP, KEY_W:
			camera.position.y -= PASSO_CAMERA / camera.zoom.y
		KEY_DOWN, KEY_S:
			camera.position.y += PASSO_CAMERA / camera.zoom.y
