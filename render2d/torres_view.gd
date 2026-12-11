class_name TorresView
extends Node2D
## Heróis (torres) no mundo 2D: lê `state.towers` e o evento `towerFired`; não implementa regras do jogo.
##
## Usa a arte do PixelLab em `heroSprites.folder` + `<tipo>/` (copiada por `tools/arte/herois_pixellab.ps1`):
## `parado/<direção>.png` e `ataque/<direção>/frame_XXX.png`, nas 8 direções de `InimigosView.DIRECOES`. Em repouso,
## olha para `restDirection`; a cada tiro vira para o alvo e toca o ataque inteiro dentro do intervalo entre os tiros.
## Com `beamColor` em `towers.models.<tipo>` (o Sir Aldric), no quadro do disparo sai um raio de luz até o alvo.
## Herói sem arte vira um bloco na cor da classe. Acima de cada um, as estrelas.

## Pixels da arte por unidade (uma casa no chão).
const ARTE_POR_UNIDADE := GroundProjection.PX_PER_UNIT / IlhaLayout.VISTA_POR_ARTE
## Bloco do herói sem arte, em pixels da arte: meia largura e altura.
const BLOCO_MEIO := 9.0
const BLOCO_ALTURA := 26.0
## Pixels da arte por "pixel do Phaser" (os tamanhos de `render.json`).
const PX_PHASER := ARTE_POR_UNIDADE * RenderConfig.PX_TO_UNIT
## Duração do brilho do gatilho e do pulso da fusão.
const FLASH_MS := 280.0
## Duração do raio de luz do Sir Aldric.
const RAIO_MS := 220.0

var _mundo: Node2D
var _data: TowerData
var _models: Dictionary
var _hero_cfg: Dictionary
var _cfg: Dictionary
## tipo -> {"quadros": SpriteFrames, "pes": {direção: Vector2}, "altura": float} ({} se não houver arte)
var _folhas := {}
## id da torre -> Heroi
var _nos := {}
var _estrela: ImageTexture
## textura do quadro -> Image (para saber se o pixel sob o mouse é do herói)
var _imagens := {}
## Raios de luz vivos: [de (pixel), para (pixel), cor, ms que faltam]
var _raios: Array = []
var _raios_no: Node2D


class Heroi:
	extends Node2D
	## AnimatedSprite2D do herói ou null (bloco)
	var sprite: AnimatedSprite2D
	var cor := Color.WHITE
	var estrelas: Node2D
	var estrela_n := 0
	## Corpo (sprite ou bloco), que brilha, pulsa e treme sem mexer nas estrelas.
	var corpo: Node2D
	## Brilho do gatilho e pulso da fusão (1 -> 0) e tremor de "travada" (ms que faltam).
	var flash := 0.0
	var merge := 0.0
	var shake_ms := 0.0
	## Direção para onde olha (uma de `InimigosView.DIRECOES`) e o ponto dos pés de cada direção (centro do quadro).
	var dir := ""
	var pes: Dictionary = {}
	## Altura do desenho (pixels, dos pés ao topo).
	var altura := 0.0
	## Alvo do último tiro, à espera do quadro para virar (-1 = nenhum).
	var alvo_id := -1
	var tipo := ""
	## Raio de luz no quadro do disparo (Sir Aldric): cor e ponto do alvo (pixel).
	var raio := false
	var raio_cor := Color.WHITE
	var raio_alvo := Vector2.ZERO


func setup(mundo: Node2D) -> void:
	_mundo = mundo
	_data = TowerData.game_data()
	_cfg = RenderConfig.data()["towers"]
	_models = _cfg.get("models", {})
	_hero_cfg = _cfg["heroSprites"]
	_estrela = TorresView.imagem_estrela(_cfg["stars"], RenderConfig.color(_cfg["outlineColor"]))
	_raios_no = Node2D.new()
	_raios_no.name = "Raios"
	_raios_no.z_as_relative = false
	_raios_no.z_index = 112
	_raios_no.draw.connect(_desenhar_raios)
	add_child(_raios_no)


## A estrela desenhada pelas linhas de `pixels` (o = contorno, y = cor, w = brilho, . = vazio).
static func imagem_estrela(cfg: Dictionary, contorno: Color) -> ImageTexture:
	var linhas: Array = cfg["pixels"]
	var cores := {"o": contorno, "y": RenderConfig.color(cfg["color"]), "w": RenderConfig.color(cfg["lightColor"])}
	var img := Image.create_empty(String(linhas[0]).length(), linhas.size(), false, Image.FORMAT_RGBA8)
	for y in linhas.size():
		var linha := String(linhas[y])
		for x in linha.length():
			if cores.has(linha[x]):
				img.set_pixel(x, y, cores[linha[x]])
	return ImageTexture.create_from_image(img)


