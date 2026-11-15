---
name: update-docs
description: Atualiza a documentação do Make Your Enemy! depois de uma mudança relevante, mantendo só informação atual e útil. Use quando pedirem /update-docs e ao fim de tarefas que mudem arquitetura, estado de um sistema, regras ou decisões de design.
---

# /update-docs — atualizar a documentação

Cada informação mora em **um** arquivo. Corrigir no lugar; não acrescentar histórico, "antes era assim" nem resumo de tarefa.

| Arquivo | Contém | Atualizar quando |
|---|---|---|
| `CLAUDE.md` | Regras de trabalho e de código; comandos | Uma regra ou comando mudou |
| `AGENTS.md` | Só aponta para `CLAUDE.md` | Nunca duplicar regras aqui |
| `PROJECT_HANDOFF.md` | Porta de entrada: estado em uma página, testes manuais pendentes, prioridades | Prioridades ou pendências mudaram |
| `docs/ARCHITECTURE.md` | Como o código funciona hoje e onde integrar | Módulo, remote, fluxo, invariante ou ponto de integração mudou |
| `docs/DEV_STATUS.md` | Estado de cada parte: confirmado no Studio, testado no harness, não testado, provisório | Algo foi implementado, testado ou confirmado pelo usuário |
| `docs/GAME_DESIGN.md` | Decisões de design; "Planejado" = ainda não implementado | O usuário decidiu algo |
| `docs/PERSISTENCE.md` | Session lock, salvamento, documento salvo, parâmetros, riscos, testes com DataStore real | Formato salvo, regra de lock/save ou parâmetro de `GameConfig.Data` mudou |
| `docs/TOOLKIT.md` | Ferramentas, testes, diagnóstico, formato de relatório | Ferramenta, helper do harness ou rotina mudou |
| `docs/audits/*.md` | Achados | Achado corrigido ou aceito: mudar só a linha "Situação" |

Passos:
1. Listar o que a mudança alterou de fato (arquivos tocados, comportamento, decisões do usuário).
2. Para cada linha da tabela afetada, editar o trecho. Conferir contra o código real, não contra a memória da conversa.
3. Remover o que ficou falso (sistema removido, pendência resolvida). Só marcar como confirmado no Studio o que o usuário disse ter testado.
4. Sistema planejado que foi implementado sai de "Planejado" em `GAME_DESIGN.md` e entra em `ARCHITECTURE.md` e `DEV_STATUS.md`.
5. Conferir que nenhum doc cita arquivo, função, remote ou comando que não existe (`.tools\lune\lune.exe run tools/dev/scan map` dá a lista real).
6. Manter curto: se um arquivo passar de ~150 linhas, cortar redundância antes de acrescentar.
