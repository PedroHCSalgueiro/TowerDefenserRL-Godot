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
##
## Desempenho (horda de centenas): cada inimigo é só um item de canvas do `RenderingServer` (sem nó), filho do
## `mundo` com Y-Sort, então se ordena com as peças e os heróis como um nó faria. A animação é contada aqui e o
## item só é redesenhado quando o quadro ou a direção mudam. Todos usam um ShaderMaterial só (`inimigo.gdshader`)
## e uma textura só (atlas), com o dado de cada um no self_modulate. Os efeitos (morte, clarão, feixe, brilho) também
## são itens sem nó (`Efeito`), animados em `_process`; os pontos de luz são desenhados numa camada só.

const SHADER := preload("res://render2d/inimigo.gdshader")
## Direções na ordem do ângulo na tela (0° = leste; o y da tela desce, então é sentido horário).
const DIRECOES := ["east", "south-east", "south", "south-west", "west", "north-west", "north", "north-east"]
## Atlas dos quadros: largura (cabe no limite de textura de qualquer placa e do navegador) e pixels vazios entre quadros.
const LARGURA_ATLAS := 2048
const FOLGA_ATLAS := 2
## Brilho na pedra do núcleo durante a chegada: segundos para acender e para apagar.
const BRILHO_ACENDE := 0.15
const BRILHO_APAGA := 0.3

var _cfg: Dictionary
var _luz: Dictionary
var _mundo: Node2D
var _fx: Node2D
var _barra_cfg: Dictionary
var _material: ShaderMaterial
var _nucleo := Vector2.ZERO
var _fps := 10.0
## tipo -> {"quadros": {direção: Array[AtlasTexture]}, "pes": {direção: Vector2}, "altura": float}
var _tipos := {}
## id do inimigo -> Vivo
var _vivos := {}
var _mortos := {}
var _chegaram := {}
## Itens de quem já saiu da simulação e ainda toca o efeito (morte ou luz): RID -> true. Soltos no fim do efeito.
var _saindo := {}
## Contador de chamadas de `draw` (marca quem ainda está na simulação).
var _quadro_atual := 0
var _clipes := {}
var _pontos: Array[PontoDeLuz] = []
var _camada_pontos: Node2D
var _brilho_tex: GradientTexture2D
var _material_somar: CanvasItemMaterial
## Efeitos tocando agora (morte, clarão, feixe, brilho), cada um um item de canvas sem nó.
var _efeitos: Array[Efeito] = []
var _rng := RandomNumberGenerator.new()


class Vivo:
	## item de canvas do RenderingServer
	var item: RID
	## barra de vida: item filho do `item` (anda junto), por cima de tudo; largura desenhada em pixels (-1 = vazia)
	var barra: RID
	var barra_px := -1
	var tipo: String
	## {"quadros", "pes", "altura"} do tipo (ver `_tipos`)
	var arte: Dictionary
	var dir := ""
	## quadros (AtlasTexture) e pés da direção atual
	var lista: Array
	var pes := Vector2.ZERO
	var voa := false
	## quadro (contador de `draw`) em que o inimigo ainda estava na simulação
	var visto := 0
	## posição na tela no tick atual (a direção só muda quando ela muda)
	var agora := Vector2.INF
	var pos := Vector2.INF
	## tempo de animação (s): anda com o quadro, parado com o inimigo atordoado
	var anim := 0.0
	## quadro desenhado agora no item (-1 = nada)
	var quadro := -1
	var hp := 0.0
	var frac := 1.0
	var flash := 0.0
	var contorno := 0.0
	var cor := Color(-1, -1, -1, -1)
	## último passo na tela (para o feixe voltar pelo caminho)
	var passo := Vector2.LEFT


## Pontinho de luz da chegada no núcleo (desenhado numa camada só, sem nó nem tween por ponto).
class PontoDeLuz:
	var de: Vector2
	var para: Vector2
	var lado: Vector2
	var fase: float
	var amp: float
	var tam: Vector2
	var cor: Color
	var viagem: float
	## segundos desde a saída (negativo = ainda esperando)
	var t: float


