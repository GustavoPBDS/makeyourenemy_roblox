# Make Your Enemy! — regras do projeto

Jogo Roblox (Luau, Rojo). Ciclo: obter itens → criar boss no Boss Gate → lutar na arena pública → recompensas.

Para retomar o projeto: `PROJECT_HANDOFF.md` (estado e prioridades) e `docs/ARCHITECTURE.md` (como o código funciona e onde mexer).

## Trabalho
- Economia de tokens: ler só arquivos da tarefa; respostas curtas; sem subagentes/pesquisas sem necessidade. Para achar arquivos, usar `docs/ARCHITECTURE.md` e `tools/dev/scan map` em vez de reler `src/`.
- Implementar somente o que foi pedido; não antecipar etapas futuras.
- Não inventar Asset IDs nem elementos (Fire, Water, Wind, Earth, Light, Darkness).
- Sem armaduras, armas, pets nem distribuição manual de pontos (direção de progressão em `docs/GAME_DESIGN_V2.md`).
- Controles: M1 ataque, Q Dash fixo, Z/X/C/V slots de skill, E só interação com o mundo (`GameConfig.Controls`). Nenhuma skill tem tecla própria nem usa E.
- Não inventar skills oficiais: o catálogo (`Config/Abilities`) só recebe conteúdo definido pelo usuário. Skills do jogador e itens de boss são separados.
- Depois de mexer em `src/` ou `default.project.json`: rodar `.tools\lune\lune.exe run tools/dev/check` e mostrar o resultado.
- Testes automáticos para risco real (dados, remotes, recompensas, arena, ciclo de vida). Visual = teste manual do usuário.
- Marcar sempre: TESTADO (harness) / NÃO TESTADO / TESTE MANUAL (Studio).
- Resposta pós-tarefa: Implementado / Arquivos / Testes / Pendências / Próximo passo.

## Código
- `src/shared` (config/tipos), `src/server` (autoridade), `src/client` (UI/VFX). Mapeamento em `default.project.json`.
- Dados em `src/shared/Config/*`; sem números mágicos na lógica.
- Servidor valida tudo que vem de remotes (tipos, posse, limites, rate limit). Cliente nunca define dano/recompensa.
- Remotes são declarados em `default.project.json` (ReplicatedStorage.Remotes), ligados só em `server/Main.server` e classificados em `tests/specs/Remotes.spec.luau`.
- Logs via `Shared/Log` com código estável: `Log.warn("CODE", "Module", {campos})`. Rejeições esperadas = debug.
- `pcall` apenas em fronteiras que podem falhar (DataStore etc.).
- Nomes em inglês. Limpar conexões/instâncias de objetos com ciclo de vida.
- Um único boss público por servidor: tudo passa por `server/ArenaService` (estados, fila, reserva, morte, recompensa). Não criar bosses fora dele.
- Posição do personagem não é prova de nada (o cliente a controla): participar da arena exige o acesso concedido pelo servidor (`arenaAccess`).
- Balanceamento da arena só em `GameConfig.Arena`; fórmula de escala só em `server/EncounterScaling`.
- Atributos do jogador: valores em `Config/PlayerStats`, fórmulas só em `server/Progression/StatFormulas`, aplicados ao dano só em `CombatService.damageBoss` / `damagePlayer`. Toda origem de bônus entra por `PlayerStatsService.setSource` com um nome próprio. Atributos finais não são salvos.
- Nível não dá atributos. Crit Damage é dano adicional (100% = 2×).
- Skill só entra na coleção por `ProgressionService.unlockAbility(player, id, source)`. O cliente nunca nomeia a skill a usar (manda `"Dash"` ou o número do slot); loadout só por `SkillService`. Comportamento de combate novo = módulo em `server/Skills`.
- Skill oficial nova segue `docs/ART_PIPELINE.md` (referência: Fireball): o servidor decide e anuncia as etapas (`SkillCast`, `SkillProjectile`, `SkillImpact`, `BossStatus`), a aparência fica em `client/Vfx/Looks/<id>` usando o kit `client/Vfx`, ids de textura/animação/som só em `Config/VfxAssets` (vazio = ainda não publicado; nunca inventar). Skill inicial = `starter = true` (não é salva, não dá bônus). Skill só entra no catálogo completa.
- Missões: conteúdo só em `Config/Quests` (definido pelo usuário; não inventar missões oficiais). Progresso só por `GameEvents` no servidor, nunca informado pelo cliente; comportamento novo = tipo em `server/Quests/ObjectiveTypes`, nunca um script por missão. Recompensa só por `QuestService.claim`. Objetos do mundo = tag + atributo no mapa (`WorldInteractionService`), sem script por objeto.
- Dados salvos só mudam pela API do `server/PlayerDataService` (nenhum módulo recebe a tabela do perfil nem chama o DataStore). Evento importante pede `requestSave`; compra só é confirmada após `applyReceipt`/`flush` devolverem `true`. Regras em `docs/PERSISTENCE.md`.
- Campo persistente novo: `server/Data/ProfileSchema` + testes em `PlayerData.spec`; formato incompatível exige subir `VERSION` e escrever migração. Atributos derivados não são salvos.
- Nada de teste nem de diagnóstico dentro de `src/`. Administração só existe pelo Owner Panel: `server/AdminService` + `server/Admin/*`, autorizada a cada pedido pelo UserId numérico em `server/Admin/AdminConfig` (0 = desligada). Nenhuma outra porta administrativa: nada por nome, DevMode, amizade, grupo ou servidor VIP; nada de execução de código. Ação nova = entrada em `server/Admin/*Actions` chamando o serviço dono da regra (as entradas "ADMINISTRATION ONLY" dos serviços não são chamadas de outro lugar).

