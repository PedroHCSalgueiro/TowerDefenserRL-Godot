# Script padrao de previa de cena (Passo 5 e Passo 6 da docs/receita-de-cena.md).
# Veste marco + base + 2 pedacos pelas regras da secao 3 da receita:
# 1. Area de jogo limpa (apenas detalhes chatos de chao nas casas livres).
# 2. Moldura de 1 casa em volta da ilha (fora da area de jogo).
# 3. Atras (lados de cima da tela): mureta, pilares de canto, pecas altas e enfeites em grupos.
# 4. Na frente (lados de baixo da tela): saia de pedra com musgo e apenas enfeites baixos esparsos.
# Uso: python previa_cena.py [saida.png]

import json, random, sys, os
import numpy as np
from PIL import Image, ImageDraw

R = "E:/Programacao/Jogos/TD RogueLite/"
J = R + "TowerDefenserRL-Godot/"
A = J + "assets/cenario/valcoroa/mapa2d/"
PX = R + "Arte/pixellab/"

W, H = 1520, 960
OX, OY = 520, 395
VAZIO = (27, 36, 64, 255)   # #1b2440 (cor do vazio da FICHA.md)

meta = json.load(open(A + "mapa2d.json", encoding="utf-8"))
atlas = Image.open(A + "chao.png").convert("RGBA")
TILES = meta["chao"]["tiles"]
exp = json.load(open(J + "data/expansion.json", encoding="utf-8"))


def P(x, z):
    return (OX + 24 * (x - z), OY + 12 * (x + z))


def img(p, espelha=False):
    im = Image.open(p).convert("RGBA")
    return im.transpose(Image.FLIP_LEFT_RIGHT) if espelha else im


def pe(im, k=3):
    b = im.getbbox()
    return ((b[0] + b[2]) / 2, b[3] - k)


