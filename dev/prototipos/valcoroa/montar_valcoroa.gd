extends SceneTree
## Monta `scenes/valcoroa.tscn` (a cena do Reino de Valcoroa feita à mão) e salva o TileSet do chão como `.tres`.
## Não há regra de posicionamento: cada peça tem a posição em pixel da arte escolhida olhando o print, e a cena salva
## é um `.tscn` comum (nós de verdade), para ajustar no editor depois.
##
## A tela do jogo é 1280x720 com zoom 2: o print mostra 640x360 px da arte. A câmera fica em (320, 180), então uma
## posição (x, y) aqui é o pixel (2x, 2y) do print.
##
## Casas do chão (losango 48x24, diamond down): a casa (cx, cy) tem o centro em ((cx - cy) * 24 + 24, (cx + cy) * 12 + 12).
##
## Uso: godot --headless --path . -s dev/prototipos/valcoroa/montar_valcoroa.gd -- --ate=1   (monta até a etapa 1)

const PASTA := "res://assets/cenario/valcoroa/mapa2d/"
const TILESET := "res://assets/cenario/valcoroa/mapa2d/valcoroa_tileset.tres"
const SAIDA := "res://scenes/valcoroa.tscn"

var meta: Dictionary
var raiz: Node2D
var ate := 99


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--ate="):
			ate = int(a.trim_prefix("--ate="))
	meta = JSON.parse_string(FileAccess.get_file_as_string(PASTA + "mapa2d.json"))
	raiz = Node2D.new()
	raiz.name = "Valcoroa"
	raiz.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var ts := _tileset()
	# etapa 1: o chão de grama, cobrindo a tela inteira com sobra
	var chao := _camada("Chao", ts, -3)
	_grama(chao)
	# tudo o que fica de pé, ordenado pelo pé (Y-Sort); cada grupo também ordena, para os filhos se misturarem
	var mundo := _grupo(raiz, "Mundo")
	if ate >= 2:
		_castelo()
	if ate >= 3:
		_muros(_grupo(mundo, "Muros"))
	if ate >= 4:
		_caminho(_camada("Caminho", ts, -2))
	if ate >= 5:
		_nucleo_e_postes(_grupo(mundo, "Rota"))
	var jardim: Node2D = null
	if ate >= 6:
		jardim = _grupo(mundo, "Jardim")
		_pracas(chao, jardim)
	if ate >= 7:
		_enfeites(jardim)
	if ate >= 8:
		_arvores(_grupo(mundo, "Arvores"))
	if ate >= 9:
		_herois(_grupo(mundo, "Herois"))
	_camera()
	var cena := PackedScene.new()
	cena.pack(raiz)
	ResourceSaver.save(cena, SAIDA)
	print("cena salva até a etapa %d" % ate)
	raiz.free()
	quit()


# ------------------------------------------------------------------ apoio
## Adiciona `no` em `pai` e marca o dono (sem dono o nó não entra no .tscn).
func _add(pai: Node, no: Node) -> Node:
	pai.add_child(no)
	no.owner = raiz
	return no


## O TileSet do chão (isométrico 48x24, atlas `chao.png` com os tiles do mapa2d.json), salvo como .tres.
func _tileset() -> TileSet:
	var ts := TileSet.new()
	ts.tile_shape = TileSet.TILE_SHAPE_ISOMETRIC
	ts.tile_layout = TileSet.TILE_LAYOUT_DIAMOND_DOWN
	ts.tile_size = Vector2i(48, 24)
	var src := TileSetAtlasSource.new()
	src.texture = load(PASTA + "chao.png")
	src.texture_region_size = Vector2i(48, 24)
	ts.add_source(src, 0)
	for nome: String in meta["chao"]["tiles"]:
		var c: Array = meta["chao"]["tiles"][nome]
		src.create_tile(Vector2i(int(c[0]), int(c[1])))
	ResourceSaver.save(ts, TILESET)
	return ResourceLoader.load(TILESET, "", ResourceLoader.CACHE_MODE_REPLACE)


