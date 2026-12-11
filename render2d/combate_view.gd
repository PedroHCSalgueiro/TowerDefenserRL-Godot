class_name CombateView
extends Node2D
## Combate no mundo 2D: núcleo, projéteis e invocações. Só lê o estado e os eventos.
##
## - No chão (este nó, por baixo dos bonecos): as armadilhas e zonas (elipse do tamanho da área) e o anel que
##   cresce e some nas explosões em área.
## - No ar (`_ar`, por cima de tudo): os projéteis (interpolados entre ticks), a barra de vida e a linha do ataque
##   do núcleo, a torreta do Bolt, o grifo da Kallia e o esqueleto que anda pelo caminho.
##
## Tudo desenhado na hora (`_draw`), sem um nó por projétil: são centenas no fim do jogo.

## Pixels da arte por "pixel do Phaser" e por unidade (uma casa no chão; as alturas vêm em unidades).
const PX := AjudasView.PX
const UNIDADE := TorresView.ARTE_POR_UNIDADE

const CORES := {
	"caltrop": Color("#4b4f55"),
	"bear": Color("#c2631a"),
	"tentacle": Color("#1fb5a5"),
	"plague": Color("#7cb342"),
	"crater": Color("#6d4c41"),
	"sentinel": Color("#d9a441"),
	"griffin": Color("#ffb74d"),
	"skeleton": Color("#e6e0c8"),
}
## Tamanho da área desenhada em relação ao raio, por tipo.
const TAMANHO_AREA := {"caltrop": 0.6, "bear": 0.9, "tentacle": 1.0, "plague": 1.0, "crater": 1.0}

var _proj: Dictionary
var _nexus_cfg: Dictionary
var _nucleo := Vector2.ZERO
## Altura (pixels da arte) da barra de vida do núcleo acima dos pés do cristal.
var _altura_barra := 0.0
var _ar: Node2D
var _state: RunState
var _alpha := 1.0
## Anéis das explosões: [centro (pixel), raio (casas), ms que faltam]
var _aneis: Array = []
var _linha_ms := 0.0
var _linha_para := Vector2.ZERO


## `altura_nucleo`: altura do desenho do núcleo (pixels da arte), para a barra de vida ficar acima dele.
func setup(map: SimMap, altura_nucleo: float) -> void:
	var cfg := RenderConfig.data()
	_proj = cfg["projectiles"]
	_nexus_cfg = cfg["nexus"]
	_nucleo = IlhaLayout.para_tela(Vector2(map.nexus))
	_altura_barra = altura_nucleo + 6.0
	_ar = Node2D.new()
	_ar.name = "NoAr"
	_ar.z_as_relative = false
	_ar.z_index = 110
	_ar.draw.connect(_desenhar_ar)
	add_child(_ar)


## Explosões em área sem gatilho (as de gatilho têm o próprio efeito, menos as que pedem o anel) e o ataque do núcleo.
func handle_events(events: Array) -> void:
	for e: Dictionary in events:
		match e["type"]:
			"areaExploded":
				if not e["trigger"] or e.get("ring", false):
					_aneis.append([IlhaLayout.para_tela(Vector2(e["x"], e["y"])), float(e["radius"]), float(_proj["explosion"]["durationMs"])])
					if _aneis.size() > int(_proj["explosion"]["maxActive"]):
						_aneis.pop_front()
			"nexusFired":
				_linha_para = IlhaLayout.para_tela(Vector2(e["x"], e["y"]))
				_linha_ms = float(_nexus_cfg["attackLine"]["durationMs"])


## `delta_ms` = 0 com o jogo congelado.
func draw(state: RunState, alpha: float, delta_ms: float) -> void:
	_state = state
	_alpha = alpha
	_linha_ms = maxf(0.0, _linha_ms - delta_ms)
	var vivos: Array = []
	for a: Array in _aneis:
		a[2] -= delta_ms
		if a[2] > 0.0:
			vivos.append(a)
	_aneis = vivos
	queue_redraw()
	_ar.queue_redraw()