## Desenvolvimento paralelo (Git e worktrees)
Detalhes, pastas e comandos em `docs/WORKFLOW.md`. Regras permanentes:
- Cada sessão trabalha só na sua worktree: `MakeYourEnemy-Gameplay` (branch `gameplay`) ou `MakeYourEnemy-Content` (branch `content`). Antes de começar: `git branch --show-current` e `git status`.
- Nenhuma sessão modifica a `main` nem trabalha na pasta original `MakeYourEnemy` (é do dono, para integração).
- Nenhuma sessão lê, altera, commita ou descarta arquivos da worktree da outra.
- Rodar o `check` antes de finalizar uma tarefa. Commits pequenos e descritivos na própria branch.
- Merge na `main` e push só com autorização do dono.
- Proibido sem autorização do dono: `push --force`, `reset --hard`, `checkout -- .`, `restore`, `clean`, `stash drop`, apagar branch, reescrever histórico ou qualquer comando que descarte alterações.
- Conflito: juntar as duas versões lendo cada trecho; nunca descartar em bloco o trabalho da outra sessão.
- Só uma sessão controla o Roblox Studio (e roda `rojo serve`) por vez.
- Mudança de código e mudança feita direto no Studio são tarefas separadas; a do Studio não passa pelo Git e é anotada em `docs/WORK_IN_PROGRESS.md`.
- Testes administrativos e de persistência: só em place de teste, nunca com os DataStores do jogo publicado.
- Registrar a tarefa em andamento e as dependências entre branches em `docs/WORK_IN_PROGRESS.md`.