func handle_events(events: Array) -> void:
	for e: Dictionary in events:
		match e["type"]:
			"towerFired":
				var h: Heroi = _nos.get(int(e["towerId"]))
				if h != null and h.sprite != null and e.get("shot", "normal") == "normal":
					h.alvo_id = int(e["targetId"])
			"towersMerged", "copyStored":
				var h: Heroi = _nos.get(int(e["towerId"]))
				if h != null:
					h.merge = 1.0


## Brilho do gatilho (chamado pelos efeitos dos gatilhos).
func flash(tower_id: int) -> void:
	var h: Heroi = _nos.get(tower_id)
	if h != null:
		h.flash = 1.0


## Tremor de "travada" (o herói não pode ser movido agora).
func show_locked(tower_id: int) -> void:
	var h: Heroi = _nos.get(tower_id)
	if h != null:
		var cfg: Dictionary = _cfg["locked"]
		h.shake_ms = float(cfg["shakeMs"]) * float(cfg["shakeRepeats"]) * 2.0


## Pixel da arte dos pés do herói (para efeitos), ou null.
func posicao(tower_id: int) -> Variant:
	var h: Heroi = _nos.get(tower_id)
	return h.position if h != null else null


## Altura (pixels da arte, acima dos pés) das estrelas do herói.
func altura_estrelas(tower_id: int) -> float:
	var h: Heroi = _nos.get(tower_id)
	return -h.estrelas.position.y if h != null else 0.0


## Herói sem id, para o fantasma do herói na mão (quem chama posiciona e pinta).
func novo_fantasma(tipo: String) -> Node2D:
	var h := _novo(tipo)
	h.estrelas.visible = false
	return h


## `delta_ms`: tempo do quadro (0 com o jogo congelado).
func draw(state: Object, delta_ms: float = 0.0) -> void:
	var vistas := {}
	var fusao: Dictionary = _cfg["fusion"]
	var trava: Dictionary = _cfg["locked"]
	for tower: Tower in state.towers:
		vistas[tower.id] = true
		var h: Heroi = _nos.get(tower.id)
		if h == null:
			h = _novo(tower.type)
			_nos[tower.id] = h
		h.position = IlhaLayout.para_tela(Vector2(tower.x, tower.y)).round()
		if h.estrela_n != tower.star:
			_por_estrelas(h, tower.star)
		h.flash = maxf(0.0, h.flash - delta_ms / FLASH_MS)
		h.merge = maxf(0.0, h.merge - delta_ms / FLASH_MS)
		var brilho := maxf(h.flash, h.merge)
		h.corpo.modulate = Color(1, 1, 1).lerp(RenderConfig.color(fusao["flashColor"]) * 2.0, brilho * 0.5)
		h.corpo.modulate.a = 1.0
		h.corpo.scale = Vector2.ONE * (1.0 + h.merge * (float(fusao["flashScale"]) - 1.0))
		h.corpo.position.x = 0.0
		if h.shake_ms > 0.0:
			h.shake_ms = maxf(0.0, h.shake_ms - delta_ms)
			var fase := int(h.shake_ms / float(trava["shakeMs"]))
			h.corpo.position.x = roundf(float(trava["shakePx"]) * PX_PHASER) * (1.0 if fase % 2 == 0 else -1.0)
		if h.alvo_id >= 0:
			_atacar(h, tower, state)
	for id: int in _nos.keys():
		if not vistas.has(id):
			(_nos[id] as Node).queue_free()
			_nos.erase(id)
	_avancar_raios(delta_ms)


