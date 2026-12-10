extends "res://dev/prototipos/valcoroa/teste_combate.gd"
## Teste dos efeitos comuns a todos os inimigos, com o Chocalho no lugar dos alvos provisórios:
## 1. dano: piscar branco por shader;
## 2. morte: nuvem de ossos e brasas (efeito "inimigo-morte-ossos-brasas" do PixelLab, grátis);
## 3. chegada no núcleo: suga a luz do núcleo (fio feito aqui; clarão de "inimigo-suga-luz"), vira luz e foge
##    como feixe ("inimigo-feixe-luz").
## Só apresentação de teste: nada da simulação do jogo além do mapa. Os efeitos vêm de efeitos/ (folha "whole"
## do pacote do PixelLab, sem o boneco, posta nos pés pelo offset do manifest).

const INIMIGO := "inimigos/chocalho_v3"
const INIMIGO_FPS := 10.0
const PISCAR := preload("res://dev/prototipos/valcoroa/piscar.gdshader")
## Cores da luz do núcleo (o cristal é azul): boneco, contorno dele e brilho na pedra.
const COR_LUZ := Color("#d8f2ff")
const COR_CONTORNO := Color("#4aa8ff")
## Para a uma casa antes do fim do caminho, de frente para o núcleo.
const CHEGADA_FOLGA := 30.0
## Sugar: quanto tempo saem pontinhos (s), a cada quanto (s), quanto cada um leva até o inimigo (s),
## altura da pedra do cristal acima do pé dele (px) e cores dos pontinhos.
const SUGA_TEMPO := 1.0
const SUGA_INTERVALO := 0.02
const SUGA_VIAGEM := 0.3
const NUCLEO_LUZ_ALTURA := 50.0
const CORES_PONTO := ["#4aa8ff", "#bfe8ff", "#ffffff", "#2a7ae0"]
## Feixe: distância (px), duração (s) e quanto sobe enquanto foge.
const FEIXE_DIST := 320.0
const FEIXE_TEMPO := 1.3
const FEIXE_SUBIDA := 70.0

## Demonstração: "-- --demo=morte" tira os heróis e mata cada inimigo ao passar por DEMO_PONTO do caminho;
## "-- --demo=nucleo" tira os heróis e põe a câmera no núcleo.
const DEMO_PONTO := 0.12
## Nas demonstrações nasce um inimigo a cada DEMO_INTERVALO s (no teste normal, 0,6 s).
const DEMO_INTERVALO := 1.6

var _quadros_inimigo: SpriteFrames
var _demo := ""


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--demo="):
			_demo = a.trim_prefix("--demo=")
	_quadros_inimigo = _quadros_heroi(INIMIGO)
	for d: String in DIRS_ANGULO:
		_quadros_inimigo.set_animation_loop(d, true)
		_quadros_inimigo.set_animation_speed(d, INIMIGO_FPS)
	super._ready()
	if _demo == "morte":
		camera.position = _ponto_no_caminho(_comprimento * DEMO_PONTO).round()
		camera.zoom = Vector2(3, 3)
	elif _demo == "nucleo":
		camera.position = _ponto_no_caminho(_comprimento - CHEGADA_FOLGA).round() + Vector2(0, -30)
		camera.zoom = Vector2(2, 2)


func _montar_herois() -> void:
	if _demo == "":
		super._montar_herois()


func _novo_alvo() -> void:
	var s := AnimatedSprite2D.new()
	s.sprite_frames = _quadros_inimigo
	s.centered = false
	var m := ShaderMaterial.new()
	m.shader = PISCAR
	s.material = m
	# na demonstração do núcleo eles já nascem perto do fim, para não esperar quase 1 minuto
	var d0 := _comprimento - 160.0 if _demo == "nucleo" else 0.0
	var a := {"no": s, "d": d0, "vida": ALVO_VIDA, "flash": 0.0, "dir": ""}
	s.position = _ponto_no_caminho(d0)
	var barra := Node2D.new()
	barra.draw.connect(_desenhar_barra.bind(a, barra))
	s.add_child(barra)
	a["barra"] = barra
	vista.mundo.add_child(s)
	_alvos.append(a)
	s.play()


