class_name IlhaLayout
extends RefCounted
## Planta da ilha 2D de uma região (docs/receita-de-cena.md): a partir do mapa da simulação e das regras de
## `data/cenario2d/<região>.json`, diz o que vai em cada casa e onde fica cada peça. Não cria nó nenhum (quem desenha é
## `IlhaView`) e não muda o mapa.
##
## - Ilha: as casas abertas do mapa (área de jogo) e o bloco do marco, atrás da base, na mesma largura dela.
## - Moldura: o anel de 1 casa em volta da ilha. Só ela recebe peças de pé; na área de jogo só entram detalhes chatos.
## - Atrás (lados de cima da tela): mureta contínua, torre nas divisas dos pedaços, pilar nas pontas e um grupo de
##   enfeites por trecho. Na frente (lados de baixo): só peças baixas. Quando um pedaço abre, tudo é recalculado.
## - As escolhas "aleatórias" saem da semente e da casa, então a mesma ilha sai sempre igual, e a parte que não mudou
##   continua igual quando o mapa cresce.
##
## Posições em casas (x, y do mapa, com fração); `para_tela` leva ao pixel da arte, alinhado com o TileMapLayer.

const JOGO := 1
const MARCO := 2

## Os quatro tipos de trecho da moldura: o lado da ilha (normal), o eixo em que o trecho corre e se é de trás.
const TRECHOS := [
	{"normal": Vector2i(0, 1), "eixo": "x", "atras": true},
	{"normal": Vector2i(1, 0), "eixo": "z", "atras": true},
	{"normal": Vector2i(0, -1), "eixo": "x", "atras": false},
	{"normal": Vector2i(-1, 0), "eixo": "z", "atras": false},
]

## casa -> JOGO ou MARCO
var ilha := {}
## casa -> true
var moldura := {}
## casas de caminho (as do mapa e a casa da moldura em frente a cada entrada) -> true
var caminho := {}
## casas de laje (a praça do marco e o núcleo) -> true
var praca := {}
var nucleo := Vector2i.ZERO
## canto (0, 0) da base, em casas do mapa
var origem := Vector2i.ZERO
## [casa, lado ("x" = baixo à direita, "z" = baixo à esquerda), variante]
var saias: Array = []
## {"peca", "pos": Vector2 (casas), "virar": bool, "vies": float (casas a mais na ordem de desenho),
##  "grupo": "marco", "atras", "frente" ou "entrada"}
var pecas: Array = []
## [nome do detalhe, posição em pixels da arte]
var detalhes: Array = []

var _regras: Dictionary
var _ruido: FastNoiseLite
var _tamanho_pedaco := 11
## {casa da moldura: Vector2 direção ao longo do trecho}
var _entradas := {}


## Pixel da arte (centro da casa (0, 0) em (24, 12), como o `TileMapLayer` isométrico 48x24 diamond down).
static func para_tela(pos: Vector2) -> Vector2:
	return Vector2((pos.x - pos.y) * 24.0 + 24.0, (pos.x + pos.y) * 12.0 + 12.0)


## Inverso de `para_tela`: pixel da arte -> posição em casas (com fração).
static func da_tela(px: Vector2) -> Vector2:
	var u := (px.x - 24.0) / 24.0
	var v := (px.y - 12.0) / 12.0
	return Vector2((u + v) * 0.5, (v - u) * 0.5)


## Casa sob o pixel da arte (a casa vai de -0,5 a +0,5 em volta do centro).
static func casa_da_tela(px: Vector2) -> Vector2i:
	var g := da_tela(px)
	return Vector2i(floori(g.x + 0.5), floori(g.y + 0.5))


## Pixels da vista da câmera (`GroundProjection.view_px`, a casa de 96x48 no zoom 1) por pixel da arte (casa de 48x24).
const VISTA_POR_ARTE := 2.0


## Ponto da vista da câmera (`CameraModel`) -> pixel da arte.
static func da_vista(view_px: Vector2) -> Vector2:
	return para_tela(GroundProjection.ground_from_view(view_px))