def casas_caminho(pontos, dx=0, dz=0):
    out = []
    for (x0, z0), (x1, z1) in zip(pontos, pontos[1:]):
        n = max(abs(x1 - x0), abs(z1 - z0))
        for i in range(n + 1):
            c = (x0 + (x1 - x0) * i // n + dx, z0 + (z1 - z0) * i // n + dz)
            if c not in out:
                out.append(c)
    return out


# ---------- 1. Planta do mapa: Marco + Base (11x11) + 2 Pedacos (11x11 cada) ----------
molde_s = next(m for m in exp["molds"] if m["id"] == "s")
molde_u = next(m for m in exp["molds"] if m["id"] == "u")

# Nucleo = primeiro ponto da base, em frente a porta do castelo (data/expansion.json)
NUCLEO = tuple(exp["base"][0])
caminho = (
    casas_caminho(exp["base"], 0, 0)
    + casas_caminho(molde_s["points"], 11, 0)
    + casas_caminho(molde_u["points"], 22, 0)
)
cam_set = set(caminho)

# Area de jogo: base (0..10) + pedaco 1 (11..21) + pedaco 2 (22..32), z em 0..10
area_jogo = {(x, z) for x in range(0, 33) for z in range(0, 11)}

# Bloco do marco atras da base: MESMA faixa z = 0..10 (uma coisa so, sem degrau!)
marco_chao = {(x, z) for x in range(-10, 0) for z in range(0, 11)}
praca_lajes = {(x, z) for x in range(-3, 0) for z in range(1, 8)}

# Moldura de 1 casa em volta da ilha inteira (Regra 2 da receita: x de -11 a 33, z de -1 a 11)
nucleo_ilha = area_jogo | marco_chao
moldura = {
    (x + dx, z + dz)
    for (x, z) in nucleo_ilha
    for dx in (-1, 0, 1)
    for dz in (-1, 0, 1)
} - nucleo_ilha
chao_total = nucleo_ilha | moldura


# ---------- 2. Gerador de saia de pedra com musgo e 6 detalhes de chao (Passo 5) ----------
parede_raw = np.asarray(Image.open(J + "assets/cenario/valcoroa/parede_c.png").convert("RGB")).astype(float)
lum = parede_raw @ np.array([0.3, 0.59, 0.11])
lo, hi = np.percentile(lum, [1, 99])
t_norm = np.clip((lum - lo) / max(hi - lo, 1), 0, 1) ** 0.85
rampa_pedra = np.array([[52, 56, 64], [84, 90, 98], [116, 122, 128], [148, 152, 154], [178, 180, 176]], float)
idx = np.clip(t_norm * (len(rampa_pedra) - 1), 0, len(rampa_pedra) - 1.001)
i0 = idx.astype(int)
f = (idx - i0)[..., None]
tex_pedra = rampa_pedra[i0] * (1 - f) + rampa_pedra[i0 + 1] * f


def desenha_saia(tela, sx, sy, lado, var=0, skirt_h=16):
    tint = np.array([1.0, 0.99, 0.95]) if lado == "z" else np.array([0.72, 0.74, 0.80])
    rim_c = np.array([196, 194, 182]) * tint
    musgo_c = np.array([82, 134, 68]) * tint
    PH, PW = tex_pedra.shape[:2]
    u_base = (var * 24) % PW
    for dx in range(24):
        x = (sx - 24 + dx) if lado == "z" else (sx + dx)
        y_top = (sy + dx // 2) if lado == "z" else (sy + 12 - (dx + 1) // 2)
        if not (0 <= x < W):
            continue
        u = (u_base + dx) % PW
        moss_len = 2 + ((u * 7 + dx * 3) % 4) if ((u + dx) % 3 != 0) else 1
        for dy in range(skirt_h):
            y = y_top + dy
            if not (0 <= y < H):
                continue
            if dy < 2:
                cor = rim_c
            elif dy < 2 + moss_len:
                cor = musgo_c * (0.9 if dy == 2 else 0.78)
            else:
                v = (PH - 1 - (dy % PH)) % PH
                cor = tex_pedra[v, u] * tint
                if dy >= skirt_h - 2 and ((u * 5 + dy) % 3 == 0):
                    cor = cor * np.array([0.65, 0.85, 0.65])
                if dy == skirt_h - 1:
                    cor = cor * 0.55
            tela.putpixel((x, y), (int(np.clip(cor[0], 0, 255)), int(np.clip(cor[1], 0, 255)), int(np.clip(cor[2], 0, 255)), 255))


def gera_detalhes():
    det = {}
    im = Image.new("RGBA", (12, 10), (0, 0, 0, 0))
    for x, y, c in [(5,6,(72,130,54)), (6,6,(72,130,54)), (4,5,(86,148,64)), (7,5,(86,148,64)),
                    (5,4,(245,242,232)), (4,4,(235,230,218)), (6,4,(235,230,218)), (5,3,(248,246,238)), (5,5,(225,220,208)),
                    (5,4,(245,205,70)), (8,6,(245,242,232)), (8,5,(245,205,70)), (9,6,(230,225,215))]:
        im.putpixel((x, y), c + (255,))
    det["flor_branca"] = im

    im = Image.new("RGBA", (12, 10), (0, 0, 0, 0))
    for x, y, c in [(5,6,(72,130,54)), (6,6,(72,130,54)), (4,5,(86,148,64)), (7,5,(86,148,64)),
                    (4,4,(80,130,220)), (6,4,(80,130,220)), (5,3,(105,155,240)), (5,5,(65,110,195)), (5,4,(245,210,80)),
                    (8,5,(95,145,230)), (7,6,(70,115,200)), (8,6,(245,210,80))]:
        im.putpixel((x, y), c + (255,))
    det["flor_azul"] = im

    im = Image.new("RGBA", (12, 10), (0, 0, 0, 0))
    for x, y, c in [(4,7,(68,122,50)), (5,7,(68,122,50)), (6,7,(68,122,50)), (7,7,(68,122,50)),
                    (3,6,(84,146,62)), (5,6,(96,162,72)), (6,6,(84,146,62)), (8,6,(84,146,62)),
                    (3,5,(108,176,82)), (5,5,(118,186,90)), (7,5,(108,176,82)), (5,4,(130,196,98))]:
        im.putpixel((x, y), c + (255,))
    det["tufo_grama"] = im

    im = Image.new("RGBA", (12, 10), (0, 0, 0, 0))
    for x, y, c in [(4,6,(95,98,104)), (5,6,(95,98,104)), (6,6,(95,98,104)),
                    (4,5,(148,152,156)), (5,5,(168,172,174)), (6,5,(132,136,142)),
                    (5,4,(192,194,192)), (8,6,(110,114,120)), (8,5,(164,168,170))]:
        im.putpixel((x, y), c + (255,))
    det["pedrinha"] = im

    im = Image.new("RGBA", (14, 10), (0, 0, 0, 0))
    for x, y, c in [(3,5,(242,238,225)), (4,5,(225,220,205)), (7,4,(100,150,235)), (8,4,(80,125,210)),
                    (6,6,(245,215,90)), (9,6,(242,238,225)), (10,5,(100,150,235))]:
        im.putpixel((x, y), c + (255,))
    det["petalas"] = im

    im = Image.new("RGBA", (14, 10), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.polygon([(7, 3), (11, 5), (7, 7), (3, 5)], fill=(210, 198, 170, 255), outline=(130, 118, 98, 255))
    im.putpixel((6, 4), (232, 222, 196, 255))
    im.putpixel((7, 4), (232, 222, 196, 255))
    det["laje_solta"] = im
    return list(det.values())


detalhes_lista = gera_detalhes()


# ---------- 3. Desenho do chao e da saia ----------
tela = Image.new("RGBA", (W, H), VAZIO)
rnd = random.Random(42)


# Ruido suave em coordenadas de tela: manchas de grama mais clara/escura (so na grama)
def ruido_suave(seed, passo):
    g = np.random.default_rng(seed).random((H // passo + 3, W // passo + 3))
    ys, xs = np.mgrid[0:H, 0:W] / passo
    y0, x0 = ys.astype(int), xs.astype(int)
    fy, fx = ys - y0, xs - x0
    fy, fx = fy * fy * (3 - 2 * fy), fx * fx * (3 - 2 * fx)
    a = g[y0, x0] * (1 - fx) + g[y0, x0 + 1] * fx
    b = g[y0 + 1, x0] * (1 - fx) + g[y0 + 1, x0 + 1] * fx
    return a * (1 - fy) + b * fy


manchas = 0.65 * ruido_suave(7, 70) + 0.35 * ruido_suave(11, 26)   # 0..1
manchas = (manchas - manchas.mean()) / (manchas.std() * 3)          # ~ -1..1
TINT_CLARO = np.array([1.10, 1.10, 0.92])   # grama ensolarada, puxa para o amarelo
TINT_ESCURO = np.array([0.84, 0.90, 0.88])  # grama densa, puxa para o azul


def tinge_grama(tile, x0, y0):
    a = np.asarray(tile).astype(float)
    m = np.clip(manchas[max(y0, 0):y0 + 24, max(x0, 0):x0 + 48], -1, 1)
    if m.shape != a.shape[:2]:
        return tile
    k = m[..., None]
    fator = np.where(k > 0, 1 + (TINT_CLARO - 1) * k, 1 + (TINT_ESCURO - 1) * (-k))
    a[..., :3] = np.clip(a[..., :3] * fator, 0, 255)
    return Image.fromarray(a.astype(np.uint8), "RGBA")


def livre(c):
    return c in chao_total and c not in cam_set and c not in praca_lajes and c != NUCLEO


for s in range(-30, 80):
    for x in range(-20, 45):
        z = s - x
        if (x, z) not in chao_total:
            continue
        sx, sy = P(x, z)
        if (x, z) in praca_lajes or (x, z) == NUCLEO:
            nome = "laje_%d_%d" % (x % 4, z % 4)
        elif (x, z) in cam_set:
            viz = lambda c: c in cam_set or c in praca_lajes
            m = 1 * viz((x + 1, z)) + 2 * viz((x - 1, z)) + 4 * viz((x, z + 1)) + 8 * viz((x, z - 1))
            nome = "caminho_m%d_%d_%d" % (m, x % 4, z % 4)
        else:
            nome = "grama_%d_%d" % (x % 4, z % 4)
        c, r = TILES[nome]
        tile = atlas.crop((c * 48, r * 24, c * 48 + 48, r * 24 + 24))
        if nome.startswith("grama"):
            tile = tinge_grama(tile, sx - 24, sy - 12)
        tela.alpha_composite(tile, (sx - 24, sy - 12))

        # Saia do bloco nas bordas da frente (+x e +z) (Regra 4)
        if (x + 1, z) not in chao_total:
            desenha_saia(tela, sx, sy, "x", z)
        if (x, z + 1) not in chao_total:
            desenha_saia(tela, sx, sy, "z", x)

# Segunda passada: detalhes chatos de chao (Regra 1: nao ocupam casa, nao escondem o caminho)
flores = detalhes_lista[:2] + [detalhes_lista[4]]
tufo, pedrinha = detalhes_lista[2], detalhes_lista[3]
# Arestas do losango: vizinho -> (vertice A, vertice B) relativos ao centro
ARESTAS = {(1, 0): ((24, 0), (0, 12)), (0, 1): ((0, 12), (-24, 0)),
           (-1, 0): ((-24, 0), (0, -12)), (0, -1): ((0, -12), (24, 0))}


def carimba(d_im, px, py):
    tela.alpha_composite(d_im, (int(px - d_im.width // 2), int(py - d_im.height // 2 - 2)))


for s in range(-30, 80):
    for x in range(-20, 45):
        z = s - x
        if not livre((x, z)):
            continue
        sx, sy = P(x, z)
        na_moldura = (x, z) in moldura
        # Franja de tufos na beira do caminho (lado da grama)
        for (dx, dz), ((ax, ay), (bx, by)) in ARESTAS.items():
            if (x + dx, z + dz) in cam_set:
                for t in (0.25, 0.5, 0.75):
                    if rnd.random() < 0.7:
                        px = sx + (ax + (bx - ax) * t) * 0.72
                        py = sy + (ay + (by - ay) * t) * 0.72
                        carimba(tufo if rnd.random() < 0.8 else pedrinha, px, py)
        # Moitas de flores: mais densas na moldura, em grupos na area de jogo
        n = rnd.choice((2, 3, 3, 4)) if na_moldura else (rnd.choice((0, 0, 1, 1, 2, 3)))
        if not na_moldura and manchas[min(max(sy, 0), H - 1), min(max(sx, 0), W - 1)] > 0.25:
            n += 2   # manchas claras viram campinhos floridos
        flor = flores[rnd.randrange(len(flores))]
        for _ in range(n):
            d_im = flor if rnd.random() < 0.65 else (tufo if rnd.random() < 0.75 else pedrinha)
            carimba(d_im, sx + rnd.randint(-11, 11), sy + rnd.randint(-4, 4))
        if rnd.random() < 0.06:
            carimba(detalhes_lista[5], sx + rnd.randint(-6, 6), sy + rnd.randint(-3, 3))


# ---------- 4. Carregar pecas do Marco, Nucleo e Kit da Moldura aprovado ----------
castelo = img(PX + "testes/castelo_marco/r3_s7_recorte.png")
cristal = img(PX + "v5/cristal.png")
heroi = img(J + "assets/personagens/sir-aldric/pixel/Idle.png").crop((0, 0, 64, 64))

# Kit da moldura aprovado (14 pecas)
mureta_z = img(PX + "v1/mureta.png")               # corre ao longo de z (borda esquerda-cima)
mureta_x = img(PX + "v1/mureta.png", True)         # corre ao longo de x (borda direita-cima)
pilar_tocha = img(PX + "v4/pilar_tocha_41.png")
torre_vigia = img(PX + "v4/torre_vigia_iso_51.png")
estatua = img(PX + "v4/estatua_iso_52.png")
estatua_esq = img(PX + "v4/estatua_iso_52.png", True)
cipreste = img(PX + "v3/cipreste.png")
estandarte = img(PX + "v4/estandarte_iso_52.png")

fonte = img(PX + "v3/fonte.png")
canteiro = img(PX + "v1/canteiro.png")
canteiro_x = img(PX + "v1/canteiro.png", True)
sebe = img(PX + "v1/sebe.png")
braseiro = img(PX + "v4/braseiro_iso_51.png")
banco_z = img(PX + "v4/banco_pedra_41.png")
banco_x = img(PX + "v4/banco_pedra_41.png", True)
barril_caixa = img(PX + "v5/bau_62.png")      # bau real de marmore e ouro
urna = img(PX + "v5/urna_62.png")
carroca = img(PX + "v5/carruagem.png")
poste = img(PX + "v4/poste_iso_51.png")

pecas_cena = []   # (profundidade, imagem, ponto_ancora, alvo_tela)


def poe(im, ponto, x, z, bias=0.0):
    pecas_cena.append((x + z + bias, im, ponto, P(x, z)))


# ---------- 5. Vestir o Marco e a Entrada do Marco ----------
# Castelo centralizado no bloco do marco (x=-10..-4, z=2..8 -> quina da frente em (-3.5, 8.5))
poe(castelo, (235, 453), -3.5, 8.5, bias=0.2)

# Entrada do marco: praca de lajes (x=-3..-1, z=1..7) com 2 estatuas de guarda ladeando a escada e 2 estandartes reais
poe(estatua, pe(estatua, 4), -2.4, 2.2, bias=1.5)
poe(estatua, pe(estatua, 4), -2.4, 6.2, bias=1.5)
poe(estandarte, pe(estandarte, 3), -1.2, 1.4, bias=1.0)
poe(estandarte, pe(estandarte, 3), -1.2, 7.2, bias=1.0)
poe(braseiro, pe(braseiro, 4), -0.4, 3.6)
poe(braseiro, pe(braseiro, 4), -0.4, 6.4)

# Nucleo em frente a porta
poe(cristal, pe(cristal, 6), float(NUCLEO[0]), float(NUCLEO[1]))


# ---------- 6. Vestir a Moldura de Tras e de Cima-Esquerda (Regra 3: uma linha continua so!) ----------
# Borda de cima-esquerda (x = -11, z de -1 a 11)
poe(pilar_tocha, pe(pilar_tocha, 5), -11.0, -1.0, bias=-2.0)
for zs in (-0.5, 3.5, 6.5):
    poe(mureta_z, (125, 34.5), -11.2, zs, bias=-3.0)
poe(pilar_tocha, pe(pilar_tocha, 5), -11.0, 10.8, bias=-0.5)
poe(cipreste, pe(cipreste, 4), -10.5, 0.2, bias=-1.5)
poe(cipreste, pe(cipreste, 4), -10.5, 9.6, bias=-0.2)

# Borda de tras continua de ponta a ponta (z = -1, x de -11 a 33)
poe(pilar_tocha, pe(pilar_tocha, 5), -11.0, -1.0, bias=-0.2)
for xp in (0.0, 11.0, 22.0, 33.0):   # torres de muralha encaixadas na mureta, nas divisas dos pedacos
    poe(torre_vigia, pe(torre_vigia, 8), xp, -1.0, bias=-0.2)

for xs in (-9.8, -5.8, -3.6, 1.0, 5.0, 7.2, 12.0, 16.0, 18.2, 23.0, 27.0, 29.2):
    poe(mureta_x, (18, 34.5), xs, -1.25, bias=-0.8)

poe(cipreste, pe(cipreste, 4), -5.5, -0.7, bias=-1.5)
poe(cipreste, pe(cipreste, 4), -1.8, -0.7, bias=-1.5)

# Pecas altas e cantinhos com motivo na moldura de tras (z = -0.7)
# Bloco Base (x = 0..10): jardim real com fonte, ciprestes, banco e canteiro
poe(urna, pe(urna, 3), 1.4, -0.6)
poe(cipreste, pe(cipreste, 4), 2.2, -0.7)
poe(fonte, pe(fonte, 10), 4.5, -0.5)
poe(banco_x, pe(banco_x, 4), 6.4, -0.6)
poe(poste, pe(poste, 3), 7.6, -0.6)
poe(canteiro_x, pe(canteiro_x, 10), 9.2, -0.5)
poe(cipreste, pe(cipreste, 4), 10.4, -0.7)

# Pedaco 1 (x = 11..21): posto de guarda com torre de vigia, deposito de barris/carroca e estandarte
poe(urna, pe(urna, 3), 12.0, -0.6)
poe(barril_caixa, pe(barril_caixa, 5), 13.0, -0.5)
poe(carroca, pe(carroca, 6), 14.8, -0.5)
poe(poste, pe(poste, 3), 16.6, -0.6)
poe(sebe, pe(sebe, 10), 18.2, -0.5)
poe(estandarte, pe(estandarte, 3), 19.8, -0.6)
poe(cipreste, pe(cipreste, 4), 21.3, -0.7)

# Pedaco 2 (x = 22..32): alameda real com estatua, fonte, canteiros e torre no canto da ilha
poe(cipreste, pe(cipreste, 4), 22.8, -0.7)
poe(canteiro_x, pe(canteiro_x, 10), 24.4, -0.5)
poe(estatua, pe(estatua, 4), 26.2, -0.6)
poe(banco_x, pe(banco_x, 4), 27.8, -0.6)
poe(fonte, pe(fonte, 10), 29.8, -0.5)
poe(poste, pe(poste, 3), 31.4, -0.6)
poe(urna, pe(urna, 3), 32.0, -0.6)


# ---------- 7. Vestir a Moldura da Frente (lados de baixo da tela: Regra 4, continua de x=-11 a 33) ----------
# Lado de baixo-esquerda (z = 10.7, x de -10 a 32):
poe(sebe, pe(sebe, 10), -8.5, 10.7)
poe(canteiro, pe(canteiro, 10), -2.2, 10.7)
poe(pilar_tocha, pe(pilar_tocha, 5), 0.0, 10.8)
poe(sebe, pe(sebe, 10), 1.6, 10.7)
poe(canteiro, pe(canteiro, 10), 3.4, 10.7)
poe(banco_x, pe(banco_x, 4), 8.5, 10.7)
poe(pilar_tocha, pe(pilar_tocha, 5), 11.0, 10.8)
poe(canteiro, pe(canteiro, 10), 15.0, 10.7)
poe(sebe, pe(sebe, 10), 16.8, 10.7)
poe(pilar_tocha, pe(pilar_tocha, 5), 22.0, 10.8)
poe(barril_caixa, pe(barril_caixa, 5), 25.5, 10.7)
poe(banco_x, pe(banco_x, 4), 29.5, 10.7)
poe(pilar_tocha, pe(pilar_tocha, 5), 33.0, 10.8)

# Lado de baixo-direita (x = 33.2, z de 0 a 10, com a entrada dos inimigos em z = 5 guardada por braseiros):
poe(sebe, pe(sebe, 10), 33.1, 1.5)
poe(braseiro, pe(braseiro, 4), 33.1, 3.8)
poe(braseiro, pe(braseiro, 4), 33.1, 6.2)
poe(canteiro, pe(canteiro, 10), 33.1, 8.5)


# Preenchimento dos vaos da moldura (passo A: mais densidade sem sair da faixa de 1 casa)
# Atras: grupos encostados na mureta
for im, x in [(cipreste, 3.3), (cipreste, 15.9), (barril_caixa, 17.4),
              (cipreste, 20.6), (sebe, 23.6), (cipreste, 25.3), (cipreste, 28.7)]:
    k = {id(cipreste): 4, id(sebe): 10, id(barril_caixa): 5, id(canteiro_x): 10, id(urna): 3}[id(im)]
    poe(im, pe(im, k), x, -0.75 if im is cipreste else -0.55)
# Frente: so pecas baixas, em pares e trios
for im, x in [(canteiro, -6.6), (sebe, -4.6), (urna, 5.2), (sebe, 6.9), (sebe, 12.8),
              (canteiro, 18.6), (sebe, 20.3), (urna, 23.8), (sebe, 27.5), (canteiro, 31.3)]:
    poe(im, pe(im, 3 if im is urna else 10), x, 10.7)
poe(barril_caixa, pe(barril_caixa, 5), 9.9, 10.7)
poe(sebe, pe(sebe, 10), 33.1, 9.9)


# ---------- 8. Herois na area de jogo limpa (para referencia de escala e leitura do TD) ----------
for hx, hz in [(1, 3), (3, 6), (5, 5), (7, 4), (14, 4), (19, 6), (25, 3), (29, 7)]:
    poe(heroi, (32, 48), hx, hz)


# ---------- 9. Ordenacao por profundidade e composicao ----------
for _, im, ponto, alvo in sorted(pecas_cena, key=lambda t: t[0]):
    tela.alpha_composite(im, (round(alvo[0] - ponto[0]), round(alvo[1] - ponto[1])))

draw = ImageDraw.Draw(tela)
draw.text((20, 16), "PREVIA DA CENA COMPLETA - VALCOROA (PASSOS 5 E 6 DA RECEITA DE CENA)", fill=(255, 225, 130, 255))
draw.text((20, 32), "Marco (Castelo r3_s7 + Praca)  +  Base (11x11)  +  Pedaco 1 (Molde S, 11x11)  +  Pedaco 2 (Molde U, 11x11)", fill=(180, 200, 225, 255))
draw.text((20, 48), "Regras: Ilha s/ fundo (#1b2440) | Area de jogo 100% limpa | Moldura de 1 casa (mureta + altas atras; saia de pedra c/ musgo + baixos na frente)", fill=(140, 225, 160, 255))

saida = sys.argv[1] if len(sys.argv) > 1 else (PX + "previa_valcoroa_completa.png")
tela.convert("RGB").save(saida)
print("Saved:", saida, tela.size)
