# Prompt para o Desktop: etapa D (interface provisória de skills, substats e reroll)

> Seção 10 aprovada pelo dono, com C2 e S2 (`PHASE1_CONTRACT.md` 9.8). Persistência já na `main` (CLI):
> `ProfileSchema.rerollRevision` e `ProfileSchema.pendingIdentity`.

---

Sessão Desktop, worktree `MakeYourEnemy-Gameplay`, branch `gameplay`, base `main` atual (A, B, P-A, P-B e C integradas).
Antes de começar: `git branch --show-current`, `git status`, `git merge --ff-only main`.

**Tarefa:** implementar a etapa D exatamente como em `docs/design-v2/PHASE1_CONTRACT.md` seção 10. Ler também as seções
8.3, 9.3, 9.4, 9.7 e **9.8** (C2 e S2). Usar `docs/ARCHITECTURE.md` para achar arquivos.

Implementar:
0. Servidor, seção 9.8:
   - **S2:**
     - `abilities.rerollRev` sobe em 1 na mesma gravação de `Start`, `Accept`, `Decline` e `ClearPendingReroll`;
     - `rev` vai em toda resposta;
     - `Start` exige `rev` igual ao atual, conferido de novo dentro da `transact`; senão `StaleRequest`, sem sorteio nem
       cobrança.
   - **C2:**
     - `Get` mostra a pendência inutilizável com identidade legível (`ProfileSchema.pendingIdentity`) como
       `{ abilityId, txn, unusable = true }`;
     - `Decline(txn)` a remove sem devolver nada nem tocar nas rolagens, respeitando `InCombat` e o isolamento
       teste/oficial;
     - `Accept` continua `PendingUnusable`;
     - sem identidade: só `ClearPendingReroll`, com log `REROLL_PENDING_RECOVERED` do conteúdo bruto antes de remover.
   - **Não editar `ProfileSchema`, `PlayerData.spec` nem `docs/PERSISTENCE.md`.**
1. Leitura no servidor (10.1) e remote `GetSkillDetails`, só leitura, com rate limit próprio em `GameConfig`. Valores
   (`full`, `applied`, marcos) calculados no servidor com `SubstatMath`/`ProgressionService`, nunca no cliente.
2. Janela Skills provisória (10.2):
   - substats por skill com valor a 100% e valor aplicado (100% / 20% / 0%);
   - gerenciamento de slots ativos e passivos pelos remotes existentes (substitui o botão provisório da P-B);
   - slots fechados com o nível que os abre;
   - marcos por raridade;
   - cristais e custo do reroll;
   - comparação atuais × candidato com "Aceitar novos" / "Manter atuais";
   - reabertura da comparação após reconexão (substitui o aviso provisório em `Interface.client`);
   - tratamento de `NotConfirmed`, `confirmed = false`, `StaleRequest` (atualizar sem repetir sozinho), pendência
     inutilizável (só "Descartar (sem devolução)") e das demais recusas;
   - o cliente envia no `Start` o `rev` da última resposta.
3. Corrigir a sobreposição da lista de skills sobre os botões de slot.
4. Testes de 10.4 no harness. `Reroll.spec` é do Desktop: adaptar ao `rev` obrigatório do `Start` e acrescentar C2 e
   S2. `Simulation.spec` e `PlayerData.spec` precisam passar sem edição (`Simulation.spec` já chama
   `RerollService.start(player, id, rev)` com a revisão atual; se a assinatura for outra, relatar ao CLI e não editar).

**Fora do escopo:**
- redesign definitivo da HUD, arte, ícones e asset ids novos;
- mudança de custos, valores ou faixa de qualidade (fica 9500–10500);
- mudança nas regras de reroll ou do Passive Loadout;
- Mastery, seleção automática de passivas, `EncounterScaling`.

**Validação:**
- `.tools\lune\lune.exe run tools/dev/check` verde.
- MCP só em place de teste, sem salvar nem publicar o place. Remote novo: reiniciar o `rojo serve` e reconectar o plugin
  (ou pedir ao dono).
- Fluxo completo na janela e layout sem sobreposição: TESTE MANUAL.
- Restaurar o perfil de teste pelos meios do painel.
- Registrar em `docs/studio-validation/` e em `docs/WORK_IN_PROGRESS.md`.

**Entrega:** commits pequenos na `gameplay`, sem merge na `main` e sem push. Relatório: Implementado / Arquivos / Testes
(TESTADO harness / NÃO TESTADO / TESTE MANUAL) / Pendências / Próximo passo. Economizar usage.
