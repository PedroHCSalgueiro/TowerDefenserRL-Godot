extends GutTest
## Castelo do Valcoroa numa peça só (`castelo_valcoroa`, gerado por `tools/arte/gerar_tiles_2d.py`): a muralha é desenhada por
## código na diagonal exata da casa, então a base dela desce 1 px a cada 2, sem o degrau de 3 px que aparecia a cada
## trecho quando ela era montada com a peça do Gemini (que desce 0,466 px por pixel). O pé da peça é o pé do portão.

const PASTA := "res://assets/cenario/valcoroa/mapa2d/"


func test_muralha_da_frente_desce_um_pixel_a_cada_dois_sem_degrau() -> void:
	var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PASTA + "mapa2d.json"))
	var info: Dictionary = meta["pecas"]["castelo_valcoroa"]
	var px := int(info["pe"][0])
	var py := int(info["pe"][1])
	var img := Image.load_from_file(ProjectSettings.globalize_path(PASTA + "pecas/castelo_valcoroa.png"))
	assert_eq(img.get_width(), int(info["tamanho"][0]), "tamanho do json bate com a imagem")
	# da ponta esquerda até antes da torre esquerda do portão (pé a 47 px do portão, 37 de raio) só há muralha: a base de
	# cada coluna fica na linha que passa pelo pé do portão
	var colunas := 0
	for x in range(0, px - 90):
		var base := -1
		for y in range(img.get_height() - 1, -1, -1):
			if img.get_pixel(x, y).a > 0.0:
				base = y
				break
		assert_eq(base, py + floori((x - px) / 2.0), "coluna %d fora da linha da muralha" % x)
		colunas += 1
	assert_gt(colunas, 200, "um trecho comprido de muralha conferido")
