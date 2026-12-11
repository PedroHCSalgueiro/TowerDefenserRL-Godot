extends SceneTree
## Vitrine dos heróis de uma região (sem interface): cada linha um herói, sobre uma casa da grade; colunas = as 8
## direções paradas e depois o ataque (olhando para o sul) quadro a quadro. Salva a captura e sai.
## Uso: $g --path . -s res://dev/vitrine_herois.gd -- --set=valcoroa --out=C:/caminho/vitrine.png

const ESCALA := 2
const PASSO := Vector2(56, 60)


func _initialize() -> void:
	var args := {}
	for a: String in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else ""
	var set_id := String(args.get("set", "valcoroa"))
	GameSets.select(set_id)
	var raiz := Node2D.new()
	raiz.scale = Vector2.ONE * ESCALA
	var fundo := ColorRect.new()
	fundo.color = Color("#2b3a2a")
	fundo.size = Vector2(4000, 4000)
	fundo.position = Vector2(-100, -100)
	raiz.add_child(fundo)
	var casas := Node2D.new()
	raiz.add_child(casas)
	var torres := TorresView.new()
	raiz.add_child(torres)
	torres.setup(raiz)
	root.add_child(raiz)
	var tipos: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/sets/%s/towers.json" % set_id))["types"]
	var y := 0
	var pontos: Array = []
	for tipo: String in tipos:
		var col := 0
		var f: Dictionary = torres._folha(tipo)
		if f.is_empty():
			continue
		var n_ataque: int = (f["quadros"] as SpriteFrames).get_frame_count("ataque_south")
		for i in InimigosView.DIRECOES.size() + n_ataque:
			var h: TorresView.Heroi = torres.novo_fantasma(tipo)
			h.position = Vector2(40, 60) + Vector2(col * PASSO.x, y * PASSO.y)
			pontos.append(h.position)
			if i < InimigosView.DIRECOES.size():
				torres._virar(h, InimigosView.DIRECOES[i])
				h.sprite.stop()
			else:
				h.sprite.play("ataque_south")
				h.sprite.stop()
				h.sprite.frame = i - InimigosView.DIRECOES.size()
			col += 1
		y += 1
	casas.draw.connect(func() -> void:
		for p: Vector2 in pontos:
			casas.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -12), p + Vector2(24, 0), p + Vector2(0, 12), p + Vector2(-24, 0)]), Color(1, 1, 1, 0.18)))
	root.size = Vector2i(ESCALA * (60 + 17 * int(PASSO.x)), ESCALA * (40 + y * int(PASSO.y)))
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	var out := String(args.get("out", "user://vitrine_herois.png"))
	root.get_texture().get_image().save_png(out)
	print("vitrine salva em ", out)
	quit()