## Efeito tocando sem nó: um item de canvas do `RenderingServer`, animado em `_process` e solto no fim.
class Efeito:
	var item: RID
	## item filho opcional (o brilho que acompanha o feixe)
	var filho: RID
	## quadros (AtlasTexture) e o fim de cada um, em segundos desde o começo
	var quadros: Array
	var fins: PackedFloat64Array
	var laco := false
	## onde o quadro é desenhado em relação à posição do item
	var desvio := Vector2.ZERO
	var quadro := -1
	var t := 0.0
	## segundos até sumir
	var vida := 0.0
	## feixe: vai de `de` até `de + ida`, acelerando, virado no `angulo`
	var feixe := false
	var de := Vector2.ZERO
	var ida := Vector2.ZERO
	var angulo := 0.0
	## brilho: acende, fica `segura` segundos e apaga, na cor `cor`
	var brilho := false
	var cor := Color.WHITE
	var segura := 0.0


## `mundo`: nó com Y-Sort onde os inimigos se ordenam com as peças; `fx`: camada por cima de tudo.
func setup(mundo: Node2D, fx: Node2D, nucleo: Vector2i) -> void:
	_cfg = RenderConfig.data()["inimigos2d"]
	_luz = _cfg["luz"]
	_fps = float(_cfg["fps"])
	_mundo = mundo
	_fx = fx
	_nucleo = IlhaLayout.para_tela(Vector2(nucleo))
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_material.set_shader_parameter("cor_dano", Color(_cfg["corDano"]))
	_material.set_shader_parameter("cor_luz", Color(_luz["cor"]))
	_material.set_shader_parameter("contorno_elite", Color(_cfg["contornoElite"]))
	_material.set_shader_parameter("contorno_luz", Color(_luz["contorno"]))
	var b: Dictionary = _cfg["barra"]
	_barra_cfg = {"largura": float(b["largura"]), "altura": float(b["altura"]), "folga": float(b["folga"]),
			"fundo": Color(b["fundo"]), "cor": Color(b["cor"])}
	_camada_pontos = Node2D.new()
	_camada_pontos.name = "PontosDeLuz"
	_camada_pontos.draw.connect(_desenhar_pontos)
	_fx.add_child(_camada_pontos)
	_brilho_tex = _textura_brilho()
	_material_somar = CanvasItemMaterial.new()
	_material_somar.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		clear()
		for item: RID in _saindo:
			RenderingServer.free_rid(item)
		_saindo.clear()
		for e: Efeito in _efeitos:
			_soltar_efeito(e)
		_efeitos.clear()


## Guarda quem morreu e quem chegou ao núcleo neste quadro (chamar antes de `draw`).
func handle_events(events: Array) -> void:
	for e: Dictionary in events:
		match e["type"]:
			"enemyKilled":
				_mortos[int(e["enemyId"])] = true
			"enemyReachedNexus":
				_chegaram[int(e["enemyId"])] = true


func draw(state: Object, alpha: float, delta: float) -> void:
	_quadro_atual += 1
	var marca := _quadro_atual
	var queda := float(_cfg["piscarQuedaPorSegundo"]) * delta
	var voo := float(_cfg["vooPx"])
	var rs := RenderingServer
	for enemy: Enemy in state.enemies.slots:
		if not enemy.active:
			continue
		var v: Vivo = _vivos.get(enemy.id)
		if v == null:
			v = _novo(enemy)
			if v == null:
				continue
			_vivos[enemy.id] = v
		v.visto = marca
		var antes := Vector2((enemy.prev_x - enemy.prev_y) * 24.0 + 24.0, (enemy.prev_x + enemy.prev_y) * 12.0 + 12.0)
		var agora := Vector2((enemy.x - enemy.y) * 24.0 + 24.0, (enemy.x + enemy.y) * 12.0 + 12.0)
		var pos := antes.lerp(agora, alpha)
		if v.voa:
			pos.y -= voo
		pos = pos.round()
		if pos != v.pos:
			v.pos = pos
			rs.canvas_item_set_transform(v.item, Transform2D(0.0, pos))
		# a direção só muda num tick novo (quando a posição do tick muda)
		if agora != v.agora:
			v.agora = agora
			if agora.distance_squared_to(antes) > 0.0001:
				v.passo = agora - antes
				var d := InimigosView.direcao(v.passo)
				if d != v.dir and v.arte["pes"].has(d):
					_virar(v, d)
		# atordoado não anda: a animação para junto
		if enemy.stun_ticks <= 0:
			v.anim += delta
		var q := int(v.anim * _fps) % v.lista.size()
		if q != v.quadro:
			v.quadro = q
			var tex: AtlasTexture = v.lista[q]
			rs.canvas_item_clear(v.item)
			tex.draw_rect(v.item, Rect2(v.pes, tex.get_size()), false)
		if enemy.hp < v.hp:
			v.flash = 1.0
		elif v.flash > 0.0:
			v.flash = maxf(0.0, v.flash - queda)
		v.hp = enemy.hp
		v.frac = clampf(enemy.hp / enemy.max_hp, 0.0, 1.0) if enemy.max_hp > 0.0 else 1.0
		var px := -1 if v.frac >= 1.0 else int(roundf(float(_barra_cfg["largura"]) * v.frac))
		if px != v.barra_px:
			_desenhar_barra(v, px)
		var r := minf(1.0, v.flash * 1.5)
		var g := 1.0 if enemy.elite else 0.0
		v.contorno = g
		if r != v.cor.r or g != v.cor.g:
			_pintar(v, Color(r, g, 0.0, 1.0))
	var saiu: Array = []
	for id: int in _vivos:
		if _vivos[id].visto != marca:
			saiu.append(id)
	for id: int in saiu:
		var v: Vivo = _vivos[id]
		_vivos.erase(id)
		if _mortos.has(id):
			_morrer(v)
		elif _chegaram.has(id):
			_chegar(v)
		else:
			_liberar(v)
	_mortos.clear()
	_chegaram.clear()


