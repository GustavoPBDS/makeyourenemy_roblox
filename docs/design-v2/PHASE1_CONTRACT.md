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
| 2026-11-18 | Seção 8: Passive Loadout, marcos decrescentes (P3) e regras P1–P4 congelados; parte P-A (persistência estrutural, CLI) entregue | dono (P1–P4) |

## 8. Passive Loadout e marcos decrescentes (congelado em 2026-11-18)
Decisões: `docs/GAME_DESIGN_V2.md` §21 (P1–P4). Valores PROVISÓRIOS; regras REGRA. Etapas: **P-A** (CLI,
persistência estrutural, entregue), **P-B** (Desktop: runtime do Passive Loadout, marcos decrescentes, remote), depois **C**
(reroll, Desktop) e **D** (interface). O CLI realinha `tools/sim` depois de P-B integrada.

### 8.1 Dados (P-A, entregue)
- `abilities.passives = { p1..p20 = abilityId }`, mapa slot → id como `abilities.loadout` (`s1..s4`). Só ids; nunca valor
  nem parcela. Ausente = nada escolhido.
- `ProfileSchema.PASSIVE_SLOTS_MAX = 20` é o limite do formato.
- **Sem mudança de versão (continua V3).** A compatibilidade está provada em `PlayerData.spec`:
  - o runtime sem Passive Loadout lê, joga (concede, equipa, desequipa) e salva sem perder nem reescrever o campo;
  - nenhum código atual troca a seção `abilities` inteira;
  - campos desconhecidos são preservados (`docs/PERSISTENCE.md`);
  - um servidor V2 recusa o documento V3 (`NewerVersion`) em vez de gravá-lo.
- **Leitura estrutural** (`ProfileSchema.normalize`; repara e registra, nunca `Corrupt`):
  - campo que não é tabela: descartado;
  - chave fora de `p1..p20` (inclusive `p0`, `p07`, `p21`, número) ou valor que não é id (string de 1 a 100 caracteres):
    descartada;
  - id também presente em `loadout`: a ativa vence e a passiva sai;
  - id repetido: fica o slot de menor número.
- Posse, elegibilidade, DevMode e slots abertos **não** são verificados na leitura: são regras do runtime (8.3), aplicadas
  no uso. Uma entrada que falha nelas fica salva e não dá nada.

### 8.2 Configuração (P-B)
- `GameConfig.Skills.PassiveSlotLevels`: 20 entradas no formato de `SlotLevels`, o nível que abre cada slot (5 × 1,
  5 × 10, 5 × 30, 5 × 60). O tamanho deve ser igual a `ProfileSchema.PASSIVE_SLOTS_MAX`, com teste em `Config.spec`.
- `Config/Substats.PassiveShare = 0.2` substitui e remove `UnequippedShare`.
- `Config/Substats.MilestoneReturns = { { upTo = 5, factor = 1 }, { upTo = 10, factor = 0.5 }, { factor = 0.25 } }`.
  `SubstatMath.milestoneWeight` = Σ por raridade de (Σ dos fatores dos marcos 1..n) × multiplicador. Sem teto; um marco
  novo nunca reduz os anteriores.

### 8.3 Regras do runtime (P-B, `SkillService` dono dos dois loadouts)
- **Elegibilidade de passiva** (vale também para o reroll em C):
  - skill possuída em `unlocked`, oficial, com raridade de `Config/Substats` e com rolagem, com o sistema ligado;
  - **nunca** inicial nem Energy Blast/provisória (P4);
  - `Test<Raridade>` só com DevMode e rolagem em `testRolls`.
- **Slots por nível:** o slot k está aberto se `nível ≥ PassiveSlotLevels[k]`. Pedido para slot fechado: `SlotLocked`.
- **Redução de nível** (painel): as passivas em slots que fecharam continuam salvas, dão 0 e voltam ao reabrir. Nada é
  movido nem apagado, como já acontece com as ativas.
- **Duplicatas:** a API não as cria. Na leitura vale 8.1.
- **Movimentação (P1)**, numa única `PlayerDataService.update("abilities")`, tudo ou nada:
  - `setPassive(slot, id)`: se `id` está em outro slot passivo, sai de lá; se está num slot ativo, sai do slot ativo; vai
    para `slot`. Quem ocupava `slot` fica sem slot e continua possuído.
  - `equip(slot, id)` é simétrico: se `id` é passiva, sai das passivas.
  - `setPassive(slot, nil)` esvazia o slot.
  - Nenhuma skill sai de `unlocked`.
- **Recálculo imediato:** depois de uma mudança aceita, a fonte `Substats` (ativa ×1, passiva em slot aberto ×
  `PassiveShare`, resto 0) é refeita antes de responder, e o estado é publicado ao cliente. Também é refeita ao carregar,
  ao mudar de nível, ao mudar a coleção, ao mudar DevMode e ao aceitar reroll. Os marcos contam a posse, não o papel.
- **Persistência e reconexão:**
  - mudança aceita = save importante (como o loadout);
  - ao reconectar, as passivas voltam como foram salvas, sem novo sorteio;
  - skill removida pelo painel sai também de `passives`;
  - em sessão sem salvamento (D7), as mudanças valem só na memória.
