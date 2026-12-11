class_name GatilhosView
extends Node2D
## Efeitos dos gatilhos no mundo 2D, a partir dos modelos de `TriggerFx`:
##
## - pulso (linha que some) do herói que disparou até o destino, na cor da classe;
## - brilho no herói que disparou um gatilho visível (`TorresView.flash`);
## - "Cadeia xN!" sobre o herói que começou a cadeia, com um anel no pé enquanto ela dura; a do núcleo sobre o núcleo;
## - números de dano agregados por efeito (liga e desliga com N).
##
## Os anéis ficam no chão (este nó); os pulsos, por cima de tudo. Os textos ficam numa camada de interface por
## baixo dos painéis, presos ao ponto do mundo: dentro do mundo ampliado pela câmera sairiam borrados.

const PX := AjudasView.PX
const UNIDADE := TorresView.ARTE_POR_UNIDADE

var _cfg: Dictionary
var _towers: TowerData
var _torres: TorresView
var _nucleo := Vector2.ZERO
var _altura_nucleo := 0.0
var _pulses: TriggerFx.PulseModel
var _numbers: TriggerFx.DamageNumberModel
var _chains: TriggerFx.ChainModel
var _ring_cfg: Dictionary
var _linhas: Node2D
var _texto: CanvasLayer
var _label_pool: Array[Label] = []
var _label_at: Array[Vector2] = []
var _label_shown: Array[Dictionary] = []
var _number_pool: Array[Label] = []
var _number_at: Array[Vector2] = []
var _number_owner: Array[int] = []
var _tower_info := {}
var _time_ms := 0.0
## Anéis das cadeias a desenhar: [centro (pixel), raio (casas)]
var _aneis: Array = []


## `texto_layer`: índice da camada dos textos (acima do mundo, abaixo da interface).
func setup(map: SimMap, towers: TowerData, torres: TorresView, altura_nucleo: float, texto_layer: int) -> void:
	_cfg = RenderConfig.data()["triggerFx"]
	_towers = towers
	_torres = torres
	_nucleo = IlhaLayout.para_tela(Vector2(map.nexus))
	_altura_nucleo = altura_nucleo
	_pulses = TriggerFx.PulseModel.new(_cfg["pulse"])
	_numbers = TriggerFx.DamageNumberModel.new(_cfg["numbers"])
	_chains = TriggerFx.ChainModel.new(_cfg["chain"])
	_ring_cfg = _cfg["chain"]["ring"]
	_linhas = Node2D.new()
	_linhas.name = "Pulsos"
	_linhas.z_as_relative = false
	_linhas.z_index = 115
	_linhas.draw.connect(_desenhar_pulsos)
	add_child(_linhas)
	_texto = CanvasLayer.new()
	_texto.name = "TextosDosGatilhos"
	_texto.layer = texto_layer
	add_child(_texto)
	var chain: Dictionary = _cfg["chain"]
	for i in int(chain["maxLabels"]):
		_label_pool.append(_make_label(chain, 2))
		_label_at.append(Vector2.ZERO)
		_label_shown.append({"chain_id": 0, "length": 0, "at_ms": 0.0})
	var numbers: Dictionary = _cfg["numbers"]
	for i in int(numbers["maxActive"]):
		_number_pool.append(_make_label(numbers, 1))
		_number_at.append(Vector2.ZERO)
		_number_owner.append(0)


func _make_label(style: Dictionary, priority: int) -> Label:
	var label := Label.new()
	var settings := LabelSettings.new()
	settings.font_size = int(style["fontSize"])
	settings.font_color = RenderConfig.color(style["color"])
	settings.outline_color = RenderConfig.color(style["strokeColor"])
	settings.outline_size = int(style["strokeWidth"])
	label.label_settings = settings
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.z_index = priority
	label.visible = false
	_texto.add_child(label)
	return label


## Liga ou desliga os números de dano (tecla N); devolve o estado novo.
func toggle_numbers() -> bool:
	return _numbers.toggle()


## Liga ou desliga os números de dano (opção do jogador, no começo da run ou pelo menu).
func set_numbers(on: bool) -> void:
	if _numbers.enabled != on:
		_numbers.toggle()


func handle_events(state: Object, events: Array) -> void:
	_tower_info.clear()
	for tower: Tower in state.towers:
		_tower_info[tower.id] = {"x": float(tower.x), "y": float(tower.y), "color": RenderConfig.effect_color(_towers, tower.type)}
	if events.is_empty():
		return
	_pulses.add(events, func(id: int) -> Dictionary: return _tower_info.get(id, {}))
	_numbers.add(events)
	_chains.add(events)
	for id in TriggerFx.flashed_towers(events):
		_torres.flash(id)


