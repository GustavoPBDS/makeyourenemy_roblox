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
| content | V2 Fase 1, etapa A: perfil V3, recursos empilháveis, `transact`, recompensa de missão com recursos, Owner Panel de recursos | arquivos da etapa A em `docs/design-v2/PHASE1_CONTRACT.md` seção 1 | contrato congelado | nenhuma |
| gameplay | V2 Fase 1, etapa B **concluída** (aguarda integração): substats, sorteio, marcos, chave do sistema, skills de teste D5, `bonuses` aposentado. Fora dos arquivos da etapa B, só `tests/specs/Quests.spec.luau` (3 asserções do antigo bônus) | arquivos da etapa B no contrato, seção 1; `Quests.spec` | contrato congelado; integração com A (perfil V3) | nenhuma (place não salvo) |
| content | Validação MCP de missões e persistência solo (concluída, só registro) | `docs/studio-validation/2026-11-18-quests-persistence-mcp.md` | — | nenhuma (place não salvo) |
| content | Central HUB Art Pass V1 (entregue, aguardando avaliação visual; nada aplicado ao mapa) | `assets/Hub/*`, `tools/InstallHubArt.lua` | — | nenhuma |
