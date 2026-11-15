# Registra no projeto as pecas aprovadas da cena do Valcoroa (Passo 7 da docs/receita-de-cena.md).
#
# - Copia as pecas escolhidas em Arte/pixellab/ para assets/cenario/valcoroa/ilha/pecas/.
# - Calcula o pe de cada peca (o ponto que toca o chao), do mesmo jeito que a previa aprovada
#   (tools/arte/previa_cena_valcoroa.py): meio da largura desenhada, k pixels acima da ultima linha.
# - Gera a saia de pedra com musgo (4 variantes de cada lado) e os 6 detalhes chatos de chao.
# - Escreve assets/cenario/valcoroa/ilha/ilha.json com tamanho e pe de cada peca.
#
# Uso: python tools/arte/gerar_ilha_valcoroa.py

import json
import os
import shutil

import numpy as np
from PIL import Image, ImageDraw

RAIZ = "E:/Programacao/Jogos/TD RogueLite/"
JOGO = RAIZ + "TowerDefenserRL-Godot/"
PX = RAIZ + "Arte/pixellab/"
SAIDA = JOGO + "assets/cenario/valcoroa/ilha/"

# nome -> (arquivo em Arte/pixellab, k = pixels acima da base do desenho, ou o pe exato [x, y])
PECAS = {
    "castelo": ("testes/castelo_marco/r3_s7_recorte.png", [235, 453]),
    "cristal": ("v5/cristal.png", 6),
    "mureta": ("v1/mureta.png", [125, 34]),
    "pilar_tocha": ("v4/pilar_tocha_41.png", 5),
    "torre": ("v4/torre_vigia_iso_51.png", 8),
    "estatua": ("v4/estatua_iso_52.png", 4),
    "cipreste": ("v3/cipreste.png", 4),
    "estandarte": ("v4/estandarte_iso_52.png", 3),
    "fonte": ("v3/fonte.png", 10),
    "canteiro": ("v1/canteiro.png", 10),
    "sebe": ("v1/sebe.png", 10),
    "braseiro": ("v4/braseiro_iso_51.png", 4),
    "banco": ("v4/banco_pedra_41.png", 4),
    "bau": ("v5/bau_62.png", 5),
    "urna": ("v5/urna_62.png", 3),
    "carruagem": ("v5/carruagem.png", 6),
    "poste": ("v4/poste_iso_51.png", 3),
}

SAIA_ALTURA = 16