static func montar(map: SimMap, dados: ExpansionData, regras: Dictionary) -> IlhaLayout:
	var l := IlhaLayout.new()
	l._regras = regras
	l._tamanho_pedaco = dados.piece_size
	l.origem = Vector2i(0, dados.base_start().y - dados.center())
	l.nucleo = map.nexus
	l._ruido = ruido(regras)
	l._ilha(map, dados)
	l._moldura_e_saias()
	l._caminho(map)
	l._marco()
	l._vestir_moldura()
	l._detalhes()
	return l


## Ruído das manchas da grama (em pixels da arte), o mesmo para o desenho e para a conta das flores.
static func ruido(regras: Dictionary) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = int(regras["semente"])
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = float(regras["chao"]["manchaFrequencia"])
	n.fractal_type = FastNoiseLite.FRACTAL_FBM
	n.fractal_octaves = 2
	n.fractal_lacunarity = 2.7
	n.fractal_gain = 0.54
	return n


## Mancha da grama no pixel: -1 (escura) a 1 (clara).
func mancha(px: Vector2) -> float:
	return clampf(_ruido.get_noise_2dv(px) * float(_regras["chao"]["manchaEscala"]), -1.0, 1.0)


func e_livre(c: Vector2i) -> bool:
	return (ilha.has(c) or moldura.has(c)) and not caminho.has(c) and not praca.has(c)


# ------------------------------------------------------------------ ilha, moldura, saia
func _ilha(map: SimMap, dados: ExpansionData) -> void:
	for y in map.height:
		for x in map.width:
			var c := Vector2i(x, y)
			if map.is_open(c):
				ilha[c] = JOGO
	var fundo := int(_regras["marco"]["profundidade"])
	for y in dados.piece_size:
		for x in range(-fundo, 0):
			ilha[origem + Vector2i(x, y)] = MARCO


func _moldura_e_saias() -> void:
	for c: Vector2i in ilha:
		for dy in [-1, 0, 1]:
			for dx in [-1, 0, 1]:
				var v := c + Vector2i(dx, dy)
				if not ilha.has(v):
					moldura[v] = true
	for c: Vector2i in _ordenadas(_chao()):
		if not _no_chao(c + Vector2i(1, 0)):
			saias.append([c, "x", posmod(c.y, 4)])
		if not _no_chao(c + Vector2i(0, 1)):
			saias.append([c, "z", posmod(c.x, 4)])


func _chao() -> Dictionary:
	var out := ilha.duplicate()
	out.merge(moldura)
	return out


func _no_chao(c: Vector2i) -> bool:
	return ilha.has(c) or moldura.has(c)


# ------------------------------------------------------------------ caminho, praça e núcleo
func _caminho(map: SimMap) -> void:
	for c: Vector2i in ilha:
		if map.is_path(c):
			caminho[c] = true
	# a estrada sai da ilha: a casa da moldura em frente a cada entrada vira caminho
	for i in map.entrance_count():
		var e := map.entrance_cell(i)
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			if moldura.has(e + d):
				caminho[e + d] = true
				_entradas[e + d] = Vector2(absf(d.y), absf(d.x))
				break
	var p: Array = _regras["marco"]["praca"]
	for y in range(int(p[0][1]), int(p[1][1]) + 1):
		for x in range(int(p[0][0]), int(p[1][0]) + 1):
			praca[origem + Vector2i(x, y)] = true
	praca[nucleo] = true


func _marco() -> void:
	for e: Array in _regras["marco"]["pecas"]:
		_por("marco", e[0], Vector2(origem) + Vector2(float(e[1]), float(e[2])), bool(e[3]), float(e[4]))
	_por("marco", _regras["nucleo"], Vector2(nucleo))


func _por(grupo: String, peca: String, pos: Vector2, virar := false, vies := 0.0) -> void:
	pecas.append({"peca": peca, "pos": pos, "virar": virar, "vies": vies, "grupo": grupo})


