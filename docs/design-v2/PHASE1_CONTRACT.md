# Fase 1 do V2: contrato técnico congelado entre as etapas A e B

Congelado em 2026-11-18, sobre `main` com as decisões D1–D10 aprovadas (`docs/GAME_DESIGN_V2.md` §20).
Mudar este contrato exige acordo das duas sessões e registro aqui (seção 7). Plano geral: `docs/design-v2/PLAN.md`.

- **Etapa A (CLI, branch `content`):** persistência V3, recursos empilháveis, transação atômica, recompensa de missão
  com recursos, Owner Panel de recursos.
- **Etapa B (Desktop, branch `gameplay`):** substats, sorteio, marcos de coleção, chave do sistema, skills de teste,
  aposentadoria de `bonuses`/`Collection`.
- C (reroll) e D (interface) vêm depois, com A e B integradas. E (simulação) começa quando B fixar `Config/Substats`.

## 1. Propriedade de arquivos na Fase 1 (só o dono edita; a outra sessão pede)

| Arquivo | Dono |
|---|---|
| `src/server/Data/ProfileSchema.luau` | A |
| `src/server/PlayerDataService.luau` | A |
| `src/server/ResourceService.luau` (novo) | A |
| `src/shared/Config/Resources.luau` (novo) | A |
| `src/server/Quests/QuestRewards.luau`, `src/server/Quests/QuestCatalog.luau` (validação da recompensa) | A |
| `src/server/QuestService.luau` (só a linha `rewards` da visão) e `src/shared/QuestText.luau` (texto da recompensa) | A |
| `src/server/Admin/ResourceActions.luau` (novo); em `src/server/AdminService.luau` só `ACTION_MODULES` e `info.resources` | A |
| `src/server/Main.server.luau`: só `require` + `ResourceService.start()` | A (na etapa B ninguém mais o edita; na etapa C ele passa para B) |
| `tests/specs/PlayerData.spec.luau`, `tests/specs/Resources.spec.luau` (novo) | A |
| `docs/PERSISTENCE.md` | A |
| `src/shared/Config/Substats.luau` (novo), `src/shared/Config/GameConfig.luau` (chave do sistema) | B |
| `src/shared/Config/Abilities.luau` (skills de teste D5, retirada de `bonuses`), `src/shared/Config/PlayerStats.luau` (comentários de `bonuses`) | B |
| `src/server/ProgressionService.luau`, `src/server/SkillService.luau`, `src/server/PlayerStatsService.luau`, `src/server/Progression/*` | B |
| `src/server/Admin/SkillActions.luau`, `src/server/Admin/ProgressionActions.luau` | B |
| `tests/specs/Substats.spec.luau` (novo), `Progression.spec`, `Skills.spec`, `Config.spec`, `Admin.spec` (só o que tocar em skills/coleção) | B |
| `default.project.json`, `tests/specs/Remotes.spec.luau`, `tests/harness/*`, `client/*` | ninguém na Fase 1 A/B (o remote e a interface são das etapas C/D) |
| `docs/DEV_STATUS.md`, `docs/ARCHITECTURE.md`, `PROJECT_HANDOFF.md`, `docs/WORK_IN_PROGRESS.md` | cada sessão descreve só a própria parte; quem integra junta |

Se o harness precisar de algo novo, a sessão pede à outra antes; nenhuma das duas edita `tests/harness/*` sem acordo.

## 2. Perfil V3 (A implementa; B só lê e escreve pelos caminhos da seção 3)

- `ProfileSchema.VERSION = 3`, com migração v2 → v3:
  - acrescenta `resources = {}`;
  - grava `meta.migratedFrom = 2` e `meta.migratedAt`;
  - mantém tudo o mais intacto;
  - **não gera rolagens** (D8: elas nascem no servidor de jogo, com a chave ligada).
- Um servidor V2 que abre um documento V3 recusa com `NewerVersion` e não escreve nada. Esse comportamento já
  existe e tem teste.
- `resources = { [resourceId: string] = inteiro >= 1 }`:
  - quantidade zero remove a chave;
  - id é string de 1 a 100 caracteres;
  - valor inválido é descartado na leitura, com registro em `repairs`;
  - ids que o config atual não conhece são **mantidos** (dado do jogador nunca é apagado por config).
- Seção `abilities` (reservada, de B):

