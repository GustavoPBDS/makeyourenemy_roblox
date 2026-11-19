# Prompt do Desktop: Fase 3 (consumíveis, mercadores e interfaces provisórias)

Você é o Claude Desktop, na worktree `MakeYourEnemy-Gameplay` (branch `gameplay`). Antes de começar:
`git branch --show-current` e `git status`.

## Leia primeiro
- `CLAUDE.md`.
- `docs/design-v2/PHASE3_CONTRACT.md` (**congelado**), seções:
  - 2 (divisão de arquivos);
  - 3 (TimeService);
  - 4.2 (`GainModifiers`);
  - 5 (consumíveis);
  - 6 (mercadores);
  - 8 (persistência, remotes, esqueletos).
- `docs/GAME_DESIGN_V2.md` §24 e §25.
- `docs/design-v2/SIMULATION_ECONOMY_2026-11-19.md`, seções 6 e 7.

## Seus arquivos (só estes)
- `src/server/Economy/BoostService.luau`: o esqueleto do CLI; você preenche, mantendo a API da 8.5.
- `src/server/Economy/ShopService.luau`: idem.
- `src/shared/Config/Consumables.luau` e `src/shared/Config/Shop.luau` (novos).
- `src/client/*`: janela da loja, cronômetros das poções, aviso do viajante, contagens regressivas, janela das diárias
  (lendo `GetDaily` / `DailyUpdate`), botões provisórios na HUD.
- `tests/specs/Boosts.spec.luau` e `tests/specs/Shop.spec.luau` (novos).
- Seu registro de validação em `docs/studio-validation/`.

**Não edite** (dono: CLI):
- `default.project.json`, `Main.server`, `Remotes.spec`;
- `ProfileSchema`, `PlayerDataService`, `RewardService`, `RewardConfig`, `MasteryService`;
- `GainModifiers`, `TimeService`, `Config/Calendar`, `Config/Resources`, `Config/Daily`, `server/Daily/*`;
- `AdminService` e `Admin/*`;
- `tests/harness/*`.

Precisa de mudança neles? Registre o pedido em `docs/WORK_IN_PROGRESS.md`.

## Ordem
1. **Já, sem esperar o CLI:**
   - `Config/Consumables`: bônus, dose de 1800 s, teto de 7200 s, categoria por recurso;
   - `Config/Shop`: preços provisórios da 5.4, estoques da 5.4, `Traveling.Pool` com as 4 superiores;
   - o cliente, com os formatos da 8.4.
2. **Depois que o dono integrar a fundação do CLI (F-CLI) na `main`**, com `merge --ff-only main` na sua branch:
   - `BoostService` (B-A): regras da 5.2 e da 5.3; `GainModifiers.setSource(player, "Potion", kind, bonus)`; seção
     `boosts` via `PlayerDataService.transact`; `EconomyEvent { kind = "Boosts" }`;
   - `ShopService` (S-A): regras da 6; `TimeService.merchantWindow` e `dayId`; `PlayerDataService.exchange`; NPC
     provisório nas partes com tag `MerchantSpot` / `Merchant`, sem alterar modelos do mapa; avisos
     `MerchantOpened` / `MerchantClosed` sem o local.

## Regras que não podem quebrar
- **Sem teto de ganho** (B4).
- **Recusas sem consumir o item:** `StrongerActive` e `DurationCap`.
- **Conversão por valor:** `floor(remaining × bônus_antigo / bônus_novo) + 1800`.
- **Tempo:** só corre online, inclusive no HUB; é salvo na saída e no autosave; nunca restaurado ao reconectar.
- **Bônus:** só onde a 4.2 manda. O `RewardService` e o `MasteryService` já leem o `GainModifiers`: você só registra a
  fonte.
- **Lojas:**
  - preço e estoque só do config;
  - estoque conferido dentro do `exchange`;
  - perfil sem salvamento = `NotPersistent`;
  - limites de taxa em `GameConfig.Economy` (peça ao CLI se precisar de outro);
  - trocar de servidor não renova o estoque.
- **Nenhuma poção dá atributo de combate.**
- **Interface:** HUD e janelas provisórias, sem arte definitiva.

## Testes
- Harness: todos os casos da seção 12 (consumíveis e lojas), mais argumentos hostis nos handlers.
- `.tools\lune\lune.exe run tools/dev/check` antes de cada commit.
- MCP: só no universo de teste autorizado pelo dono. Nunca salvar nem publicar o place. Interface é TESTE MANUAL.

## Entrega
- Commits pequenos na `gameplay`, sem merge na `main` e sem push.
- Relatório: Implementado / Arquivos / Testes / Pendências / Próximo passo, com TESTADO / NÃO TESTADO / TESTE MANUAL.
