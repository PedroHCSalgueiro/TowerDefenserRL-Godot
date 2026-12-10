# Proposta: inimigos dragões e horda sorteada

> **Status: proposta.** Em 07/12/2026 o Pedro aprovou a direção (horda sorteada por orçamento) e respondeu as perguntas da §7. Ainda falta: escolher os nomes, calibrar números no playtest e registrar no Mini-GDD (Sistema 6, hordas).
> Escrita em 07/12/2026. A história está em standby; esta proposta só usa o tema (dragões apagados + esqueletos) para dar cara aos inimigos.

## 1. Resumo

- Uma facção única (decisão de 26/11): **a Ninhada Apagada**, dragões sem fogo e esqueletos que os acompanham.
- Paleta da facção: azul-ardósia ou roxo-noite, olhos de brasa fraca. Evitar tons de fogo (Forjaferro) e cinza puro (Cripta).
- **Muitos inimigos diferentes**, entrando em levas, cada um pedindo uma resposta diferente do jogador.
- **Horda sorteada com regras**: cada onda tem um orçamento de ameaça fixo; o sorteio monta a mistura. Chefões continuam fixos.
- **Aviso da próxima horda**: só a próxima onda, completa.

## 2. Os inimigos

Números de vida e velocidade são **relativos ao comum de hoje** (`data/enemies.json`: comum 30 de vida, velocidade 1,0) e são só ponto de partida para o playtest.

| Inimigo | Papel (tipo atual) | Anda | Vida | Veloc. | O que faz | Custo | Entra na onda |
|---|---|---|---|---|---|---|---|
| **Ossinho** | massa (comum) | chão | 0,8× | 1,0× | Esqueletinho desengonçado, vem em bando | 1 | 1 |
| **Lagartixa de osso** | corre (rápido) | chão | 0,6× | 2,0× | Esqueleto de lagarto rente ao chão | 2 | 2 |
| **Filhote sem asa** | massa (comum) | chão | 1,2× | 0,9× | Dragãozinho gordinho que tropeça | 2 | 3 |
| **Dragonete** | voa (voador) | ar, segue o caminho | 0,8× | 1,2× | Dragãozinho de asa rasgada | 3 | 5 |
| **Casco** | aguenta (blindado) | chão | 2,5× | 0,6× | Dragão-tartaruga de carapaça de pedra, armadura alta | 6 | 6 |
| **Escudeiro de escama** | aguenta (blindado) | chão | 1,5× | 0,8× | Esqueleto com escama gigante como escudo; armadura normal | 5 | 8 |
| **Serpe de osso** | corre | chão | 1,0× | 1,6× | Cobra-dragão de vértebras, zigue-zague (visual) | 3 | 9 |
| **Evocador de ossos** | multiplica | chão | 2,0× | 0,7× | De tempos em tempos levanta 2–3 Ossinhos | 8 | 11 |
| **Cavaleiro de lagarto** | troca de forma | chão | 1,5× | 1,8× | Quando o lagarto morre, o esqueleto cai e segue a pé (vira Ossinho) | 5 | 13 |
| **Ovo andante** | multiplica | chão | 1,5× | 0,7× | Ovo rachado com perninhas; ao morrer, choca 1 Filhote | 3 | 15 |
| **Carregadores do ovo** | sabota | chão | 3,0× | 0,6× | Dois Ossinhos levando um ovo grande; se chegar ao núcleo, choca (dano extra) | 10 | 17 |
| **Ginete de dragão** | voa (elite) | ar | 6,0× | 1,0× | Esqueleto montado num dragão jovem | 12 | 22 |
| **Apagador** | sabota | chão | 1,5× | 1,0× | Cultista de lanterna apagada; desliga por alguns segundos a torre por onde passa | 8 | 24 |
| **Evocador de dragão** | multiplica (elite) | chão | 4,0× | 0,6× | Chama Filhotes ou Dragonetes | 15 | 27 |

**Chefões (fixos):**

| Onda | Chefão | Ideia |
|---|---|---|
| 20 | **Dragão de Osso** | Grande, lento, blindado. Pode chamar Ossinhos em fases da vida. |
| 40 | **Mãe-Dragão** | Chefão final. |

**Elite** continua como modificador (já existe em `data/enemies.json`: vida ×6, velocidade ×0,8). Qualquer inimigo pode vir "elite", com brilho de brasa mais forte, custando **5× o custo normal**.

### Checagem "cada um pede uma resposta diferente"

| Comportamento | Inimigos | Resposta do jogador |
|---|---|---|
| Massa | Ossinho, Filhote | Dano em área |
| Corre | Lagartixa, Serpe, Cavaleiro | Lentidão, alcance, dano rápido |
| Aguenta | Casco, Escudeiro | Perfurar armadura, dano alto num alvo só |
| Multiplica | Evocadores, Ovo | Focar o evocador, matar antes que espalhe |
| Voa | Dragonete, Ginete | Torres que acertam o ar |
| Sabota | Carregadores, Apagador | Prioridade de alvo, torre redundante |

Se no playtest dois inimigos parecerem iguais na prática, um sai ou muda.

## 3. Horda sorteada com regras

### 3.1 Orçamento de ameaça

- Cada onda tem um **orçamento** (pontos de ameaça), em `data/`.
- Cada inimigo tem um **custo** (tabela acima). O sorteio "compra" inimigos até gastar o orçamento.
- Sugestão para calibrar: **medir as ondas atuais com esses custos**. Assim a primeira versão da horda sorteada tem a mesma dificuldade de hoje, e o balanço parte de um lugar conhecido.

