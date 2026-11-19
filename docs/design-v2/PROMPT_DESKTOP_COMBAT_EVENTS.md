# Prompt para o Desktop: etapa E-A (fatos de combate com autoria e ledger do encontro)

> Usar só depois que o dono aprovar `docs/design-v2/PHASE2_CONTRACT.md`. Se a decisão A2 (esquiva e Wind) mudar o
> evento `Dodged`, seguir a versão aprovada do contrato.

---

Sessão Desktop, worktree `MakeYourEnemy-Gameplay`, branch `gameplay`, base `main` atual (Fase 1 concluída).
Antes de começar: `git branch --show-current`, `git status`, `git merge --ff-only main`.

**Tarefa:** implementar a etapa E-A exatamente como em `PHASE2_CONTRACT.md`, seções 3 e 4.4. Ler também a seção 2
(donos de arquivos) e a seção 10 (testes de E-A). Usar `docs/ARCHITECTURE.md` para achar arquivos.

Implementar:
1. Contexto comum (3.2):
   - `factId`;
   - `encounterKey` = `"<run>:<encounter.id>"` (`JobId` ou um GUID por servidor);
   - `category`, `kind`, `abilityId`, `element`, `derived` (lido de `ability.derivedElement`, que ainda não existe:
     `nil`);
   - `target`, `beneficiary`, `soloHealth`, `at`.
2. `DamageDealt` estendido:
   - continua com `amount` (sem overkill) e `ability`;
   - novos: `delivery` (`Hit`/`Area`/`Status`), `statusId`, `critical`, `killing` (no mesmo fato do golpe final),
     `normalized`, `attributed`.
3. Eventos novos em `GameEvents.Names`, documentados no cabeçalho: `PlayerDamaged`, `StatusApplied` (Burn), `Dodged`
   (regra exata de 3.3, toda no servidor) e `EncounterEnded` (uma vez por participante, com o resumo do ledger).
   **Não** declarar `HealDone`, `DamageAbsorbed`, `Interrupted`, `BuffApplied` nem `DebuffApplied`: não há mecânica que
   os produza.
4. `server/Combat/EncounterLedger` (3.4), só em memória, limpo no fim do encontro, e `server/Combat/CombatFacts` com
   `Capabilities` (3.6).
5. `EncounterScaling.soloHealth`, a vida que o boss teria contra o autor sozinho (4.4). A fórmula de escala continua só
   nesse módulo.
6. Atribuição de buff/debuff em `StatFormulas` (3.3: `removido × (1 − 1/M)`, divisão por `ln(mᵢ)`, sem autocrédito):
   - o gancho fica em `CombatService.damageBoss`;
   - em produção, `attributed` é sempre vazio (não há modificador temporário com autor);
   - testar com um modificador sintético **só no harness**.
7. Testes de E-A da seção 10 em `tests/specs/CombatEvents.spec.luau` (novo), ajustando os specs de combate, arena, boss
   e Fireball se necessário. As missões que escutam `DamageDealt` precisam continuar passando.

**Não tocar** (são do CLI nesta fase):
- `ProfileSchema`, `PlayerDataService`, `PlayerData.spec`;
- `Config/Progression`, `LevelMath`, `ProgressionService`, `Progression.spec`;
- `RewardConfig`, `RewardService`;
- `Config/Mastery`, `Config/DerivedElements`, `Config/Abilities`;
- `MasteryService`, `server/Mastery/*`, `server/Quests/*`, `Config.spec`, `Quests.spec`;
- `Main.server`, `default.project.json`, `Remotes.spec`, `server/Admin/*`;
- `tools/sim/*`, `Simulation.spec`.

Se precisar de mudança em algum deles, relatar ao CLI.

**Fora do escopo:**
- Mastery;
- mecânicas novas: cura, escudo, buff, debuff, congelamento, interrupção;
- mudança na elegibilidade de drops (o `share` de 5% e o `RewardService` não mudam);
- balanceamento, HUD, VFX, assets;
- remote novo.

**Validação:**
- `.tools\lune\lune.exe run tools/dev/check` verde.
- MCP opcional, só em place de teste, sem salvar nem publicar: Fireball contra boss Standard produz `DamageDealt` com
  `killing`, tiques de Burn, `PlayerDamaged`, `Dodged` com Dash fora da área e `EncounterEnded`. Conferir com um
  listener temporário colado na Command Bar, sem nada novo em `src/`.
- Registrar em `docs/studio-validation/` e em `docs/WORK_IN_PROGRESS.md`.

**Entrega:** commits pequenos na `gameplay`, sem merge na `main` e sem push. Relatório: Implementado / Arquivos / Testes
(TESTADO harness / NÃO TESTADO / TESTE MANUAL) / Pendências / Próximo passo. Economizar usage.
