class_name IlhaView
extends Node2D
## Desenha a ilha 2D de uma região a partir da planta (`IlhaLayout`). Só lê o mapa; chamar `montar` de novo (por
## exemplo quando um pedaço abre) refaz tudo.
##
## Camadas, de trás para a frente: saia de pedra, grama (com as manchas), calçada (caminho, praça e núcleo),
## detalhes chatos de chão e o `mundo` (Y-Sort), onde ficam as peças de pé. Quem usa a vista pode pôr heróis,
## inimigos etc. no `mundo`, que se ordenam junto com as peças.

const TILESET := "res://assets/cenario/valcoroa/mapa2d/valcoroa_tileset.tres"
const CHAO := "res://assets/cenario/valcoroa/mapa2d/mapa2d.json"
const SHADER := preload("res://render2d/grama_manchas.gdshader")
## Resolução do mapa de manchas (1 texel a cada N pixels da arte).
const PASSO_MANCHAS := 4

var layout: IlhaLayout
## Camadas que aparecem (para conferir uma de cada vez): "saia", "detalhes" e os grupos de peças
## ("marco", "atras", "frente", "entrada"). Vazio = todas.
var so_camadas: PackedStringArray = []
## Nó com Y-Sort onde ficam as peças de pé; pode receber outros nós (heróis, inimigos).
var mundo: Node2D

var _pasta := ""
var _regras: Dictionary
var _meta: Dictionary
var _tiles: Dictionary
var _texturas := {}
var _saia: Node2D
var _grama: TileMapLayer
var _calcada: TileMapLayer
var _detalhes: Node2D
var _pecas: Node2D


func _init() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_tiles = JSON.parse_string(FileAccess.get_file_as_string(CHAO))["chao"]["tiles"]
	var ts: TileSet = load(TILESET)
	_saia = _no(Node2D.new(), "Saia", -4)
	_grama = _no(TileMapLayer.new(), "Grama", -3)
	_grama.tile_set = ts
	_calcada = _no(TileMapLayer.new(), "Calcada", -2)
	_calcada.tile_set = ts
	_detalhes = _no(Node2D.new(), "Detalhes", -1)
	_detalhes.draw.connect(_desenhar_detalhes)
	mundo = _no(Node2D.new(), "Mundo", 0)
	mundo.y_sort_enabled = true
	_pecas = Node2D.new()
	_pecas.name = "Pecas"
	_pecas.y_sort_enabled = true
	mundo.add_child(_pecas)


func _no(n: Node2D, nome: String, z: int) -> Node2D:
	n.name = nome
	n.z_index = z
	add_child(n)
	return n


## Monta (ou remonta) a ilha do mapa `map` com as regras da região (`data/cenario2d/<região>.json`).
func montar(map: SimMap, dados: ExpansionData, regras: Dictionary) -> void:
	_regras = regras
	_pasta = regras["pecas"]
	_meta = JSON.parse_string(FileAccess.get_file_as_string(_pasta + "ilha.json"))
	layout = IlhaLayout.montar(map, dados, regras)
	_limpar()
	_pintar_chao(regras)
	if _mostra("saia"):
		_por_saia()
	_por_pecas()
	_detalhes.visible = _mostra("detalhes")
	_detalhes.queue_redraw()


## Altura (pixels da arte) do desenho do núcleo acima do pé dele.
func altura_nucleo() -> float:
	return float(_meta["pecas"][_regras["nucleo"]]["pe"][1])


## Retângulo (pixels da arte) que cobre tudo o que foi desenhado: o chão, a saia e as peças de pé.
func limites() -> Rect2:
	var r := Rect2()
	var primeiro := true
	for c: Vector2i in layout.ilha.keys() + layout.moldura.keys():
		var p := IlhaLayout.para_tela(Vector2(c))
		var casa := Rect2(p - Vector2(24, 12), Vector2(48, 24))
		r = casa if primeiro else r.merge(casa)
		primeiro = false
	for grupo: Node2D in [_saia, _pecas]:
		for s: Sprite2D in grupo.get_children():
			r = r.merge(Rect2(s.position + s.offset, s.texture.get_size()))
	return r


func _mostra(camada: String) -> bool:
	return so_camadas.is_empty() or so_camadas.has(camada)


func _limpar() -> void:
	_grama.clear()
	_calcada.clear()
	for n in _saia.get_children():
		n.free()
	for n in _pecas.get_children():
		n.free()


func _tex(caminho: String) -> Texture2D:
	if not _texturas.has(caminho):
		_texturas[caminho] = load(caminho)
	return _texturas[caminho]