```
abilities.unlocked       { [abilityId] = true }            (V1, sem mudança)
abilities.loadout        { s1..s4 = abilityId }            (V1, sem mudança)
abilities.rolls          { [abilityId] = Roll }            skills de produção possuídas e elegíveis
abilities.testRolls      { [abilityId] = Roll }            só skills de teste (D5); nunca lidas com DevMode desligado
abilities.pendingReroll  nil | Pending                     no máximo uma (D9)

Roll    = { v = inteiro >= 1,                                versão da regra de sorteio (B define; começa em 1)
            stats = { { stat = <nome de Config/PlayerStats.Order>, q = inteiro 9500..10500 }, ... } }
                                                             1 a 7 entradas, sem stat repetido; ordem = ordem do sorteio
Pending = { abilityId = string, txn = string, test = boolean?, v = inteiro >= 1, stats = <como em Roll>, at = unix }
```

- `q` é a qualidade em décimos de milésimo: 10000 = 100%, faixa D2 95–105%. O **valor nunca é salvo**: valor =
  base do atributo × multiplicador da raridade × `q`/10000 × (1 se equipada, 0,2 se desequipada). Mudar a base ou o
  multiplicador muda o valor sem migração e preserva o sorteio.
- Quantidade de substats = `#stats`. Raridade, elemento e dano vêm sempre da definição, nunca do perfil.
- **Leitura defensiva (A, em `ProfileSchema.normalize`):** `q` fora da faixa é limitado e arredondado; stat
  desconhecido ou repetido é descartado; `Roll` sem stats válidos é descartado; `rolls`, `testRolls` ou
  `pendingReroll` com formato inválido são descartados. Tudo vai para `repairs`; nada disso torna o documento `Corrupt`.
  Constantes públicas: `ProfileSchema.ROLL_QUALITY_MIN = 9500`, `ROLL_QUALITY_MAX = 10500`, `ROLL_QUALITY_ONE = 10000`.

## 3. Interfaces

### 3.1 `PlayerDataService` (A)
| Função | Comportamento |
|---|---|
| `getResource(player, id) -> number` | 0 se não houver ou se o perfil não estiver pronto |
| `getResources(player) -> { [id]: number }` | cópia |
| `addResource(player, id, amount) -> number?` | novo total, ou nil (perfil não pronto, id ou quantidade inválidos). Pede save prioritário |
| `spendResource(player, id, amount) -> boolean` | só se houver saldo; nunca fica negativo. Pede save prioritário |
| `transact(player, cost, section?, mutate?, important?) -> (boolean, string?)` | ver abaixo |
| `onResourceChanged(callback(player, id, total))` | chamada em toda mudança de recurso (add, spend, transact) |
| `update`, `getSection`, `flush`, `isPersistent`, `requestSave` | sem mudança (V1) |

`transact` é a operação atômica da Fase 1. Não cede, então nada se intercala.
- `cost = { coins = inteiro >= 0?, resources = { [id] = inteiro >= 1 }? }`.
- Recusa sem mudar nada:
  - `NotReady`: perfil não pronto;
  - `NotPersistent`: sessão sem salvamento (D7);
  - `InvalidCost`;
  - `InsufficientCoins`;
  - `InsufficientResource`;
  - `UnknownSection`;
  - `MutatorFailed` / `NotStorable`: a seção volta ao estado anterior.
- Em caso de sucesso, aplica `mutate(section)` e debita moedas e recursos juntos. Pede save prioritário por padrão.
- **Confirmação:** quem precisa garantir que a mudança está salva chama `flush(player)` e só informa sucesso ao
  jogador se ele devolver `true` (regra "nunca informar sucesso não confirmado").
- Se o `flush` falhar, o estado continua consistente em memória (custo e pendência juntos) e é salvo na próxima
  oportunidade. O cliente recebe "não confirmado" e, ao reabrir, vê a pendência gravada.

### 3.2 `ResourceService` (A)
- `get(player, id) -> number`.
- `grant(player, id, amount, source) -> (boolean, string?)`:
  - `source` em `Config/Resources.Sources` (`"Admin"`, `"Quest"`; D10);
  - recusas: `UnknownResource`, `InvalidAmount`, `InvalidSource`, `NotReady`.
- `spend(player, id, amount) -> (boolean, string?)`: recusas `UnknownResource`, `InvalidAmount`, `Insufficient`,
  `NotReady`.
- Réplica para o cliente: atributo `Resource_<id>` no `Player`, atualizado ao carregar e em toda mudança (via
  `onResourceChanged`, inclusive as feitas por `transact`). O cliente só lê.