## Some tudo (run nova).
func clear() -> void:
	for v: Vivo in _vivos.values():
		_liberar(v)
	_vivos.clear()


# ------------------------------------------------------------------ montagem
func _novo(enemy: Enemy) -> Vivo:
	var t := _tipo(enemy.type)
	if t.is_empty():
		return null
	var v := Vivo.new()
	v.tipo = enemy.type
	v.arte = t
	v.hp = enemy.hp
	v.voa = enemy.type_data != null and enemy.type_data.movement == "air"
	_virar(v, "south" if t["pes"].has("south") else t["pes"].keys()[0])
	# quadro inicial variado para a horda não andar em passo marcado
	v.anim = float(_rng.randi() % maxi(1, v.lista.size())) / _fps
	var rs := RenderingServer
	v.item = rs.canvas_item_create()
	rs.canvas_item_set_parent(v.item, _mundo.get_canvas_item())
	rs.canvas_item_set_material(v.item, _material.get_rid())
	rs.canvas_item_set_default_texture_filter(v.item, RenderingServer.CANVAS_ITEM_TEXTURE_FILTER_NEAREST)
	v.barra = rs.canvas_item_create()
	rs.canvas_item_set_parent(v.barra, v.item)
	rs.canvas_item_set_z_as_relative_to_parent(v.barra, false)
	rs.canvas_item_set_z_index(v.barra, _fx.z_index)
	return v


## Solta os itens de um inimigo (o do boneco e o da barra).
func _liberar(v: Vivo) -> void:
	RenderingServer.free_rid(v.barra)
	RenderingServer.free_rid(v.item)


## Vira o inimigo para `d` (o quadro da animação continua; o item é redesenhado no próximo `draw`).
func _virar(v: Vivo, d: String) -> void:
	v.dir = d
	v.lista = v.arte["quadros"][d]
	v.pes = v.arte["pes"][d]
	v.quadro = -1

## Muda o dado do shader (self_modulate) só se mudou.
func _pintar(v: Vivo, cor: Color) -> void:
	if cor == v.cor:
		return
	v.cor = cor
	RenderingServer.canvas_item_set_self_modulate(v.item, cor)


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
	# quadros de cada direção, na ordem dos arquivos
	for k in quadros.size():
		var tipo: String = quadros[k][0]
		var d: String = quadros[k][1]
		var img: Image = quadros[k][2]
		var corte: Rect2i = quadros[k][3]
		if not _tipos.has(tipo):
			_tipos[tipo] = {"quadros": {}, "pes": {}, "altura": 0.0}
		var t: Dictionary = _tipos[tipo]
		if not t["quadros"].has(d):
			t["quadros"][d] = []
			# pés: base do desenho do quadro 0, no meio
			var r := img.get_used_rect()
			t["pes"][d] = -Vector2(r.position.x + r.size.x / 2, r.end.y)
			t["altura"] = maxf(t["altura"], float(r.size.y))
		var a := AtlasTexture.new()
		a.atlas = tex
		a.region = Rect2(pos[k], corte.size)
		a.margin = Rect2(corte.position, img.get_size() - corte.size)
		t["quadros"][d].append(a)


