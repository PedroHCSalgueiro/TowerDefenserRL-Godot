---
name: retomar
description: Começo de conversa do Tower Defense Roguelite. Lê só o PLANO.md do assunto e o estado do git e do CI, e propõe UMA próxima tarefa. Use quando o Pedro disser "/retomar <assunto>", "vamos continuar o cenário", "onde paramos?".
---

# /retomar

Objetivo: começar a conversa barata, sem investigar o projeto de novo.

1. **Achar o plano.** O argumento é o assunto (ex.: `cenário`, `2D`, `inimigos`). Os planos ativos estão
   listados no índice de memória (MEMORY.md) e na seção "Planos ativos" do CLAUDE.md. Leia **só** o PLANO.md
   do assunto. Sem argumento ou sem plano que case: liste os planos ativos em uma linha cada e pergunte qual.
2. **Estado em 3 comandos** (não leia mais nada):
   - `git status -sb` → anote o "ahead N" e arquivos soltos;
   - `git log --oneline -5`;
   - `gh run list --limit 2` → resultado do CI e a que commit ele se refere. Se o `gh` falhar, escreva
     "CI não verificado" e siga, sem tentar de novo.
3. **Responder em até 8 linhas**, em português simples:
   - onde paramos (2 a 3 linhas, do PLANO.md);
   - git/CI em uma linha (ex.: "7 commits sem push; CI vermelho no 98b7809");
   - **uma** próxima tarefa proposta, com o critério de pronto;
   - pergunte se pode começar. Não comece a editar antes do sim.

Regras: não releia CLAUDE.md nem docs inteiros; não abra subagentes; não escreva o prompt de continuação aqui
(ele vai só no /fechar).
