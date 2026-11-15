"""Prepara os assets do mapa 2D a partir das artes que já existem. Não desenha arte nova: só reduz, recorta e projeta no
isométrico 2:1 (e desenha por código o chão, a mureta e a muralha comprida do castelo).

Uso (da raiz do repositório): python tools/arte/gerar_tiles_2d.py [--bioma=valcoroa|costa-rubra]
Precisa de numpy e Pillow, e dos recortes nativos das peças em `Arte/cenario/<bioma>/recortes/` (arte de trabalho, fora
do repositório; ver CLAUDE.md e o LEIA-ME.md de lá). Texturas de parede vêm de `assets/cenario/valcoroa/`. O jogo não
precisa deste script para rodar: os arquivos gerados ficam no repositório; ele só serve para gerar tudo de novo.

Biomas (`TEMAS`):
- "valcoroa" (padrão): o castelo e o jardim do Reino de Valcoroa, de dia (cena `scenes/valcoroa.tscn`). Saída em
  assets/cenario/valcoroa/mapa2d/, só com o que a cena usa:
  - chao.png: atlas de losangos 48x24 (grama contínua 4x4, calçada com bordas por máscara de vizinhos, lajes);
  - pecas/<nome>.png: as peças do Gemini (VALCOROA_ALVO), a mureta do jardim desenhada aqui e o castelo inteiro
    (`castelo_valcoroa`: a muralha desenhada na diagonal exata, com as torres e o portão por cima);
  - mapa2d.json: posição de cada tile no atlas e, de cada peça, tamanho e ponto do pé.
- "costa-rubra": a região costeira (saída em assets/cenario/costa-rubra/mapa2d/), com as texturas de Valcoroa
  recoloridas: lajes de pedra úmida verde-azulada, passarela de tábuas molhadas, areia escura, capim costeiro, muralha de
  pedra úmida com limo no pé, e cristal do núcleo e redemoinho do portal em turquesa-marinho; leva também a saia
  (borda.png) e a muralha em tiles (muralha.png).
"""
import json, os, sys, collections
import numpy as np
from PIL import Image

BIOMA = "valcoroa"
for _arg in sys.argv[1:]:
    if _arg.startswith("--bioma="):
        BIOMA = _arg.split("=", 1)[1]

# assets/cenario/ do repositório (este arquivo fica em tools/arte/) e os recortes na pasta de arte, ao lado do repositório
JOGO = os.path.join(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))), "assets", "cenario").replace("\\", "/") + "/"
# os recortes de cada bioma ficam em Arte/cenario/<bioma>/recortes
_BASE_REC = BIOMA
ARTE = os.path.normpath(os.path.join(os.path.dirname(JOGO.rstrip("/")), "..", "..", "Arte", "cenario")).replace("\\", "/") + "/"
REC = os.environ.get("RECORTES", ARTE + _BASE_REC + "/recortes")
REC = os.path.normpath(REC).replace("\\", "/") + "/"
OUT = JOGO + f"{BIOMA}/mapa2d/"
os.makedirs(OUT + "pecas", exist_ok=True)

TEMAS = {
    # Valcoroa de dia: calcário claro, sol vindo da esquerda (a luz da cena aprovada)
    "valcoroa": {
        "left": [1.0, 0.99, 0.96], "right": [0.70, 0.70, 0.76],
        "top": [0.86, 0.80, 0.68], "rim": [0.93, 0.88, 0.76],
        "portal": [[60, 30, 110], [110, 70, 200], [170, 140, 255], [235, 225, 255]],
    },
    "costa-rubra": {
        "left": [0.86, 0.96, 0.96], "right": [0.58, 0.70, 0.74],
        "top": [0.40, 0.50, 0.50], "rim": [0.36, 0.44, 0.44],
        "portal": [[12, 60, 72], [20, 120, 130], [60, 200, 190], [190, 255, 235]],
    },
}
if BIOMA not in TEMAS:
    sys.exit(f"bioma desconhecido: {BIOMA} (opções: {', '.join(TEMAS)})")
TEMA = TEMAS[BIOMA]
COSTA = BIOMA == "costa-rubra"
VALCOROA = BIOMA == "valcoroa"
NOBRE = VALCOROA   # o calcário claro de dia: lajes, muralha e mureta recoloridas

TW, TH = 48, 24           # losango
WALL, SKIRT, MER_H, MER_T, MER_L, RIM = 40, 12, 6, 4, 6, 3
LEFT, RIGHT = np.array(TEMA["left"]), np.array(TEMA["right"])
TOP = np.array(TEMA["top"]) * 255
RIM_C = np.array(TEMA["rim"]) * 255
OUTLINE = 0.45


def rgb(path, k=1.0):
    return (np.asarray(Image.open(path).convert("RGB")).astype(float) * k)


# ------------------------------------------------------------------ recolorir para a Costa Rubra
def pedra_umida(a):
    """Pedra de Valcoroa (cinza-azulada) -> pedra úmida verde-azulada, mais escura e menos saturada."""
    cinza = a[..., :3].mean(-1, keepdims=True)
    return (a[..., :3] * 0.35 + cinza * 0.65) * np.array([0.80, 0.98, 0.96])


def rampa(lum, cores):
    """Mapeia a luminância (0..1) numa rampa de cores (lista de RGB), mantendo o desenho do tile."""
    cores = np.array(cores, float)
    t = np.clip(lum, 0, 1) * (len(cores) - 1)
    i = np.minimum(t.astype(int), len(cores) - 2)
    f = (t - i)[..., None]
    return cores[i] * (1 - f) + cores[i + 1] * f


# rampas do bioma nobre (escuro -> claro)
CALCARIO = [[62, 52, 50], [118, 104, 90], [168, 152, 126], [204, 190, 160], [234, 224, 196]]
LAJE_NOBRE = [[46, 46, 52], [84, 84, 90], [114, 112, 114], [138, 136, 134], [158, 154, 148]]
CALCADA = [[84, 68, 56], [150, 128, 98], [196, 176, 138], [222, 206, 168], [242, 232, 202]]


def na_rampa(tex, cores, gama=1.0):
    """Textura -> rampa de cores pela luminância normalizada (1% a 99%), mantendo o desenho."""
    lum = tex[..., :3] @ np.array([0.3, 0.59, 0.11])
    lo, hi = np.percentile(lum, [1, 99])
    t = np.clip((lum - lo) / max(hi - lo, 1), 0, 1) ** gama
    return rampa(t, cores)