func _process(delta: float) -> void:
	super._process(delta)
	if _demo != "" and is_equal_approx(_gerar, 0.6):
		_gerar = DEMO_INTERVALO
	if _demo == "morte":
		for a: Dictionary in _alvos.duplicate():
			if a["d"] >= _comprimento * DEMO_PONTO:
				a["vida"] = 0.0
				_remover_alvo(a)
	for a: Dictionary in _alvos.duplicate():
		if a["d"] >= _comprimento - CHEGADA_FOLGA:
			_remover_alvo(a)
	for a: Dictionary in _alvos:
		var s: AnimatedSprite2D = a["no"]
		var d := _direcao(_ponto_no_caminho(a["d"] + 6.0) - _ponto_no_caminho(a["d"]))
		if d != a["dir"]:
			a["dir"] = d
			var f := s.frame
			s.animation = d
			var tex: Texture2D = _quadros_inimigo.get_frame_texture(d, 0)
			var r := tex.get_image().get_used_rect()
			s.offset = -Vector2(r.position.x + r.size.x / 2, r.end.y)
			s.frame = f
			s.play()
		# branco cheio no golpe e some rápido (o pai desconta 6 por segundo)
		(s.material as ShaderMaterial).set_shader_parameter("flash", minf(1.0, a["flash"] * 1.5))
		(a["barra"] as Node2D).queue_redraw()


## Morte (vida 0): o boneco fica branco por 2 quadros do efeito e some; a nuvem de ossos e brasas toca nos pés.
## Chegada no núcleo (vida > 0): ver _chegar.
func _remover_alvo(a: Dictionary) -> void:
	_alvos.erase(a)
	var s: AnimatedSprite2D = a["no"]
	(a["barra"] as Node2D).visible = false
	s.pause()
	if float(a["vida"]) > 0.0:
		_chegar(s)
		return
	(s.material as ShaderMaterial).set_shader_parameter("flash", 1.0)
	var fx := _tocar("inimigo-morte", "whole", s.position)
	get_tree().create_timer(2.0 / float(fx["fps"])).timeout.connect(s.queue_free)


## Chegada: pontinhos de luz saem da pedra do núcleo e entram no inimigo, que ganha contorno azul e vai clareando; no clarão
## ele some e sai um feixe de luz voando de volta pelo caminho, subindo e apagando.
## O fio é feito aqui (e não no PixelLab) para ligar o núcleo ao inimigo em qualquer distância e direção.
func _chegar(s: AnimatedSprite2D) -> void:
	var fonte := IlhaLayout.para_tela(Vector2(vista.layout.nucleo)) + Vector2(0, -NUCLEO_LUZ_ALTURA)
	var peito := s.position + Vector2(0, -22)
	var m := s.material as ShaderMaterial
	m.set_shader_parameter("cor", COR_LUZ)
	m.set_shader_parameter("cor_contorno", COR_CONTORNO)
	# brilho na pedra do núcleo enquanto a luz é puxada
	var luz := _brilho(COR_CONTORNO, 0.45)
	luz.position = fonte
	luz.modulate.a = 0.0
	_camada_fx.add_child(luz)
	var tl := luz.create_tween()
	tl.tween_property(luz, "modulate:a", 1.0, 0.15)
	tl.tween_interval(SUGA_TEMPO - 0.3)
	tl.tween_property(luz, "modulate:a", 0.0, 0.3)
	tl.tween_callback(luz.queue_free)
	# pontinhos indo da pedra até o peito
	var n := int(SUGA_TEMPO / SUGA_INTERVALO)
	for i in n:
		get_tree().create_timer(i * SUGA_INTERVALO).timeout.connect(_ponto_de_luz.bind(fonte, peito))
	# o boneco enche de luz e some no clarão
	var tc := s.create_tween()
	tc.tween_method(func(v: float) -> void: m.set_shader_parameter("contorno", v), 0.0, 1.0, 0.2)
	var tw := s.create_tween()
	tw.tween_method(func(v: float) -> void: m.set_shader_parameter("flash", v), 0.0, 0.2, SUGA_TEMPO * 0.4)
	tw.tween_method(func(v: float) -> void: m.set_shader_parameter("flash", v), 0.2, 1.0, SUGA_TEMPO * 0.6 + SUGA_VIAGEM)
	tw.tween_callback(_tocar.bind("inimigo-suga", "part-flash_burst", s.position))
	tw.tween_callback(_feixe.bind(peito))
	tw.tween_interval(0.05)
	tw.tween_callback(s.queue_free)


