# Prompt para o Desktop: etapa C (reroll de substats)

> C1 aprovado pelo dono (`abilities.testPendingReroll`). Persistência estrutural já na `main` (CLI):
> `ProfileSchema.PENDING_FIELDS` e `ProfileSchema.validatePending`.

---

Sessão Desktop, worktree `MakeYourEnemy-Gameplay`, branch `gameplay`, base `main` atual (A, B, P-A e P-B integradas).
Antes de começar: `git branch --show-current`, `git status`, `git merge --ff-only main`.

**Tarefa:** implementar a etapa C (reroll de substats) exatamente como em `docs/design-v2/PHASE1_CONTRACT.md` seção 9,
com as regras de `docs/GAME_DESIGN_V2.md` §5, D3, D7, D9, P2 e P4. Ler também as seções 3.1 (`transact`/`flush`), 4 e
8.3 do contrato. Não ler o resto do projeto além do necessário (`docs/ARCHITECTURE.md` para achar arquivos).

Implementar:
1. `Config/Substats.Reroll` (D3, PROVISÓRIO) e `GameConfig.Skills.RerollCooldown`.
2. `server/RerollService` com `get`, `start`, `accept`, `decline` (9.3): sorteio fora da transação, débito de moedas +
   1 Reforge Crystal + pendência numa única `PlayerDataService.transact(..., "abilities", ...)`, `flush` antes de anunciar
   sucesso, `NotConfirmed` com estado consistente, idempotência por pendência única e `txn` gerado no servidor,
   elegibilidade conferida ao iniciar e ao aceitar, `InCombat` em todas as operações com a pendência preservada,
   `NotPersistent` sem gasto, recálculo imediato da fonte `Substats` ao aceitar sem mexer nos slots ativos/passivos.
3. Pendências conforme 9.1: oficial em `pendingReroll`, de teste em `testPendingReroll`; ler sempre por
   `ProfileSchema.validatePending`; com DevMode desligado a de teste fica salva, invisível e não bloqueia o oficial; um
   reroll por vez entre as pendências visíveis; pendência inutilizável → `PendingUnusable`; **nenhuma pendência é
   descartada automaticamente** (só aceitar, recusar ou `ClearPendingReroll`); sem sorteio nem cobrança duplicados. O CLI cuida da leitura estrutural em `ProfileSchema`; **não editar
   `ProfileSchema`, `PlayerData.spec` nem `docs/PERSISTENCE.md`** (seção 9.5): se o runtime precisar de algo deles,
   relatar.
4. Skill removida pelo painel (`SkillRemoved`): a pendência continua salva; aceitar dá `NotEligible`, recusar é permitido.
5. Remote `Reroll` (`action, arg`, 9.4): declarado em `default.project.json`, ligado só em `Main.server`, classificado em
   `Remotes.spec` com argumentos hostis, rate limit próprio. Reiniciar o `rojo serve` na validação.
6. Owner Panel: `info.pendingReroll` e `ClearPendingReroll` (destrutiva, confirmação, sem devolução).
7. Testes de 9.6 em `tests/specs/Reroll.spec.luau` (e onde o contrato indica). `Simulation.spec` tem de passar sem edição;
   se falhar, relatar e não editar.

**Fora do escopo:** interface do reroll (etapa D; no máximo um botão provisório se for indispensável para o teste no
Studio, marcado como provisório), mudança de custos, quantidades, faixa de qualidade (fica 9500–10500; ±10% é só
hipótese futura), `EncounterScaling`, Mastery, seleção automática de passivas, VFX/arte.

**Validação:** `.tools\lune\lune.exe run tools/dev/check` verde. MCP só em place de teste, sem salvar nem publicar o place,
sem operações destrutivas no DataStore; nunca nos DataStores do jogo publicado. Restaurar o perfil de teste ao final
(`ClearPendingReroll`, devolver moedas/cristais só pelas ações do painel que já existem). Registrar a validação em
`docs/studio-validation/` e a tarefa em `docs/WORK_IN_PROGRESS.md`.

**Entrega:** commits pequenos na `gameplay`, sem merge na `main` e sem push. Relatório: Implementado / Arquivos / Testes
(TESTADO harness / NÃO TESTADO / TESTE MANUAL) / Pendências / Próximo passo. Economizar usage.
