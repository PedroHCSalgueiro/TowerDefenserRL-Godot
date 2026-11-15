extends SceneTree
## Abre uma cena, espera alguns quadros e salva o print da tela (1280x720, como o jogo).
## Uso: godot --path . -s dev/prototipos/valcoroa/capturar.gd -- --cena=res://scenes/valcoroa.tscn --saida=C:/caminho/print.png

var _saida := ""
var _quadros := 0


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
	root.add_child((load(cena) as PackedScene).instantiate())


func _process(_delta: float) -> bool:
	_quadros += 1
	if _quadros < 20:
		return false
	root.get_texture().get_image().save_png(_saida)
	return true
