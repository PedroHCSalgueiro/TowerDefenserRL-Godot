extends "res://dev/prototipos/valcoroa/teste_ilha.gd"
## Piloto de animação e efeitos (PixelLab): Sir Aldric e Lyra atacam alvos provisórios que andam pelo caminho.
## Mostra a animação de ataque nas 8 direções, projétil, impacto com brilho, flash no alvo, números de dano
## (crítico maior) e tremida de tela no golpe do Aldric. Tudo aqui é apresentação de teste: nada da simulação
## do jogo é usado além do mapa, e os números não vêm de data/. O jogo não muda.
##
## Teclas extras: Espaço pausa os alvos; +/- zoom; setas movem a câmera.

const PX := "res://dev/prototipos/valcoroa/pixellab/"
const FX := "res://dev/prototipos/valcoroa/efeitos/"
## Direções na ordem do ângulo na tela (0° = leste, sentido horário porque o y da tela desce).
const DIRS_ANGULO := ["east", "south-east", "south", "south-west", "west", "north-west", "north", "north-east"]
## Valores só de teste (apresentação), não regras do jogo.
const HEROIS_COMBATE := [
	{"pasta": "aldric_v3_ataque", "fracao": 0.1, "intervalo": 1.3, "alcance": 170.0, "disparo": 5,
		"proj": "aldric-projetil-de-luz", "impacto": "aldric-impacto-de-luz", "vel": 300.0,
		"dano": [60, 110], "tremida": 3.0, "brilho": Color(1.0, 0.85, 0.3)},
	{"pasta": "lyra_v3_ataque", "fracao": 0.17, "intervalo": 0.55, "alcance": 200.0, "disparo": 5,
		"proj": "lyra-projetil-verde", "impacto": "lyra-impacto-verde", "vel": 420.0,
		"dano": [18, 34], "tremida": 0.0, "brilho": Color(0.45, 1.0, 0.4)},
]
const MAX_ALVOS := 30
const ALVO_VIDA := 400.0
const ALVO_VEL := 36.0
const CHANCE_CRITICO := 0.2

var _caminho_px: PackedVector2Array
var _comprimento := 0.0
var _alvos: Array = []
var _herois_c: Array = []
var _projeteis: Array = []
var _fx_cache := {}
var _camada_fx: Node2D
var _brilho_tex: GradientTexture2D
var _tremida := 0.0
var _gerar := 0.0
var _pausado := false
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_herois = false
	super._ready()
	_rng.seed = 7
	_camada_fx = Node2D.new()
	_camada_fx.z_index = 100
	add_child(_camada_fx)
	_brilho_tex = _textura_brilho()
	_montar_caminho()
	_montar_herois()
	# câmera em 2x no meio dos heróis
	if not _herois_c.is_empty():
		var m := Vector2.ZERO
		for e: Dictionary in _herois_c:
			m += e["no"].position
		camera.position = (m / _herois_c.size()).round()
		camera.zoom = Vector2(2, 2)


# ------------------------------------------------------------------ montagem
func _montar_caminho() -> void:
	var casas: Array[Vector2i] = map.entrance_path(0)
	_caminho_px = PackedVector2Array()
	for c in casas:
		_caminho_px.append(IlhaLayout.para_tela(Vector2(c)))
	_comprimento = 0.0
	for i in range(1, _caminho_px.size()):
		_comprimento += _caminho_px[i].distance_to(_caminho_px[i - 1])


func _ponto_no_caminho(d: float) -> Vector2:
	for i in range(1, _caminho_px.size()):
		var seg := _caminho_px[i].distance_to(_caminho_px[i - 1])
		if d <= seg:
			return _caminho_px[i - 1].lerp(_caminho_px[i], d / seg)
		d -= seg
	return _caminho_px[_caminho_px.size() - 1]