func _grupo(pai: Node, nome: String) -> Node2D:
	var g := Node2D.new()
	g.name = nome
	g.y_sort_enabled = true
	_add(pai, g)
	return g


## Peça de pé: `Sprite2D` com a origem no pé (o ponto onde ela toca o chão), então `pos` é esse ponto.
## Virada (`flip`), o desenho espelha em volta do pé.
func _peca(pai: Node, nome_no: String, peca: String, pos: Vector2, flip := false) -> Sprite2D:
	var info: Dictionary = meta["pecas"][peca]
	var pe := Vector2(float(info["pe"][0]) + float(info["ajuste"][0]), float(info["pe"][1]) + float(info["ajuste"][1]))
	var s := Sprite2D.new()
	s.name = nome_no
	s.texture = load(PASTA + "pecas/" + peca + ".png")
	s.centered = false
	s.offset = -pe
	if flip:
		s.flip_h = true
		s.offset.x = -(float(info["tamanho"][0]) - pe.x)
	s.position = pos
	_add(pai, s)
	return s


func _camada(nome: String, ts: TileSet, z: int) -> TileMapLayer:
	var l := TileMapLayer.new()
	l.name = nome
	l.tile_set = ts
	l.z_index = z
	_add(raiz, l)
	return l


func _tile(nome: String) -> Vector2i:
	var c: Array = meta["chao"]["tiles"][nome]
	return Vector2i(int(c[0]), int(c[1]))


## Casas cujo losango aparece na tela (com uma casa de sobra em volta).
func _casas_da_tela() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for u in range(-3, 29):          # u = cx - cy
		for v in range(-3, 32):      # v = cx + cy
			if (u + v) % 2 != 0:
				continue
			out.append(Vector2i((u + v) / 2, (v - u) / 2))
	return out


# ------------------------------------------------------------------ etapa 1: chão
## Grama contínua: a casa (cx, cy) usa o pedaço (cx mod 4, cy mod 4) da mesma textura, então não aparece emenda.
func _grama(chao: TileMapLayer) -> void:
	for c in _casas_da_tela():
		chao.set_cell(c, 0, _tile("grama_%d_%d" % [posmod(c.x, 4), posmod(c.y, 4)]))


# ------------------------------------------------------------------ etapa 2: castelo
## O castelo é uma peça só (`castelo_valcoroa`, montada por `tools/arte/gerar_tiles_2d.py`): as duas linhas de muralha
## desenhadas por código na diagonal exata da casa, sem emenda, com as torres do kit e o portão por cima. O pé da peça é
## o pé do portão (470, 172); a fachada passa por ele em y = x/2 - 63.
## Ele fica numa camada própria, atrás de tudo do jardim (z_index -1): uma peça comprida na diagonal tem um ponto só de
## ordenação, e no Y-Sort um herói perto da ponta esquerda da muralha (mais alta na tela) cairia atrás dela. Nada passa
## atrás do castelo, então a camada resolve. As árvores que ficam atrás do castelo entram na mesma camada.
const ARVORES_ATRAS := [
	["carvalho", 470, 36, false],
	["carvalho", 566, 64, true],
	["carvalho", 632, 110, false],
]


func _castelo() -> void:
	var c := Node2D.new()
	c.name = "Castelo"
	c.z_index = -1
	c.y_sort_enabled = true
	_add(raiz, c)
	_peca(c, "Castelo", "castelo_valcoroa", Vector2(470, 172))
	for i in ARVORES_ATRAS.size():
		var t: Array = ARVORES_ATRAS[i]
		_peca(c, "Carvalho%d" % (i + 1), t[0], Vector2(t[1], t[2]), t[3])


