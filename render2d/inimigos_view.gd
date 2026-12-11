class_name InimigosView
extends Node2D
## Inimigos no mundo 2D: lê `state.enemies` e os eventos da simulação, não implementa regras do jogo.
##
## Cada tipo da simulação usa a arte de um inimigo da Ninhada (só aparência; `inimigos2d.tipos` em
## `data/render.json`): andar em 8 direções, virado para onde anda, interpolado entre ticks. Efeitos comuns:
## - dano: pisca branco (a vida caiu desde o quadro anterior);
## - morte (`enemyKilled`): fica branco por alguns quadros e some na nuvem de ossos e brasas;
## - chegada no núcleo (`enemyReachedNexus`): suga a luz do cristal, vira um feixe azul que volta pelo
##   caminho e some. Só apresentação: o dano no núcleo é o da simulação.
## Todos usam um ShaderMaterial só (`inimigo.gdshader`), com o dado de cada um no self_modulate.

const SHADER := preload("res://render2d/inimigo.gdshader")
## Direções na ordem do ângulo na tela (0° = leste; o y da tela desce, então é sentido horário).
const DIRECOES := ["east", "south-east", "south", "south-west", "west", "north-west", "north", "north-east"]
## Atlas dos quadros: largura (cabe no limite de textura de qualquer placa e do navegador) e pixels vazios entre quadros.
const LARGURA_ATLAS := 2048
const FOLGA_ATLAS := 2

var _cfg: Dictionary
var _luz: Dictionary
var _mundo: Node2D
var _fx: Node2D
var _barras: Node2D
var _material: ShaderMaterial
var _nucleo := Vector2.ZERO
## tipo -> {"quadros": SpriteFrames, "pes": {direção: Vector2}, "altura": float}
var _tipos := {}
## id do inimigo -> Vivo
var _vivos := {}
var _mortos := {}
var _chegaram := {}
var _clipes := {}
var _brilho_tex: GradientTexture2D
var _rng := RandomNumberGenerator.new()


class Vivo:
	var no: AnimatedSprite2D
	var tipo: String
	var dir := ""
	var hp := 0.0
	var frac := 1.0
	var flash := 0.0
	var contorno := 0.0
	## último passo na tela (para o feixe voltar pelo caminho)
	var passo := Vector2.LEFT


## `mundo`: nó com Y-Sort onde os inimigos se ordenam com as peças; `fx`: camada por cima de tudo.
func setup(mundo: Node2D, fx: Node2D, nucleo: Vector2i) -> void:
	_cfg = RenderConfig.data()["inimigos2d"]
	_luz = _cfg["luz"]
	_mundo = mundo
	_fx = fx
	_nucleo = IlhaLayout.para_tela(Vector2(nucleo))
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_material.set_shader_parameter("cor_dano", Color(_cfg["corDano"]))
	_material.set_shader_parameter("cor_luz", Color(_luz["cor"]))
	_material.set_shader_parameter("contorno_elite", Color(_cfg["contornoElite"]))
	_material.set_shader_parameter("contorno_luz", Color(_luz["contorno"]))
	_barras = Node2D.new()
	_barras.name = "Barras"
	_barras.draw.connect(_desenhar_barras)
	_fx.add_child(_barras)
	_brilho_tex = _textura_brilho()


## Guarda quem morreu e quem chegou ao núcleo neste quadro (chamar antes de `draw`).
func handle_events(events: Array) -> void:
	for e: Dictionary in events:
		match e["type"]:
			"enemyKilled":
				_mortos[int(e["enemyId"])] = true
			"enemyReachedNexus":
				_chegaram[int(e["enemyId"])] = true