# ------------------------------------------------------------------ moldura
## Trechos retos da moldura: casas seguidas na mesma linha que têm a ilha do mesmo lado (de frente ou na diagonal,
## para os cantos entrarem). Cada trecho: {"tipo": um de TRECHOS, "linha": int, "de": int, "ate": int}.
func _trechos() -> Array:
	var out: Array = []
	for tipo: Dictionary in TRECHOS:
		var n: Vector2i = tipo["normal"]
		var ao_longo := Vector2i(absi(n.y), absi(n.x))
		var linhas := {}
		for c: Vector2i in moldura:
			# a diagonal só conta nos cantos (casa sem vizinha direta na ilha), para os trechos se encontrarem neles
			var de_frente := ilha.has(c + n)
			var canto := not _vizinha_direta(c) and (ilha.has(c + n + ao_longo) or ilha.has(c + n - ao_longo))
			if de_frente or canto:
				var linha := c.y if tipo["eixo"] == "x" else c.x
				var pos := c.x if tipo["eixo"] == "x" else c.y
				if not linhas.has(linha):
					linhas[linha] = []
				linhas[linha].append(pos)
		var chaves := linhas.keys()
		chaves.sort()
		for linha: int in chaves:
			var lista: Array = linhas[linha]
			lista.sort()
			var de: int = lista[0]
			for i in range(1, lista.size() + 1):
				if i == lista.size() or int(lista[i]) != int(lista[i - 1]) + 1:
					out.append({"tipo": tipo, "linha": linha, "de": de, "ate": int(lista[i - 1])})
					if i < lista.size():
						de = lista[i]
	return out


func _vizinha_direta(c: Vector2i) -> bool:
	for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		if ilha.has(c + d):
			return true
	return false


func _casa(trecho: Dictionary, ao_longo: float) -> Vector2:
	if trecho["tipo"]["eixo"] == "x":
		return Vector2(ao_longo, float(trecho["linha"]))
	return Vector2(float(trecho["linha"]), ao_longo)


## Ponto do trecho: `ao_longo` no eixo dele e `recuo` casas para dentro da ilha.
func _ponto(trecho: Dictionary, ao_longo: float, recuo: float) -> Vector2:
	return _casa(trecho, ao_longo) + Vector2(trecho["tipo"]["normal"]) * recuo


## Lado da ilha em frente à posição do trecho (JOGO, MARCO ou 0).
func _lado(trecho: Dictionary, ao_longo: float) -> int:
	var n: Vector2i = trecho["tipo"]["normal"]
	var c := Vector2i(_casa(trecho, roundf(ao_longo))) + n
	var lateral := Vector2i(absi(n.y), absi(n.x))
	for v: Vector2i in [c, c - lateral, c + lateral]:
		if ilha.has(v):
			return int(ilha[v])
	return 0


func _perto_da_entrada(trecho: Dictionary, ao_longo: float, folga: float) -> bool:
	for e: Vector2i in _entradas:
		var na_linha := e.y if trecho["tipo"]["eixo"] == "x" else e.x
		var pos := e.x if trecho["tipo"]["eixo"] == "x" else e.y
		if na_linha == int(trecho["linha"]) and absf(float(pos) - ao_longo) < folga:
			return true
	return false