func _montar_herois() -> void:
	var casas: Array[Vector2i] = map.entrance_path(0)
	var usadas := {}
	for h: Dictionary in HEROIS_COMBATE:
		var i := int(casas.size() * float(h["fracao"]))
		var casa := Vector2i(-999, -999)
		for v: Vector2i in [Vector2i(0, 1), Vector2i(1, 0), Vector2i(0, -1), Vector2i(-1, 0), Vector2i(1, 1), Vector2i(-1, -1)]:
			var c := casas[i] + v
			if map.can_place_tower(c) and vista.layout.ilha.has(c) and not usadas.has(c):
				casa = c
				break
		if casa.x == -999:
			push_warning("sem casa livre perto do caminho para %s" % h["pasta"])
			continue
		usadas[casa] = true
		var s := AnimatedSprite2D.new()
		s.sprite_frames = _quadros_heroi(String(h["pasta"]))
		s.centered = false
		s.position = IlhaLayout.para_tela(Vector2(casa)).round()
		vista.mundo.add_child(s)
		var e := {"no": s, "cfg": h, "espera": _rng.randf() * float(h["intervalo"]), "alvo": null, "dir": "south-east", "atirou": true}
		s.frame_changed.connect(_ao_mudar_quadro.bind(e))
		_herois_c.append(e)
		_olhar(e, "south-east")
		s.stop()


func _quadros_heroi(pasta: String) -> SpriteFrames:
	var f := SpriteFrames.new()
	f.remove_animation("default")
	for d: String in DIRS_ANGULO:
		f.add_animation(d)
		f.set_animation_loop(d, false)
		var dir_res := PX + pasta + "/" + d + "/"
		var i := 0
		while ResourceLoader.exists(dir_res + "frame_%03d.png" % i):
			f.add_frame(d, load(dir_res + "frame_%03d.png" % i))
			i += 1
	return f


## Pés na casa: base do desenho do quadro 0 daquela direção.
func _olhar(e: Dictionary, d: String) -> void:
	var s: AnimatedSprite2D = e["no"]
	e["dir"] = d
	s.animation = d
	var tex: Texture2D = s.sprite_frames.get_frame_texture(d, 0)
	var r := tex.get_image().get_used_rect()
	s.offset = -Vector2(r.position.x + r.size.x / 2, r.end.y)


func _fx(nome: String) -> Dictionary:
	if _fx_cache.has(nome):
		return _fx_cache[nome]
	var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FX + nome + ".json"))
	var folha: Texture2D = load(FX + nome + ".png")
	var f := SpriteFrames.new()
	var quadros: Array = info["frames"]
	var base_ms := float(quadros[0]["duration"])
	f.set_animation_speed("default", 1000.0 / base_ms)
	# o JSON não diz se repete: projéteis repetem, impactos tocam uma vez
	f.set_animation_loop("default", nome.contains("projetil"))
	for q: Dictionary in quadros:
		var a := AtlasTexture.new()
		a.atlas = folha
		var r: Dictionary = q["frame"]
		a.region = Rect2(r["x"], r["y"], r["w"], r["h"])
		f.add_frame("default", a, float(q["duration"]) / base_ms)
	var q0: Dictionary = quadros[0]
	var pivo := Vector2(float(q0["pivot"]["x"]) * float(q0["frame"]["w"]), float(q0["pivot"]["y"]) * float(q0["frame"]["h"]))
	var res := {"quadros": f, "pivo": pivo}
	_fx_cache[nome] = res
	return res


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


# ------------------------------------------------------------------ laço
func _process(delta: float) -> void:
	if not _pausado:
		_gerar -= delta
		if _gerar <= 0.0 and _alvos.size() < MAX_ALVOS:
			_gerar = 0.6
			_novo_alvo()
		for a: Dictionary in _alvos.duplicate():
			a["d"] += ALVO_VEL * delta
			if a["d"] >= _comprimento:
				_remover_alvo(a)
				continue
			a["no"].position = _ponto_no_caminho(a["d"]).round()
	for a: Dictionary in _alvos:
		a["flash"] = maxf(0.0, a["flash"] - delta * 6.0)
		a["no"].queue_redraw()
	_herois_tick(delta)
	_projeteis_tick(delta)
	if _tremida > 0.0:
		_tremida = maxf(0.0, _tremida - delta * 18.0)
		camera.offset = Vector2(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1)).round() * _tremida
	else:
		camera.offset = Vector2.ZERO