func draw(state: Object, alpha: float, delta: float) -> void:
	var vistos := {}
	var queda := float(_cfg["piscarQuedaPorSegundo"]) * delta
	var voo := float(_cfg["vooPx"])
	for enemy: Enemy in state.enemies.slots:
		if not enemy.active:
			continue
		vistos[enemy.id] = true
		var v: Vivo = _vivos.get(enemy.id)
		if v == null:
			v = _novo(enemy)
			if v == null:
				continue
			_vivos[enemy.id] = v
		var antes := IlhaLayout.para_tela(Vector2(enemy.prev_x, enemy.prev_y))
		var agora := IlhaLayout.para_tela(Vector2(enemy.x, enemy.y))
		var pos := antes.lerp(agora, alpha)
		if enemy.type_data != null and enemy.type_data.movement == "air":
			pos.y -= voo
		v.no.position = pos.round()
		if agora.distance_squared_to(antes) > 0.0001:
			v.passo = agora - antes
			_virar(v, InimigosView.direcao(v.passo))
		# atordoado não anda: a animação para junto
		v.no.speed_scale = 0.0 if enemy.stun_ticks > 0 else 1.0
		if enemy.hp < v.hp:
			v.flash = 1.0
		else:
			v.flash = maxf(0.0, v.flash - queda)
		v.hp = enemy.hp
		v.frac = clampf(enemy.hp / enemy.max_hp, 0.0, 1.0) if enemy.max_hp > 0.0 else 1.0
		v.contorno = 1.0 if enemy.elite else 0.0
		v.no.self_modulate = Color(minf(1.0, v.flash * 1.5), v.contorno, 0.0, 1.0)
	for id: int in _vivos.keys():
		if vistos.has(id):
			continue
		var v: Vivo = _vivos[id]
		_vivos.erase(id)
		if _mortos.has(id):
			_morrer(v)
		elif _chegaram.has(id):
			_chegar(v)
		else:
			v.no.queue_free()
	_mortos.clear()
	_chegaram.clear()
	_barras.queue_redraw()


## Some tudo (run nova).
func clear() -> void:
	for v: Vivo in _vivos.values():
		v.no.queue_free()
	_vivos.clear()


# ------------------------------------------------------------------ montagem
func _novo(enemy: Enemy) -> Vivo:
	var t := _tipo(enemy.type)
	if t.is_empty():
		return null
	var v := Vivo.new()
	v.tipo = enemy.type
	v.hp = enemy.hp
	v.no = AnimatedSprite2D.new()
	v.no.sprite_frames = t["quadros"]
	v.no.centered = false
	v.no.material = _material
	v.no.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_mundo.add_child(v.no)
	_virar(v, "south")
	# quadro inicial variado para a horda não andar em passo marcado
	v.no.frame = _rng.randi() % maxi(1, t["quadros"].get_frame_count("south"))
	v.no.play()
	return v


func _tipo(tipo: String) -> Dictionary:
	if _tipos.is_empty():
		_montar_atlas()
	if _tipos.has(tipo):
		return _tipos[tipo]
	push_error("InimigosView: tipo sem arte em inimigos2d.tipos: %s" % tipo)
	_tipos[tipo] = {}
	return {}