def tabuas(lado=96):
    """Passarela de tábuas molhadas vista de cima: tábuas de 6 texels ao longo de u (4 por casa), emendas escuras,
    pontas desencontradas, veio da madeira e pregos. Determinístico (semente fixa)."""
    rng = np.random.default_rng(31)
    pal = np.array([[70, 50, 36], [82, 59, 42], [94, 68, 47], [62, 45, 33]], float)
    t = np.zeros((lado, lado, 3))
    larg = 6
    for k in range(lado // larg):
        v0 = k * larg
        corte = int(rng.integers(0, lado))
        comp = int(rng.choice([24, 36, 48]))
        for u in range(lado):
            seg = ((u - corte) % lado) // comp
            base = pal[(k * 3 + seg) % len(pal)] * rng.uniform(0.96, 1.04)
            for dv in range(larg):
                c = base.copy()
                if dv == larg - 1:
                    c = c * 0.45                       # vão entre tábuas
                elif (u - corte) % comp == 0:
                    c = c * 0.55                       # ponta da tábua
                else:
                    c = c * (1 + 0.06 * np.sin(u * 0.7 + dv * 2.1 + k))   # veio
                    if dv == 0:
                        c = c * 1.12                   # quina de cima mais clara (molhada, reflete)
                    if (u - corte) % comp in (2, comp - 3) and dv in (1, larg - 3):
                        c = np.array([48, 52, 56.0])   # prego
                t[v0 + dv, u] = c
    return t


def turquesa(im):
    """Cristal do núcleo de Valcoroa (azul) -> turquesa-marinho, girando o matiz e mantendo o desenho."""
    a = np.asarray(im.convert("RGBA")).copy()
    hsv = np.asarray(Image.fromarray(a[..., :3]).convert("HSV")).astype(int)
    hsv[..., 0] = (hsv[..., 0] - 26) % 256          # azul (~155) -> turquesa (~129)
    a[..., :3] = np.asarray(Image.fromarray(hsv.astype(np.uint8), "HSV").convert("RGB"))
    return Image.fromarray(a)


# ------------------------------------------------------------------ peças: fator inteiro + pé
ALVO = {  # altura desejada em pixels da arte (herói ~34)
    "Lote01_0": ("tocha", 30), "Lote01_1": ("braseiro", 20), "Lote01_2": ("barril", 18), "Lote01_3": ("caixa", 16),
    "Lote02_0": ("pilar", 52), "Lote02_1": ("coluna", 32), "Lote02_2": ("cristal", 30), "Lote02_3": ("pedra_pe", 20),
    "Lote03_0": ("arvore", 58), "Lote03_1": ("seca", 40), "Lote03_2": ("toco", 26), "Lote03_3": ("moita", 24),
    "Lote03_4": ("espinho", 22), "Lote05_1": ("arco", 58), "Lote05_2": ("obelisco", 50),
    "Pixel__0": ("raiz", 13), "Pixel__1": ("capim", 9), "Pixel__2": ("cranio", 11), "Pixel__3": ("pedras", 12),
    "Pixel__4": ("cogumelo", 14), "Pixel__5": ("tabua", 9),
}


def reduz_inteiro(im, k):
    """Cada bloco k x k vira 1 pixel: a cor mais comum entre os opacos; opaco se a maioria for opaca."""
    a = np.asarray(im.convert("RGBA"))
    h, w = a.shape[0] // k * k, a.shape[1] // k * k
    a = a[:h, :w]
    out = np.zeros((h // k, w // k, 4), np.uint8)
    for j in range(h // k):
        for i in range(w // k):
            b = a[j * k:(j + 1) * k, i * k:(i + 1) * k].reshape(-1, 4)
            op = b[b[:, 3] > 0]
            if len(op) * 2 < len(b):
                continue
            cor = collections.Counter(map(tuple, op[:, :3])).most_common(1)[0][0]
            out[j, i, :3] = cor
            out[j, i, 3] = 255
    return Image.fromarray(out)


def pe(im):
    """Âncora "base": centro dos pixels opacos das 3 linhas de baixo, na linha mais baixa. Serve para o que é achatado
    no chão (capim, pedrinhas, crânio), onde a linha mais baixa já é o contato."""
    a = np.asarray(im)[..., 3] > 0
    ys = np.nonzero(a.any(1))[0]
    base = ys.max()
    xs = np.nonzero(a[max(0, base - 2):base + 1].any(0))[0]
    return [int(round((xs.min() + xs.max() + 1) / 2)), int(base + 1)]


def pe_pegada(im):
    """Âncora "pegada": centro da base de um objeto de pé desenhado em isométrico. A linha mais baixa é a ponta da
    frente da pegada; subindo dela, a largura cresce até a largura da base (os lados do losango) e então para. O
    contato com o chão fica no centro da pegada, largura_da_base / 4 acima da ponta (o losango é 2:1)."""
    a = np.asarray(im)[..., 3] > 0
    ys = np.nonzero(a.any(1))[0]
    base = int(ys.max())
    larg, meio, y = 0, 0.0, base
    for y in range(base, max(ys.min(), base - a.shape[0] // 2) - 1, -1):
        xs = np.nonzero(a[y])[0]
        w = int(xs.max() - xs.min() + 1)
        if w + 1 < larg:             # a largura voltou a cair: passou da base
            break
        if w >= larg:
            larg, meio = w, (xs.min() + xs.max() + 1) / 2
    # round() do Python arredonda o meio para o par (52,5 -> 52, 25,5 -> 26). As âncoras de mapa2d.json foram geradas
    # assim; trocar a regra mudaria a da árvore (52 -> 53). Os testes reproduzem a mesma regra.
    return [int(round(meio)), int(round(base + 1 - larg / 4))], larg


# Como achar o pé de cada peça. "pegada": objeto de pé (centro da base); "base": coisa achatada no chão (linha mais
# baixa); "portal": meio entre os pés dos pilares; "bastiao": a torre do canto, desenhada aqui (o pé é o centro dela
# no chão, ver torre_de_canto). Correção manual: o campo "ajuste" [dx, dy] de cada peça
# em mapa2d.json, que é mantido quando o gerador roda de novo e somado ao pé na cena (_peca do montar_valcoroa.gd).
MODO = {
    "tocha": "pegada", "braseiro": "pegada", "barril": "pegada", "caixa": "pegada", "pilar": "pegada", "coluna": "pegada",
    "cristal": "pegada", "pedra_pe": "pegada", "arvore": "pegada", "seca": "pegada", "toco": "pegada",
    "moita": "pegada", "espinho": "pegada", "obelisco": "pegada", "cristal_nucleo": "pegada",
    "arco": "base", "torre": "bastiao", "portal": "portal",
    "raiz": "base", "capim": "base", "cranio": "base", "pedras": "base", "cogumelo": "base", "tabua": "base",
}
try:
    _antes = json.load(open(OUT + "mapa2d.json", encoding="utf-8"))["pecas"]
except (OSError, ValueError, KeyError):
    _antes = {}


def pe_pilares(im):
    """Âncora "portal": o meio entre os pés dos dois pilares (a ponta de baixo de cada metade da imagem). É o centro da
    passagem no chão, o ponto que fica no meio da espessura da muralha."""
    a = np.asarray(im)[..., 3] > 0
    w = a.shape[1]
    pes = []
    for x0, x1 in ((0, w // 2), (w // 2, w)):
        ys, xs = np.nonzero(a[:, x0:x1])
        y = ys.max()
        xs_base = xs[ys == y] + x0
        pes.append(((xs_base.min() + xs_base.max() + 1) / 2, y + 1))
    return [int(round((pes[0][0] + pes[1][0]) / 2)), int(round((pes[0][1] + pes[1][1]) / 2))]


def portal_de_arco(src, k, pre=None):
    """Portal = o arco do recorte nativo reduzido por fator inteiro, com o redemoinho pintado só na abertura (os
    pixels transparentes que têm pedra dos dois lados na mesma linha e pedra acima na mesma coluna)."""
    red = reduz_inteiro(Image.open(src), k)
    red = red.crop(red.getbbox())
    if pre:
        red = pre(red)
    a = np.asarray(red).copy()
    op = a[..., 3] > 0
    h, w = op.shape
    esq = np.maximum.accumulate(op, axis=1)
    dir_ = np.maximum.accumulate(op[:, ::-1], axis=1)[:, ::-1]
    cima = np.maximum.accumulate(op, axis=0)
    ab = (~op) & esq & dir_ & cima
    ys, xs = np.nonzero(ab)
    cx, cy = xs.mean(), ys.mean()
    rx, ry = (xs.max() - xs.min() + 1) / 2, (ys.max() - ys.min() + 1) / 2
    yy, xx = np.mgrid[0:h, 0:w]
    r = np.sqrt(((xx - cx) / rx) ** 2 + ((yy - cy) / ry) ** 2)
    ang = np.arctan2((yy - cy) / ry, (xx - cx) / rx)
    esp = np.sin(ang * 3 + r * 9) > 0
    pal = np.array(TEMA["portal"])
    idx = np.clip((1 - r) * 2.2 + esp * 0.9, 0, 3).astype(int)
    a[ab, :3] = pal[idx[ab]]
    a[ab, 3] = 255
    return Image.fromarray(a), [int(xs.min()), int(ys.min()), int(xs.max() + 1), int(ys.max() + 1)]


def registra(nome, im, k):
    modo = MODO[nome]
    if modo == "pegada":
        p, larg = pe_pegada(im)
    elif modo == "portal":
        p, larg = pe_pilares(im), 0
    elif modo == "meio_base":
        # parede comprida em diagonal: o pé é o ponto da base da face no meio da largura
        al = np.asarray(im)[..., 3] > 0
        meio = al.shape[1] // 2
        p, larg = [meio, int(np.nonzero(al[:, meio])[0].max()) + 1], 0
    else:
        p, larg = pe(im), 0
    pecas[nome] = {"pe": p, "modo": modo, "base": larg, "tamanho": list(im.size), "fator": k,
                   "ajuste": _ajuste(nome)}


def _ajuste(nome):
    """O ajuste manual que já estava no mapa2d.json vale mais que o padrão daqui (quem editou o json à mão ganha)."""
    feito = _antes.get(nome, {}).get("ajuste")
    if feito and list(feito) != [0, 0]:
        return list(feito)
    return AJUSTE.get(nome, [0, 0])


# Ajuste manual inicial, em pixels da arte (só vale se o mapa2d.json não tiver outro):
# - árvore: a pegada pega a raiz da esquerda; o tronco toca o chão 8 px à direita e 3 px acima;
# - moita e espinheiro: são achatados (sem lados retos), então o contato fica mais perto da linha de baixo.
# - portal: os pés dos pilares ficam na linha do chão (y = 0), mas o tile da muralha desenha a face de dentro até o
#   fundo da saia (SKIRT = 12 px abaixo do chão), por cima do chão da casa da frente. A base visível da parede fica
#   12 px abaixo; o portal desce os mesmos 12 px para os pilares encostarem nela (medido coluna a coluna).
AJUSTE = {"arvore": [8, -3], "moita": [0, 4], "espinho": [0, 3], "portal": [0, -SKIRT]}


pecas = {}
# peças base (Lote*/Pixel* do Gemini): a Costa Rubra usa; o Valcoroa tem as próprias (VALCOROA_ALVO)
for src, (nome, alvo) in ({} if VALCOROA else ALVO).items():
    im = Image.open(REC + src + ".png")
    k = max(1, int(round(im.height / alvo)))
    red = reduz_inteiro(im, k)
    bb = red.getbbox()
    red = red.crop(bb)
    red.save(OUT + f"pecas/{nome}.png")
    registra(nome, red, k)

# peças do Valcoroa (folhas Reino0N, R6_* e R7 do Gemini, recortadas em Arte/cenario/valcoroa/recortes; ver o
# LEIA-ME.md de lá). nome: (recorte, fator de redução, modo do pé)
VALCOROA_ALVO = {
    "torre_castelo": ("R6_torre", 1, "pegada"), "muralha_castelo": ("R6_muralha", 1, "meio_base"),
    "portao_castelo": ("R6_portao", 1, "meio_base"),
    "arco_real": ("R6_arco", 3, "portal"), "altar_cristal": ("Reino02_1", 1, "pegada"),
    "lanterna": ("Reino02_2", 0.7, "pegada"), "pilar_cristal": ("Reino02_3", 1, "pegada"),
    "fonte": ("R6_fonte", 3, "pegada"), "estatua": ("Reino03_1", 1, "pegada"),
    "canteiro": ("Reino03_2", 1, "pegada"), "sebe": ("Reino03_3", 1, "pegada"),
    "carvalho": ("Reino04_0", 1, "pegada"), "cipreste": ("Reino04_1", 1, "pegada"),
    "arbusto_branco": ("Reino04_2", 1, "pegada"), "muro_baixo": ("Reino04_3", 1, "pegada"),
    "capim_claro": ("Reino05_3", 1, "base"),
    # torre montada com o kit de torres do Gemini (folha R7: base azul sem o toco de muralha + seção de janelas +
    # telhado, empilhados em alta resolução, pedra levada ao creme do R6 e cores da paleta do castelo; ver
    # Arte/cenario/valcoroa/recortar_kit_torres.py)
    "torre_kit": ("R7_torre_kit", 1, "pegada"),
}

# ------------------------------------------------------------------ castelo do Valcoroa (uma peça só)
# Regra 9 da direção visual: parede comprida se monta por código; do gerador de imagens vêm só as peças pontuais.
# A muralha_castelo do Gemini desce 0,466 px por pixel (a casa desce 0,5): encadeada, ela dá um degrau de 3 px a cada
# trecho e mostra a face da ponta. Aqui a fachada dela é desentortada para a vista de frente, um trecho que emenda sem
# costura (CASTELO_TRECHO: começo e largura, com um estandarte) é repetido e entortado de novo na diagonal exata da casa
# (desce 1 px a cada 2), nas duas linhas da muralha. Torres e portão entram por cima, na ordem em que se cobrem.
# Coordenadas em pixels da arte, relativas ao pé do portão (a linha da frente passa por ele: y = x // 2).
CASTELO_TRECHO = (16, 41)
CASTELO_FRENTE = (-394, 230)          # de x a x da muralha da frente
CASTELO_FUNDO = (-358, 230, -36)      # de x a x da muralha de trás e quanto ela fica acima da da frente (1,5 casa)
CASTELO_PECAS = [                     # (peça, x, y do pé), na ordem de desenho
    ("fundo", 0, 0),                  # a muralha de trás (x e y são ignorados: usa CASTELO_FUNDO)
    ("torre_kit", 35, -19),           # torre de dentro, atrás do portão
    ("frente", *CASTELO_FRENTE),      # a muralha da frente (de x a x)
    ("torre_kit", -47, -31),          # torre esquerda do portão
    ("portao_castelo", 0, 0),
    ("torre_kit", 61, 23),            # torre direita do portão
    ("torre_kit", 152, 74),           # torre do canto (sai pela direita da tela)
]


def fachada_de_frente(im):
    """A face da muralha vista de frente: cada coluna da face (do fim da ponta de trás ao começo da ponta da frente)
    descida até a base ficar numa linha só."""
    a = np.asarray(im.convert("RGBA"))
    al = a[..., 3] > 0
    base = [int(np.nonzero(al[:, x])[0].max()) if al[:, x].any() else 0 for x in range(a.shape[1])]
    topo = [int(np.nonzero(al[:, x])[0].min()) if al[:, x].any() else 0 for x in range(a.shape[1])]
    x0, x1 = 4, 92                                         # a frente da peça (antes e depois são as pontas)
    alt = max(base[x] - topo[x] for x in range(x0, x1 + 1)) + 2
    tira = np.zeros((alt, x1 - x0 + 1, 4), np.uint8)
    for i, x in enumerate(range(x0, x1 + 1)):
        col = a[max(0, base[x] - alt + 1):base[x] + 1, x]
        tira[alt - len(col):, i] = col
    return tira


def muralha_reta(tela, ox, oy, xa, xb, dy, tira, x_ref):
    """Muralha de xa a xb (relativo ao pé do portão, em `tela` com a origem em (ox, oy)): a coluna x usa a coluna
    (x - x_ref) mod trecho do trecho que se repete (a mesma fase em qualquer pedaço redesenhado), com a base em
    y = x // 2 + dy."""
    c0, n = CASTELO_TRECHO
    alt = tira.shape[0]
    for x in range(xa, xb + 1):
        col = Image.fromarray(tira[:, c0 + (x - x_ref) % n][:, None, :])
        tela.alpha_composite(col, (ox + x, oy + x // 2 + dy - alt + 1))


def castelo_valcoroa():
    tira = fachada_de_frente(Image.open(OUT + "pecas/muralha_castelo.png"))
    ox, oy = 420, 330                                      # onde fica o pé do portão na tela de trabalho
    tela = Image.new("RGBA", (900, 520), (0, 0, 0, 0))
    for nome, x, y in CASTELO_PECAS:
        if nome == "fundo":
            muralha_reta(tela, ox, oy, CASTELO_FUNDO[0], CASTELO_FUNDO[1], CASTELO_FUNDO[2], tira, CASTELO_FUNDO[0])
        elif nome == "frente":
            muralha_reta(tela, ox, oy, x, y, 0, tira, CASTELO_FRENTE[0])
        else:
            im = Image.open(OUT + f"pecas/{nome}.png").convert("RGBA")
            p = pecas[nome]
            px, py = p["pe"][0] + p["ajuste"][0], p["pe"][1] + p["ajuste"][1]
            tela.alpha_composite(im, (ox + x - px, oy + y - py))
    caixa = tela.getbbox()
    im = tela.crop(caixa)
    im.save(OUT + "pecas/castelo_valcoroa.png")
    # o pé da peça é o pé do portão: na cena, a peça vai no mesmo ponto em que o portão ia
    pecas["castelo_valcoroa"] = {"pe": [ox - caixa[0], oy - caixa[1]], "modo": "conjunto", "base": 0,
                              "tamanho": list(im.size), "fator": 1, "ajuste": [0, 0]}
if VALCOROA:
    for nome, (src, k, modo) in VALCOROA_ALVO.items():
        im = Image.open(REC + src + ".png")
        if k < 1:   # escala fracionária: vizinho mais próximo (só para peças pequenas e finas, como o poste)
            red = im.convert("RGBA").resize((round(im.width * k), round(im.height * k)), Image.NEAREST)
        else:
            red = reduz_inteiro(im, k)
        red = red.crop(red.getbbox())
        red.save(OUT + f"pecas/{nome}.png")
        MODO[nome] = modo
        registra(nome, red, k)
    castelo_valcoroa()
if not VALCOROA:   # o Valcoroa usa o altar de cristal e o arco real
    # o cristal do núcleo vem da versão do jogo
    for nome in ("cristal_nucleo",):
        im = Image.open(JOGO + f"valcoroa/pecas/{nome}.png").convert("RGBA")
        if COSTA:
            im = turquesa(im)
        im.save(OUT + f"pecas/{nome}.png")
        registra(nome, im, 1)
    # o portal: o arco nativo (56x77) por fator 2, para caber na muralha de 40 px; a abertura fica guardada
    PORTAL_FATOR = 2
    _portal, _abertura = portal_de_arco(REC + "Lote05_1.png", PORTAL_FATOR)
    _portal.save(OUT + "pecas/portal.png")
    registra("portal", _portal, PORTAL_FATOR)
    pecas["portal"]["abertura"] = _abertura


# ------------------------------------------------------------------ chão (losangos 48x24)
def losango_mask():
    m = np.zeros((TH, TW), bool)
    for y in range(TH):
        k = y if y < TH // 2 else TH - 1 - y
        m[y, TW // 2 - 1 - 2 * k: TW // 2 + 1 + 2 * k] = True
    return m


MASK = losango_mask()


def textura_quadrada(path, lado, k=1.0):
    return np.asarray(Image.open(path).convert("RGB").resize((lado, lado), Image.NEAREST)).astype(float) * k


def losango_de_textura(tex, cx, cz, per_cell=24):
    """Projeta uma textura vista de cima no losango da casa (cx, cz): o texel do chão (u, v) vem do ponto do chão sob
    o pixel, então casas vizinhas continuam a textura (com 96 texels = 4 casas, as variantes repetem a cada 4)."""
    out = np.zeros((TH, TW, 4), np.uint8)
    S = tex.shape[0]
    for y in range(TH):
        for x in range(TW):
            if not MASK[y, x]:
                continue
            sx, sy = x + 0.5 - TW / 2, y + 0.5 - TH / 2           # pixel relativo ao centro da casa
            gx = (sx / (TW / 2) + sy / (TH / 2)) / 2 + cx            # ponto do chão (em casas)
            gz = (sy / (TH / 2) - sx / (TW / 2)) / 2 + cz
            u = int(np.floor(gx * per_cell)) % S
            v = int(np.floor(gz * per_cell)) % S
            out[y, x, :3] = np.clip(tex[v, u], 0, 255)
            out[y, x, 3] = 255
    return out


chao_tiles = collections.OrderedDict()
lajes = textura_quadrada(JOGO + "valcoroa/parede_b.png", 96, 0.8)
pedra = textura_quadrada(JOGO + "valcoroa/parede_a.png", 96, 0.95)
if COSTA:
    lajes = pedra_umida(lajes) * 1.2        # lajes de pedra úmida verde-azulada
    pedra = tabuas(96) * 0.78               # o caminho é uma passarela de tábuas molhadas
if NOBRE:
    lajes = na_rampa(lajes, LAJE_NOBRE, 0.9)    # lajes do pátio: pedra cinza quente, média
    pedra = na_rampa(pedra, CALCADA, 0.8)       # caminho: calçada clara cor de areia (lê na hora contra as lajes)
for cz in range(4):
    for cx in range(4):
        chao_tiles[f"laje_{cx}_{cz}"] = losango_de_textura(lajes, cx, cz)
        chao_tiles[f"caminho_{cx}_{cz}"] = losango_de_textura(pedra, cx, cz)
# soleira: o chão do caminho só na metade de dentro da casa do portal (a espessura da muralha, que é de meia casa).
# "soleira_z": muralha ao longo de z, aberta em +x (fica a metade de x >= 0); "soleira_x": aberta em +z.
for cz in range(4):
    for cx in range(4):
        cheio = chao_tiles[f"caminho_{cx}_{cz}"]
        for lado in ("z", "x"):
            t = cheio.copy()
            for y in range(TH):
                for x in range(TW):
                    sx, sy = x + 0.5 - TW / 2, y + 0.5 - TH / 2
                    gx = (sx / (TW / 2) + sy / (TH / 2)) / 2
                    gz = (sy / (TH / 2) - sx / (TW / 2)) / 2
                    if (gx if lado == "z" else gz) < 0:
                        t[y, x] = 0
            chao_tiles[f"soleira_{lado}_{cx}_{cz}"] = t
# grama e terra: os losangos de 48x24 que já existiam, escurecidos para o clima da noite
_GRAMAS = [("lisa_01", 0.45), ("lisa_02", 0.45), ("lisa_03", 0.45), ("lisa_04", 0.45), ("escura_01", 0.5),
           ("pedrinhas_01", 0.45), ("terra_01", 0.5), ("caminho_01", 0.45), ("caminho_02", 0.45)]
if NOBRE:
    _GRAMAS += [("lisa_05", 1), ("flores_01", 1), ("flores_02", 1)]
for nome, k in _GRAMAS:
    a = np.asarray(Image.open(JOGO + f"grama/{nome}.png").convert("RGBA")).astype(float)
    # noite: mais escuro, menos saturado e puxado para o azul (a terra laranja some no chão)
    cinza = a[..., :3].mean(-1, keepdims=True)
    if NOBRE:
        # dia: as cores do tile, um pouco mais vivas e quentes (grama de jardim cuidado)
        a[..., :3] = (a[..., :3] * 1.12 - cinza * 0.12) * np.array([1.33, 1.26, 0.81])
        if nome.startswith("lisa"):
            # gramado aparado: o desenho dos tufos fica, mas bem mais calmo (o chão não disputa com o caminho)
            media = a[..., :3][a[..., 3] > 0].mean(0)
            a[..., :3] = media + (a[..., :3] - media) * 0.5
    elif COSTA:
        # o mesmo desenho do tile numa rampa nova: capim costeiro (oliva-azulado) e areia escura molhada
        lum = (cinza[..., 0] / 255 - 0.15) * 1.6
        areia = not nome.startswith(("lisa", "escura", "pedrinhas"))
        cores = ([[38, 34, 32], [62, 54, 46], [86, 74, 60], [112, 98, 78]] if areia else
                 [[22, 34, 32], [34, 52, 44], [52, 70, 52], [78, 92, 64]])
        a[..., :3] = rampa(lum, cores)
    else:
        a[..., :3] = (a[..., :3] * 0.55 + cinza * 0.45) * k * np.array([0.9, 0.95, 1.12])
    chao_tiles[("grama_" if nome.startswith(("lisa", "escura", "pedrinhas", "flores")) else "terra_") + nome] = np.clip(a, 0, 255).astype(np.uint8)


# ------------------------------------------------------------------ chão do Valcoroa (cores da cena aprovada)
# Tudo desenhado aqui, em textura vista de cima projetada no losango (casas vizinhas continuam o desenho):
# - grama: verde liso de jardim cuidado, só com folhinhas mais claras e mais escuras espalhadas (não disputa com nada);
# - caminho: calçada de tijolos creme em amarração, com meio-fio claro e contorno escuro só nos lados sem vizinho de
#   caminho; na curva o lado de fora arredonda e o de dentro faz um quarto de anel ("caminho_m<máscara>_<x>_<y>",
#   máscara: 1 = vizinho em +x, 2 = -x, 4 = +z, 8 = -z);
# - laje: as lajes cinza quentes das praças das fontes.
def _local(x, y):
    """Pixel do losango -> ponto do chão relativo ao centro da casa (em casas, de -0,5 a 0,5)."""
    sx, sy = x + 0.5 - TW / 2, y + 0.5 - TH / 2
    return (sx / (TW / 2) + sy / (TH / 2)) / 2, (sy / (TH / 2) - sx / (TW / 2)) / 2


def _ruido(seed, S=96):
    return np.random.default_rng(seed).random((S, S))


def grama_valcoroa(seed):
    r = np.random.default_rng(seed)
    S = 96
    base = np.array([104.0, 168.0, 76.0])
    tex = np.tile(base, (S, S, 1))
    # manchas bem largas e suaves (+-3), para o gramado não ficar chapado
    lo = np.kron(r.random((6, 6)), np.ones((16, 16)))
    tex += ((lo - 0.5) * 6)[..., None]
    n = r.random((S, S))
    tex[n < 0.035] = [90, 150, 64]       # folhinha escura
    tex[(n > 0.035) & (n < 0.055)] = [120, 182, 86]   # folhinha clara
    return tex


def grama_continua(seed, S=96, celulas=6):
    """Gramado do Valcoroa que repete sem emenda a cada 96 texels (4 casas): manchas largas e suaves (ruído interpolado e
    fechado nas bordas, +-3 de tom, sem os blocos quadrados da `grama_valcoroa`) e folhinhas soltas. Cor da cena aprovada."""
    r = np.random.default_rng(seed)
    base = np.array([109.0, 173.0, 77.0])
    g = r.random((celulas, celulas))
    passo = S / celulas
    tex = np.zeros((S, S, 3))
    for v in range(S):
        for u in range(S):
            fu, fv = u / passo, v / passo
            i0, j0 = int(fu) % celulas, int(fv) % celulas
            i1, j1 = (i0 + 1) % celulas, (j0 + 1) % celulas
            tu, tv = fu - int(fu), fv - int(fv)
            tu, tv = tu * tu * (3 - 2 * tu), tv * tv * (3 - 2 * tv)
            a = g[j0, i0] * (1 - tu) + g[j0, i1] * tu
            b = g[j1, i0] * (1 - tu) + g[j1, i1] * tu
            tex[v, u] = base + (a * (1 - tv) + b * tv - 0.5) * 6
    n = r.random((S, S))
    tex[n < 0.03] = [92, 152, 66]                       # folhinha escura
    tex[(n > 0.03) & (n < 0.045)] = [124, 186, 90]      # folhinha clara
    return tex


def flores_valcoroa(tex, seed):
    r = np.random.default_rng(seed)
    t = tex.copy()
    cores = [[244, 240, 228], [250, 220, 90], [236, 150, 170], [170, 160, 236]]
    for _ in range(14):
        u, v = r.integers(1, 95, 2)
        t[v, u] = cores[r.integers(len(cores))]
        t[v, u + 1] = [90, 150, 64]
    return t


def tijolos(seed, S=96):
    """Calçada vista de cima: tijolos 8x4 texels em amarração (3 por casa), cada um num creme liso, com a beira de cima
    e da esquerda mais clara (luz da esquerda) e juntas mais escuras."""
    r = np.random.default_rng(seed)
    tons = np.array([[236, 220, 186], [228, 210, 172], [240, 228, 196], [222, 204, 166], [232, 214, 178]], float)
    junta = np.array([186, 162, 126], float)
    tex = np.zeros((S, S, 3))
    cor = {}
    for v in range(S):
        for u in range(S):
            linha = v // 4
            desl = 4 if linha % 2 else 0
            uu = (u + desl) % S
            col = uu // 8
            if v % 4 == 3 or uu % 8 == 7:
                tex[v, u] = junta
                continue
            k = (linha, col)
            if k not in cor:
                cor[k] = tons[r.integers(len(tons))]
            c = cor[k]
            if v % 4 == 0 or uu % 8 == 0:
                c = c + 10
            tex[v, u] = c
    return tex


def lajes_valcoroa(seed, S=96):
    """Praça: lajes cinza quentes de 8x8 texels, juntas escuras, algumas lajes mais escuras ou gastas."""
    r = np.random.default_rng(seed)
    tex = np.zeros((S, S, 3))
    for v in range(S):
        for u in range(S):
            if v % 8 == 7 or u % 8 == 7:
                tex[v, u] = [150, 140, 120]
    for bv in range(S // 8):
        for bu in range(S // 8):
            c = np.array([200, 190, 166], float) + (r.random() - 0.5) * 18
            for v in range(bv * 8, bv * 8 + 7):
                for u in range(bu * 8, bu * 8 + 7):
                    tex[v, u] = c + (r.random() - 0.5) * 6
            # luz da esquerda: a beira de cima-esquerda da laje é mais clara
            tex[bv * 8, bu * 8:bu * 8 + 7] = c + 14
            tex[bv * 8:bv * 8 + 7, bu * 8] = c + 10
    return tex


def _amostra(tex, gx, gz, per_cell=24):
    S = tex.shape[0]
    return tex[int(np.floor(gz * per_cell)) % S, int(np.floor(gx * per_cell)) % S]


def caminho_valcoroa(tex, mascara, cx, cz):
    """Casa de caminho com bordas: d = distância (em casas) até a beira do caminho dentro desta casa."""
    liga = {(1, 0): mascara & 1, (-1, 0): mascara & 2, (0, 1): mascara & 4, (0, -1): mascara & 8}
    R, CONT, MEIO = 0.42, 0.035, 0.13
    out = np.zeros((TH, TW, 4), np.uint8)
    for y in range(TH):
        for x in range(TW):
            if not MASK[y, x]:
                continue
            lx, lz = _local(x, y)
            d = 9.0
            for (sx, sz), ok in liga.items():
                if not ok:
                    d = min(d, 0.5 - (lx * sx + lz * sz))
            for sx in (1, -1):
                for sz in (1, -1):
                    a, b = liga[(sx, 0)], liga[(0, sz)]
                    if not a and not b:
                        # quina de fora: arredonda
                        c = (sx * (0.5 - R), sz * (0.5 - R))
                        if lx * sx > c[0] * sx and lz * sz > c[1] * sz:
                            d = min(d, R - np.hypot(lx - c[0], lz - c[1]))
                    elif a and b:
                        # quina de dentro (a curva): quarto de anel em volta do ponto da quina
                        d = min(d, np.hypot(lx - sx * 0.5, lz - sz * 0.5))
            if d < 0:
                continue
            gx, gz = lx + cx, lz + cz
            if d < CONT:
                cor = [96, 84, 98]                        # contorno escuro (cinza arroxeado)
            elif d < CONT + 0.025:
                cor = [200, 182, 150]                     # junta entre contorno e meio-fio
            elif d < MEIO:
                # meio-fio: pedras claras compridas, com junta a cada 1/3 de casa
                cor = [246, 238, 214] if (int(np.floor((gx + gz) * 6)) % 4) else [204, 186, 152]
            elif d < MEIO + 0.035:
                cor = [168, 146, 116]                     # junta entre meio-fio e tijolos
            else:
                cor = _amostra(tex, gx, gz)
            out[y, x, :3] = np.clip(cor, 0, 255)
            out[y, x, 3] = 255
    return out


if VALCOROA:
    for i in range(1, 6):
        chao_tiles[f"grama_lisa_0{i}"] = losango_de_textura(grama_valcoroa(40 + i), i, 0)
    for i in range(1, 3):
        chao_tiles[f"grama_flores_0{i}"] = losango_de_textura(flores_valcoroa(grama_valcoroa(50 + i), 60 + i), 0, 0)
    _tij = tijolos(7)
    _laj = lajes_valcoroa(8)
    for cz in range(4):
        for cx in range(4):
            chao_tiles[f"laje_{cx}_{cz}"] = losango_de_textura(_laj, cx, cz)
            chao_tiles[f"caminho_{cx}_{cz}"] = caminho_valcoroa(_tij, 15, cx, cz)
            for m in range(16):
                chao_tiles[f"caminho_m{m}_{cx}_{cz}"] = caminho_valcoroa(_tij, m, cx, cz)
    # grama contínua: as 4x4 casas cortadas de UMA textura (como as lajes), então a grama emenda de uma casa para a outra
    # e o losango não aparece. Vem depois de tudo para não mudar a posição dos tiles que já existiam no atlas.
    _gra = grama_continua(41)
    for cz in range(4):
        for cx in range(4):
            chao_tiles[f"grama_{cx}_{cz}"] = losango_de_textura(_gra, cx, cz)


# ------------------------------------------------------------------ prismas (saia e muralha) desenhados em pixels
def proj(x, z, y_px, ox, oy):
    """Ponto do mundo (x, z em casas a partir do centro da casa; y em pixels da arte para cima) -> pixel do canvas."""
    return ox + (x - z) * TW / 2, oy + (x + z) * TH / 2 - y_px


def poligono_mask(shape, pts):
    from PIL import ImageDraw
    im = Image.new("L", (shape[1], shape[0]), 0)
    ImageDraw.Draw(im).polygon([tuple(p) for p in pts], fill=255)
    return np.asarray(im) > 0


PAREDE = rgb(JOGO + "valcoroa/parede_c.png")
if COSTA:
    PAREDE = pedra_umida(PAREDE) * 0.95
if NOBRE:
    PAREDE = na_rampa(PAREDE, CALCARIO, 0.75) * 0.97   # muralha de calcário claro
ALGA_H = 5 if COSTA else 0      # faixa de limo/alga no pé da muralha (px acima do chão)
PH, PW = PAREDE.shape[:2]


def face_vertical(canvas, a, b, y0, y1, ox, oy, tint, u_base, tex=None):
    """Face vertical entre os pontos do chão a e b (x, z), de y0 a y1 (px). A textura vista de frente anda 1 coluna por
    pixel na horizontal da tela; a linha é a altura em pixels (os tijolos ficam no tamanho original)."""
    pts = [proj(a[0], a[1], y0, ox, oy), proj(b[0], b[1], y0, ox, oy), proj(b[0], b[1], y1, ox, oy), proj(a[0], a[1], y1, ox, oy)]
    m = poligono_mask(canvas.shape, pts)
    ys, xs = np.nonzero(m)
    xa, ya = proj(a[0], a[1], 0, ox, oy)
    xb, yb = proj(b[0], b[1], 0, ox, oy)
    T = PAREDE if tex is None else tex
    PH, PW = T.shape[:2]
    for y, x in zip(ys, xs):
        t = (x + 0.5 - xa) / (xb - xa) if xb != xa else 0
        ground_y = ya + t * (yb - ya)
        h = int(np.floor(ground_y - (y + 0.5)))               # altura do pixel acima do chão
        u = int(u_base + (x - xa)) % PW
        v = (PH - 1 - (h % PH)) % PH
        c = T[v, u] * tint
        if ALGA_H and -SKIRT <= h < ALGA_H and (h < ALGA_H - 2 or (u * 7) % 5 < 2):
            c = c * np.array([0.55, 0.85, 0.62])          # limo verde no pé da muralha
        if h >= y1 - 1:                                       # quina de cima: linha clara
            c = c * 1.3
        canvas[y, x, :3] = np.clip(c, 0, 255)
        canvas[y, x, 3] = 255


def topo(canvas, x0, x1, z0, z1, y, ox, oy, cor):
    pts = [proj(x0, z0, y, ox, oy), proj(x1, z0, y, ox, oy), proj(x1, z1, y, ox, oy), proj(x0, z1, y, ox, oy)]
    m = poligono_mask(canvas.shape, pts)
    canvas[m, :3] = cor
    canvas[m, 3] = 255
    # contorno de 1 px
    borda = m & ~(np.roll(m, 1, 0) & np.roll(m, -1, 0) & np.roll(m, 1, 1) & np.roll(m, -1, 1))
    canvas[borda, :3] = cor * OUTLINE


def prisma(canvas, x0, x1, z0, z1, y0, y1, ox, oy, u_x, u_z, cor_topo=TOP, tex=None):
    """Caixa com as faces que a câmera vê: +z (esquerda-baixo, iluminada), +x (direita-baixo, sombra) e o topo."""
    face_vertical(canvas, (x0, z1), (x1, z1), y0, y1, ox, oy, LEFT, u_x, tex)
    face_vertical(canvas, (x1, z1), (x1, z0), y0, y1, ox, oy, RIGHT, u_z, tex)
    topo(canvas, x0, x1, z0, z1, y1, ox, oy, cor_topo)


CW, CH = 72, 104             # canvas de cada peça de muralha
OX, OY = CW // 2, CH - 34    # centro da casa (no chão) dentro do canvas
mer_t, mer_l, rim = MER_T / 24, MER_L / 24, RIM / 24


def ameias(canvas, along_z, a0, a1, fixo, anchor, ox, oy, u):
    step = 1 / 3
    c = anchor - mer_l / 2
    while c - mer_l / 2 > a1 + 1e-6:
        c -= step
    pecas_ = []
    while c - mer_l / 2 >= a0 - 1e-6:
        pecas_.append(c)
        c -= step
    for c in sorted(pecas_, key=lambda v: v):   # de trás para a frente
        if along_z:
            prisma(canvas, fixo, fixo + mer_t, c - mer_l / 2, c + mer_l / 2, WALL, WALL + MER_H, ox, oy, u, u)
        else:
            prisma(canvas, c - mer_l / 2, c + mer_l / 2, fixo, fixo + mer_t, WALL, WALL + MER_H, ox, oy, u, u)


muralha = collections.OrderedDict()
for var in range(4):                      # variante = posição % 4 ao longo da parede (a textura continua)
    u = var * 24
    for ponta in (False, True):
        # parede ao longo de z (aberta em +x): x de 0 a 0,5; na ponta da frente avança o rebordo em +z
        c = np.zeros((CH, CW, 4), np.uint8)
        z1 = 0.5 + (rim if ponta else 0)
        prisma(c, 0, 0.5, -0.5, z1, -SKIRT, WALL, OX, OY, u, u)
        ameias(c, True, -0.5, z1, 0.0, z1 if ponta else 0.5, OX, OY, u)
        muralha[f"z_{var}" + ("_ponta" if ponta else "")] = c
        # parede ao longo de x (aberta em +z)
        c = np.zeros((CH, CW, 4), np.uint8)
        x1 = 0.5 + (rim if ponta else 0)
        prisma(c, -0.5, x1, 0, 0.5, -SKIRT, WALL, OX, OY, u, u)
        ameias(c, False, -0.5, x1, 0.0, x1 if ponta else 0.5, OX, OY, u)
        muralha[f"x_{var}" + ("_ponta" if ponta else "")] = c
c = np.zeros((CH, CW, 4), np.uint8)
prisma(c, 0, 0.5, 0, 0.5, -SKIRT, WALL, OX, OY, 0, 0)
ameias(c, True, 0, 0.5, 0.0, 0.5, OX, OY, 0)
ameias(c, False, 0, 0.5, 0.0, 0.5, OX, OY, 0)
muralha["canto"] = c

# ------------------------------------------------------------------ torre do canto de trás (bastião da própria muralha)
# A torre não é um recorte de outra arte: é um bastião feito com os mesmos prismas, a mesma textura de tijolo (PAREDE, e
# as fiadas casam com as da parede porque a linha da textura vem da altura), a mesma luz (LEFT/RIGHT/TOP), o mesmo limo
# da Costa Rubra e ameias do mesmo tamanho. Tem 1 casa de lado, centrada na quina de dentro das duas paredes que chegam
# (a 0,25 casa do centro da casa do canto, em x e em z): avança 0,25 casa para dentro do pátio e 0,25 para fora. Desce
# até -SKIRT, a base visível da muralha (com um talude 1 px mais largo no pé), e sobe até TORRE_H, com cordão na
# altura do adarve, seteiras e cornija.
#
# Ela é uma peça (Sprite2D) com o pé no próprio centro, então o Y-Sort a desenha depois das paredes vizinhas (que se
# ordenam meia casa para trás). A parte dessas paredes que fica na frente da torre (tudo o que sai das faces +x e +z do
# bastião) é recortada do desenho da torre: ali aparece o tile da muralha, desenhado antes. O recorte usa os mesmos
# polígonos, na mesma grade de pixels, que os tiles "x_*" e "z_*" (o centro da torre fica a (0, 6) px do centro da casa).
TORRE_MEIO = 0.5                 # meia largura do corpo (casas)
TORRE_H = WALL + 24              # topo da cornija (px)
TORRE_CORDAO = (WALL + 1, WALL + 4)
TORRE_TALUDE = 5                 # altura do talude (embasamento 1 px mais largo) a partir de -SKIRT
TORRE_CORNIJA = 2 / 24           # quanto a cornija avança além do corpo (casas)
TORRE_CENTRO = (0.25, 0.25)      # centro da torre a partir do centro da casa do canto (casas)


def caixa_mask(shape, x0, x1, z0, z1, y0, y1, ox, oy):
    """O que um prisma() pintaria: as faces +z e +x e o topo (os mesmos polígonos)."""
    if x1 <= x0 or z1 <= z0:
        return np.zeros(shape[:2], bool)
    faces = [
        [proj(x0, z1, y0, ox, oy), proj(x1, z1, y0, ox, oy), proj(x1, z1, y1, ox, oy), proj(x0, z1, y1, ox, oy)],
        [proj(x1, z1, y0, ox, oy), proj(x1, z0, y0, ox, oy), proj(x1, z0, y1, ox, oy), proj(x1, z1, y1, ox, oy)],
        [proj(x0, z0, y1, ox, oy), proj(x1, z0, y1, ox, oy), proj(x1, z1, y1, ox, oy), proj(x0, z1, y1, ox, oy)],
    ]
    m = np.zeros(shape[:2], bool)
    for f in faces:
        m |= poligono_mask(shape, f)
    return m


def seteira(canvas, face, t, h0, h1, ox, oy, m):
    """Seteira de 2 px na face +z (face="z": t é o x) ou +x (face="x": t é o z), de h0 a h1 px acima do chão, com o
    peitoril (a linha de baixo) mais claro. A altura de cada pixel segue a mesma regra de face_vertical."""
    sx0, sy0 = proj(t, m, 0, ox, oy) if face == "z" else proj(m, t, 0, ox, oy)
    inclina = 0.5 if face == "z" else -0.5          # a linha do chão desce meio px por px (face +z) ou sobe (+x)
    x0 = int(np.floor(sx0)) - 1
    for x in range(x0 - 1, x0 + 3):                 # moldura de pedra clara (1 px) em volta do vão de 2 px
        chao = sy0 + (x + 0.5 - sx0) * inclina
        vao = x0 <= x <= x0 + 1
        for y in range(canvas.shape[0]):
            h = int(np.floor(chao - (y + 0.5)))
            if not canvas[y, x, 3] or not (h0 - 1 <= h <= h1):
                continue
            if vao and h0 <= h < h1:
                canvas[y, x, :3] = (14, 12, 20)
            else:
                canvas[y, x, :3] = np.clip(canvas[y, x, :3] * 1.45 + 6, 0, 255)


def torre_de_canto():
    W_, H_ = 72, 124
    ox, oy = W_ // 2, H_ - 32                     # centro da torre, no chão
    c = np.zeros((H_, W_, 4), np.uint8)
    m, k = TORRE_MEIO, TORRE_CORNIJA
    # corpo em fatias de baixo para cima (cada fatia por cima da anterior: o topo de uma não cobre a de cima)
    d = 1 / 24
    prisma(c, -m - d, m + d, -m - d, m + d, -SKIRT, -SKIRT + TORRE_TALUDE, ox, oy, 0, 0)        # talude no pé
    prisma(c, -m, m, -m, m, -SKIRT + TORRE_TALUDE, TORRE_CORDAO[0], ox, oy, 0, 0)
    prisma(c, -m - d, m + d, -m - d, m + d, TORRE_CORDAO[0], TORRE_CORDAO[1], ox, oy, 0, 0)   # cordão (adarve)
    prisma(c, -m, m, -m, m, TORRE_CORDAO[1], TORRE_H - 6, ox, oy, 0, 0)
    for face in ("z", "x"):
        seteira(c, face, 0.0, WALL + 8, WALL + 16, ox, oy, m)
    # cornija: avança 2 px, com a fiada de baixo mais escura (sombra dos mata-cães)
    prisma(c, -m - k, m + k, -m - k, m + k, TORRE_H - 6, TORRE_H, ox, oy, 0, 0)
    base_cornija = caixa_mask(c.shape, -m - k, m + k, -m - k, m + k, TORRE_H - 6, TORRE_H - 4, ox, oy) &         ~caixa_mask(c.shape, -m - k, m + k, -m - k, m + k, TORRE_H - 4, TORRE_H, ox, oy)
    c[base_cornija, :3] = (c[base_cornija, :3] * 0.6).astype(np.uint8)
    # ameias em volta do topo: uma em cada quina e uma no meio de cada lado, de trás para a frente
    M = m + k
    blocos = []
    for a in (-M, M - mer_l):                     # quinas
        for b in (-M, M - mer_l):
            blocos.append((a, a + mer_l, b, b + mer_l))
    for a in (-M, M - mer_t):                     # meio dos lados
        blocos.append((a, a + mer_t, -mer_l / 2, mer_l / 2))
        blocos.append((-mer_l / 2, mer_l / 2, a, a + mer_t))
    for x0, x1, z0, z1 in sorted(blocos, key=lambda b: b[0] + b[1] + b[2] + b[3]):
        prisma(c, x0, x1, z0, z1, TORRE_H, TORRE_H + MER_H, ox, oy, 0, 0)
    # recorte: as paredes que chegam na torre ficam na frente dela (x >= m na parede ao longo de x, z >= m na outra)
    cx, cz = -TORRE_CENTRO[0], -TORRE_CENTRO[1]   # centro da casa do canto, no sistema da torre
    corte = np.zeros(c.shape[:2], bool)
    for ao_longo_x in (True, False):
        def caixa(a0, a1, b0, b1, y0, y1):
            # a: ao longo da parede; b: a espessura. Corta só o que fica fora do corpo (a >= m).
            a0 = max(a0, m)
            if ao_longo_x:
                return caixa_mask(c.shape, a0, a1, b0, b1, y0, y1, ox, oy)
            return caixa_mask(c.shape, b0, b1, a0, a1, y0, y1, ox, oy)
        corte |= caixa(m, 3.0, cz, cz + 0.5, -SKIRT, WALL)              # corpo da parede (meia casa de espessura)
        for casa in range(1, 4):                                          # ameias das casas vizinhas (ver ameias())
            for meio in (0.5 - mer_l / 2, 0.5 - mer_l / 2 - 1 / 3, 0.5 - mer_l / 2 - 2 / 3):
                a = cx + casa + meio
                corte |= caixa(a - mer_l / 2, a + mer_l / 2, cz, cz + mer_t, WALL, WALL + MER_H)
    c[corte] = 0
    bb = Image.fromarray(c).getbbox()
    c = c[bb[1]:bb[3], bb[0]:bb[2]]
    return c, [ox - bb[0], oy - bb[1]]


_torre, _torre_pe = torre_de_canto()
Image.fromarray(_torre).save(OUT + "pecas/torre.png")
pecas["torre"] = {"pe": _torre_pe, "modo": "bastiao", "base": 0, "tamanho": [_torre.shape[1], _torre.shape[0]], "fator": 1,
                  "ajuste": _ajuste("torre"), "centro": list(TORRE_CENTRO), "meio": TORRE_MEIO, "altura": TORRE_H}

# ------------------------------------------------------------------ mureta do jardim, com pilares
# Os limites do jardim não são uma muralha fechada: trechos de mureta baixa com pilares, feitos com os mesmos prismas e
# a mesma luz da muralha, então emendam de casa em casa. Cada peça é de 1 casa, com o pé no meio dela no chão:
# mureta_<x|z>_<v>[_a][_b][_ab]: corre ao longo de x ou de z; v = posição % 4 (a textura continua); "_a" tem um pilar na
# ponta de trás (-0,5), "_b" na da frente (+0,5).
MURETA_H, MURETA_CAPA, MURETA_MEIA = 11, 2, 0.11       # corpo (px), capa (px) e meia espessura (casas)
PILAR_MEIO, PILAR_H, PILAR_CAPA = 0.17, 19, 3
CAPA_COR = np.array([236, 226, 198.0])
JW, JH = 120, 100
JOX, JOY = JW // 2, 66


def _fecha(nome, c, pe_xy, extra=None):
    bb = Image.fromarray(c).getbbox()
    c = c[bb[1]:bb[3], bb[0]:bb[2]]
    Image.fromarray(c).save(OUT + f"pecas/{nome}.png")
    pecas[nome] = {"pe": [int(round(pe_xy[0] - bb[0])), int(round(pe_xy[1] - bb[1]))], "modo": "jardim", "base": 0,
                   "tamanho": [c.shape[1], c.shape[0]], "fator": 1, "ajuste": [0, 0]}
    pecas[nome].update(extra or {})


def mureta(ao_longo, var, pilar_a, pilar_b):
    c = np.zeros((JH, JW, 4), np.uint8)
    u = (var if ao_longo == "x" else (4 - var) % 4) * 24
    d = 1 / 24

    def caixa(a0, a1, b0, b1, y0, y1, cor=TOP):       # a: ao longo da mureta; b: a espessura
        if ao_longo == "x":
            prisma(c, a0, a1, b0, b1, y0, y1, JOX, JOY, u, u, cor)
        else:
            prisma(c, b0, b1, a0, a1, y0, y1, JOX, JOY, u, u, cor)

    def muro(a0, a1):
        caixa(a0, a1, -MURETA_MEIA, MURETA_MEIA, 0, MURETA_H)
        caixa(a0, a1, -MURETA_MEIA - d, MURETA_MEIA + d, MURETA_H, MURETA_H + MURETA_CAPA, CAPA_COR)

    def pilar(a):
        m = PILAR_MEIO
        caixa(a - m, a + m, -m, m, 0, PILAR_H)
        caixa(a - m - d, a + m + d, -m - d, m + d, PILAR_H, PILAR_H + PILAR_CAPA, CAPA_COR)
        caixa(a - m + 2 * d, a + m - 2 * d, -m + 2 * d, m - 2 * d, PILAR_H + PILAR_CAPA, PILAR_H + PILAR_CAPA + 2, CAPA_COR)

    # de trás para a frente: o pilar de trás, o muro (que sai de dentro dele) e o pilar da frente
    if pilar_a:
        pilar(-0.5)
    muro(-0.5 + (PILAR_MEIO if pilar_a else 0), 0.5)
    if pilar_b:
        pilar(0.5)
    return c


if NOBRE:
    for var in range(4):
        for ao_longo in ("x", "z"):
            pe_m = proj(0, 0, 0, JOX, JOY)
            for suf, pa, pb in (("", False, False), ("_a", True, False), ("_b", False, True), ("_ab", True, True)):
                _fecha(f"mureta_{ao_longo}_{var}{suf}", mureta(ao_longo, var, pa, pb), pe_m)


# ------------------------------------------------------------------ saia da frente (embaixo da casa aberta da borda)
BW, BH = 56, 44
BOX, BOY = BW // 2, 14          # centro da casa dentro do canvas da saia
borda = collections.OrderedDict()
for var in range(4):
    u = var * 24
    for lado in ("z", "x", "zx"):
        c = np.zeros((BH, BW, 4), np.uint8)
        if "z" in lado:   # borda de baixo-esquerda (casa na última linha de z): face +z
            face_vertical(c, (-0.5, 0.5), (0.5, 0.5), -SKIRT, 0, BOX, BOY, LEFT, u)
        if "x" in lado:   # borda de baixo-direita (casa na última coluna de x): face +x
            face_vertical(c, (0.5, 0.5), (0.5, -0.5), -SKIRT, 0, BOX, BOY, RIGHT, u)
        # rebordo: a linha de cima da saia vira meio-fio liso
        top_rows = np.zeros(c.shape[:2], bool)
        for y in range(BH):
            for x in range(BW):
                if c[y, x, 3] and (y == 0 or not c[y - 1, x, 3]):
                    top_rows[y, x] = True
        c[top_rows, :3] = RIM_C
        borda[f"{lado}_{var}"] = c


# ------------------------------------------------------------------ atlas + json
def atlas(tiles, w, h, nome):
    n = len(tiles); cols = 8; rows = (n + cols - 1) // cols
    A = np.zeros((rows * h, cols * w, 4), np.uint8)
    idx = {}
    for k, (key, t) in enumerate(tiles.items()):
        r, col = divmod(k, cols)
        A[r * h:r * h + t.shape[0], col * w:col * w + t.shape[1]] = t
        idx[key] = [col, r]
    Image.fromarray(A).save(OUT + nome + ".png")
    return idx


if VALCOROA:
    # só o que a cena do Valcoroa usa vai para o jogo: o bastião de canto, a saia e a muralha em tiles são do mapa
    # fechado por muralha, que o Valcoroa não tem
    for nome in [n for n in pecas if n not in VALCOROA_ALVO and n != "castelo_valcoroa" and not n.startswith("mureta_")]:
        pecas.pop(nome)
        os.remove(OUT + f"pecas/{nome}.png")
meta = {"tile": [TW, TH],
        "chao": {"tamanho": [TW, TH], "centro": [TW // 2, TH // 2], "tiles": atlas(chao_tiles, TW, TH, "chao")}}
if not VALCOROA:
    meta["borda"] = {"tamanho": [BW, BH], "centro": [BOX, BOY], "tiles": atlas(borda, BW, BH, "borda")}
    meta["muralha"] = {"tamanho": [CW, CH], "centro": [OX, OY], "tiles": atlas(muralha, CW, CH, "muralha")}
meta["pecas"] = pecas
json.dump(meta, open(OUT + "mapa2d.json", "w", encoding="utf-8"), ensure_ascii=False, indent=1)
print("ok", len(chao_tiles), len(borda), len(muralha), len(pecas))
