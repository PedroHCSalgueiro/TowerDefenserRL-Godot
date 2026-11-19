extends "res://dev/prototipos/valcoroa/teste_ilha.gd"
## Teste dos heróis novos do PixelLab (Sir Aldric e Lyra, versões v3 e standard) em cima da ilha, ao lado dos atuais.
## Cada novo fica numa casa de construir vizinha a um herói atual. Tecla D gira os novos pelas 8 direções.
## O jogo não muda.

const NOVOS := ["aldric_v3", "aldric_standard", "lyra_v3", "lyra_standard"]
const DIRECOES := ["south", "south-east", "east", "north-east", "north", "north-west", "west", "south-west"]
const VIZINHAS := [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(-1, 0), Vector2i(0, -1), Vector2i(2, 0), Vector2i(0, 2)]

var _dir := 1
var _novos: Array[Sprite2D] = []


## Com --todos: os 40 heróis v3 espalhados pelas casas de construir, na ordem das regiões.
const TODOS := [
	"aldric", "lyra", "tomas", "brom", "selene", "wulf", "mabel", "isolde",
	"bart", "ruby", "anchor", "morgana", "pena", "kraus", "zuri", "nerea",
	"bolt", "vapora", "caldeira", "tic", "greta", "volta", "engrena", "ferro",
	"morn", "nyx", "acolito", "ossos", "vex", "agatha", "grim", "lich",
	"dorian", "iliria", "amunet", "ciclope", "pitia", "sigrun", "tritao", "kallia",
]


func _por_herois() -> void:
	super._por_herois()
	_novos.clear()
	if "--todos" in OS.get_cmdline_user_args():
		_por_todos()
		_aplicar_direcao()
		return
	var o := vista.layout.origem
	var usadas := {}
	for e in HEROIS:
		usadas[o + Vector2i(int(e[1]), int(e[2]))] = true
	# dois grupos: perto dos heróis 0..3 (esquerda) e 4..7 (direita), um novo de cada versão em cada grupo
	for g in 2:
		for i in NOVOS.size():
			var e: Array = HEROIS[g * 4 + i]
			var base := o + Vector2i(int(e[1]), int(e[2]))
			for v: Vector2i in VIZINHAS:
				var casa := base + v
				if usadas.has(casa) or not map.can_place_tower(casa):
					continue
				usadas[casa] = true
				var s := Sprite2D.new()
				s.name = "HeroiNovo%d_%d" % [g, i]
				s.centered = false
				s.set_meta("versao", NOVOS[i])
				s.position = IlhaLayout.para_tela(Vector2(casa)).round()
				vista.mundo.add_child(s)
				_novos.append(s)
				break
	_aplicar_direcao()


func _por_todos() -> void:
	var o := vista.layout.origem
	var usadas := {}
	for e in HEROIS:
		usadas[o + Vector2i(int(e[1]), int(e[2]))] = true
	var casas: Array[Vector2i] = []
	for c: Vector2i in vista.layout.ilha:
		# uma casa sim, outra não, para os sprites não se cobrirem
		if posmod(c.x, 2) == 0 and posmod(c.y, 2) == 0 and not usadas.has(c) and map.can_place_tower(c):
			casas.append(c)
	casas.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.x < b.x or (a.x == b.x and a.y < b.y))
	for i in mini(TODOS.size(), casas.size()):
		var s := Sprite2D.new()
		s.name = "HeroiNovo_%s" % TODOS[i]
		s.centered = false
		s.set_meta("versao", TODOS[i] + "_v3")
		s.position = IlhaLayout.para_tela(Vector2(casas[i])).round()
		vista.mundo.add_child(s)
		_novos.append(s)
	if casas.size() < TODOS.size():
		push_warning("só %d casas livres para %d heróis" % [casas.size(), TODOS.size()])


func _aplicar_direcao() -> void:
	for s in _novos:
		var tex: Texture2D = load("res://dev/prototipos/valcoroa/pixellab/%s/%s.png" % [s.get_meta("versao"), DIRECOES[_dir]])
		s.texture = tex
		# pés (base do desenho, no meio) na posição da casa, como os heróis atuais
		var r := tex.get_image().get_used_rect()
		s.offset = -Vector2(r.position.x + r.size.x / 2, r.end.y)


func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventKey and ev.pressed and (ev as InputEventKey).keycode == KEY_D:
		_dir = (_dir + 1) % DIRECOES.size()
		_aplicar_direcao()
		return
	super._unhandled_input(ev)