# ------------------------------------------------------------------ etapa 3: muros do jardim
## O jardim são as casas de cx 5 a 21 e cy -2 a 9 (a frente do castelo fica logo atrás da linha cy = -2). A mureta corre
## 0,14 casa por fora da borda: na esquerda em cx = 4,36, embaixo em cy = 9,64 (com o arco no vão da casa 13) e na
## direita em cx = 21,64, encostando na torre do canto.
const ARCO_CASA := 13


func _muros(m: Node2D) -> void:
	_mureta(m, "Esq", "z", 4.36, -2, 6, [])
	_mureta(m, "Frente", "x", 9.64, 0, 21, [ARCO_CASA])
	_mureta(m, "Dir", "z", 21.64, -2, 9, [])
	# o arco fica na linha da mureta de baixo, no meio do vão. O pé da peça (25, 72) é a base do pilar da frente; o meio
	# do vão, no chão, fica 6 px acima e à esquerda: o deslocamento põe o vão em cima da calçada
	_peca(m, "Arco", "arco_real", _ponto(ARCO_CASA, 9.64).round() + Vector2(6, 6))


## Centro (ou ponto com fração) da casa (cx, cy) em pixels da arte, alinhado com o TileMapLayer na posição (0, 0).
func _ponto(cx: float, cy: float) -> Vector2:
	return Vector2((cx - cy) * 24.0 + 24.0, (cx + cy) * 12.0 + 12.0)


## Trecho de mureta: uma peça por casa, ao longo de x (`eixo` "x", na linha cy = `linha`) ou de y ("z", na linha
## cx = `linha`), de `de` a `ate_k`. As casas de `vao` ficam sem peça (o arco tem os próprios pilares). Pilar nas pontas e
## a cada 2 casas, nunca colado no vão. As variantes 0-3 seguem a casa, para o tijolo continuar de uma peça para a outra.
func _mureta(pai: Node2D, nome: String, eixo: String, linha: float, de: int, ate_k: int, vao: Array) -> void:
	for k in range(de, ate_k + 1):
		if vao.has(k):
			continue
		var suf := ""
		if _pilar(k, de, ate_k, vao):
			suf += "a"
		if (k == ate_k or vao.has(k + 1)) and _pilar(k + 1, de, ate_k, vao):
			suf += "b"
		var peca := "mureta_%s_%d%s" % [eixo, posmod(k, 4), "" if suf == "" else "_" + suf]
		var at := _ponto(k, linha) if eixo == "x" else _ponto(linha, k)
		_peca(pai, "Mureta%s%d" % [nome, k + 10], peca, at.round())


func _pilar(b: int, de: int, ate_k: int, vao: Array) -> bool:
	if vao.has(b) or vao.has(b - 1):
		return false
	if b == de or b == ate_k + 1:
		return true
	return posmod(b - de, 2) == 0


# ------------------------------------------------------------------ etapa 4: caminho
## A rota do arco ao portão, em casas inteiras (pontas de cada reta). Antes do arco, a estrada que vem de fora; depois
## do núcleo (16, -2), a casa embaixo do portão, para a calçada entrar nele.
const ROTA := [Vector2i(13, 15), Vector2i(13, 7), Vector2i(17, 7), Vector2i(17, 3), Vector2i(9, 3), Vector2i(9, 0),
		Vector2i(16, 0), Vector2i(16, -3)]
const NUCLEO := Vector2i(16, -2)


## Casas da rota, uma a uma, na ordem.
func _casas_da_rota() -> Array[Vector2i]:
	var out: Array[Vector2i] = [ROTA[0]]
	for i in range(1, ROTA.size()):
		var d: Vector2i = (ROTA[i] - ROTA[i - 1]).sign()
		var c: Vector2i = ROTA[i - 1]
		while c != ROTA[i]:
			c += d
			out.append(c)
	return out