- `start()` chamado por `Main.server`.

### 3.3 `Config/Resources` (A)
- `Definitions.ReforgeCrystal = { name = "Reforge Crystal", description = ... }` (D4).
- `Sources = { "Admin", "Quest" }` (D10).
- Sem raridade e sem preço.

### 3.4 Recompensa de missão (A)
- `rewards.resources = { [resourceId] = inteiro >= 1 }`:
  - validado pelo `QuestCatalog` (id existente em `Config/Resources`);
  - concedido por `QuestRewards.grant` via `ResourceService.grant(..., "Quest")`;
  - aparece em `Granted.resources` e na visão `rewards.resources`.
- Nenhuma missão oficial recebe cristal sem definição do dono.

### 3.5 Owner Panel (A)
- Para cada recurso: `Give<Id>` (número 1 a 1000, persistente) e `Take<Id>` (destrutiva, persistente).
- `info.resources` no retrato do jogador.

### 3.6 O que B consome de A
- Etapa B não depende de A: grava `abilities.rolls`/`testRolls` por `PlayerDataService.update(player, "abilities", ...)`,
  que já existe.
- Na sessão sem salvamento, `update` muda só a memória, o que já cumpre o D7 para substats.
- Etapa C (reroll) usa `transact` com `section = "abilities"` para gravar `pendingReroll` e debitar moedas e cristal
  juntos, e `flush` para confirmar. Etapa D lê `Resource_ReforgeCrystal`.

## 4. Regras de B que A precisa respeitar (e vice-versa)

- **Fontes de atributo:** `PlayerStatsService.setSource(player, "Substats", ...)` e `(player, "CollectionMilestones", ...)`.
  A fonte `"Collection"` deixa de existir (D6). A não cria fontes de atributo.
- **Chave do sistema (D8)**, em `GameConfig`, propriedade de B: desligada = nenhuma rolagem gerada, nenhum bônus,
  e `rolls` existentes ficam intactos.
- **Geração da rolagem (B):**
  - acontece no servidor, uma vez por skill elegível possuída sem `Roll`: ao carregar com a chave ligada e ao conceder;
  - é gravada com `important`;
  - nunca é refeita ao equipar, desequipar ou entrar de novo.
- **Skills de teste (D5, B):**
  - vão só para `testRolls` e só existem com DevMode ligado;
  - uma `Pending` com `test = true` é ignorada com DevMode desligado: não bloqueia reroll real e não é apagada;
  - Energy Blast nunca tem rolagem.
- **Iniciais:** sem `Roll` e sem reroll; contam nos marcos pela raridade.
- **Marcos:** `peso = Σ floor(possuídas[r] / 10) × mult[r]`. Possuídas = `unlocked` + iniciais + (DevMode) skills
  de teste elegíveis. Recalculado a partir do estado, sem somar recompensas.

## 5. Dependências e ordem
1. Este contrato vai para a `main` local antes de qualquer código.
2. A e B em paralelo, cada um na sua branch, sem tocar nos arquivos do outro.
3. Integração de A e B (CLI Integration, com autorização) e `check` verde.
4. C (reroll, B) e D (interface, B), sobre A + B integradas.
5. E (simulação, CLI), a partir de `Config/Substats` de B, só leitura.

## 6. Aceite de cada etapa
Testes de harness da própria etapa, `check` verde e relatório no formato do projeto (TESTADO / NÃO TESTADO /
TESTE MANUAL). MCP só no universo de teste 10776742534, depois da integração, com o DataStore só lido (`GetAsync`).

## 7. Mudanças no contrato
| Data | Mudança | Acordo |
|---|---|---|
| 2026-11-18 | Versão inicial | dono (D1–D10) |
| 2026-11-18 | A: definições em `Config/Resources.Definitions`; `Granted.resources` ausente quando a missão não dá recurso; A altera em `Admin.spec` só a lista de categorias do painel (acrescenta `Resources`) | A (sem efeito sobre B) |
| 2026-11-18 | Integração A + B (`integration` → `main`): faixa de qualidade única conferida por teste (`ProfileSchema.ROLL_QUALITY_*` = `Config/Substats.Quality`); rolagens de teste só em `testRolls`, posse de `Test<Raridade>` = rolagem em `testRolls` com DevMode, concedida pelo Owner Panel (`GrantTestSkills`) | dono |
