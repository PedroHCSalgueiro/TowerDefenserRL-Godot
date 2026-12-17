extends SceneTree
## Bancada de desempenho do mundo 2D (com janela): o estresse da horda (1.000 inimigos e 30 heróis do
## "fullScenario" em ★2) no `Mundo2D` do jogo, sem vsync, e imprime FPS e o tempo de cada parte por quadro.
##   godot --path . -s dev/bench_horda.gd -- --set=valcoroa --inimigos=1000 --torres=30 --segundos=8

var _mundo: Mundo2D
var _runner: SimulationRunner
var _aquecer := 3.0
var _segundos := 8.0
var _tempo := 0.0
var _quadros := 0
## soma dos ms por quadro: simulação, desenho (GDScript dos views), CPU e GPU do render
var _soma := {"sim": 0.0, "desenho": 0.0, "render_cpu": 0.0, "render_gpu": 0.0, "quadro": 0.0, "  eventos": 0.0, "  inimigos": 0.0, "  torres": 0.0, "  combate": 0.0, "  gatilhos": 0.0}
var _pior := 0.0
## --captura=caminho.png: salva a tela no fim; --zoom=N: zoom da câmera (padrão: a ilha inteira)
var _captura := ""
var _zoom := 0.0


func _initialize() -> void:
	var set_name := "valcoroa"
	var inimigos := 1000
	var torres := 30
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--set="):
			set_name = arg.trim_prefix("--set=")
		elif arg.begins_with("--inimigos="):
			inimigos = int(arg.trim_prefix("--inimigos="))
		elif arg.begins_with("--torres="):
			torres = int(arg.trim_prefix("--torres="))
		elif arg.begins_with("--captura="):
			_captura = arg.trim_prefix("--captura=")
		elif arg.begins_with("--zoom="):
			_zoom = float(arg.trim_prefix("--zoom="))
		elif arg.begins_with("--segundos="):
			_segundos = float(arg.trim_prefix("--segundos="))
	GameSets.select(set_name)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	var expansion := ExpansionData.game_data()
	var map := expansion.build_map() if expansion.enabled else SimMap.load_map(DataLoader.load_json("map.json"))
	_runner = SimulationRunner.new(Simulation.create("bench", GameSystems.create(map)))
	_mundo = Mundo2D.new()
	root.add_child(_mundo)
	_mundo.setup(map)
	var limites := _mundo.ilha.limites()
	_mundo.camera.position = limites.get_center()
	var tela := root.get_visible_rect().size
	var z := minf(tela.x / limites.size.x, tela.y / limites.size.y)
	if _zoom > 0.0:
		z = _zoom
	_mundo.camera.zoom = Vector2(z, z)
	var cfg: Dictionary = DataLoader.load_json("debug.json")
	var sim := _runner.sim
	sim.enqueue({"type": "debugSetNexusInvulnerable", "value": true})
	if torres > 0:
		sim.enqueue({"type": "debugSpawnTowers", "count": torres, "towerTypes": cfg["fullScenario"]["towerTypes"],
				"layout": "clustered", "star": 2})
	sim.enqueue({"type": "debugSetStress", "stress": {"count": inimigos, "layout": "spread"}})
	print("Bancada: conjunto %s, %d inimigos, %d torres, janela %s" % [set_name, inimigos, torres, tela])


func _process(delta: float) -> bool:
	var t0 := Time.get_ticks_usec()
	var events := _runner.update(delta * 1000.0)
	var t1 := Time.get_ticks_usec()
	var state: RunState = _runner.sim.state
	_mundo.refresh(delta)
	_mundo.handle_events(state, events)
	var ta := Time.get_ticks_usec()
	_mundo.inimigos.draw(state, _runner.alpha, delta)
	var tb := Time.get_ticks_usec()
	_mundo.torres.draw(state, delta * 1000.0)
	var tc := Time.get_ticks_usec()
	_mundo.combate.draw(state, _runner.alpha, delta * 1000.0)
	var td := Time.get_ticks_usec()
	_mundo.gatilhos.draw(state, delta * 1000.0)
	var t2 := Time.get_ticks_usec()
	_tempo += delta
	if _tempo < _aquecer:
		return false
	_quadros += 1
	var vp := root.get_viewport_rid()
	_soma["sim"] += (t1 - t0) / 1000.0
	_soma["desenho"] += (t2 - t1) / 1000.0
	_soma["  eventos"] += (ta - t1) / 1000.0
	_soma["  inimigos"] += (tb - ta) / 1000.0
	_soma["  torres"] += (tc - tb) / 1000.0
	_soma["  combate"] += (td - tc) / 1000.0
	_soma["  gatilhos"] += (t2 - td) / 1000.0
	_soma["render_cpu"] += RenderingServer.viewport_get_measured_render_time_cpu(vp)
	_soma["render_gpu"] += RenderingServer.viewport_get_measured_render_time_gpu(vp)
	_soma["quadro"] += delta * 1000.0
	_pior = maxf(_pior, delta * 1000.0)
	if _tempo < _aquecer + _segundos:
		return false
	if _captura != "":
		root.get_texture().get_image().save_png(_captura)
	var vivos := 0
	for e: Enemy in state.enemies.slots:
		if e.active:
			vivos += 1
	print("Quadros: %d em %.1f s → %.1f FPS (pior quadro %.1f ms), inimigos vivos %d, nós na árvore %d" % [
			_quadros, _segundos, _quadros / _segundos, _pior, vivos, get_node_count()])
	for k: String in _soma:
		print("  %-11s %6.2f ms/quadro" % [k, _soma[k] / _quadros])
	print("  draw calls %d, itens de canvas %d, objetos %d" % [
			Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
			Performance.get_monitor(Performance.OBJECT_COUNT)])
	var classes := {}
	var pilha: Array[Node] = [root]
	while not pilha.is_empty():
		var n: Node = pilha.pop_back()
		var nome := n.get_class() + ("" if n.get_parent() == null else " em " + n.get_parent().name)
		classes[nome] = classes.get(nome, 0) + 1
		pilha.append_array(n.get_children())
	var top := classes.keys()
	top.sort_custom(func(a: String, b: String) -> bool: return classes[a] > classes[b])
	for k: String in top.slice(0, 8):
		print("  %5d %s" % [classes[k], k])
	return true
