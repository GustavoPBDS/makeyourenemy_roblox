# Tarefas em andamento

Cada sessão registra aqui a tarefa que está fazendo, na própria branch, e remove a linha quando a tarefa entra na `main`. Conflitos neste arquivo: manter as linhas das duas branches.

**Base comum (2026-11-17, quarta):** `main`, `gameplay`, `content` e `integration` no mesmo commit, o merge `--no-ff`
da `integration` na `main` que encerrou a etapa **Luz + Escuridão + Fogo Azul** (76 ids) e a **produção inicial dos dez
kits visuais**. Saíram desta tabela, por terem entrado na `main`:
- Luz e Fogo Azul (`gameplay`): kits `Vfx/Light` e `Vfx/BlueFire`, `LightStudy`, `BlueFireStudy`;
- Escuridão (`content`): kit `Vfx/Darkness`, `DarknessStudy`;
- a validação integrada (`integration`): `assets/Publish/LightDarknessBlueFireV1/`, 11 ids.

Pendências artísticas e técnicas de todos os kits (não resolvidas): `docs/art-production/BACKLOG.md`. Nenhuma produção
nova em andamento; a próxima tarefa depende do dono.

As 7 malhas da Terra (usadas também pela Lava) vivem só no place, em `ReplicatedStorage.Assets.Vfx.Earth`.

| Branch | Tarefa | Arquivos / áreas principais | Depende de | Mudanças feitas no Studio |
|---|---|---|---|---|
| gameplay | Validação de gameplay pelo MCP (testar2) e correções: liberação de lock após 403, "Grant all" sem skill inicial | `server/PlayerDataService`, `server/Data/SessionStore`, `server/AdminService`, `server/Admin/SkillActions`, `tests/`, `docs/studio-validation/` | — | nenhuma (place não salvo) |
| integration → main | V2 Fase 1, etapas A + B **integradas** (2026-11-18); E (simulação) em `tools/sim` | contrato, seção 1 | — | nenhuma |
| content | Passive Loadout P-A (persistência estrutural de `abilities.passives`) — entregue, aguarda integração | contrato seção 8.5 (CLI) | contrato seção 8 congelado | nenhuma |
| gameplay | Passive Loadout P-B (runtime, marcos decrescentes, remote `SetPassive`, `ClearPassives`) — **entregue**, aguarda integração; C (reroll) não iniciada | contrato seção 8.5 (Desktop); `docs/studio-validation/2026-11-18-passive-loadout-pb-mcp.md` | P-A integrada na `main` | nenhuma salva; `Remotes.SetPassive` criado à mão na sessão Edit do testar2 (plugin Rojo desconectado após reiniciar o serve) |
| content | Validação MCP de missões e persistência solo (concluída, só registro) | `docs/studio-validation/2026-11-18-quests-persistence-mcp.md` | — | nenhuma (place não salvo) |
| content | Central HUB Art Pass V1 (entregue, aguardando avaliação visual; nada aplicado ao mapa) | `assets/Hub/*`, `tools/InstallHubArt.lua` | — | nenhuma |
