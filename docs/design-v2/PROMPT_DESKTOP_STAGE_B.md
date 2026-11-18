# Prompt para o Claude Desktop: etapa B da Fase 1 do V2

Copiar o bloco abaixo para a sessão Desktop (worktree `MakeYourEnemy-Gameplay`, branch `gameplay`).

---

Execute a **etapa B da Fase 1 do Game Design V2** (substats, sorteio, marcos de coleção), na worktree
`MakeYourEnemy-Gameplay`, branch `gameplay`.

**Antes de começar**
- `git branch --show-current` e `git status`; sincronize com a `main` local por fast-forward (`git merge --ff-only main`).
- Leia `docs/GAME_DESIGN_V2.md` §4, §6 e §20, `docs/design-v2/PLAN.md` seção 4 e, principalmente,
  `docs/design-v2/PHASE1_CONTRACT.md`, que está congelado e prevalece em caso de dúvida.

**Escopo (só isto)**
1. `Config/Substats` com os valores D1/D2, todos PROVISÓRIOS:
   - base Common: MaxHealth `percent` 0,05; HealthRegen `flat` 0,0002; Damage `flat` 0,02; DamageReduction `flat`
     0,002; Speed `flat` 0,25; CritChance `flat` 0,001; CritDamage `flat` 0,02;
   - multiplicadores 1 / 1,25 / 1,5 / 2 / 2,5 / 3;
   - quantidades por raridade com as probabilidades aprovadas;
   - qualidade 9500–10500 (décimos de milésimo);
   - parcela desequipada 0,2;
   - passo dos marcos 10.
   Também a chave do sistema em `GameConfig` (D8): ligada só com `DevMode`.
2. Sorteio puro e testável (por exemplo `server/Progression/SubstatRoller`):
   - quantidade pela tabela, stats sem repetição entre os sete, qualidade uniforme inteira;
   - RNG só no servidor, com `Random` injetável pelos testes.
3. Geração única da rolagem no formato `Roll` do contrato (seção 2):
   - por skill elegível possuída sem rolagem, ao carregar com a chave ligada e ao conceder;
   - gravada por `PlayerDataService.update(player, "abilities", ...)` com `important`;
   - nunca refeita ao equipar, desequipar ou entrar de novo;
   - na sessão sem salvamento fica só em memória (D7).
4. Fontes `Substats` (100% equipada, 20% desequipada, sem somar as duas) e `CollectionMilestones`
   (`peso = Σ floor(n[r]/10) × mult[r]`; iniciais contam; Energy Blast e conteúdo de teste não contam em produção):
   - pelo `PlayerStatsService.setSource`;
   - recálculo idempotente ao carregar, conceder, equipar/desequipar e nas ações de administração existentes.
5. D6: aposentar o campo `bonuses` e a fonte `Collection`, preservando a cobertura relevante dos testes (o que
   testava a não duplicação passa a testar `Substats` e `CollectionMilestones`).
6. D5:
   - skills temporárias exclusivas de DevMode, uma por raridade, reaproveitando comportamentos, animações e VFX
     existentes, sem arte nova;
   - as rolagens delas vão só em `abilities.testRolls`; nada delas conta ou dá benefício com DevMode desligado;
   - Energy Blast continua fora do sistema;
   - no harness, catálogos sintéticos para coleções grandes e marcos (10/20/30 por raridade).
7. Testes em `tests/specs/Substats.spec.luau` (novo) e ajustes em `Progression.spec`, `Skills.spec`, `Config.spec` e
   `Admin.spec` só no que tocar em skills ou coleção. Cobrir:
   - distribuição com semente fixa (Common 1, Mythic 5 distintos, faixas);
   - nenhuma dupla contagem ao equipar/desequipar;
   - marcos com iniciais;
   - chave desligada = nada gerado e nada aplicado;
   - entrar de novo não sorteia de novo;
   - sessão sem salvamento;
   - isolamento das skills de teste.

**Não fazer (arquivos da etapa A, da CLI)**
- Não editar:
  - `Data/ProfileSchema`, `PlayerDataService`, `ResourceService`, `Config/Resources`;
  - `Quests/QuestRewards`, `Quests/QuestCatalog`, `QuestService`, `QuestText`;
  - `Admin/ResourceActions`, `AdminService`, `Main.server`;
  - `PlayerData.spec`, `Resources.spec`, `docs/PERSISTENCE.md`;
  - `default.project.json`, `Remotes.spec`, `tests/harness/*`, `client/*`.
- Se precisar de algo neles, registre o pedido no relatório em vez de editar.
- Não implementar reroll (etapa C), interface (etapa D), drops, diárias, contratos, Mastery nem outro sistema do V2.
- Sem arte, animação, VFX novos ou HUD definitiva. Não alterar valores além dos aprovados.
- Sem merge na `main`, push ou publicação. Studio só na sua instância, sem salvar o place.

**Entrega**
- `.tools\lune\lune.exe run tools/dev/check` verde.
- Commits pequenos na `gameplay`.
- Relatório no formato do projeto: Implementado / Arquivos / Testes (TESTADO / NÃO TESTADO / TESTE MANUAL) /
  Pendências / Próximo passo.
- Se descobrir que o contrato precisa mudar, pare e descreva a mudança. Não a aplique sozinho.