func _draw() -> void:
	if _state == null:
		return
	for trap: Trap in _state.traps:
		var tipo := _tipo(trap)
		if TAMANHO_AREA.has(tipo):
			var cor: Color = CORES[tipo]
			cor.a = 0.55 if tipo == "plague" or tipo == "crater" else 0.85
			draw_colored_polygon(AjudasView.elipse(IlhaLayout.para_tela(Vector2(trap.x, trap.y)), trap.radius * float(TAMANHO_AREA[tipo])), cor)
	var ex: Dictionary = _proj["explosion"]
	var duracao := float(ex["durationMs"])
	for a: Array in _aneis:
		var vida := float(a[2]) / duracao
		var cor := RenderConfig.color(ex["color"], float(ex["alpha"]) * vida)
		var pts := AjudasView.elipse(a[0], float(a[1]) * (1.0 - 0.6 * vida))
		pts.append(pts[0])
		draw_polyline(pts, cor, float(ex["lineWidth"]))


func _tipo(trap: Trap) -> String:
	if trap.kind == "sentinel" and trap.params.get("flying", false):
		return "griffin"
	return trap.kind


func _desenhar_ar() -> void:
	if _state == null:
		return
	# invocações de pé
	for trap: Trap in _state.traps:
		var tipo := _tipo(trap)
		var p := IlhaLayout.para_tela(Vector2(trap.x, trap.y)).round()
		match tipo:
			"sentinel":
				_ar.draw_rect(Rect2(p + Vector2(-4, -10), Vector2(8, 10)), CORES[tipo])
				_ar.draw_rect(Rect2(p + Vector2(-4, -10), Vector2(8, 10)), Color("#1d1f21"), false, 1.0)
			"griffin":
				_ar.draw_circle(p - Vector2(0, roundf(1.05 * UNIDADE)), 4.5, CORES[tipo])
			"skeleton":
				_ar.draw_circle(p - Vector2(0, 5), 3.5, CORES[tipo])
	# projéteis
	var cor := RenderConfig.color(_proj["color"])
	var raio := maxf(1.5, float(_proj["radius"]) * PX * 1.6)
	var altura := Vector2(0, roundf(0.45 * UNIDADE))
	for pr: Projectile in _state.projectiles.slots:
		if not pr.active:
			continue
		var g := Vector2(lerpf(pr.prev_x, pr.x, _alpha), lerpf(pr.prev_y, pr.y, _alpha))
		_ar.draw_circle(IlhaLayout.para_tela(g) - altura, raio, cor)
	# ataque do núcleo
	if _linha_ms > 0.0:
		var linha: Dictionary = _nexus_cfg["attackLine"]
		_ar.draw_line(_nucleo - Vector2(0, _altura_barra * 0.5), _linha_para - Vector2(0, 8),
				RenderConfig.color(linha["color"]), float(linha["width"]))
	# vida do núcleo
	var barra: Dictionary = _nexus_cfg["healthBar"]
	var w := roundf(float(barra["width"]) * PX)
	var h := maxf(2.0, roundf(float(barra["height"]) * PX))
	var canto := (_nucleo - Vector2(w * 0.5, _altura_barra)).round()
	var frac := clampf(_state.nexus.hp / float(_state.nexus.max_hp), 0.0, 1.0)
	_ar.draw_rect(Rect2(canto - Vector2.ONE, Vector2(w, h) + Vector2(2, 2)), Color("#1d1f21"))
	_ar.draw_rect(Rect2(canto, Vector2(w, h)), RenderConfig.color(barra["backColor"]))
	if frac > 0.0:
		_ar.draw_rect(Rect2(canto, Vector2(maxf(1.0, roundf(w * frac)), h)), RenderConfig.color(barra["fillColor"]))