## Vira o herói para o alvo do tiro e toca o ataque inteiro dentro do intervalo entre os tiros, nunca mais devagar
## que `attackFps`.
func _atacar(h: Heroi, tower: Tower, state: Object) -> void:
	var alvo: Enemy = null
	for e: Enemy in state.enemies.slots:
		if e.active and e.id == h.alvo_id:
			alvo = e
			break
	h.alvo_id = -1
	if alvo == null:
		return
	var alvo_tela := IlhaLayout.para_tela(Vector2(alvo.x, alvo.y))
	var d := alvo_tela - IlhaLayout.para_tela(Vector2(tower.x, tower.y))
	if d.length_squared() > 0.0001:
		_virar(h, InimigosView.direcao(d))
	h.raio_alvo = alvo_tela - Vector2(0, roundf(0.35 * ARTE_POR_UNIDADE))
	var intervalo := 1.0 / maxf(0.1, _data.get_type(tower.type).shots_per_second)
	var cols := h.sprite.sprite_frames.get_frame_count("ataque_" + h.dir)
	var fps := maxf(float(_hero_cfg["attackFps"]), cols / maxf(0.05, intervalo * float(_hero_cfg["attackShare"])))
	h.sprite.speed_scale = fps / float(_hero_cfg["attackFps"])
	h.sprite.stop()
	h.sprite.play("ataque_" + h.dir)


## Vira o herói mantendo a animação e o quadro.
func _virar(h: Heroi, d: String) -> void:
	if d == h.dir or not h.pes.has(d):
		return
	h.dir = d
	var atacando := h.sprite.animation.begins_with("ataque")
	var quadro := h.sprite.frame
	var progresso := h.sprite.frame_progress
	h.sprite.offset = -h.pes[d]
	h.sprite.play(("ataque_" if atacando else "parado_") + d)
	h.sprite.set_frame_and_progress(quadro, progresso)


func _ao_trocar_quadro(h: Heroi) -> void:
	if not h.raio or not h.sprite.animation.begins_with("ataque"):
		return
	var ultimo := h.sprite.sprite_frames.get_frame_count(h.sprite.animation) - 1
	if h.sprite.frame == mini(int(_hero_cfg["fireFrame"]), ultimo):
		var ponta := h.position - Vector2(0, roundf(h.altura * float(_hero_cfg["beamHeight"])))
		_raios.append([ponta, h.raio_alvo, h.raio_cor, RAIO_MS])


func _ao_terminar(h: Heroi) -> void:
	h.sprite.speed_scale = 1.0
	h.sprite.play("parado_" + h.dir)


func _avancar_raios(delta_ms: float) -> void:
	if _raios.is_empty():
		return
	var vivos: Array = []
	for r: Array in _raios:
		r[3] -= delta_ms
		if r[3] > 0.0:
			vivos.append(r)
	_raios = vivos
	_raios_no.queue_redraw()


func _desenhar_raios() -> void:
	for r: Array in _raios:
		var cor: Color = r[2]
		cor.a = float(r[3]) / RAIO_MS
		_raios_no.draw_line(r[0], r[1], cor, 2.0)


## Id do herói desenhado sob o ponto da tela (o da frente, se houver dois), ou -1.
func torre_na_tela(screen_pos: Vector2) -> int:
	var p := get_canvas_transform().affine_inverse() * screen_pos
	var melhor := -1
	var melhor_y := -INF
	for id: int in _nos:
		var h: Heroi = _nos[id]
		if h.position.y > melhor_y and _acerta(h, p - h.position):
			melhor = id
			melhor_y = h.position.y
	return melhor


func _acerta(h: Heroi, local: Vector2) -> bool:
	if h.sprite == null:
		return Rect2(-BLOCO_MEIO, -BLOCO_ALTURA - 5.0, BLOCO_MEIO * 2.0, BLOCO_ALTURA + 10.0).has_point(local)
	var tex := h.sprite.sprite_frames.get_frame_texture(h.sprite.animation, h.sprite.frame)
	if tex == null:
		return false
	# o quadro é desenhado centrado em `offset`
	var q := local - h.sprite.offset + tex.get_size() / 2.0
	if not Rect2(Vector2.ZERO, tex.get_size()).has_point(q):
		return false
	var img := _imagem(tex)
	return img != null and img.get_pixelv(Vector2i(q)).a > 0.1


func _imagem(t: Texture2D) -> Image:
	if not _imagens.has(t):
		var img := t.get_image()
		if img != null and img.is_compressed():
			img.decompress()
		_imagens[t] = img
	return _imagens[t]