func _ponto_de_luz(de: Vector2, para: Vector2) -> void:
	var p := ColorRect.new()
	var t := 1.0 if _rng.randf() < 0.3 else 2.0
	p.size = Vector2(t, t)
	p.color = Color(CORES_PONTO[_rng.randi() % CORES_PONTO.size()])
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_camada_fx.add_child(p)
	var lado := (para - de).orthogonal().normalized()
	var onda := _mover_ponto.bind(p, de, para, lado, _rng.randf() * TAU, _rng.randf_range(2.0, 5.0))
	onda.call(0.0)
	var tw := p.create_tween()
	tw.tween_method(onda, 0.0, 1.0, SUGA_VIAGEM)
	tw.tween_callback(p.queue_free)


## Acelera rumo ao inimigo, ondulando de lado cada vez menos.
func _mover_ponto(u: float, p: ColorRect, de: Vector2, para: Vector2, lado: Vector2, fase: float, amp: float) -> void:
	p.position = (de.lerp(para, u * u) + lado * sin(u * TAU + fase) * amp * (1.0 - u)).round()


func _feixe(de: Vector2) -> void:
	var fx := _fx("inimigo-feixe-luz")
	(fx["quadros"] as SpriteFrames).set_animation_loop("default", true)
	var f := AnimatedSprite2D.new()
	f.sprite_frames = fx["quadros"]
	f.centered = false
	f.offset = -fx["pivo"]
	f.position = de
	f.play()
	f.add_child(_brilho(COR_CONTORNO, 0.5))
	_camada_fx.add_child(f)
	var ida := (_ponto_no_caminho(0.0) - de).normalized() * FEIXE_DIST + Vector2(0, -FEIXE_SUBIDA)
	f.rotation = ida.angle()
	var tw := f.create_tween()
	tw.tween_property(f, "position", de + ida, FEIXE_TEMPO).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(f, "modulate:a", 0.0, FEIXE_TEMPO * 0.5).set_delay(FEIXE_TEMPO * 0.5)
	tw.tween_callback(f.queue_free)


var _clipes := {}


## Toca um clipe de um pacote do PixelLab (manifest.json do --game-pack) nos pés (onde) e devolve os dados dele.
## Arquivos em efeitos/: <pacote>.manifest.json e <pacote>-<clipe>.png.
func _tocar(pacote: String, clipe: String, onde: Vector2) -> Dictionary:
	var fx := _clipe(pacote, clipe)
	var m := AnimatedSprite2D.new()
	m.sprite_frames = fx["quadros"]
	m.centered = false
	m.offset = fx["offset"]
	m.position = onde
	m.animation_finished.connect(m.queue_free)
	vista.mundo.add_child(m)
	m.play()
	return fx


func _clipe(pacote: String, nome: String) -> Dictionary:
	var chave := pacote + "/" + nome
	if _clipes.has(chave):
		return _clipes[chave]
	var man: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FX + pacote + ".manifest.json"))
	var clip: Dictionary = {}
	for c: Dictionary in man["clips"]:
		if c["name"] == nome:
			clip = c
	var folha: Texture2D = load(FX + pacote + "-" + nome + ".png")
	var w := int(clip["frame"]["w"])
	var h := int(clip["frame"]["h"])
	var cols := int(clip["sheets"][0]["columns"])
	var f := SpriteFrames.new()
	f.set_animation_loop("default", false)
	f.set_animation_speed("default", float(man["fps"]))
	# a folha pode ter menos quadros que o clipe (último vazio cortado)
	for i in int(clip["sheets"][0]["frames"]):
		var t := AtlasTexture.new()
		t.atlas = folha
		t.region = Rect2((i % cols) * w, (i / cols) * h, w, h)
		f.add_frame("default", t)
	var res := {"quadros": f, "fps": float(man["fps"]),
		"offset": Vector2(float(clip["offset"]["x"]), float(clip["offset"]["y"]))}
	_clipes[chave] = res
	return res


func _desenhar_barra(a: Dictionary, n: Node2D) -> void:
	var v := clampf(float(a["vida"]) / ALVO_VIDA, 0.0, 1.0)
	if v >= 1.0:
		return
	n.draw_rect(Rect2(-9, -38, 18, 3), Color(0.1, 0.05, 0.05))
	n.draw_rect(Rect2(-9, -38, 18 * v, 3), Color(0.85, 0.2, 0.2))
