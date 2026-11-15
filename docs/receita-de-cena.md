# Receita de cena: a forma padrão de fazer o cenário de cada região

**Situação (13/11/2026):** aprovada pelo Pedro (ilha sem fundo, marco atrás do núcleo, moldura de 1 casa com área de jogo limpa, e o cenário sem alterar as regras do jogo).
Os rascunhos das três opções estão em `Arte/pixellab/esbocos/`.

## 1. A ideia

- **Não existe fundo.** Só existem os blocos do mapa, como uma ilha, sobre um vazio de uma cor só (céu, mar, névoa: uma cor por região).
- **O marco da região fica atrás do núcleo.** O mapa só cresce para a direita, para cima e para baixo
  (`sim/expansion/expansion_data.gd`), então esse lado nunca recebe pedaço novo.
- **Os inimigos andam em direção ao marco.** Em Valcoroa, é o castelo que o jogador defende.

## 2. Os três blocos

| Bloco | O que é | Como é feito |
|---|---|---|
| **Marco** | o chão atrás do núcleo, com **uma peça grande e inteira** (castelo, farol, forja, mausoléu, templo) e a entrada dela | fixo, igual em toda partida; pode ser arrumado à mão no editor |
| **Base** | o pedaço inicial, com o núcleo e o caminho em zigue-zague | por regra, a partir do mapa |
| **Expansão** | cada pedaço novo (e as ligações) | por regra, a partir do mapa, com sorteio |

Como o mapa cresce diferente a cada partida e fica irregular, base e expansão **não podem ser montadas à mão**:
quem veste o bloco são regras, iguais para todas as regiões.

## 3. Regras de vestir um bloco (iguais para toda região)

1. **Dentro da área de jogo, nada que atrapalhe.** Toda casa de um pedaço é caminho ou casa de construir.
   Ali só entra detalhe chato de chão (flor, tufo, pedrinha), que não ocupa a casa.
2. **Moldura:** uma faixa de 1 casa em volta da ilha, que não é de jogo. É nela que ficam a borda, as peças altas e os enfeites.
3. **Atrás** (lados de cima da tela): borda da região (mureta, cerca, paliçada), peças altas e enfeites em grupos.
4. **Na frente** (lados de baixo da tela): só a saia do bloco (terra ou pedra) e, no máximo, enfeite baixo. Nada cobre a área de jogo.
5. **Quando um pedaço abre**, a moldura daquele lado sai e a nova é calculada.
6. **O cenário não mexe nas regras do jogo** (sugestão que já estava em `docs/plano-cenario.md`, decisão 3).

## 4. O molde: as mesmas vagas em toda região

| Vaga | Quantas | Tamanho (pixels da arte; herói = 34) | Quem faz |
|---|---|---|---|
| Cor do vazio | 1 | — | dados |
| Chão, caminho, praça e saia do bloco | 1 conjunto | losango 48×24 | nosso gerador, com as cores da região |
| Detalhes de chão | cerca de 6 | até 16 | nosso gerador |
| Borda de trás (trecho que repete) | 1 | 4 casas de comprimento, até 30 de altura | PixelLab |
| Canto ou pilar da borda | 1 | 1 casa | PixelLab |
| Peças altas | 4 | 60 a 110 de altura | PixelLab |
| Enfeites da moldura | 8 | 24 a 72 | PixelLab |
| **Marco** | 1 | pegada de 7×7 casas (336 de largura), até 420 de altura | PixelLab |
| Entrada do marco (praça e 2 a 4 peças de guarda) | 1 conjunto | — | praça no gerador, peças no PixelLab |
| Núcleo | 1 | cerca de 56×72 | o que já existe, até a decisão 5 do `plano-cenario.md` |

São cerca de 15 imagens geradas por região, contra as 35 do molde antigo.

## 5. Passos de uma região nova

Cada passo tem o seu "pronto quando" e só segue com o sim do Pedro.

1. **Ficha da região.** Meia página: lugar, marco, borda, cor do vazio, paleta e a lista do molde preenchida.
   *Pronto quando:* o Pedro aprova a ficha.
2. **Referência do marco.** Imagens de ideia (nunca copiar arte de outro jogo) e o que se tira de cada uma.
   *Pronto quando:* dá para dizer em três frases como o marco é.
3. **Marco.** Gerar de 2 a 4 tentativas e conferir: ângulo 2:1, pegada de 7×7 casas, sem chão embaixo, entrada virada para o caminho.
   *Pronto quando:* o Pedro olha e diz que parece o lugar (em Valcoroa: "isso é um castelo").
4. **Kit da moldura.** Borda, canto, peças altas e enfeites, nos tamanhos da tabela, duas tentativas de cada.
   *Pronto quando:* todas passam na conferência de ângulo, tamanho e base.
5. **Chão e saia** no gerador, com as cores da região.
6. **Prévia por script:** marco + base + 2 pedaços, vestidos pelas regras da seção 3.
   *Pronto quando:* o Pedro aprova a imagem.
7. **Godot:** registrar as peças e ligar as regras ao mapa de verdade, uma camada por vez.
   *Feito no Valcoroa (15/11):* `tools/arte/gerar_ilha_valcoroa.py` registra as peças; as regras ficam em
   `data/cenario2d/<região>.json`; `render2d/ilha_layout.gd` faz a planta e `render2d/ilha_view.gd` desenha.
   Para uma região nova, basta um arquivo de regras e as peças dela.

## 6. O que se constrói uma vez só

- **Planta padrão:** onde fica o bloco do marco em relação ao núcleo e como a moldura é calculada.
- **Script de prévia** que veste qualquer mapa pelas regras (substitui o `montar_teste.py`, feito à mão para uma cena).
- **Receita de geração** com conferência automática (ângulo, tamanho, chão embaixo). Os ajustes que funcionaram
  estão na memória `pixellab-como-usar`.
- **Modelo da ficha.**

## 7. Riscos e perguntas abertas

- **Marco grande:** o PixelLab só dá fundo transparente até 200×200. O marco precisa de uns 340×420 e vem com fundo
  de cor lisa, removido por preenchimento a partir dos cantos (validado no castelo de Valcoroa, semente 7 da rodada 3: `Arte/pixellab/testes/castelo_marco/r3_s7_recorte.png`, 333×414 px).
- **Ligação do marco com o núcleo (resolvido em 14/11):** o núcleo saiu da casa (1, 2) e foi para (0, 5), no meio da
  borda de trás da base, em frente ao portão do marco (`data/expansion.json`, caminho da base com as mesmas 31 casas).
  O bloco do marco fica na mesma faixa da base, sem degrau.
- **Bioma numa run que mistura regiões** (decisão 2 do `plano-cenario.md`): continua aberta.
