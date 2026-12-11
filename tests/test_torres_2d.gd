extends GutTest
## Heróis no mundo 2D (`TorresView`): a arte do PixelLab de cada herói e a direção escolhida pelo alvo.


func test_direcao_na_tela() -> void:
	assert_eq(InimigosView.direcao(Vector2(1, 0)), "east")
	assert_eq(InimigosView.direcao(Vector2(0, 1)), "south", "o y da tela desce")
	assert_eq(InimigosView.direcao(Vector2(-1, -1)), "north-west")
	assert_eq(InimigosView.direcao(Vector2(-3, 0.2)), "west")


func test_todos_os_herois_tem_arte() -> void:
	var torres := TorresView.new()
	add_child_autofree(torres)
	for set_id: String in ["valcoroa", "costarubra", "forjaferro", "cripta", "panteao"]:
		GameSets.select(set_id)
		torres.setup(Node2D.new())
		torres._folhas.clear()
		var tipos: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/sets/%s/towers.json" % set_id))
		for tipo: String in tipos["types"]:
			var f: Dictionary = torres._folha(tipo)
			assert_false(f.is_empty(), "%s/%s tem arte" % [set_id, tipo])
			if f.is_empty():
				continue
			var q: SpriteFrames = f["quadros"]
			for d: String in InimigosView.DIRECOES:
				assert_gt(q.get_frame_count("ataque_" + d), 1, "%s ataca para %s" % [tipo, d])
			assert_between(float(f["altura"]), 30.0, 60.0, "%s: altura do desenho" % tipo)
	GameSets.select(GameSets.DEFAULT_ID)


func test_heroi_vira_para_o_alvo_ao_atirar() -> void:
	GameSets.select("valcoroa")
	var map := ExpansionData.game_data().build_map()
	var mundo := Node2D.new()
	add_child_autofree(mundo)
	var torres := TorresView.new()
	mundo.add_child(torres)
	torres.setup(mundo)
	var sim := Simulation.create("virar", GameSystems.create(map))
	var cell: Vector2i = WaveBot.bot_cells(map)[0]
	sim.enqueue({"type": "debugSetNexusInvulnerable", "value": true})
	sim.enqueue({"type": "placeTower", "towerType": "lyra", "x": cell.x, "y": cell.y})
	sim.enqueue({"type": "debugSetStress", "stress": {"count": 20, "layout": "spread"}})
	var virou := false
	var atacou := false
	for i in 300:
		sim.step()
		var events: Array = sim.drain_events()
		torres.handle_events(events)
		torres.draw(sim.state, 33.0)
		var h: TorresView.Heroi = torres._nos.values()[0] if not torres._nos.is_empty() else null
		if h != null and h.sprite.animation.begins_with("ataque"):
			atacou = true
			virou = virou or h.dir != "south"
	GameSets.select(GameSets.DEFAULT_ID)
	assert_true(atacou, "tocou o ataque")
	assert_true(virou, "virou para algum alvo fora da direção de repouso")