## Direção da arte (uma de `DIRECOES`) mais perto do vetor `tela` (pixels da tela).
static func direcao(tela: Vector2) -> String:
	return DIRECOES[posmod(int(roundf(tela.angle() / (PI / 4.0))), 8)]


## Redesenha a barra de vida com `px` pixels de vida (-1 = vida cheia, sem barra), acima da cabeça do tipo.
func _desenhar_barra(v: Vivo, px: int) -> void:
	v.barra_px = px
	RenderingServer.canvas_item_clear(v.barra)
	if px < 0:
		return
	var w: float = _barra_cfg["largura"]
	var h: float = _barra_cfg["altura"]
	var topo := Vector2(-w * 0.5, -float(v.arte["altura"]) - float(_barra_cfg["folga"]) - h).round()
	RenderingServer.canvas_item_add_rect(v.barra, Rect2(topo, Vector2(w, h)), _barra_cfg["fundo"])
	if px > 0:
		RenderingServer.canvas_item_add_rect(v.barra, Rect2(topo, Vector2(px, h)), _barra_cfg["cor"])

## Solta o item de quem saiu, no fim do efeito.
func _soltar(item: RID) -> void:
	if _saindo.erase(item):
		RenderingServer.free_rid(item)


# ------------------------------------------------------------------ morte
## O boneco fica branco por alguns quadros do efeito e some; a nuvem de ossos e brasas toca nos pés.
func _morrer(v: Vivo) -> void:
	RenderingServer.free_rid(v.barra)
	_saindo[v.item] = true
	_pintar(v, Color(1.0, v.contorno, 0.0, 1.0))
	var fx := _tocar("inimigo-morte", "whole", v.pos)
	get_tree().create_timer(float(_cfg["morteQuadrosBranco"]) / float(fx["fps"])).timeout.connect(_soltar.bind(v.item))


# ------------------------------------------------------------------ chegada no núcleo
## Pontinhos de luz saem da pedra do núcleo e entram no inimigo, que ganha contorno azul e vai clareando; no
## clarão ele some e sai um feixe de luz voando de volta pelo caminho, subindo e apagando.
func _chegar(v: Vivo) -> void:
	RenderingServer.free_rid(v.barra)
	var item := v.item
	_saindo[item] = true
	var tempo := float(_luz["sugaTempo"])
	var viagem := float(_luz["sugaViagem"])
	var fonte := _nucleo + Vector2(0, -float(_luz["nucleoAlturaPx"]))
	var onde := v.pos
	var peito := onde + Vector2(0, -float(_tipos[v.tipo]["altura"]) * 0.5)
	# brilho na pedra do núcleo enquanto a luz é puxada: acende, fica e apaga
	var luz := _efeito(_fx, [], PackedFloat64Array(), fonte)
	_brilho(luz.item, 0.45)
	luz.cor = Color(_luz["contorno"])
	luz.brilho = true
	luz.segura = maxf(0.0, tempo - 0.3)
	luz.vida = BRILHO_ACENDE + luz.segura + BRILHO_APAGA
	_mexer(luz)
	var intervalo := float(_luz["sugaIntervalo"])
	for i in int(tempo / intervalo):
		_ponto_de_luz(fonte, peito, viagem, i * intervalo)
	# o boneco enche de luz (b = 1) e some no clarão
	var rs := RenderingServer
	var tw := create_tween()
	tw.tween_method(func(u: float) -> void: rs.canvas_item_set_self_modulate(item, Color(u, minf(1.0, u * 5.0), 1.0, 1.0)),
			0.0, 0.2, tempo * 0.4)
	tw.tween_method(func(u: float) -> void: rs.canvas_item_set_self_modulate(item, Color(u, 1.0, 1.0, 1.0)),
			0.2, 1.0, tempo * 0.6 + viagem)
	tw.tween_callback(func() -> void: _tocar("inimigo-suga", "part-flash_burst", onde))
	tw.tween_callback(_feixe.bind(peito, -v.passo))
	tw.tween_interval(0.05)
	tw.tween_callback(_soltar.bind(item))

