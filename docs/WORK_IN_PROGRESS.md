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
| integration → main | Passive Loadout P-A + P-B **integradas** (2026-11-18); `tools/sim` realinhado; validação MCP no universo de teste | contrato seção 8; `docs/studio-validation/2026-11-18-passive-loadout-integration-mcp.md` | — | nenhuma (place não salvo; perfil de teste restaurado) |
| integration → main | Etapa C (reroll) **integrada** (2026-11-18), revisão de segurança (contrato 9.7) e validação real no universo de teste | `docs/studio-validation/2026-11-18-reroll-integration-mcp.md` | — | nenhuma salva; `Remotes.Reroll` criado à mão na sessão Edit do universo de teste (plugin não cria remote novo) |
| gameplay | Etapa D (interface provisória) — **entregue**, aguarda integração e o teste manual do fluxo de reroll com salvamento; `docs/studio-validation/2026-11-18-interface-d-mcp.md` | contrato seção 10.3 (Desktop) | seção 10 e 9.8 aprovadas; `rerollRevision` / `pendingIdentity` na `main` (CLI) | nenhuma salva; `Remotes.GetSkillDetails` criado à mão na sessão Edit do testar2 (Rojo não cria remote novo com o plugin já conectado) |
| content | Validação MCP de missões e persistência solo (concluída, só registro) | `docs/studio-validation/2026-11-18-quests-persistence-mcp.md` | — | nenhuma (place não salvo) |
| content | Central HUB Art Pass V1 (entregue, aguardando avaliação visual; nada aplicado ao mapa) | `assets/Hub/*`, `tools/InstallHubArt.lua` | — | nenhuma |