## Junta os quadros de todos os tipos numa textura só (atlas), cada um recortado na parte desenhada (com 1 pixel de
## folga para o contorno): com uma textura e um material para todos, a placa de vídeo desenha a horda de uma vez em
## vez de um boneco por chamada. A margem recortada fica na `AtlasTexture`, então o quadro tem o tamanho original.
func _montar_atlas() -> void:
	var quadros: Array = []  # [tipo, direção, Image, recorte (Rect2i)]
	for tipo: String in _cfg["tipos"]:
		var pasta: String = _cfg["tipos"][tipo]
		for d: String in DIRECOES:
			var i := 0
			while ResourceLoader.exists(pasta + d + "/frame_%03d.png" % i):
				var img := (load(pasta + d + "/frame_%03d.png" % i) as Texture2D).get_image()
				if img.is_compressed():
					img.decompress()
				img.convert(Image.FORMAT_RGBA8)
				var usado := img.get_used_rect()
				if usado.size == Vector2i.ZERO:
					usado = Rect2i(0, 0, 1, 1)
				quadros.append([tipo, d, img, usado.grow(1).intersection(Rect2i(Vector2i.ZERO, img.get_size()))])
				i += 1
			if i == 0:
				push_error("InimigosView: %s sem quadros em %s" % [tipo, pasta + d])
	# prateleiras: da maior altura para a menor, da esquerda para a direita
	var ordem := range(quadros.size())
	ordem.sort_custom(func(a: int, b: int) -> bool: return quadros[a][3].size.y > quadros[b][3].size.y)
	var pos := {}
	var x := FOLGA_ATLAS
	var y := FOLGA_ATLAS
	var linha := 0
	for k: int in ordem:
		var tam: Vector2i = quadros[k][3].size
		if x + tam.x + FOLGA_ATLAS > LARGURA_ATLAS:
			x = FOLGA_ATLAS
			y += linha + FOLGA_ATLAS
			linha = 0
		pos[k] = Vector2i(x, y)
		x += tam.x + FOLGA_ATLAS
		linha = maxi(linha, tam.y)
	var atlas := Image.create_empty(LARGURA_ATLAS, y + linha + FOLGA_ATLAS, false, Image.FORMAT_RGBA8)
	for k in quadros.size():
		atlas.blit_rect(quadros[k][2], quadros[k][3], pos[k])
	var tex := ImageTexture.create_from_image(atlas)
	# monta os SpriteFrames na ordem dos arquivos
	for k in quadros.size():
		var tipo: String = quadros[k][0]
		var d: String = quadros[k][1]
		var img: Image = quadros[k][2]
		var corte: Rect2i = quadros[k][3]
		if not _tipos.has(tipo):
			var novo := SpriteFrames.new()
			novo.remove_animation("default")
			_tipos[tipo] = {"quadros": novo, "pes": {}, "altura": 0.0}
		var t: Dictionary = _tipos[tipo]
		var f: SpriteFrames = t["quadros"]
		if not f.has_animation(d):
			f.add_animation(d)
			f.set_animation_loop(d, true)
			f.set_animation_speed(d, float(_cfg["fps"]))
			# pés: base do desenho do quadro 0, no meio
			var r := img.get_used_rect()
			t["pes"][d] = -Vector2(r.position.x + r.size.x / 2, r.end.y)
			t["altura"] = maxf(t["altura"], float(r.size.y))
		var a := AtlasTexture.new()
		a.atlas = tex
		a.region = Rect2(pos[k], corte.size)
		a.margin = Rect2(corte.position, img.get_size() - corte.size)
		f.add_frame(d, a)


func _virar(v: Vivo, d: String) -> void:
	if d == v.dir:
		return
	var t: Dictionary = _tipos[v.tipo]
	if not t["pes"].has(d):
		return
	v.dir = d
	var quadro := v.no.frame
	var progresso := v.no.frame_progress
	v.no.animation = d
	v.no.offset = t["pes"][d]
	v.no.set_frame_and_progress(quadro, progresso)


## Direção da arte (uma de `DIRECOES`) mais perto do vetor `tela` (pixels da tela).
static func direcao(tela: Vector2) -> String:
	return DIRECOES[posmod(int(roundf(tela.angle() / (PI / 4.0))), 8)]


func _desenhar_barras() -> void:
	var b: Dictionary = _cfg["barra"]
	var w := float(b["largura"])
	var h := float(b["altura"])
	var fundo := Color(b["fundo"])
	var cor := Color(b["cor"])
	for v: Vivo in _vivos.values():
		if v.frac >= 1.0:
			continue
		var topo := v.no.position + Vector2(-w * 0.5, -float(_tipos[v.tipo]["altura"]) - float(b["folga"]) - h)
		_barras.draw_rect(Rect2(topo.round(), Vector2(w, h)), fundo)
		_barras.draw_rect(Rect2(topo.round(), Vector2(roundf(w * v.frac), h)), cor)


