# Prompt para o Desktop: etapa D (interface provisória de skills, substats e reroll)

> Usar depois que o dono aprovar `PHASE1_CONTRACT.md` seção 10 (e decidir C2, seção 9.7, se quiser incluí-lo).

---

Sessão Desktop, worktree `MakeYourEnemy-Gameplay`, branch `gameplay`, base `main` atual (A, B, P-A, P-B e C integradas).
Antes de começar: `git branch --show-current`, `git status`, `git merge --ff-only main`.

**Tarefa:** implementar a etapa D exatamente como em `docs/design-v2/PHASE1_CONTRACT.md` seção 10. Ler também as seções
8.3, 9.3, 9.4 e 9.7 (S2: botão desabilitado com pedido em andamento). Usar `docs/ARCHITECTURE.md` para achar arquivos.

Implementar:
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
   - tratamento de `NotConfirmed`, `confirmed = false` e das demais recusas.
3. Corrigir a sobreposição da lista de skills sobre os botões de slot.
4. Testes de 10.4 no harness. `Simulation.spec`, `Reroll.spec` e `PlayerData.spec` precisam passar sem edição. Se algum
   falhar, relatar e não editar.

**Fora do escopo:**
- redesign definitivo da HUD, arte, ícones e asset ids novos;
- mudança de custos, valores ou faixa de qualidade (fica 9500–10500);
- mudança nas regras de reroll ou do Passive Loadout;
- C2, a menos que o dono o aprove antes;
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