## Um ponto de luz que espera `espera` segundos e então voa da pedra do núcleo até o inimigo.
func _ponto_de_luz(de: Vector2, para: Vector2, viagem: float, espera: float) -> void:
	var p := PontoDeLuz.new()
	var t := 1.0 if _rng.randf() < 0.3 else 2.0
	p.tam = Vector2(t, t)
	var cores: Array = _luz["pontos"]
	p.cor = Color(cores[_rng.randi() % cores.size()])
	p.de = de
	p.para = para
	p.lado = (para - de).orthogonal().normalized()
	p.fase = _rng.randf() * TAU
	p.amp = _rng.randf_range(2.0, 5.0)
	p.viagem = viagem
	p.t = -espera
	_pontos.append(p)


func _process(delta: float) -> void:
	if not _efeitos.is_empty():
		var seguem: Array[Efeito] = []
		for e: Efeito in _efeitos:
			e.t += delta
			if e.t >= e.vida:
				_soltar_efeito(e)
			else:
				_mexer(e)
				seguem.append(e)
		_efeitos = seguem
	if _pontos.is_empty():
		return
	var vivos: Array[PontoDeLuz] = []
	for p: PontoDeLuz in _pontos:
		p.t += delta
		if p.t < p.viagem:
			vivos.append(p)
	_pontos = vivos
	_camada_pontos.queue_redraw()


## Os pontos de luz que já saíram: aceleram rumo ao inimigo, ondulando de lado cada vez menos.
func _desenhar_pontos() -> void:
	for p: PontoDeLuz in _pontos:
		if p.t < 0.0:
			continue
		var u := p.t / p.viagem
		var pos := (p.de.lerp(p.para, u * u) + p.lado * sin(u * TAU + p.fase) * p.amp * (1.0 - u)).round()
		_camada_pontos.draw_rect(Rect2(pos, p.tam), p.cor)

## Feixe de luz que sai do inimigo e volta pelo caminho (`volta`), subindo, acelerando e apagando na segunda metade.
func _feixe(de: Vector2, volta: Vector2) -> void:
	var fx := _folha("inimigo-feixe-luz")
	var e := _efeito(_fx, fx["quadros"], fx["fins"], de, -fx["pivo"])
	e.laco = true
	var rs := RenderingServer
	e.filho = rs.canvas_item_create()
	rs.canvas_item_set_parent(e.filho, e.item)
	rs.canvas_item_set_default_texture_filter(e.filho, RenderingServer.CANVAS_ITEM_TEXTURE_FILTER_NEAREST)
	_brilho(e.filho, 0.5)
	rs.canvas_item_set_modulate(e.filho, Color(_luz["contorno"]))
	var dir := volta.normalized() if volta.length_squared() > 0.0 else Vector2.LEFT
	e.de = de
	e.ida = dir * float(_luz["feixeDistPx"]) + Vector2(0, -float(_luz["feixeSubidaPx"]))
	e.angulo = e.ida.angle()
	e.vida = float(_luz["feixeTempo"])
	e.feixe = true
	_mexer(e)


# ------------------------------------------------------------------ efeitos sem nó
## Começa um efeito: item de canvas filho de `pai` em `onde`, com os quadros desenhados em `desvio`.
func _efeito(pai: Node2D, quadros: Array, fins: PackedFloat64Array, onde: Vector2, desvio := Vector2.ZERO) -> Efeito:
	var e := Efeito.new()
	var rs := RenderingServer
	e.item = rs.canvas_item_create()
	rs.canvas_item_set_parent(e.item, pai.get_canvas_item())
	rs.canvas_item_set_default_texture_filter(e.item, RenderingServer.CANVAS_ITEM_TEXTURE_FILTER_NEAREST)
	rs.canvas_item_set_transform(e.item, Transform2D(0.0, onde))
	e.quadros = quadros
	e.fins = fins
	e.desvio = desvio
	if not fins.is_empty():
		e.vida = fins[fins.size() - 1]
	_efeitos.append(e)
	return e


