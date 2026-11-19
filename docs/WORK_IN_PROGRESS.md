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
| integration → main | Etapa D **integrada** (2026-11-18) e **Fase 1 concluída**; validação final pelo MCP no universo de teste | `docs/design-v2/PHASE1_COMPLETION.md`; `docs/studio-validation/2026-11-18-phase1-final-mcp.md` | — | nenhuma salva; remotes criados pelo Rojo (o `Reroll` feito à mão antes foi apagado na sessão Edit); perfil de teste restaurado (`rerollRev` 6 e Test Mythic rerolada ficam) |
| integration → main | **Fase 2 concluída e integrada** (2026-11-19): E-A, X-A, M-A, M-B, UI provisória da Mastery, Proposta A, suavização 50–70, formato dos objetivos no `GetMastery` | `docs/design-v2/PHASE2_COMPLETION.md`; `docs/studio-validation/2026-11-19-phase2-final-mcp.md` | — | nenhuma salva (sonda só no Play); TESTE MANUAL: % de objetivo normalizado e X da janela da Mastery |
| gameplay | Fase 2, E-A (fatos de combate) — **integrada** (`3dd9b49`); `docs/studio-validation/2026-11-19-combat-facts-ea-mcp.md` | contrato seção 2 (arquivos do Desktop) | M-A (CLI) consome `DamageDealt`/`Dodged`/`EncounterEnded`, `CombatFacts.Capabilities` e `EncounterLedger.get`; divergência: o contexto tem `kind` (encontro) e `StatusApplied` também usa `kind` (`"DoT"`), por isso todo fato traz `encounterKind` | nenhuma (place não salvo; listener só no Play) |
| gameplay | Fase 2, UI provisória da Mastery — **integrada**; `docs/studio-validation/2026-11-19-mastery-ui-mcp.md` | `client/UI/MasteryWindow`, `client/UI/Hud`, `client/Interface.client`, `tools/dev/scan` (GetMastery saiu de `AWAITING_CLIENT`); backend autorizado pelo dono: `reserveCap`/`stage` em `MasteryService.describe`, `MasteryMath.reserveCap`/`stage`, `Config/Mastery.Stages`, asserção em `MasteryLive.spec` | arquivos do CLI tocados só nesses dois campos de leitura (avisar o CLI); resolvido: `progress` traz `format` (`percent`/`count`) e a UI o usa (`e43f078`) | nenhuma (place não salvo; sonda e sintético só no Play) |
| gameplay | Fase 3, B-A + S-A + U-A (Desktop) — **entregue**, aguarda integração; `docs/studio-validation/2026-11-19-phase3-economy-ui-mcp.md` | `server/Economy/BoostService`, `server/Economy/ShopService`, `Config/Consumables`, `Config/Shop`, `client/UI/{EconomyUi,EconomyText,EconomyTimers,Panel,PotionsWindow,ShopWindow,DailyWindow}`, `client/UI/Hud`, `client/Interface.client`, `tools/dev/scan` (5 remotes saíram de `AWAITING_CLIENT`), `tests/specs/Boosts.spec`, `tests/specs/Shop.spec`; **arquivo do CLI tocado com autorização do dono:** `tests/specs/PlayerData.spec` ("Phase 3 sections survive…": a poção gravada direto agora perde exatamente o tempo online no relógio virtual, 1794 em 6 s, e o valor salvo na saída é conferido) | contrato: o permanente vende só básicas e avançadas (superiores só no viajante, como na simulação seção 7); X-A (CLI): ações do painel para dar poções/moedas e abrir o viajante ajudariam a validar no Studio com perfil persistente | nenhuma (place não salvo; sonda e janelas sintéticas só no Play; NPCs provisórios só em `Workspace.Runtime` durante o Play) |
| content | Fase 3: contrato **congelado** (B1–B6); F-CLI (TimeService, persistência, `GainModifiers`, moedas, reroll, remotes, esqueletos) e D-A (diárias) **entregues na `content`** (harness); aguardam autorização de integração na `main`; X-A pendente | `PHASE3_CONTRACT.md` seção 2.1 | Desktop (B-A, S-A servidor) espera a integração da F-CLI na `main`; configs e cliente podem começar já (`PROMPT_DESKTOP_PHASE3.md`) | nenhuma |
| content | Validação MCP de missões e persistência solo (concluída, só registro) | `docs/studio-validation/2026-11-18-quests-persistence-mcp.md` | — | nenhuma (place não salvo) |
| content | Central HUB Art Pass V1 (entregue, aguardando avaliação visual; nada aplicado ao mapa) | `assets/Hub/*`, `tools/InstallHubArt.lua` | — | nenhuma |