## Cada casa recebe o tile com borda onde a calçada não continua (máscara: 1 = +x, 2 = -x, 4 = +y, 8 = -y); a textura
## continua de uma casa para a outra (variante cx mod 4, cy mod 4).
func _caminho(cam: TileMapLayer) -> void:
	var casas := {}
	for c in _casas_da_rota():
		casas[c] = true
	for c: Vector2i in casas:
		var m := 0
		for par: Array in [[Vector2i(1, 0), 1], [Vector2i(-1, 0), 2], [Vector2i(0, 1), 4], [Vector2i(0, -1), 8]]:
			if casas.has(c + (par[0] as Vector2i)):
				m |= int(par[1])
		cam.set_cell(c, 0, _tile("caminho_m%d_%d_%d" % [m, posmod(c.x, 4), posmod(c.y, 4)]))


# ------------------------------------------------------------------ etapa 5: núcleo e postes
## Postes na grama, 0,65 casa fora do eixo do caminho (fora da calçada), sempre do lado de TRÁS da reta (acima das retas
## que descem para a direita, à esquerda das subidas): no isométrico, um poste do lado da frente sobe por cima da calçada
## na tela. A lâmpada pende 13 px para a direita do poste: espelhado quando o caminho fica à direita dele na tela, para a
## lâmpada ficar sempre sobre a grama. [casa x, casa y, espelhado]
const POSTES := [
	[14.0, 6.35, false],    # reta de baixo, atrás
	[15.8, 6.35, false],    # reta de baixo, atrás, antes da curva
	[11.0, 2.35, false],    # reta do meio, atrás
	[16.0, 2.35, false],    # reta do meio, atrás, perto da curva
	[11.0, -0.65, false],   # reta de cima, atrás (lado do castelo)
]


func _nucleo_e_postes(r: Node2D) -> void:
	_peca(r, "Nucleo", "altar_cristal", _ponto(NUCLEO.x, NUCLEO.y).round())
	_peca(r, "PilarCristalEsq", "pilar_cristal", _ponto(NUCLEO.x - 0.8, NUCLEO.y).round())
	_peca(r, "PilarCristalDir", "pilar_cristal", _ponto(NUCLEO.x + 0.8, NUCLEO.y).round())
	for i in POSTES.size():
		var p: Array = POSTES[i]
		_peca(r, "Poste%d" % (i + 1), "lanterna", _ponto(p[0], p[1]).round(), p[2])


# ------------------------------------------------------------------ etapa 6: praças com fonte
## Duas praças de laje 2x2 com a fonte no meio, nos gramados dos lados, como na referência: a de cima à esquerda (entre
## a mureta da esquerda e a subida da esquerda) e a de baixo à direita (entre a subida da direita e a mureta da
## direita). Cada uma tem uma casa de grama de folga para o caminho e para o muro. [canto x, canto y] (2x2 a partir dele)
const PRACAS := [Vector2i(6, 0), Vector2i(19, 4)]


func _pracas(chao: TileMapLayer, j: Node2D) -> void:
	for i in PRACAS.size():
		var c0: Vector2i = PRACAS[i]
		for dy in 2:
			for dx in 2:
				var c := c0 + Vector2i(dx, dy)
				chao.set_cell(c, 0, _tile("laje_%d_%d" % [posmod(c.x, 4), posmod(c.y, 4)]))
		_peca(j, "Fonte%d" % (i + 1), "fonte", _ponto(c0.x + 0.5, c0.y + 0.5).round())


# ------------------------------------------------------------------ etapa 7: enfeites do jardim
## Canteiros e sebes encostados por dentro dos muros de TRÁS (a mureta da esquerda e o pé do castelo): ali eles aparecem
## inteiros na frente do muro. Por dentro dos muros da frente (o de baixo e o da direita) a mureta fica entre a peça e a
## câmera e a esconde pela metade, como se a peça estivesse em cima do muro: ali o enfeite fica de fora (as árvores).
## O canteiro e a sebe correm em x; espelhados na mureta que corre em y. [peça, casa x, casa y, espelhado]
const ENFEITES := [
	# mureta da esquerda (corre em y)
	["canteiro", 4.85, -1.0, true],
	["sebe", 4.85, 2.6, true],
	["canteiro", 4.85, 4.6, true],
	# pé do castelo: canteiro à esquerda e a estátua encostada na torre esquerda do portão
	["canteiro", 8.0, -1.75, false],
	["estatua", 12.4, -1.9, false],
]


