extends SceneTree
## Abre uma cena, espera alguns quadros e salva o print da tela (1280x720, como o jogo).
## Uso: godot --path . -s dev/prototipos/valcoroa/capturar.gd -- --cena=res://scenes/valcoroa.tscn --saida=C:/caminho/print.png

var _saida := ""
var _quadros := 0
var _espera := 20
var _serie := 0


func _initialize() -> void:
	var cena := "res://scenes/valcoroa.tscn"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--cena="):
			cena = a.trim_prefix("--cena=")
		elif a.begins_with("--saida="):
			_saida = a.trim_prefix("--saida=")
		elif a.begins_with("--tamanho="):
			# print maior que a tela do jogo, 1 pixel da tela = 1 pixel do print (sem esticar)
			var t := a.trim_prefix("--tamanho=").split("x")
			root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
			root.size = Vector2i(int(t[0]), int(t[1]))
		elif a.begins_with("--espera="):
			# quadros até o print (padrão 20)
			_espera = int(a.trim_prefix("--espera="))
		elif a.begins_with("--serie="):
			# salva mais N prints, um a cada 2 quadros: <saida>_1.png, <saida>_2.png...
			_serie = int(a.trim_prefix("--serie="))
	root.add_child((load(cena) as PackedScene).instantiate())


func _process(_delta: float) -> bool:
	_quadros += 1
	if _quadros < _espera:
		return false
	var n := (_quadros - _espera) / 2
	if (_quadros - _espera) % 2 == 0:
		var nome := _saida if n == 0 else _saida.get_basename() + "_%d.png" % n
		root.get_texture().get_image().save_png(nome)
	return n >= _serie
