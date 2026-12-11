# Tower Defense Roguelite (Godot)

Tower defense roguelite 2D (isométrico, pixel art) para PC (Steam) e navegador, com mouse e teclado. O jogador compra torres numa loja com reroll, posiciona em grade e monta composições de classes cujos gatilhos disparam em cadeia contra hordas de centenas de inimigos.

Este repositório é o **porte para Godot** do jogo em Phaser 4 + TypeScript (`PedroHCSalgueiro/TowerDefenserRL`). O Phaser é referência de comportamento e fonte dos testes de paridade. Clone local de consulta: `C:\Users\pedro\Documents\TowerDefenserRL-reference` (somente leitura; não copiar código para cá). Em 28/11/2026 esse clone não existia no disco; re-clonar só com o aval do Pedro. Os golden files estão congelados de propósito (economia e ondas antigas do Phaser): não regenerar.

**Decisão de 26/11/2026:** o mundo do jogo vai para **2D** (desde 10/12/2026 o `game.tscn` usa só o mundo 2D de `render2d/`; o render 3D saiu), e haverá **uma facção única de inimigos** para todas as regiões. Ainda não registrada no Notion; registrar só com o aval do Pedro.

## Contexto e fontes de verdade

- Plano do porte: `docs/plano-porte-godot.md`.
- Direção aprovada para cenários: `docs/direcao-visual-cenario.md`.
- Proposta de biomas, transições e relevo, com decisões pendentes: `docs/plano-cenario.md`.
- Mini-GDD (regras do jogo; página índice com visão, pilares e loops): https://app.notion.com/p/3e4c656560ae81f4b23dc4c4ece91da4. Os sistemas ficam em subpáginas dele, com a numeração original ("Sistema 4" = Estrelas): Sistema 1 (torres, classes, gatilhos); Sistemas 2 a 5 (economia, loja, estrelas, núcleo); Sistemas 6 e 7 (hordas, mapa que cresce); Sistemas 8 a 10 (relíquias, Laboratório, recompensas); Ritmo, Jogador, Escopo e Protótipo 1; Mira, projéteis e decisões de design; Em aberto e Riscos; Histórico de mudanças.
- Documento Técnico (arquitetura original do Phaser): https://app.notion.com/p/3e5c656560ae81e991d3fc03b62227a4
- Diário de Desenvolvimento: https://app.notion.com/p/3e5c656560ae811f9631fdd9de2301f0
- Teste Godot: https://app.notion.com/p/3f9c656560ae81fb8a12ce9a4607b871
- Direção de Arte: https://app.notion.com/p/3ebc656560ae8102a571de5ca487830d
- Guia de Estilo Visual — Personagens: https://app.notion.com/p/3fac656560ae8150933de77457155594
- Regras de estilo para agente de imagem (cenário e peças): https://app.notion.com/p/40fc656560ae81e9b794ce92ae48269d

Se fontes divergirem, use esta precedência: decisão explícita mais recente do Pedro; Mini-GDD para regras de jogo; direção visual aprovada para arte; comportamento do Phaser para tarefas de porte/paridade; arquitetura e convenções deste arquivo para implementação. Propostas marcadas como pendentes não são decisões aprovadas, e itens da subpágina "Em aberto" nunca valem como decisão. Se a divergência mudar o resultado do jogo ou a direção aprovada, explique e pergunte antes de decidir.

## Como trabalhar e tomar decisões

1. Entenda o resultado esperado e identifique os sistemas e documentos relevantes antes de editar.
2. Use julgamento próprio em detalhes técnicos reversíveis: siga padrões existentes, preserve comportamento e escolha a solução mais simples que atende aos requisitos.
3. Pergunte ao Pedro antes de mudanças que alterem regras, equilíbrio, progressão, experiência do jogador, direção visual aprovada, escopo ou que possam descartar trabalho. Se faltar uma decisão, descreva opções e impacto de forma objetiva. Não pergunte sobre detalhes que podem ser inferidos com segurança.
4. Para tarefas claras e de baixo risco, apresente brevemente a abordagem e execute sem esperar uma confirmação adicional. Para trabalho extenso ou com etapas dependentes, proponha um checklist com critérios de pronto; peça confirmação apenas se houver decisão ou compromisso relevante a aprovar.
5. Faça mudanças pequenas e coerentes com o pedido. Se surgir um problema que mude o escopo ou revele risco, pare nessa parte, explique e continue o que for independente.
6. Ao concluir, resuma o que mudou, as verificações realizadas e limitações conhecidas. Não afirme que algo passou sem ter executado a verificação.

Para trabalho que atravessa conversas, use `PLANO.md` na pasta do assunto quando existir um conjunto de etapas que precise ser acompanhado. Em tarefas vindas do Notion, leia a tarefa e as seções do Mini-GDD que ela cita antes de implementar.

## Critérios de decisão do jogo