def pe(im, k):
    if isinstance(k, list):
        return k
    b = im.getbbox()
    return [int((b[0] + b[2]) // 2), int(b[3] - k)]


# ---------------------------------------------------------------- saia de pedra com musgo
def textura_pedra():
    raw = np.asarray(Image.open(JOGO + "assets/cenario/valcoroa/parede_c.png").convert("RGB")).astype(float)
    lum = raw @ np.array([0.3, 0.59, 0.11])
    lo, hi = np.percentile(lum, [1, 99])
    t = np.clip((lum - lo) / max(hi - lo, 1), 0, 1) ** 0.85
    rampa = np.array([[52, 56, 64], [84, 90, 98], [116, 122, 128], [148, 152, 154], [178, 180, 176]], float)
    idx = np.clip(t * (len(rampa) - 1), 0, len(rampa) - 1.001)
    i0 = idx.astype(int)
    f = (idx - i0)[..., None]
    return rampa[i0] * (1 - f) + rampa[i0 + 1] * f


def saia(tex, lado, var):
    # Losango 48x24 com o centro em (24, 12): a saia do lado "x" (borda de baixo a direita) vai de (0, 12) a (24, 0)
    # a partir do centro; a do lado "z" (baixo a esquerda) de (-24, 0) a (0, 12). A imagem tem 24 x (12 + altura)
    # e o canto de cima a esquerda fica no centro da casa (lado "x") ou 24 px a esquerda dele (lado "z").
    im = Image.new("RGBA", (24, 12 + SAIA_ALTURA), (0, 0, 0, 0))
    tint = np.array([1.0, 0.99, 0.95]) if lado == "z" else np.array([0.72, 0.74, 0.80])
    rim_c = np.array([196, 194, 182]) * tint
    musgo_c = np.array([82, 134, 68]) * tint
    ph, pw = tex.shape[:2]
    u_base = (var * 24) % pw
    for dx in range(24):
        y_top = (dx // 2) if lado == "z" else (12 - (dx + 1) // 2)
        u = (u_base + dx) % pw
        musgo = 2 + ((u * 7 + dx * 3) % 4) if ((u + dx) % 3 != 0) else 1
        for dy in range(SAIA_ALTURA):
            if dy < 2:
                cor = rim_c
            elif dy < 2 + musgo:
                cor = musgo_c * (0.9 if dy == 2 else 0.78)
            else:
                v = (ph - 1 - (dy % ph)) % ph
                cor = tex[v, u] * tint
                if dy >= SAIA_ALTURA - 2 and ((u * 5 + dy) % 3 == 0):
                    cor = cor * np.array([0.65, 0.85, 0.65])
                if dy == SAIA_ALTURA - 1:
                    cor = cor * 0.55
            c = np.clip(cor, 0, 255).astype(int)
            im.putpixel((dx, y_top + dy), (int(c[0]), int(c[1]), int(c[2]), 255))
    return im


# ---------------------------------------------------------------- detalhes chatos de chao
def detalhes():
    def pontos(tam, lista):
        im = Image.new("RGBA", tam, (0, 0, 0, 0))
        for x, y, c in lista:
            im.putpixel((x, y), c + (255,))
        return im

    d = {}
    d["flor_branca"] = pontos((12, 10), [
        (5, 6, (72, 130, 54)), (6, 6, (72, 130, 54)), (4, 5, (86, 148, 64)), (7, 5, (86, 148, 64)),
        (5, 4, (245, 242, 232)), (4, 4, (235, 230, 218)), (6, 4, (235, 230, 218)), (5, 3, (248, 246, 238)),
        (5, 5, (225, 220, 208)), (5, 4, (245, 205, 70)), (8, 6, (245, 242, 232)), (8, 5, (245, 205, 70)),
        (9, 6, (230, 225, 215))])
    d["flor_azul"] = pontos((12, 10), [
        (5, 6, (72, 130, 54)), (6, 6, (72, 130, 54)), (4, 5, (86, 148, 64)), (7, 5, (86, 148, 64)),
        (4, 4, (80, 130, 220)), (6, 4, (80, 130, 220)), (5, 3, (105, 155, 240)), (5, 5, (65, 110, 195)),
        (5, 4, (245, 210, 80)), (8, 5, (95, 145, 230)), (7, 6, (70, 115, 200)), (8, 6, (245, 210, 80))])
    d["tufo"] = pontos((12, 10), [
        (4, 7, (68, 122, 50)), (5, 7, (68, 122, 50)), (6, 7, (68, 122, 50)), (7, 7, (68, 122, 50)),
        (3, 6, (84, 146, 62)), (5, 6, (96, 162, 72)), (6, 6, (84, 146, 62)), (8, 6, (84, 146, 62)),
        (3, 5, (108, 176, 82)), (5, 5, (118, 186, 90)), (7, 5, (108, 176, 82)), (5, 4, (130, 196, 98))])
    d["pedrinha"] = pontos((12, 10), [
        (4, 6, (95, 98, 104)), (5, 6, (95, 98, 104)), (6, 6, (95, 98, 104)),
        (4, 5, (148, 152, 156)), (5, 5, (168, 172, 174)), (6, 5, (132, 136, 142)),
        (5, 4, (192, 194, 192)), (8, 6, (110, 114, 120)), (8, 5, (164, 168, 170))])
    d["petalas"] = pontos((14, 10), [
        (3, 5, (242, 238, 225)), (4, 5, (225, 220, 205)), (7, 4, (100, 150, 235)), (8, 4, (80, 125, 210)),
        (6, 6, (245, 215, 90)), (9, 6, (242, 238, 225)), (10, 5, (100, 150, 235))])
    im = Image.new("RGBA", (14, 10), (0, 0, 0, 0))
    dr = ImageDraw.Draw(im)
    dr.polygon([(7, 3), (11, 5), (7, 7), (3, 5)], fill=(210, 198, 170, 255), outline=(130, 118, 98, 255))
    im.putpixel((6, 4), (232, 222, 196, 255))
    im.putpixel((7, 4), (232, 222, 196, 255))
    d["laje_solta"] = im
    return d


def main():
    os.makedirs(SAIDA + "pecas", exist_ok=True)
    os.makedirs(SAIDA + "saia", exist_ok=True)
    os.makedirs(SAIDA + "detalhes", exist_ok=True)
    meta = {"tile": [48, 24], "pecas": {}, "saia": {"altura": SAIA_ALTURA, "variantes": 4}, "detalhes": []}

    for nome, (arq, k) in PECAS.items():
        im = Image.open(PX + arq).convert("RGBA")
        destino = SAIDA + "pecas/" + nome + ".png"
        shutil.copyfile(PX + arq, destino)
        meta["pecas"][nome] = {"tamanho": [im.width, im.height], "pe": pe(im, k)}

    tex = textura_pedra()
    for lado in ("x", "z"):
        for v in range(4):
            saia(tex, lado, v).save(SAIDA + "saia/saia_%s_%d.png" % (lado, v))

    for nome, im in detalhes().items():
        im.save(SAIDA + "detalhes/" + nome + ".png")
        meta["detalhes"].append(nome)

    with open(SAIDA + "ilha.json", "w", encoding="utf-8") as f:
        json.dump(meta, f, ensure_ascii=False, indent=1)
    print("pecas:", len(meta["pecas"]), "| saia: 8 | detalhes:", len(meta["detalhes"]))


if __name__ == "__main__":
    main()