func _vestir_moldura() -> void:
	var postes: Array = []   # [prioridade, casa, peça, grupo]
	var regras_entrada: Dictionary = _regras["entrada"]
	var folga_entrada := float(regras_entrada["folga"])
	for t: Dictionary in _trechos():
		var lado: Dictionary = _regras["atras"] if t["tipo"]["atras"] else _regras["frente"]
		var eixo_o := origem.x if t["tipo"]["eixo"] == "x" else origem.y
		var marcos: Array[int] = [int(t["de"])]
		# divisas no meio do trecho, longe das pontas (senão o poste fica colado no do canto)
		for g in range(int(t["de"]) + 2, int(t["ate"]) - 1):
			if posmod(g - eixo_o, _tamanho_pedaco) == 0 and _lado(t, g) == JOGO:
				marcos.append(g)
		if int(t["ate"]) > int(t["de"]):
			marcos.append(int(t["ate"]))
		for g in marcos:
			if _perto_da_entrada(t, g, folga_entrada):
				continue
			var divisa := posmod(g - eixo_o, _tamanho_pedaco) == 0 and _lado(t, g) == JOGO
			var peca: String = lado["divisa"] if divisa else lado["ponta"]
			var prioridade := 0 if divisa and t["tipo"]["atras"] else (1 if t["tipo"]["atras"] else 2)
			postes.append([prioridade, Vector2i(_casa(t, g)), peca, "atras" if t["tipo"]["atras"] else "frente"])
		var seq := 0
		for i in marcos.size() - 1:
			var de := float(marcos[i])
			var ate := float(marcos[i + 1])
			if t["tipo"]["atras"]:
				_vestir_atras(t, de, ate, folga_entrada)
			else:
				seq = _vestir_frente(t, de, ate, seq, folga_entrada)
	_por_postes(postes)
	for e: Vector2i in _ordenadas(_entradas):
		var ao: Vector2 = _entradas[e]
		var para_ilha := Vector2.ZERO
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			if ilha.has(e + d):
				para_ilha = Vector2(d)
		var lado_px := float(regras_entrada["lado"])
		var recuo := float(regras_entrada["recuo"])
		_por("entrada", regras_entrada["peca"], Vector2(e) - ao * lado_px + para_ilha * recuo)
		_por("entrada", regras_entrada["peca"], Vector2(e) + ao * lado_px + para_ilha * recuo)


## Um poste por canto: a torre da divisa de trás ganha, depois o pilar de trás, depois o da frente; poste em casa
## vizinha (inclusive na diagonal) de outro já posto fica de fora, para não sair um colado no outro nos degraus.
func _por_postes(postes: Array) -> void:
	postes.sort_custom(func(a: Array, b: Array) -> bool:
		var ca: Vector2i = a[1]
		var cb: Vector2i = b[1]
		if a[0] != b[0]:
			return a[0] < b[0]
		return ca.y < cb.y or (ca.y == cb.y and ca.x < cb.x))
	var postos: Array[Vector2i] = []
	for p: Array in postes:
		var casa: Vector2i = p[1]
		var perto := false
		for q in postos:
			if absi(q.x - casa.x) <= 1 and absi(q.y - casa.y) <= 1:
				perto = true
				break
		if not perto:
			postos.append(casa)
			_por(p[3], p[2], Vector2(casa))


func _virar(t: Dictionary, virar: bool) -> bool:
	return virar if t["tipo"]["eixo"] == "x" else not virar


func _vestir_atras(t: Dictionary, de: float, ate: float, folga_entrada: float) -> void:
	var r: Dictionary = _regras["atras"]
	var b: Dictionary = r["borda"]
	var comp := ate - de
	if comp < 1.5:
		return
	# mureta contínua: da primeira à última posição, com passo de no máximo `passoMax`
	var ini := de + float(b["inicio"])
	var fim := ate - float(b["comprimento"])
	var posicoes: Array[float] = [ini]
	if fim > ini:
		var n := ceili((fim - ini) / float(b["passoMax"]))
		posicoes.clear()
		for k in n + 1:
			posicoes.append(lerpf(ini, fim, float(k) / n))
	for p in posicoes:
		if _perto_da_entrada(t, p + 1.9, 2.0 + folga_entrada):
			continue
		_por("atras", b["peca"], _ponto(t, p, float(b["recuo"])), _virar(t, bool(b["virar"])))
	# um grupo de enfeites por trecho (atrás do marco, só ciprestes)
	var lista: Array
	if _lado(t, (de + ate) * 0.5) == MARCO:
		lista = r["atrasDoMarco"]
	else:
		var eixo_o := origem.x if t["tipo"]["eixo"] == "x" else origem.y
		var grupos: Array = r["grupos"]
		var idx := posmod(floori((de - eixo_o) / _tamanho_pedaco) + (0 if t["tipo"]["eixo"] == "x" else 1), grupos.size())
		lista = grupos[idx]
	for e: Array in lista:
		var off := float(e[1])
		if off < 0.8 or off > comp - 0.8:
			continue
		if _perto_da_entrada(t, de + off, folga_entrada):
			continue
		_por("atras", e[0], _ponto(t, de + off, float(e[2])), _virar(t, bool(e[3])))


