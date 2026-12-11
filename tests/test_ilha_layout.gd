extends GutTest
## Planta da ilha 2D (`IlhaLayout`, regras da docs/receita-de-cena.md, seção 3) com o mapa de verdade
## (`data/expansion.json`) e as regras do Valcoroa (`data/cenario2d/valcoroa.json`).

const REGRAS := "res://data/cenario2d/valcoroa.json"
const ABERTURAS := [
	[],
	["0:direita:s", "0:direita:u"],
	["0:direita:s", "0:direita:u", "0:cima:reto"],
]

var regras: Dictionary
var dados: ExpansionData


func before_each() -> void:
	regras = JSON.parse_string(FileAccess.get_file_as_string(REGRAS))
	dados = ExpansionData.game_data()


func _mapa(aberturas: Array) -> SimMap:
	var m := dados.build_map()
	for id: String in aberturas:
		assert_true(Expansion.apply(m, null, dados, id), "abertura %s" % id)
	return m


## O ponto fica dentro (não na borda) de uma casa aberta do mapa?
func _dentro_de_casa_aberta(m: SimMap, pos: Vector2) -> bool:
	var c := Vector2i(roundi(pos.x), roundi(pos.y))
	return m.is_open(c) and absf(pos.x - c.x) < 0.5 - 1e-4 and absf(pos.y - c.y) < 0.5 - 1e-4


func test_area_de_jogo_fica_limpa() -> void:
	for ab: Array in ABERTURAS:
		var m := _mapa(ab)
		var l := IlhaLayout.montar(m, dados, regras)
		var fora := 0
		for p: Dictionary in l.pecas:
			if p["grupo"] == "marco":
				continue
			if _dentro_de_casa_aberta(m, p["pos"]):
				fora += 1
				print("peça na área de jogo: ", p)
		assert_eq(fora, 0, "nenhuma peça de pé dentro de casa de jogo (%s)" % [ab])
		assert_gt(l.pecas.size(), 20, "a moldura foi vestida")


func test_ilha_e_as_casas_abertas_mais_o_marco() -> void:
	var m := _mapa(ABERTURAS[2])
	var l := IlhaLayout.montar(m, dados, regras)
	var abertas := 0
	for y in m.height:
		for x in m.width:
			if m.is_open(Vector2i(x, y)):
				abertas += 1
				assert_eq(l.ilha.get(Vector2i(x, y), 0), IlhaLayout.JOGO)
	var jogo := 0
	var marco := 0
	for c: Vector2i in l.ilha:
		if l.ilha[c] == IlhaLayout.JOGO:
			jogo += 1
		else:
			marco += 1
			assert_lt(c.x, 0, "o marco fica atrás da base")
	assert_eq(jogo, abertas)
	assert_eq(marco, int(regras["marco"]["profundidade"]) * dados.piece_size)
	for c: Vector2i in l.moldura:
		assert_false(l.ilha.has(c))


func test_moldura_e_um_anel_de_uma_casa() -> void:
	var l := IlhaLayout.montar(_mapa(ABERTURAS[2]), dados, regras)
	for c: Vector2i in l.moldura:
		var encosta := false
		for dy in [-1, 0, 1]:
			for dx in [-1, 0, 1]:
				encosta = encosta or l.ilha.has(c + Vector2i(dx, dy))
		assert_true(encosta, "casa %s da moldura encosta na ilha" % c)


func test_nucleo_em_frente_ao_castelo() -> void:
	var m := _mapa([])
	var l := IlhaLayout.montar(m, dados, regras)
	var cristal := l.pecas.filter(func(p: Dictionary) -> bool: return p["peca"] == regras["nucleo"])
	assert_eq(cristal.size(), 1)
	assert_eq(cristal[0]["pos"], Vector2(m.nexus))
	assert_true(l.praca.has(m.nexus), "o núcleo fica na praça de lajes")
	var castelo := l.pecas.filter(func(p: Dictionary) -> bool: return p["peca"] == "castelo")
	assert_eq(castelo.size(), 1)
	assert_lt((castelo[0]["pos"] as Vector2).x, float(m.nexus.x), "castelo atrás do núcleo")


func test_estrada_sai_por_cada_entrada_com_braseiros() -> void:
	var m := _mapa(ABERTURAS[2])
	var l := IlhaLayout.montar(m, dados, regras)
	var e := m.entrance_cell(0)
	var saida := 0
	for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		if l.moldura.has(e + d) and l.caminho.has(e + d):
			saida += 1
	assert_eq(saida, 1, "a casa da moldura em frente à entrada vira caminho")
	var braseiros := l.pecas.filter(func(p: Dictionary) -> bool: return p["grupo"] == "entrada")
	assert_eq(braseiros.size(), 2 * m.entrance_count())


func test_mesma_semente_mesma_ilha() -> void:
	var a := IlhaLayout.montar(_mapa(ABERTURAS[1]), dados, regras)
	var b := IlhaLayout.montar(_mapa(ABERTURAS[1]), dados, regras)
	assert_eq(str(a.pecas), str(b.pecas))
	assert_eq(str(a.detalhes), str(b.detalhes))


func test_o_que_nao_mudou_continua_igual_quando_o_mapa_cresce() -> void:
	# a moldura de trás da base e do primeiro pedaço não muda quando um pedaço abre lá na frente
	var antes := IlhaLayout.montar(_mapa(ABERTURAS[1]), dados, regras)
	var depois := IlhaLayout.montar(_mapa(ABERTURAS[2]), dados, regras)
	var trecho := func(l: IlhaLayout) -> String:
		return str(l.pecas.filter(func(p: Dictionary) -> bool:
			return p["grupo"] == "atras" and (p["pos"] as Vector2).x < 21.0 and (p["pos"] as Vector2).y < float(l.origem.y)))
	assert_eq(trecho.call(depois), trecho.call(antes))
	assert_ne(str(depois.pecas), str(antes.pecas), "a parte nova foi vestida")


func test_da_tela_e_o_inverso_de_para_tela() -> void:
	for pos: Vector2 in [Vector2(0, 0), Vector2(3, 7), Vector2(-2.5, 4.25), Vector2(10, -1)]:
		assert_almost_eq(IlhaLayout.da_tela(IlhaLayout.para_tela(pos)), pos, Vector2(0.001, 0.001))
	# o centro e as pontas do losango (um pouco para dentro) ficam na casa
	var c := Vector2i(4, 6)
	var meio := IlhaLayout.para_tela(Vector2(c))
	for d: Vector2 in [Vector2.ZERO, Vector2(23, 0), Vector2(-23, 0), Vector2(0, 11), Vector2(0, -11)]:
		assert_eq(IlhaLayout.casa_da_tela(meio + d), c)
	assert_eq(IlhaLayout.casa_da_tela(meio + Vector2(25, 0)), c + Vector2i(1, -1), "passou da ponta direita")


func test_da_vista_bate_com_a_camera_3d() -> void:
	# a vista da câmera (casa de 96x48) é o dobro do pixel da arte, com a casa (0, 0) em (24, 12)
	assert_almost_eq(IlhaLayout.da_vista(Vector2.ZERO), Vector2(24, 12), Vector2(0.01, 0.01))
	var v := GroundProjection.view_px(3.0, 5.0)
	assert_almost_eq(IlhaLayout.da_vista(v), IlhaLayout.para_tela(Vector2(3, 5)), Vector2(0.01, 0.01))
	assert_almost_eq(IlhaLayout.da_vista(v) - IlhaLayout.da_vista(Vector2.ZERO), v / IlhaLayout.VISTA_POR_ARTE, Vector2(0.01, 0.01))