func _novo(tipo: String) -> Heroi:
	var h := Heroi.new()
	h.tipo = tipo
	h.cor = RenderConfig.tower_color(_data, tipo)
	var f := _folha(tipo)
	if not f.is_empty():
		var model: Dictionary = _models.get(tipo, {})
		var s := AnimatedSprite2D.new()
		s.sprite_frames = f["quadros"]
		s.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		h.sprite = s
		h.corpo = s
		h.pes = f["pes"]
		h.altura = f["altura"]
		h.raio = model.has("beamColor")
		h.raio_cor = RenderConfig.color(model.get("beamColor", "#ffe066"))
		s.animation_finished.connect(_ao_terminar.bind(h))
		s.frame_changed.connect(_ao_trocar_quadro.bind(h))
		var repouso := String(_hero_cfg["restDirection"])
		h.dir = repouso
		s.offset = -h.pes[repouso]
		s.play("parado_" + repouso)
	else:
		h.corpo = Node2D.new()
		h.corpo.draw.connect(_desenhar_bloco.bind(h))
	h.add_child(h.corpo)
	h.estrelas = Node2D.new()
	h.estrelas.position.y = -roundf(h.altura + float(_hero_cfg["starGapPx"])) if h.sprite != null else -BLOCO_ALTURA - 10.0
	h.add_child(h.estrelas)
	_mundo.add_child(h)
	return h


## Bloco do herói sem arte: um pilar isométrico na cor da classe (topo claro, lado direito escuro).
func _desenhar_bloco(h: Heroi) -> void:
	var w := BLOCO_MEIO
	var a := BLOCO_ALTURA
	var d := w * 0.5
	h.corpo.draw_colored_polygon(PackedVector2Array([Vector2(-w, -a), Vector2(0, -a + d), Vector2(0, d), Vector2(-w, 0)]), h.cor)
	h.corpo.draw_colored_polygon(PackedVector2Array([Vector2(0, -a + d), Vector2(w, -a), Vector2(w, 0), Vector2(0, d)]), h.cor.darkened(0.3))
	h.corpo.draw_colored_polygon(PackedVector2Array([Vector2(0, -a - d), Vector2(w, -a), Vector2(0, -a + d), Vector2(-w, -a)]), h.cor.lightened(0.25))
	var contorno := PackedVector2Array([Vector2(0, -a - d), Vector2(w, -a), Vector2(w, 0), Vector2(0, d), Vector2(-w, 0), Vector2(-w, -a), Vector2(0, -a - d)])
	h.corpo.draw_polyline(contorno, RenderConfig.color(_cfg["outlineColor"]), 1.0)


func _por_estrelas(h: Heroi, n: int) -> void:
	h.estrela_n = n
	for c in h.estrelas.get_children():
		c.free()
	var passo := float(_cfg["stars"]["spacingPx"])
	for i in n:
		var s := Sprite2D.new()
		s.texture = _estrela
		s.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		s.position = Vector2(roundf((i - (n - 1) * 0.5) * passo), 0)
		h.estrelas.add_child(s)


func _folha(tipo: String) -> Dictionary:
	if _folhas.has(tipo):
		return _folhas[tipo]
	_folhas[tipo] = {}
	var pasta := String(_hero_cfg["folder"]) + tipo + "/"
	if not ResourceLoader.exists(pasta + "parado/south.png"):
		return {}
	var q := SpriteFrames.new()
	q.remove_animation("default")
	var pes := {}
	var altura := 0.0
	for d: String in InimigosView.DIRECOES:
		var parado: Texture2D = load(pasta + "parado/%s.png" % d)
		if parado == null:
			push_error("TorresView: %s sem %sparado/%s.png" % [tipo, pasta, d])
			return {}
		q.add_animation("parado_" + d)
		q.add_frame("parado_" + d, parado)
		# pés: meio do quadro na horizontal, base do desenho na vertical, a partir do centro do quadro (os quadros
		# do ataque são maiores, com o mesmo centro)
		var img := _imagem(parado)
		var r := img.get_used_rect()
		pes[d] = Vector2(0, r.end.y - img.get_height() / 2)
		altura = maxf(altura, float(r.size.y))
		var ataque := "ataque_" + d
		q.add_animation(ataque)
		q.set_animation_loop(ataque, false)
		q.set_animation_speed(ataque, float(_hero_cfg["attackFps"]))
		var i := 0
		while ResourceLoader.exists(pasta + "ataque/%s/frame_%03d.png" % [d, i]):
			q.add_frame(ataque, load(pasta + "ataque/%s/frame_%03d.png" % [d, i]))
			i += 1
		if i == 0:
			q.add_frame(ataque, parado)
	_folhas[tipo] = {"quadros": q, "pes": pes, "altura": altura}
	return _folhas[tipo]