- Preserve regras do Mini-GDD e decisões explícitas já tomadas.
- Em porte, busque paridade com Phaser: mesma semente e comandos devem produzir o mesmo estado, salvo quando houver decisão explícita de mudar o comportamento.
- Mantenha a simulação independente de apresentação e determinística.
- Siga a direção visual aprovada e a legibilidade durante o jogo.
- Considere desempenho e limitações de Windows/Steam e navegador.
- Prefira soluções simples, dados configuráveis e consistentes com os padrões já usados no projeto.
- Quando duas opções atenderem aos requisitos, escolha a que reduz acoplamento e facilita balanceamento, depuração e evolução.

## Stack e alvos

- Godot 4.7, GDScript (C# não exporta para Web), renderer GL Compatibility.
- Alvos: Windows/Steam (GodotSteam posteriormente) e Web.
- Testes da simulação: GUT, executados headless.

## Arquitetura

- `sim/`: lógica pura em GDScript (`RefCounted`), sem `Node` ou cenas.
- `render/`: peças de apresentação sem nó de mundo: câmera (`CameraModel`, `CameraController`), projeção da vista (`GroundProjection`), `RenderConfig` e os modelos dos efeitos dos gatilhos (`TriggerFx`).
- `render2d/`: o mundo do jogo, em 2D; lê estado e eventos da simulação e não implementa regras. `mundo2d.gd` liga a ilha (`ilha_layout.gd`/`ilha_view.gd`), a grade (`grade_view.gd`: casa sob o mouse, seleção, pedaços oferecidos), os heróis (`torres_view.gd`), os inimigos (`inimigos_view.gd`), as ajudas de posicionamento (`ajudas_view.gd`), o combate (`combate_view.gd`: núcleo, projéteis, invocações), os gatilhos (`gatilhos_view.gd`) e a `Camera2D`. Números de apresentação em `data/render.json` e `data/cenario2d/` (conjunto sem arquivo próprio usa o Valcoroa). Vitrine sem interface: `scenes/valcoroa_onda.tscn`.
- `ui/`: nós `Control` e `Theme` central. Mantenha lógica de tela em models puros quando isso seguir o padrão existente; nós apresentam e encaminham interação.
- `data/`: números e configurações do jogo em JSON, seguindo a estrutura do Phaser. `data/sets/sets.json` define camadas (`layers`) mescladas em ordem sobre `data/`: `heroes` (regras comuns dos heróis, 8 classes, economia e ondas), pastas regionais (`valcoroa`, `costarubra`, `forjaferro`, `cripta`, `panteao`) e combinações (`valcoroa_costarubra`, `todas`, esta última para cenários de debug).
- `tests/`: testes da simulação e casos de paridade.
- `assets/` e `scenes/`: arte final carregada pelo jogo. Heróis do PixelLab em `assets/herois/<id>/` (copiados por `tools/arte/herois_pixellab.ps1`; vitrine: `dev/vitrine_herois.gd`); inimigos em `assets/inimigos/<nome>/`; `assets/personagens/<nome>/` guarda os modelos 3D antigos.
- `dev/prototipos/`: experimentos visuais fora do export.
- Arte de trabalho fica fora do repositório, em `E:\Programacao\Jogos\TD RogueLite\Arte` (consultar o `LEIA-ME.md` de lá quando necessário); apenas arquivos finais entram no projeto. A arte do PixelLab fica em `Arte\pixellab\<regiao>\` (personagens, efeitos, peças, prévias).

## Convenções e regras técnicas

- Não embutir números de jogo no código: use `data/`.
- Mudanças em regras da simulação devem ter cobertura em `tests/`.
- Simulação determinística: usar o RNG com semente portado de `rng.ts` do Phaser; não usar `randf()` nem `RandomNumberGenerator` na simulação.
- Tick fixo de 30/s; render interpola. Velocidades 1x/2x/3x significam mais ticks por quadro.
- Porte arquivo a arquivo quando isso ajudar a isolar paridade; atualizar os golden files correspondentes se o formato ou resultado esperado mudar de forma intencional. Mesma semente + mesmos comandos devem produzir o mesmo estado por onda.
- Atenção às diferenças entre TypeScript e GDScript: divisão, `Math.round`/`floor`, `int` e `float`. JSON do Godot carrega números como `float`: converta com `int()` quando necessário. Verifique os tipos ao dividir e comparar valores; `Array.has(2.0)` não encontra `2` em todos os contextos esperados.
- Convenção do porte: classes, métodos e propriedades em `snake_case`; chaves que cruzam fronteiras (eventos, comandos, golden/save em JSON) preservam `camelCase` do Phaser, por exemplo `{"type": "enemySpawned", "enemyId": 7}`. Célula da grade: `Vector2i`.
- Para entrada inválida, siga o padrão local: `push_error` e valor neutro (`null`) em vez de exceção; cubra com `assert_push_error` quando houver teste.
- Evite nomes que colidam com classes do Godot (por exemplo, use `SimMap` em vez de `GridMap`).
- Não adicione dependências ou addons sem necessidade técnica clara; explique o motivo.
- Arquivos pesados (`.glb`, `.png`, `.jpg`, `.blend`) são armazenados com Git LFS conforme `.gitattributes`. Otimize modelos e texturas para Web antes de exportar.

## Verificação e conclusão

- Escolha verificações proporcionais à mudança. Rode testes relevantes quando a tarefa os solicitar, quando mudar lógica coberta por testes ou quando forem necessários para afirmar que a alteração funciona. Não crie testes para mudanças sem comportamento testável; explique se uma verificação não puder ser executada.
- Para mudanças em heróis, classes, economia ou ondas, o playtest por bots é uma verificação útil: consulte `.claude/agents/testador.md` e gere o relatório em uma pasta temporária apropriada.
- Atualize tarefa no Notion ou Diário de Desenvolvimento quando fizer parte do pedido, do fluxo definido para aquela tarefa ou quando houver integração disponível e o registro for necessário para manter o trabalho acompanhado. Se a integração não estiver disponível, informe; não invente atualização.
- Não faça commit, push, publicação ou marque tarefa como concluída em sistema externo sem pedido ou autorização já dada para essa tarefa. Relate claramente o estado do trabalho local e externo.
- Nunca altere regra de jogo ou balanço por conta própria. Se o pedido não autorizar a decisão, registre a pergunta de design no local apropriado e peça orientação.

## Leitura eficiente e escopo

- Evite carregar arquivos grandes ou binários sem necessidade. Para imagens, prefira uma versão reduzida (cerca de 1000 px) quando suficiente. Em texto com mais de ~300 linhas (arquivo, log ou saída de comando), use Grep, `offset`/`limit` ou `| head`/`tail` em vez de ler tudo; leia mais só se o trecho não bastar para uma decisão segura.
- Não leia `data/waves.json`, `tests/golden/`, `addons/gut/`, `.godot/`, `build/` ou arquivos de personagens em massa sem relação com a tarefa; esses caminhos podem conter arquivos extensos ou gerados. Leia-os quando forem essenciais ao pedido ou à investigação.
- No Notion, leia só a subpágina do Mini-GDD do sistema que a tarefa cita; não leia o Mini-GDD inteiro, a "cópia até 13/10", o Conceito nem o Histórico de mudanças sem necessidade.
- Trabalhe na raiz deste repositório; não faça buscas na pasta pai sem necessidade explícita.
- Não abra subagentes, a menos que Pedro peça. Quando pedir, use esforço `medium`; para leitura, busca ou resumo, use o modelo Sonnet. `high`/`xhigh` ou Opus só se o Pedro pedir.

## Atalhos e planos ativos

- `/retomar <assunto>`: começo de conversa; lê só o PLANO.md do assunto e o estado do git e do CI, e propõe uma tarefa.
- `/fechar`: fim de sessão; testes, PLANO.md, rascunho do Diário, mensagem de commit e prompt de continuação.
- Trava (`tools/hooks/trava.ps1`, ligada em `.claude/settings.json`): bloqueia ferramentas pagas ou de apagar do PixelLab, escrita no Notion e `git commit`/`git push`. Quando ela negar, pergunte ao Pedro; só com o sim dele crie `.claude/trava-liberada` (libera uma ação) e tente de novo.
- Planos ativos: cenário 2D do Valcoroa em `E:\Programacao\Jogos\TD RogueLite\Arte\cenario\valcoroa\PLANO.md`; inimigos no PixelLab em `E:\Programacao\Jogos\TD RogueLite\Arte\pixellab\inimigos\PLANO.md`.

## Comandos locais

Os caminhos abaixo descrevem a máquina atual e podem não existir em outros ambientes. Verifique os caminhos disponíveis antes de executar comandos; não presuma que o executável ou addon esteja instalado.

- Godot 4.7.2 local: `E:\Download\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe` (pode ser atribuído a `$g`). O MCP do Godot procura `C:\Program Files\Godot\Godot.exe`; ajuste `GODOT_PATH` se necessário.
- Importar assets: `$g --headless --path . --import`
- Abrir editor: `$g --editor --path .`
- Rodar jogo: `$g --path .`
- Testes GUT 9.7.1 (prefira o resumo): `powershell -NoProfile -File tools/test/gut.ps1` (suíte inteira, cerca de 3 min) ou `-Tests ilha,shop` (só `tests/test_*ilha*.gd` e `tests/test_*shop*.gd`) e `-Name <trecho>` (só os testes com esse nome). Mostra total, falhas e os scripts mais lentos; o log completo fica em `%TEMP%\gut-resumo`. Comando cru: `$g --headless --path . -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit`
- Export: `$g --headless --export-release "Windows" build/windows/game.exe` ou preset `"Web"` (confirmar presets existentes).
- Playtest: `powershell -NoProfile -File tools/playtest/agent.ps1 -Out <pasta>`; relatório em `<pasta>/relatorio.md`. Consulte `.claude/agents/testador.md` para opções e interpretação.

Texturas extraídas de `sir-aldric.glb` durante a importação ficam fora do Git, conforme `.gitignore`.