func _herois_tick(delta: float) -> void:
	for e: Dictionary in _herois_c:
		var s: AnimatedSprite2D = e["no"]
		var cfg: Dictionary = e["cfg"]
		e["espera"] -= delta
		if e["espera"] > 0.0 or s.is_playing():
			continue
		var alvo = _mais_avancado_no_alcance(s.position, float(cfg["alcance"]))
		if alvo == null:
			continue
		e["alvo"] = alvo
		e["espera"] = float(cfg["intervalo"])
		e["atirou"] = false
		_olhar(e, _direcao(alvo["no"].position - s.position))
		var n := s.sprite_frames.get_frame_count(s.animation)
		# a animação inteira cabe no intervalo (no máximo 0,8 s)
		s.sprite_frames.set_animation_speed(s.animation, n / minf(float(cfg["intervalo"]) * 0.9, 0.8))
		s.frame = 0
		s.play()


func _ao_mudar_quadro(e: Dictionary) -> void:
	var s: AnimatedSprite2D = e["no"]
	if e["atirou"] or s.frame < int(e["cfg"]["disparo"]):
		return
	e["atirou"] = true
	var alvo = e["alvo"]
	if alvo == null or not _alvos.has(alvo):
		alvo = _mais_avancado_no_alcance(s.position, float(e["cfg"]["alcance"]) * 1.2)
	if alvo == null:
		return
	_disparar(e["cfg"], s.position + Vector2(0, -22), alvo)


func _direcao(v: Vector2) -> String:
	var k := posmod(int(roundf(v.angle() / (PI / 4.0))), 8)
	return DIRS_ANGULO[k]


func _mais_avancado_no_alcance(p: Vector2, alcance: float):
	var melhor = null
	for a: Dictionary in _alvos:
		if a["no"].position.distance_to(p) <= alcance and (melhor == null or a["d"] > melhor["d"]):
			melhor = a
	return melhor


# ------------------------------------------------------------------ projéteis e impacto
func _disparar(cfg: Dictionary, de: Vector2, alvo: Dictionary) -> void:
	var fx := _fx(String(cfg["proj"]))
	var s := AnimatedSprite2D.new()
	s.sprite_frames = fx["quadros"]
	s.centered = false
	s.offset = -fx["pivo"]
	s.position = de
	s.play()
	_camada_fx.add_child(s)
	var luz := _brilho(cfg["brilho"], 0.5)
	s.add_child(luz)
	_projeteis.append({"no": s, "alvo": alvo, "cfg": cfg, "ultimo": alvo["no"].position})


func _projeteis_tick(delta: float) -> void:
	for p: Dictionary in _projeteis.duplicate():
		var s: AnimatedSprite2D = p["no"]
		if _alvos.has(p["alvo"]):
			p["ultimo"] = p["alvo"]["no"].position + Vector2(0, -10)
		var para: Vector2 = p["ultimo"] - s.position
		var passo := float(p["cfg"]["vel"]) * delta
		s.rotation = para.angle()
		if para.length() <= passo:
			_projeteis.erase(p)
			s.queue_free()
			_impacto(p["cfg"], p["ultimo"], p["alvo"] if _alvos.has(p["alvo"]) else null)
		else:
			s.position += para.normalized() * passo


