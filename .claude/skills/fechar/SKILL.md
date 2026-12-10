---
name: fechar
description: Fim de sessão do Tower Defense Roguelite. Roda os testes, atualiza o PLANO.md do assunto, rascunha a entrada do Diário e a mensagem de commit, e escreve o prompt de continuação uma vez. Use quando o Pedro disser "/fechar", "terminamos por hoje", "salva o estado".
---

# /fechar

Objetivo: deixar o estado salvo em arquivo para a próxima conversa começar lendo só o PLANO.md.

1. **Testes.** Veja `git status --short` primeiro: se nada mudou em `sim/`, `render/`, `render2d/`, `ui/`, `data/`,
   `scenes/` ou `tests/` (ex.: sessão só de arte no PixelLab), pule os testes e diga "testes pulados: sem mudança
   de código". Senão, rode `powershell -NoProfile -File tools/test/gut.ps1`. Se a sessão só mexeu numa área, use
   `-Tests <trecho>` (ex.: `-Tests ilha`); se mexeu em `sim/` ou `data/`, rode a suíte inteira.
   Mostre só o resumo que o script imprime. Falhou: diga qual teste e pare aqui até o Pedro decidir.
2. **O que mudou.** `git status -sb` e `git diff --stat`. Se aparecer `tests/golden/`, avise em destaque:
   golden só muda com o aval do Pedro.
3. **PLANO.md do assunto.** Atualize com teto de tamanho:
   - "Estado" com até 10 linhas, "Próximos passos" com até 5;
   - histórico antigo não cresce aqui (fica nos commits);
   - se o PLANO.md está fora do repositório (ex.: `E:\Programacao\Jogos\TD RogueLite\Arte\...`), mostre o
     trecho novo antes de salvar.
   Se o assunto ganhou um plano novo, acrescente uma linha no índice de memória (MEMORY.md) e na seção
   "Planos ativos" do CLAUDE.md.
4. **Diário.** Escreva no chat um rascunho de 5 a 10 linhas da entrada do Diário de Desenvolvimento
   (o que foi feito, decisões, o que falta). Só grave no Notion se o Pedro disser sim; a trava
   (`tools/hooks/trava.ps1`) bloqueia a escrita até lá. Decisões de design novas vão para a lista de
   "Perguntas de design", também só com o sim.
5. **Commit.** Proponha a mensagem de commit (português, 1 linha + detalhes curtos). Não faça commit nem push
   sem pedido; a trava também bloqueia.
6. **Prompt de continuação.** Escreva uma vez, no fim: 3 a 5 linhas com o assunto, o arquivo do plano e a
   próxima tarefa. Comece com `/retomar <assunto>`.

Regras: não abra subagentes (o testador só se o Pedro pedir); não mude regra nem balanço; respostas curtas.