func _vestir_frente(t: Dictionary, de: float, ate: float, seq: int, folga_entrada: float) -> int:
	var r: Dictionary = _regras["frente"]
	var lista: Array = r["sequencia"]
	var p := de + float(r["inicio"])
	while p <= ate - float(r["folga"]):
		if not _perto_da_entrada(t, p, folga_entrada):
			var e: Array = lista[posmod(seq, lista.size())]
			_por("frente", e[0], _ponto(t, p, float(r["recuo"])), _virar(t, bool(e[1])))
			seq += 1
		p += float(r["passo"])
	return seq


# ------------------------------------------------------------------ detalhes chatos de chão
const FLORES := ["flor_branca", "flor_azul", "petalas"]
## Arestas do losango (vizinho -> dois vértices, em pixels a partir do centro da casa).
const ARESTAS := {
	Vector2i(1, 0): [Vector2(24, 0), Vector2(0, 12)],
	Vector2i(0, 1): [Vector2(0, 12), Vector2(-24, 0)],
	Vector2i(-1, 0): [Vector2(-24, 0), Vector2(0, -12)],
	Vector2i(0, -1): [Vector2(0, -12), Vector2(24, 0)],
}


func _detalhes() -> void:
	var r: Dictionary = _regras["chao"]
	var semente := int(_regras["semente"])
	for c: Vector2i in _ordenadas(_chao()):
		if not e_livre(c):
			continue
		var rng := RandomNumberGenerator.new()
		rng.seed = hash([semente, c.x, c.y])
		var centro := para_tela(Vector2(c))
		# franja de tufos na beira do caminho
		for d: Vector2i in ARESTAS:
			if not caminho.has(c + d) or praca.has(c + d):
				continue
			var a: Vector2 = ARESTAS[d][0]
			var b: Vector2 = ARESTAS[d][1]
			for t in [0.25, 0.5, 0.75]:
				if rng.randf() < float(r["chanceFranja"]):
					var nome := "tufo" if rng.randf() < 0.8 else "pedrinha"
					detalhes.append([nome, (centro + a.lerp(b, t) * 0.72).round()])
		# moitas de flores, mais densas na moldura e nas manchas claras
		var na_moldura := moldura.has(c)
		var quantos: Array = r["floresMoldura"] if na_moldura else r["floresJogo"]
		var n := int(quantos[rng.randi_range(0, quantos.size() - 1)])
		if not na_moldura and mancha(centro) > float(r["manchaFlorida"]):
			n += int(r["extraFlorida"])
		var flor: String = FLORES[rng.randi_range(0, FLORES.size() - 1)]
		for i in n:
			var nome := flor
			if rng.randf() >= 0.65:
				nome = "tufo" if rng.randf() < 0.75 else "pedrinha"
			detalhes.append([nome, centro + Vector2(rng.randi_range(-11, 11), rng.randi_range(-4, 4))])
		if rng.randf() < float(r["chanceLaje"]):
			detalhes.append(["laje_solta", centro + Vector2(rng.randi_range(-6, 6), rng.randi_range(-3, 3))])


## Chaves (Vector2i) em ordem fixa: y, depois x.
static func _ordenadas(d: Dictionary) -> Array:
	var out := d.keys()
	out.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y or (a.y == b.y and a.x < b.x))
	return out