func _impacto(cfg: Dictionary, onde: Vector2, alvo) -> void:
	var fx := _fx(String(cfg["impacto"]))
	var s := AnimatedSprite2D.new()
	s.sprite_frames = fx["quadros"]
	s.centered = false
	s.offset = -fx["pivo"]
	s.position = onde.round()
	s.animation_finished.connect(s.queue_free)
	s.play()
	_camada_fx.add_child(s)
	# brilho que soma luz por baixo do impacto
	var luz := _brilho(cfg["brilho"], 1.1)
	luz.position = onde
	_camada_fx.add_child(luz)
	var tw := luz.create_tween()
	tw.tween_property(luz, "modulate:a", 0.0, 0.3)
	tw.tween_callback(luz.queue_free)
	_tremida = maxf(_tremida, float(cfg["tremida"]))
	if alvo == null:
		return
	var critico := _rng.randf() < CHANCE_CRITICO
	var dano := _rng.randi_range(int(cfg["dano"][0]), int(cfg["dano"][1])) * (2 if critico else 1)
	alvo["vida"] -= dano
	alvo["flash"] = 1.0
	_numero(onde + Vector2(0, -12), dano, critico)
	if critico:
		_tremida = maxf(_tremida, 2.0)
	if alvo["vida"] <= 0.0:
		_remover_alvo(alvo)


func _brilho(cor: Color, escala: float) -> Sprite2D:
	var l := Sprite2D.new()
	l.texture = _brilho_tex
	l.modulate = cor
	l.scale = Vector2(escala, escala * 0.6)
	var m := CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	l.material = m
	return l


func _numero(onde: Vector2, dano: int, critico: bool) -> void:
	var l := Label.new()
	l.text = str(dano) + ("!" if critico else "")
	l.add_theme_font_size_override("font_size", 22 if critico else 14)
	l.add_theme_color_override("font_color", Color(1.0, 0.75, 0.15) if critico else Color.WHITE)
	l.add_theme_color_override("font_outline_color", Color(0.1, 0.06, 0.04))
	l.add_theme_constant_override("outline_size", 4)
	l.position = onde + Vector2(_rng.randf_range(-6, 6), 0) - Vector2(12, 10)
	l.pivot_offset = Vector2(12, 10)
	l.z_index = 110
	_camada_fx.add_child(l)
	var tw := l.create_tween()
	if critico:
		l.scale = Vector2(1.8, 1.8)
		tw.tween_property(l, "scale", Vector2.ONE, 0.12)
	tw.tween_property(l, "position:y", l.position.y - 20, 0.7).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.parallel().tween_property(l, "modulate:a", 0.0, 0.35).set_delay(0.35)
	tw.tween_callback(l.queue_free)


# ------------------------------------------------------------------ alvos provisórios
func _novo_alvo() -> void:
	var n := Node2D.new()
	var a := {"no": n, "d": 0.0, "vida": ALVO_VIDA, "flash": 0.0}
	n.draw.connect(_desenhar_alvo.bind(a))
	n.position = _ponto_no_caminho(0.0)
	vista.mundo.add_child(n)
	_alvos.append(a)


func _desenhar_alvo(a: Dictionary) -> void:
	var n: Node2D = a["no"]
	var f: float = a["flash"]
	var corpo := Color(0.42, 0.16, 0.22).lerp(Color.WHITE, f)
	n.draw_set_transform(Vector2(0, -7), 0.0, Vector2(1.0, 0.8))
	n.draw_circle(Vector2.ZERO, 9.0, Color(0.08, 0.04, 0.06))
	n.draw_circle(Vector2.ZERO, 8.0, corpo)
	n.draw_set_transform(Vector2.ZERO)
	n.draw_rect(Rect2(-4, -10, 2, 2), Color(1, 0.9, 0.4))
	n.draw_rect(Rect2(2, -10, 2, 2), Color(1, 0.9, 0.4))
	# barra de vida
	var v := clampf(float(a["vida"]) / ALVO_VIDA, 0.0, 1.0)
	n.draw_rect(Rect2(-9, -21, 18, 3), Color(0.1, 0.05, 0.05))
	n.draw_rect(Rect2(-9, -21, 18 * v, 3), Color(0.85, 0.2, 0.2))


func _remover_alvo(a: Dictionary) -> void:
	_alvos.erase(a)
	a["no"].queue_free()


func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventKey and ev.pressed and (ev as InputEventKey).keycode == KEY_SPACE:
		_pausado = not _pausado
		return
	super._unhandled_input(ev)