func _tile(nome: String) -> Vector2i:
	var c: Array = _tiles[nome]
	return Vector2i(int(c[0]), int(c[1]))


# ------------------------------------------------------------------ chão
func _pintar_chao(regras: Dictionary) -> void:
	var l := layout
	var chao := l.ilha.duplicate()
	chao.merge(l.moldura)
	for c: Vector2i in chao:
		_grama.set_cell(c, 0, _tile("grama_%d_%d" % [posmod(c.x, 4), posmod(c.y, 4)]))
		if l.praca.has(c):
			_calcada.set_cell(c, 0, _tile("laje_%d_%d" % [posmod(c.x, 4), posmod(c.y, 4)]))
		elif l.caminho.has(c):
			var m := 0
			for par: Array in [[Vector2i(1, 0), 1], [Vector2i(-1, 0), 2], [Vector2i(0, 1), 4], [Vector2i(0, -1), 8]]:
				var v: Vector2i = c + (par[0] as Vector2i)
				if l.caminho.has(v) or l.praca.has(v):
					m |= int(par[1])
			_calcada.set_cell(c, 0, _tile("caminho_m%d_%d_%d" % [m, posmod(c.x, 4), posmod(c.y, 4)]))
	_manchas(chao, regras)


## Mapa de manchas do retângulo que cobre a ilha, no shader da grama.
func _manchas(chao: Dictionary, regras: Dictionary) -> void:
	var mn := Vector2(INF, INF)
	var mx := Vector2(-INF, -INF)
	for c: Vector2i in chao:
		var p := IlhaLayout.para_tela(Vector2(c))
		mn = mn.min(p - Vector2(24, 12))
		mx = mx.max(p + Vector2(24, 12))
	var tam := Vector2i(((mx - mn) / PASSO_MANCHAS).ceil()) + Vector2i.ONE
	var img := Image.create(tam.x, tam.y, false, Image.FORMAT_R8)
	for y in tam.y:
		for x in tam.x:
			var k := layout.mancha(mn + Vector2(x, y) * PASSO_MANCHAS)
			img.set_pixel(x, y, Color(k * 0.5 + 0.5, 0, 0))
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter("manchas", ImageTexture.create_from_image(img))
	mat.set_shader_parameter("origem", global_position + mn)
	mat.set_shader_parameter("tamanho", Vector2(tam * PASSO_MANCHAS))
	var cl: Array = regras["chao"]["claro"]
	var es: Array = regras["chao"]["escuro"]
	mat.set_shader_parameter("claro", Vector3(cl[0], cl[1], cl[2]))
	mat.set_shader_parameter("escuro", Vector3(es[0], es[1], es[2]))
	_grama.material = mat


func _por_saia() -> void:
	for s: Array in layout.saias:
		var spr := Sprite2D.new()
		spr.texture = _tex(_pasta + "saia/saia_%s_%d.png" % [s[1], s[2]])
		spr.centered = false
		var centro := IlhaLayout.para_tela(Vector2(s[0] as Vector2i))
		spr.position = centro if s[1] == "x" else centro - Vector2(24, 0)
		_saia.add_child(spr)


func _desenhar_detalhes() -> void:
	if layout == null:
		return
	for d: Array in layout.detalhes:
		var t := _tex(_pasta + "detalhes/%s.png" % d[0])
		var p: Vector2 = d[1]
		_detalhes.draw_texture(t, Vector2(floorf(p.x - t.get_width() / 2), floorf(p.y - t.get_height() / 2) - 2))


# ------------------------------------------------------------------ peças de pé
## Cada peça é um `Sprite2D` com a posição no pé (o ponto do Y-Sort). O `vies` empurra o ponto de ordenação para a
## frente sem mexer no desenho.
func _por_pecas() -> void:
	for p: Dictionary in layout.pecas:
		if not _mostra(p["grupo"]):
			continue
		var info: Dictionary = _meta["pecas"][p["peca"]]
		var w := float(info["tamanho"][0])
		var pe := Vector2(float(info["pe"][0]), float(info["pe"][1]))
		var vies := Vector2(0, roundf(float(p["vies"]) * 12.0))
		var spr := Sprite2D.new()
		spr.name = String(p["peca"])
		spr.texture = _tex(_pasta + "pecas/%s.png" % p["peca"])
		spr.centered = false
		spr.flip_h = bool(p["virar"])
		spr.offset = -Vector2(w - pe.x if spr.flip_h else pe.x, pe.y) - vies
		spr.position = IlhaLayout.para_tela(p["pos"]).round() + vies
		_pecas.add_child(spr, true)
