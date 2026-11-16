# Make Your Enemy! — instruções para agentes

As regras do projeto estão em `CLAUDE.md` e valem para qualquer modelo. Não duplicar regras aqui.

Desenvolvimento paralelo: duas sessões em worktrees separadas (`gameplay` e `content`). Antes de qualquer coisa, ler a seção "Desenvolvimento paralelo" de `CLAUDE.md` e `docs/WORKFLOW.md`. Resumo obrigatório: trabalhar só na sua worktree e branch; nunca mexer na `main` nem na worktree da outra sessão; rodar o `check` antes de finalizar; commits pequenos; sem merge na `main`, force push, reset destrutivo ou descarte de alterações sem autorização do dono; conflitos resolvidos juntando as versões; uma sessão no Studio por vez; mudanças de Studio separadas das de código; nunca DataStores de produção em testes; registrar a tarefa em `docs/WORK_IN_PROGRESS.md`.

Ordem de leitura para começar uma tarefa:
1. `CLAUDE.md` — regras de trabalho e de código, comandos.
2. `PROJECT_HANDOFF.md` — estado atual e prioridades.
3. `docs/ARCHITECTURE.md` — onde fica cada coisa e onde integrar.
4. `docs/TOOLKIT.md` — testes, scanner, diagnóstico, formato de relatório.

As rotinas `/audit`, `/find-bugs`, `/optimize`, `/security`, `/regression`, `/release-check`, `/update-docs` e `/mye-art-production` (produção artística; `docs/ART_PIPELINE.md` seção 11) são procedimentos em Markdown em `.claude/skills/<nome>/SKILL.md`: quem não tem suporte a skills lê o arquivo e segue os passos.

Depois de qualquer mudança em `src/` ou `default.project.json`: `.tools\lune\lune.exe run tools/dev/check`.
