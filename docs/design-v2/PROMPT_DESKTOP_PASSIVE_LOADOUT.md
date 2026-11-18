# Prompt para o Desktop — Passive Loadout (P-B), marcos decrescentes e, depois, reroll (C)

Cole o texto abaixo na sessão Desktop (worktree `MakeYourEnemy-Gameplay`, branch `gameplay`).

---

Implemente a etapa **P-B** do V2 Fase 1: Passive Loadout e marcos com retornos decrescentes. Depois, numa segunda entrega
separada, implemente a etapa **C** (reroll).

**Antes de começar**
- `git branch --show-current` e `git status`.
- Confirme que a `gameplay` contém a P-A do CLI (persistência estrutural de `abilities.passives`, `ProfileSchema.PASSIVE_SLOTS_MAX`). Sem ela, pare e avise o dono.
- Leia, nesta ordem:
  1. `CLAUDE.md`;
  2. `docs/GAME_DESIGN_V2.md` §20 e §21;
  3. `docs/design-v2/PHASE1_CONTRACT.md`, **seção 8 inteira** (congelada; é a especificação);
  4. `docs/PERSISTENCE.md`;
  5. `docs/ARCHITECTURE.md`.

**Escopo da P-B** (só os arquivos de Desktop da seção 8.5):
- **Configuração:**
  - `GameConfig.Skills.PassiveSlotLevels`: 20 entradas (5 × 1, 5 × 10, 5 × 30, 5 × 60);
  - `Config/Substats.PassiveShare = 0.2`, que substitui e remove `UnequippedShare`;
  - `Config/Substats.MilestoneReturns` como na seção 8.2;
  - `SubstatMath.milestoneWeight` com retornos por raridade, sem teto, sem nunca reduzir marcos anteriores.
- **`SkillService`:** `getPassives`, `getAvailablePassiveSlots`, `setPassive` e `clearPassivesAsAdmin`, com as regras da
  seção 8.3:
  - elegibilidade, sem iniciais nem Energy Blast;
  - slots por nível e redução de nível;
  - movimentação automática ativa ↔ passiva numa única `update` (atômica, sem perder skill), com `equip` simétrico;
  - recálculo imediato da fonte `Substats` (ativa 100%, passiva em slot aberto 20%, resto 0%);
  - save importante;
  - isolamento do DevMode;
  - `InCombat` para `setPassive` **e** `equip`.
- **Remote `SetPassive`:** em `default.project.json`, ligado só em `Main.server`, classificado em `Remotes.spec`, com a
  validação e o rate limit compartilhado com `equip` da seção 8.3. Avise o dono para reiniciar o `rojo serve`.
- **Owner Panel:** `info.passives` em `AdminService` (só essa linha) e a ação `ClearPassives` (destrutiva, com confirmação)
  em `Admin/SkillActions`.
- **Testes de harness da seção 8.6**, nos specs de Desktop. `tests/specs/Simulation.spec.luau` é do CLI e já espera a API
  da seção 8.4. Ele deve passar sem edição; se falhar, relate e não edite.

**Fora do escopo da P-B**
- Interface definitiva (etapa D): só o estado publicado para o cliente.
- Seleção automática de passivas.
- Mudar D2, D3, Speed 32, DR 0,2 p.p. ou `EncounterScaling`.
- `ProfileSchema`, `PlayerDataService`, `tools/sim`, `tests/harness`.
- Arte, VFX e animação.

**Entrega da P-B**
- `.tools\lune\lune.exe run tools/dev/check` verde.
- Commits pequenos na `gameplay`.
- `docs/ARCHITECTURE.md`, `docs/DEV_STATUS.md` e `docs/WORK_IN_PROGRESS.md` (só a sua parte).
- Relatório Implementado / Arquivos / Testes / Pendências / Próximo passo, marcando TESTADO (harness) / NÃO TESTADO /
  TESTE MANUAL.
- Sem merge na `main`, sem push, sem publicar, sem salvar place. MCP só no universo de teste 10776742534 e só se o dono
  pedir.

**Etapa C (reroll), só depois da P-B integrada e autorizada pelo dono.** Siga a seção 8.3 (Reroll) e as decisões D3, D7 e
D9:
- elegível = mesma regra das passivas, seja qual for o papel da skill;
- cada tentativa custa exatamente 1 Reforge Crystal mais as moedas D3, consumidos aceitando ou recusando, numa única
  `PlayerDataService.transact` com `abilities`, e `flush` antes de anunciar sucesso;
- uma `pendingReroll` por jogador, sem expiração, preservada em reconexão;
- iniciar, aceitar ou recusar é proibido em encontro ativo e em sessão sem salvamento;
- aceitar recalcula a fonte na hora;
- skill de teste só com DevMode (`pendingReroll.test = true`);
- remote(s) declarados e classificados como acima.

A baixa eficiência do reroll em coleções grandes é uma pendência futura registrada: **não** mude regras nem custos.