## `delta_ms` = 0 com o jogo congelado.
func draw(state: Object, delta_ms: float) -> void:
	_time_ms += delta_ms
	var live := {}
	for chain: TriggerState.ChainRecord in state.triggers.chains:
		live[chain.id] = true
	_chains.advance(delta_ms, live)
	_draw_chains()
	_draw_numbers()
	_place_texts()
	queue_redraw()
	_linhas.queue_redraw()
	_pulses.advance(delta_ms)
	_numbers.advance(delta_ms)


func _desenhar_pulsos() -> void:
	var cfg: Dictionary = _cfg["pulse"]
	var w := maxf(1.0, float(cfg["lineWidth"]) * PX * 1.6)
	var de_alt := Vector2(0, 0.55 * UNIDADE)
	var para_alt := Vector2(0, 0.35 * UNIDADE)
	for p in _pulses.pulses:
		var c := p.color
		c.a = float(cfg["alpha"]) * maxf(0.0, p.ms_left / float(cfg["durationMs"]))
		_linhas.draw_line(IlhaLayout.para_tela(p.from) - de_alt, IlhaLayout.para_tela(p.to) - para_alt, c, w)


func _draw() -> void:
	var cor := RenderConfig.color(_ring_cfg["color"], _ring_cfg["alpha"])
	for a: Array in _aneis:
		var pts := AjudasView.elipse(a[0], float(a[1]))
		pts.append(pts[0])
		draw_polyline(pts, cor, float(_ring_cfg["lineWidth"]))


func _draw_chains() -> void:
	var chain_cfg: Dictionary = _cfg["chain"]
	var labels := _chains.labels()
	_aneis.clear()
	for i in _label_pool.size():
		var text := _label_pool[i]
		var label: TriggerFx.ChainLabel = labels[i] if i < labels.size() else null
		var pe: Variant = null
		if label != null and label.origin_tower_id != null:
			pe = _torres.posicao(label.origin_tower_id)
		if label == null or (label.origin_tower_id != null and pe == null):
			text.visible = false
			continue
		var anchor: Vector2
		if pe != null:
			# acima das estrelas
			anchor = pe - Vector2(0, _torres.altura_estrelas(label.origin_tower_id) + float(chain_cfg["offsetY"]) * PX)
			var pulse := 1.0
			if label.alive:
				pulse = 1.0 + float(_ring_cfg["pulseScale"]) * sin(_time_ms / float(_ring_cfg["pulseMs"]) * TAU)
			_aneis.append([pe, float(_ring_cfg["radius"]) * pulse])
		else:
			anchor = _nucleo - Vector2(0, _altura_nucleo + float(chain_cfg["nexusOffsetY"]) * PX)
		var shown: Dictionary = _label_shown[i]
		if shown["chain_id"] != label.chain_id or (shown["length"] != label.length \
				and _time_ms - shown["at_ms"] >= float(chain_cfg["labelRefreshMs"])):
			shown["chain_id"] = label.chain_id
			shown["length"] = label.length
			shown["at_ms"] = _time_ms
			text.text = String(chain_cfg["text"]).replace("{n}", str(label.length))
		_label_at[i] = anchor
		text.modulate.a = 1.0 if label.alive else 0.6
		text.visible = true


## Cada número fica preso a um texto do pool enquanto vive: o texto é feito uma vez só.
func _draw_numbers() -> void:
	var cfg: Dictionary = _cfg["numbers"]
	var rise := float(cfg["risePx"]) * PX * 1.5
	var alive := {}
	for n in _numbers.numbers:
		alive[n.id] = true
	for i in _number_owner.size():
		if _number_owner[i] != 0 and not alive.has(_number_owner[i]):
			_number_owner[i] = 0
			_number_pool[i].visible = false
	for n in _numbers.numbers:
		var slot := _number_owner.find(n.id)
		if slot < 0:
			slot = _number_owner.find(0)
			if slot < 0:
				continue
			_number_owner[slot] = n.id
			_number_pool[slot].text = str(roundi(n.value))
			_number_pool[slot].visible = true
		var life := maxf(0.0, n.ms_left / float(cfg["durationMs"]))
		_number_at[slot] = IlhaLayout.para_tela(n.at) - Vector2(0, 0.6 * UNIDADE + rise * (1.0 - life))
		_number_pool[slot].modulate.a = life


## Põe cada texto visível sobre o ponto dele no mundo (centrado), em pixels inteiros da tela.
func _place_texts() -> void:
	var xf := get_canvas_transform()
	for pair: Array in [[_label_pool, _label_at], [_number_pool, _number_at]]:
		var labels: Array[Label] = pair[0]
		var points: Array[Vector2] = pair[1]
		for i in labels.size():
			var label := labels[i]
			if label.visible:
				label.size = label.get_minimum_size()
				label.position = (xf * points[i] - label.size * 0.5).round()