## Toolkit (detalhes em `docs/TOOLKIT.md`)
- `.tools\lune\lune.exe run tools/dev/check` — testes + scanner + `rojo build`.
- `.tools\lune\lune.exe run tests/run [filtro]` — testes (`tests/specs`, módulos reais de `src/` num Roblox falso com relógio virtual).
- `.tools\lune\lune.exe run tools/dev/scan [map|remotes|patterns]` — índice e varredura estática.
- Rotinas em `.claude/skills/`: `/audit`, `/find-bugs`, `/optimize`, `/security`, `/regression`, `/release-check`, `/update-docs`, `/mye-vfx-lab`.
- Produção artística: `/mye-art-production [audit|plan|build|review|refine|record]` (`docs/ART_PIPELINE.md` seções 11 e 12). Só altera o jogo em `build`/`refine`, com plano aprovado pelo dono. A ArtLibrary e o livro Yoshida ficam fora do Git, só para leitura; nada deles vira asset.
- Arte: antes de estudar referências, ler `docs/art-production/knowledge/<Estilo>.md` (decisões já tomadas, com marca de evidência em cada frase). Assets originais em `assets/VfxLibrary/` (procedimento no README de lá). Nenhum efeito é avaliado como arte com id vazio em `Config/VfxAssets`: `python -I -X utf8 tools/vfx/check_assets.py`.
- VFX: único runtime em `src/client/Vfx`, em duas camadas: registro (`init`, `Effects/`, contrato em `docs/VFX_LAB.md`) e kit (`SkillEffects`, `Looks/`, guia em `docs/ART_PIPELINE.md`). `Combat.client` só faz a ponte `CombatFx` → `Vfx.play` / `SkillEffects`. Avaliação de efeitos pelo `tools/vfxlab/MYEVfxLab.lua` (Command Bar, visão Client). Looks têm versões (`Looks/<id>/v<n>`); a versão do jogo só muda em `Config/VfxLooks`; versão nova nasce experimental e nunca edita a anterior (`docs/VFX_LAB_INTEGRATION.md` seção 11).
- Auditorias só relatam (`docs/audits/`, formato em `docs/TOOLKIT.md`). Corrigir código de produção exige autorização explícita do usuário.

## Studio e assets
- Não há acesso ao Roblox Studio: nada é testado lá por aqui. O harness testa a lógica do servidor, não física, replicação, UI nem cliente. O `rojo build` (`D:\rojo\rojo.exe`) faz parte do `check`.
- Rojo só gerencia `ReplicatedStorage.Shared`, `Remotes`, `ServerScriptService.Server` e `StarterPlayerScripts.Client`. Workspace, Terrain e ServerStorage são do usuário: nunca colocá-los no `default.project.json`.
- Remote novo exige reiniciar o `rojo serve`.
- Cenário é feito por scripts em `tools/*.lua` (fora do Rojo), rodados manualmente na Command Bar em modo Edit. Não rodar reconstruções nem alterar modelos, Terrain ou assets do usuário sem pedido explícito.
- Diagnóstico no Studio: `tools/diagnostics/MYEDiagnostics.lua` (só leitura, colado na Command Bar durante o Play).

## Docs (ler só quando necessário)
- `PROJECT_HANDOFF.md` — estado em uma página, regras da arena, testes manuais pendentes, prioridades.
- `docs/ARCHITECTURE.md` — módulos, fluxos, invariantes, onde integrar.
- `docs/PERSISTENCE.md` — session lock, salvamento, documento V2, decisão técnica, testes que exigem DataStore real.
- `docs/TOOLKIT.md` — ferramentas, testes, diagnóstico, formato de relatório.
- `docs/ART_PIPELINE.md` — padrão de produção de skill: estrutura, animação, VFX, áudio, importação e publicação de assets, testes.
- `docs/art-production/` — conhecimento por estilo visual (`knowledge/`), planos e registros por skill (`fireball/PLAN-V2.md`).
- `docs/GAME_DESIGN_V2.md` — design normativo (REGRA / PROVISÓRIO / ABERTO); nada dele é implementado sem fase autorizada.
- `docs/design-v2/PLAN.md` — divergências V2 × código, dependências, divisão Desktop × CLI, plano da Fase 1.
- `docs/design-v2/PHASE1_CONTRACT.md` — contrato congelado da Fase 1 (formato do perfil V3, interfaces, dono de cada arquivo).
- `docs/GAME_DESIGN.md` — o que o V1 implementa hoje, com as marcas do que o V2 substitui.
- `docs/DEV_STATUS.md` — estado de cada parte.
- `docs/audits/` — achados de auditoria e sua situação.
- `docs/WORKFLOW.md` — Git, worktrees, integração, Studio com duas sessões.
- `docs/WORK_IN_PROGRESS.md` — tarefas em andamento por branch.