## Desenha o efeito no tempo `e.t`: troca o quadro quando muda; o feixe anda e apaga; o brilho acende e apaga.
func _mexer(e: Efeito) -> void:
	var rs := RenderingServer
	if not e.quadros.is_empty():
		var tq := fmod(e.t, e.fins[e.fins.size() - 1]) if e.laco else e.t
		var q := mini(e.fins.bsearch(tq, false), e.quadros.size() - 1)
		if q != e.quadro:
			e.quadro = q
			rs.canvas_item_clear(e.item)
			var tex: Texture2D = e.quadros[q]
			tex.draw_rect(e.item, Rect2(e.desvio, tex.get_size()), false)
	if e.feixe:
		var u := e.t / e.vida
		rs.canvas_item_set_transform(e.item, Transform2D(e.angulo, e.de + e.ida * u * u))
		rs.canvas_item_set_modulate(e.item, Color(1, 1, 1, clampf(2.0 - 2.0 * u, 0.0, 1.0)))
	elif e.brilho:
		var a := 1.0
		if e.t < BRILHO_ACENDE:
			a = e.t / BRILHO_ACENDE
		elif e.t > BRILHO_ACENDE + e.segura:
			a = 1.0 - (e.t - BRILHO_ACENDE - e.segura) / BRILHO_APAGA
		rs.canvas_item_set_modulate(e.item, Color(e.cor, clampf(a, 0.0, 1.0)))


func _soltar_efeito(e: Efeito) -> void:
	if e.filho.is_valid():
		RenderingServer.free_rid(e.filho)
	RenderingServer.free_rid(e.item)


# ------------------------------------------------------------------ efeitos do PixelLab
## Toca um clipe de um pacote do PixelLab (`<pacote>.manifest.json` e `<pacote>-<clipe>.png`) nos pés (`onde`),
## no `mundo` (Y-Sort), uma vez.
func _tocar(pacote: String, clipe: String, onde: Vector2) -> Dictionary:
	var fx := _clipe(pacote, clipe)
	_mexer(_efeito(_mundo, fx["quadros"], fx["fins"], onde, fx["offset"]))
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
	var fps := float(man["fps"])
	var quadros: Array = []
	var fins := PackedFloat64Array()
	for i in int(clip["sheets"][0]["frames"]):
		var t := AtlasTexture.new()
		t.atlas = folha
		t.region = Rect2((i % cols) * w, (i / cols) * h, w, h)
		quadros.append(t)
		fins.append((i + 1) / fps)
	var res := {"quadros": quadros, "fins": fins, "fps": fps,
		"offset": Vector2(float(clip["offset"]["x"]), float(clip["offset"]["y"]))}
	_clipes[chave] = res
	return res


## Folha com JSON de quadros (formato do Aseprite exportado pelo PixelLab), cada quadro com sua duração.
func _folha(nome: String) -> Dictionary:
	if _clipes.has(nome):
		return _clipes[nome]
	var pasta: String = _cfg["efeitos"]
	var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(pasta + nome + ".json"))
	var folha: Texture2D = load(pasta + nome + ".png")
	var quadros: Array = []
	var fins := PackedFloat64Array()
	var soma := 0.0
	for q: Dictionary in info["frames"]:
		var a := AtlasTexture.new()
		a.atlas = folha
		var r: Dictionary = q["frame"]
		a.region = Rect2(r["x"], r["y"], r["w"], r["h"])
		quadros.append(a)
		soma += float(q["duration"]) / 1000.0
		fins.append(soma)
	var q0: Dictionary = info["frames"][0]
	var pivo := Vector2(float(q0["pivot"]["x"]) * float(q0["frame"]["w"]), float(q0["pivot"]["y"]) * float(q0["frame"]["h"]))
	_clipes[nome] = {"quadros": quadros, "fins": fins, "pivo": pivo}
	return _clipes[nome]


## Desenha no `item` o brilho redondo (somando luz), centrado e achatado na escala `escala`.
func _brilho(item: RID, escala: float) -> void:
	var rs := RenderingServer
	rs.canvas_item_set_material(item, _material_somar.get_rid())
	var lado := Vector2(_brilho_tex.get_width(), _brilho_tex.get_height()) * Vector2(escala, escala * 0.6)
	rs.canvas_item_add_texture_rect(item, Rect2(-lado * 0.5, lado), _brilho_tex.get_rid())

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