# ------------------------------------------------------------------ morte
## O boneco fica branco por alguns quadros do efeito e some; a nuvem de ossos e brasas toca nos pés.
func _morrer(v: Vivo) -> void:
	v.no.pause()
	v.no.self_modulate = Color(1.0, v.contorno, 0.0, 1.0)
	var fx := _tocar("inimigo-morte", "whole", v.no.position)
	get_tree().create_timer(float(_cfg["morteQuadrosBranco"]) / float(fx["fps"])).timeout.connect(v.no.queue_free)


# ------------------------------------------------------------------ chegada no núcleo
## Pontinhos de luz saem da pedra do núcleo e entram no inimigo, que ganha contorno azul e vai clareando; no
## clarão ele some e sai um feixe de luz voando de volta pelo caminho, subindo e apagando.
func _chegar(v: Vivo) -> void:
	var s := v.no
	s.pause()
	var tempo := float(_luz["sugaTempo"])
	var viagem := float(_luz["sugaViagem"])
	var fonte := _nucleo + Vector2(0, -float(_luz["nucleoAlturaPx"]))
	var peito := s.position + Vector2(0, -float(_tipos[v.tipo]["altura"]) * 0.5)
	# brilho na pedra do núcleo enquanto a luz é puxada
	var luz := _brilho(Color(_luz["contorno"]), 0.45)
	luz.position = fonte
	luz.modulate.a = 0.0
	_fx.add_child(luz)
	var tl := luz.create_tween()
	tl.tween_property(luz, "modulate:a", 1.0, 0.15)
	tl.tween_interval(maxf(0.0, tempo - 0.3))
	tl.tween_property(luz, "modulate:a", 0.0, 0.3)
	tl.tween_callback(luz.queue_free)
	var intervalo := float(_luz["sugaIntervalo"])
	for i in int(tempo / intervalo):
		get_tree().create_timer(i * intervalo).timeout.connect(_ponto_de_luz.bind(fonte, peito, viagem))
	# o boneco enche de luz (b = 1) e some no clarão
	var tw := s.create_tween()
	tw.tween_method(func(u: float) -> void: s.self_modulate = Color(u, minf(1.0, u * 5.0), 1.0, 1.0), 0.0, 0.2, tempo * 0.4)
	tw.tween_method(func(u: float) -> void: s.self_modulate = Color(u, 1.0, 1.0, 1.0), 0.2, 1.0, tempo * 0.6 + viagem)
	tw.tween_callback(func() -> void: _tocar("inimigo-suga", "part-flash_burst", s.position))
	tw.tween_callback(_feixe.bind(peito, -v.passo))
	tw.tween_interval(0.05)
	tw.tween_callback(s.queue_free)


func _ponto_de_luz(de: Vector2, para: Vector2, viagem: float) -> void:
	var p := ColorRect.new()
	var t := 1.0 if _rng.randf() < 0.3 else 2.0
	p.size = Vector2(t, t)
	var cores: Array = _luz["pontos"]
	p.color = Color(cores[_rng.randi() % cores.size()])
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fx.add_child(p)
	var lado := (para - de).orthogonal().normalized()
	var onda := _mover_ponto.bind(p, de, para, lado, _rng.randf() * TAU, _rng.randf_range(2.0, 5.0))
	onda.call(0.0)
	var tw := p.create_tween()
	tw.tween_method(onda, 0.0, 1.0, viagem)
	tw.tween_callback(p.queue_free)


## Acelera rumo ao inimigo, ondulando de lado cada vez menos.
func _mover_ponto(u: float, p: ColorRect, de: Vector2, para: Vector2, lado: Vector2, fase: float, amp: float) -> void:
	p.position = (de.lerp(para, u * u) + lado * sin(u * TAU + fase) * amp * (1.0 - u)).round()