func _enfeites(j: Node2D) -> void:
	for i in ENFEITES.size():
		var e: Array = ENFEITES[i]
		_peca(j, "%s%d" % [String(e[0]).capitalize(), i + 1], e[0], _ponto(e[1], e[2]).round(), e[3])


# ------------------------------------------------------------------ etapa 8: árvores de fora
## A mata emoldura o jardim por fora, sem cobrir o caminho, a estrada de fora, o arco nem as praças: ciprestes e
## carvalhos atrás da mureta da esquerda e árvores e arbustos na frente dos muros de baixo, nos cantos (as copas atrás do
## castelo ficam na camada dele, em ARVORES_ATRAS). Posição em pixel (fora do jardim não há casa de jogo). [peça, x, y, espelhado]
const ARVORES := [
	# atrás da mureta da esquerda (canto de cima à esquerda)
	["carvalho", 26, 44, false],
	["cipreste", 70, 84, false],
	["cipreste", 100, 70, true],
	["carvalho", 132, 30, true],
	["cipreste", 20, 112, true],
	# frente da mureta de baixo: um cipreste à esquerda da estrada, o resto à direita do arco
	["cipreste", 14, 296, false],
	["arbusto_branco", 196, 352, false],
	["carvalho", 240, 400, true],
	# frente da mureta da direita
	["cipreste", 470, 362, false],
	["carvalho", 536, 354, false],
	["carvalho", 612, 356, true],
]


func _arvores(a: Node2D) -> void:
	for i in ARVORES.size():
		var t: Array = ARVORES[i]
		_peca(a, "%s%d" % [String(t[0]).capitalize(), i + 1], t[0], Vector2(t[1], t[2]), t[3])


# ------------------------------------------------------------------ etapa 9: heróis
## Os heróis são as torres do jogo: cada um numa casa de construir encostada no caminho, longe de poste e fonte.
## [id, casa x, casa y]
const HEROIS := [
	["sir-aldric", 16, 5],   # dentro da volta de baixo, ao lado da subida da direita
	["lyra", 13, 1],         # na volta de cima, entre as duas retas
	["tomas", 19, 2],        # gramado da direita, acima da praça
	["brom", 11, 5],         # gramado da esquerda, na boca da volta de baixo
]


func _herois(h: Node2D) -> void:
	for e: Array in HEROIS:
		var pasta := "res://assets/personagens/%s/pixel/" % e[0]
		var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(pasta + "meta.json"))
		var folha: Texture2D = load(pasta + "Idle.png")
		var cel := int(info["cell"])
		var quadros := SpriteFrames.new()
		quadros.set_animation_speed("default", 8)
		for f in int(info["cols"]):
			var a := AtlasTexture.new()
			a.atlas = folha
			a.region = Rect2(f * cel, cel, cel, cel)     # 2ª linha da folha (o mesmo ângulo da cena antiga)
			quadros.add_frame("default", a)
		var s := AnimatedSprite2D.new()
		s.name = String(e[0]).capitalize().replace(" ", "")
		s.sprite_frames = quadros
		s.autoplay = "default"
		s.centered = false
		s.offset = -Vector2(roundf(float(info["anchor"][0])), roundf(float(info["anchor"][1])))
		s.position = _ponto(e[1], e[2]).round()
		_add(h, s)


func _camera() -> void:
	var cam := Camera2D.new()
	cam.name = "Camera2D"
	cam.zoom = Vector2(2, 2)
	cam.position = Vector2(320, 180)
	_add(raiz, cam)