### 3.2 Regras do sorteio

1. Só entram inimigos já liberados (coluna "Entra na onda").
2. **No máximo 1 inimigo novo por onda.** Na onda em que estreia, ele vem garantido e com a etiqueta "novo!" no aviso.
3. Pelo menos 40% do orçamento vai para massa (Ossinho, Filhote), para a onda ter volume.
4. Limites por papel: voadores até 40% do orçamento; evocadores no máximo 2 por onda antes da onda 20; sabotadores no máximo 1 por onda antes da onda 30.
5. Ondas 20 e 40: chefão fixo, mais uma escolta pequena sorteada.
6. Os números (porcentagens e limites) ficam em `data/`, não no código.

### 3.3 Temas de onda

A partir da onda 6, cerca de 30% das ondas recebem um tema sorteado. O tema puxa o sorteio para um grupo, sem proibir os outros:

| Tema | Puxa para |
|---|---|
| **Ninhada** | Filhotes, Ovos, Evocador de dragão |
| **Cavalaria** | Cavaleiros, Lagartixas, Serpes |
| **Ritual** | Evocadores, Ossinhos |
| **Céu** | Dragonetes, Ginete |
| **Muralha** | Casco, Escudeiro |

Nunca o mesmo tema em duas ondas seguidas.

### 3.4 Ordem de entrada

A onda sai em **pulsos** (grupos com pequenas pausas), não numa fila contínua. Assim um Casco pode vir protegendo um grupo de Ossinhos, por exemplo. A regra dos pulsos fica para a implementação, com números em `data/`.

## 4. Aviso da próxima horda

- **Próxima onda:** tema (se tiver), ícones dos inimigos com a quantidade, e etiqueta "novo!" no inimigo que estreia. Exemplo: `Cavalaria · 🦎 x12 · 🐍 x4 · Cavaleiro x3 · novo!`
- Isso conversa com a loja: o jogador vê o que vem e compra a resposta.

## 5. Determinismo e paridade

- O sorteio usa o RNG com semente do projeto (o de `rng.ts`), num **fluxo separado só para as ondas**. Assim, comprar, rerolar ou posicionar torres não muda a horda já anunciada.
- Cada onda é sorteada com 1 de antecedência (para o aviso) e fica no estado da run e no save.
- **Paridade com o Phaser:** as ondas fixas de hoje (`data/waves.json`) continuam existindo como modo "fixo", usado pelos testes de paridade e golden files (que não serão regenerados). O jogo novo usa o modo "sorteado".

## 6. Ordem de trabalho sugerida (em levas)

| Leva | Conteúdo | Mecânica nova na simulação |
|---|---|---|
| **1** | Ossinho, Lagartixa, Filhote, Dragonete, Casco, Escudeiro; horda sorteada; aviso da próxima onda | Gerador de ondas por orçamento; aviso |
| **2** | Evocador de ossos, Cavaleiro de lagarto, Ovo andante, Serpe | Inimigo cria inimigo; morrer e virar outro |
| **3** | Carregadores do ovo, Apagador, Ginete, Evocador de dragão | Sabotador (efeito em torre/núcleo) |
| **Chefões** | Dragão de Osso, Mãe-Dragão | Fases de chefão (se houver) |

Cada leva: regras e números em `data/`, testes em `tests/`, playtest por bots.

### Custo de arte (PixelLab)

- Boneco parado (v3, 48 px): 2 gerações cada. Os 14 inimigos + 2 chefões ≈ 32 gerações, sem animação.
- A animação de andar custa à parte, por boneco.
- Corpo humano (Ossinho, Escudeiro, Evocadores, Cultistas) o v3 faz bem. Quadrúpedes e dragões (Lagartixa, Casco, Filhote, Dragonete) são incógnita: **testar 1 ou 2 antes** de gerar a leva inteira.
- Hoje restam cerca de 84 gerações. Fazer por leva.

## 7. Decisões do Pedro (07/12/2026)

1. **Horda sorteada por orçamento:** aprovada como direção.
2. **Aviso:** só a próxima onda.
3. **Escudeiro:** armadura normal (sem mecânica de direção).
4. **Evocados contam para o orçamento**, com custo menor que o inimigo normal; recompensa pequena, algo como 1 de ouro. Testar depois.
5. **Inimigos evocados ou chocados dão recompensa:** a mesma regra do item 4 (pequena, cerca de 1 de ouro, a testar).
6. **Ginete:** esqueleto em cima do dragão.
7. **Nomes** (os favoritos): facção **Ninhada Apagada**. Ossinho = **Chocalho**, Lagartixa de osso = **Lagartossa**, Filhote sem asa = **Tropeço**, Dragonete = **Asa-Rota**, Casco = **Cascudo**, Escudeiro de escama = **Porta-Escama**, Serpe de osso = **Vértebra**, Evocador de ossos = **Coveiro**, Cavaleiro de lagarto = **Galope**, Ovo andante = **Ovo-Pé**, Carregadores do ovo = **Procissão**, Ginete de dragão = **Ginete**, Apagador = **Abafador**, Evocador de dragão = **Ninhadeiro**, chefão 20 = **Ossário**, chefão 40 = **Mãe-Brasa**.

Roteiro de arte (um personagem por vez): `Arte\pixellab\inimigos\ROTEIRO.md`.