func _feixe(de: Vector2, volta: Vector2) -> void:
	var fx := _folha("inimigo-feixe-luz")
	var f := AnimatedSprite2D.new()
	f.sprite_frames = fx["quadros"]
	f.centered = false
	f.offset = -fx["pivo"]
	f.position = de
	f.play()
	f.add_child(_brilho(Color(_luz["contorno"]), 0.5))
	_fx.add_child(f)
	var dir := volta.normalized() if volta.length_squared() > 0.0 else Vector2.LEFT
	var ida := dir * float(_luz["feixeDistPx"]) + Vector2(0, -float(_luz["feixeSubidaPx"]))
	var tempo := float(_luz["feixeTempo"])
	f.rotation = ida.angle()
	var tw := f.create_tween()
	tw.tween_property(f, "position", de + ida, tempo).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(f, "modulate:a", 0.0, tempo * 0.5).set_delay(tempo * 0.5)
	tw.tween_callback(f.queue_free)


# ------------------------------------------------------------------ efeitos do PixelLab
## Toca um clipe de um pacote do PixelLab (`<pacote>.manifest.json` e `<pacote>-<clipe>.png`) nos pés (`onde`).
func _tocar(pacote: String, clipe: String, onde: Vector2) -> Dictionary:
	var fx := _clipe(pacote, clipe)
	var m := AnimatedSprite2D.new()
	m.sprite_frames = fx["quadros"]
	m.centered = false
	m.offset = fx["offset"]
	m.position = onde
	m.animation_finished.connect(m.queue_free)
	_mundo.add_child(m)
	m.play()
	return fx


func _clipe(pacote: String, nome: String) -> Dictionary:
	var chave := pacote + "/" + nome
	if _clipes.has(chave):
		return _clipes[chave]
	var pasta: String = _cfg["efeitos"]
	var man: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(pasta + pacote + ".manifest.json"))
	var clip: Dictionary = {}
	for c: Dictionary in man["clips"]:
		if c["name"] == nome:
			clip = c
	var folha: Texture2D = load(pasta + pacote + "-" + nome + ".png")
	var w := int(clip["frame"]["w"])
	var h := int(clip["frame"]["h"])
	var cols := int(clip["sheets"][0]["columns"])
	var f := SpriteFrames.new()
	f.set_animation_loop("default", false)
	f.set_animation_speed("default", float(man["fps"]))
	for i in int(clip["sheets"][0]["frames"]):
		var t := AtlasTexture.new()
		t.atlas = folha
		t.region = Rect2((i % cols) * w, (i / cols) * h, w, h)
		f.add_frame("default", t)
	var res := {"quadros": f, "fps": float(man["fps"]),
		"offset": Vector2(float(clip["offset"]["x"]), float(clip["offset"]["y"]))}
	_clipes[chave] = res
	return res


## Folha com JSON de quadros (formato do Aseprite exportado pelo PixelLab), repetindo.
func _folha(nome: String) -> Dictionary:
	if _clipes.has(nome):
		return _clipes[nome]
	var pasta: String = _cfg["efeitos"]
	var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(pasta + nome + ".json"))
	var folha: Texture2D = load(pasta + nome + ".png")
	var f := SpriteFrames.new()
	var quadros: Array = info["frames"]
	var base_ms := float(quadros[0]["duration"])
	f.set_animation_speed("default", 1000.0 / base_ms)
	f.set_animation_loop("default", true)
	for q: Dictionary in quadros:
		var a := AtlasTexture.new()
		a.atlas = folha
		var r: Dictionary = q["frame"]
		a.region = Rect2(r["x"], r["y"], r["w"], r["h"])
		f.add_frame("default", a, float(q["duration"]) / base_ms)
	var q0: Dictionary = quadros[0]
	var pivo := Vector2(float(q0["pivot"]["x"]) * float(q0["frame"]["w"]), float(q0["pivot"]["y"]) * float(q0["frame"]["h"]))
	_clipes[nome] = {"quadros": f, "pivo": pivo}
	return _clipes[nome]


func _brilho(cor: Color, escala: float) -> Sprite2D:
	var l := Sprite2D.new()
	l.texture = _brilho_tex
	l.modulate = cor
	l.scale = Vector2(escala, escala * 0.6)
	var m := CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	l.material = m
	return l


func _textura_brilho() -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0.9))
	g.set_color(1, Color(1, 1, 1, 0.0))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 64
	t.height = 64
	return t