- **Isolamento do DevMode:** sem DevMode, `Test<Raridade>` em `passives` fica salva e dá 0, e `setPassive` com elas é
  recusado. Em produção nunca dão benefício.
- **Perfis existentes:** sem `passives`, nada é preenchido automaticamente (seleção automática é futura). As desequipadas
  passam a 0% até o jogador escolher. Não há migração.
- **Encontro ativo (P2):** `setPassive` e `equip` são recusados com `InCombat` (mesma regra atual: `ArenaService.getBossFor`).
  Em C, iniciar reroll e aceitar ou recusar o candidato também são recusados; a `pendingReroll` continua salva (D9).
- **Remote `SetPassive`** (RemoteFunction):
  - Argumentos `(slot, abilityId | nil)` → `{ ok, reason }`. Validação: `slot` inteiro em 1..`PASSIVE_SLOTS_MAX`;
    `abilityId` nil ou string de até 100 caracteres que exista no catálogo; qualquer outro tipo recusado.
  - Rate limit: o mesmo `lastChange` / `Rules.EquipCooldown` do `equip`, compartilhado entre os dois.
  - Recusas esperadas viram log `debug`. Nunca devolve dados de outro jogador. O cliente nunca envia valor nem parcela.
  - Declarado em `default.project.json`, ligado só em `Main.server`, classificado em `Remotes.spec` (argumentos hostis). O
    `rojo serve` precisa ser reiniciado.
- **Motivos de recusa:** `TooFast`, `NotReady`, `SystemOff`, `InvalidSlot`, `SlotLocked`, `InCombat`, `NotOwned`,
  `NotEligible`.
- **Owner Panel:**
  - `info.passives` no retrato;
  - ação `ClearPassives` (destrutiva, com confirmação), em `Admin/SkillActions`, chamando
    `SkillService.clearPassivesAsAdmin` (ADMINISTRATION ONLY).
- **Reroll (C):**
  - Elegibilidade de 8.3, seja qual for o papel da skill.
  - Custo: 1 Reforge Crystal + moedas D3 por tentativa, consumidos aceitando ou recusando, numa `transact` com
    `abilities`. `flush` antes de anunciar sucesso.
  - Uma pendência por jogador (D9). Recusado em encontro ativo e em sessão sem salvamento.
  - Aceitar recalcula a fonte na hora.

### 8.4 Interfaces (P-B)
- `SkillService.getPassives(player): { [number]: string }` — o que está salvo, por número de slot.
- `SkillService.getAvailablePassiveSlots(player): number`.
- `SkillService.setPassive(player, slot, abilityId?): (boolean, string?)`.
- `SkillService.clearPassivesAsAdmin(player): boolean`.
- `tests/specs/Simulation.spec.luau` já usa `setPassive` / `getPassives` / `PassiveShare` / `MilestoneReturns` quando eles
  existirem. Se a P-B seguir este contrato, o spec passa sem edição; se falhar, o Desktop relata e não o edita.

### 8.5 Propriedade de arquivos
| Arquivo | Dono |
|---|---|
| `src/server/Data/ProfileSchema.luau`, `tests/specs/PlayerData.spec.luau`, `docs/PERSISTENCE.md`, `tools/sim/*`, `tests/specs/Simulation.spec.luau` | CLI |
| `src/shared/Config/Substats.luau`, `src/shared/Config/GameConfig.luau` (`PassiveSlotLevels`), `src/server/Progression/SubstatMath.luau` | Desktop |
| `src/server/SkillService.luau`, `src/server/ProgressionService.luau`, `src/server/PlayerStatsService.luau` | Desktop |
| `src/server/AdminService.luau` (só `info.passives`), `src/server/Admin/SkillActions.luau` | Desktop |
| `default.project.json` (`SetPassive`), `src/server/Main.server.luau` (ligação), `tests/specs/Remotes.spec.luau` (classificação) | Desktop |
| `Substats.spec`, `Skills.spec`, `Config.spec`, `Admin.spec` (partes de skills), `client/*` (etapa D) | Desktop |
| `tests/harness/*` | ninguém sem acordo |
| `docs/ARCHITECTURE.md`, `docs/DEV_STATUS.md`, `docs/WORK_IN_PROGRESS.md` | cada sessão a sua parte |

### 8.6 Testes exigidos da P-B
- Elegibilidade: não possuída, inicial, Energy Blast, `Test*` com e sem DevMode.
- Slots abrindo com o nível (5/10/15/20); redução de nível pelo painel.
- Movimentação nos dois sentidos, atômica, sem perder skill.
- Parcelas 100% / 20% / 0% sem dupla contagem.
- Recálculo imediato depois de cada mudança.
- `InCombat` para `setPassive` e `equip`.
- Persistência e reconexão.
- Sessão sem salvamento.
- Remote com argumentos hostis e rate limit compartilhado com `equip`.
- `ClearPassives` exige confirmação.
- Marcos decrescentes: 5, 6, 10, 11 e 30 marcos por raridade; nunca diminuem ao ganhar uma skill.
- `Simulation.spec` verde sem edição.
