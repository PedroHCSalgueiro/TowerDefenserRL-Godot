class_name TorresView
extends Node2D
## Heróis (torres) no mundo 2D: lê `state.towers` e o evento `towerFired`; não implementa regras do jogo.
##
## Usa as folhas em pixel de `towers.models.<tipo>.sprites` (`Idle.png` e `Attack.png`, as mesmas do jogo 3D),
## sempre na linha de repouso (`restYawDegrees`): ainda não vira para o alvo. Torre sem folha não aparece.

var _mundo: Node2D
var _models: Dictionary
var _hero_cfg: Dictionary
## tipo -> {"quadros": SpriteFrames, "offset": Vector2} ({} se não houver folha)
var _folhas := {}
## id da torre -> AnimatedSprite2D
var _nos := {}


func setup(mundo: Node2D) -> void:
	_mundo = mundo
	var towers: Dictionary = RenderConfig.data()["towers"]
	_models = towers.get("models", {})
	_hero_cfg = towers["heroSprites"]


func handle_events(events: Array) -> void:
	for e: Dictionary in events:
		if e["type"] != "towerFired":
			continue
		var s: AnimatedSprite2D = _nos.get(int(e["towerId"]))
		if s != null:
			s.play("attack")


func draw(state: Object) -> void:
	var vistas := {}
	for tower: Tower in state.towers:
		vistas[tower.id] = true
		var s: AnimatedSprite2D = _nos.get(tower.id)
		if s == null:
			s = _novo(tower.type)
			if s == null:
				continue
			_nos[tower.id] = s
		s.position = IlhaLayout.para_tela(Vector2(tower.x, tower.y)).round()
	for id: int in _nos.keys():
		if not vistas.has(id):
			(_nos[id] as Node).queue_free()
			_nos.erase(id)


func _novo(tipo: String) -> AnimatedSprite2D:
	var f := _folha(tipo)
	if f.is_empty():
		return null
	var s := AnimatedSprite2D.new()
	s.sprite_frames = f["quadros"]
	s.centered = false
	s.offset = f["offset"]
	s.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	s.animation_finished.connect(s.play.bind("idle"))
	_mundo.add_child(s)
	s.play("idle")
	return s


func _folha(tipo: String) -> Dictionary:
	if _folhas.has(tipo):
		return _folhas[tipo]
	_folhas[tipo] = {}
	var model: Dictionary = _models.get(tipo, {})
	var pasta: String = model.get("sprites", "")
	if pasta == "" or not FileAccess.file_exists(pasta + "meta.json"):
		return {}
	var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(pasta + "meta.json"))
	var idle: Texture2D = load(pasta + "Idle.png")
	var attack: Texture2D = load(pasta + "Attack.png")
	var cel := float(meta["cell"])
	# linha de repouso: a de ângulo mais perto de `restYawDegrees`
	var rest := float(model.get("restYawDegrees", 45.0))
	var linha := 0
	var angulos: Array = meta["angles"]
	for i in angulos.size():
		if absf(angle_difference(deg_to_rad(float(angulos[i])), deg_to_rad(rest))) < absf(angle_difference(deg_to_rad(float(angulos[linha])), deg_to_rad(rest))):
			linha = i
	var q := SpriteFrames.new()
	q.remove_animation("default")
	q.add_animation("idle")
	q.set_animation_speed("idle", float(_hero_cfg["idleFps"]))
	q.add_animation("attack")
	q.set_animation_loop("attack", false)
	q.set_animation_speed("attack", float(_hero_cfg["attackFps"]))
	for c in int(meta["cols"]):
		q.add_frame("idle", _celula(idle, c, linha, cel))
		q.add_frame("attack", _celula(attack, c, linha, cel))
	_folhas[tipo] = {"quadros": q, "offset": -Vector2(roundf(float(meta["anchor"][0])), roundf(float(meta["anchor"][1])))}
	return _folhas[tipo]


static func _celula(folha: Texture2D, col: int, linha: int, cel: float) -> AtlasTexture:
	var a := AtlasTexture.new()
	a.atlas = folha
	a.region = Rect2(col * cel, linha * cel, cel, cel)
	return a
