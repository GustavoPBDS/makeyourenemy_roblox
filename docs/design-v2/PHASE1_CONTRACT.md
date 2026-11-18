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
abilities.pendingReroll  nil | Pending                     oficial, no máximo uma (D9)
abilities.testPendingReroll nil | Pending                  só skills de teste (D5, C1); nunca lida com DevMode desligado

Roll    = { v = inteiro >= 1,                                versão da regra de sorteio (B define; começa em 1)
            stats = { { stat = <nome de Config/PlayerStats.Order>, q = inteiro 9500..10500 }, ... } }
                                                             1 a 7 entradas, sem stat repetido; ordem = ordem do sorteio
Pending = { abilityId = string, txn = string, v = inteiro >= 1, stats = <como em Roll>, at = unix }   (sem `test`: o campo diz o espaço)
```

- `q` é a qualidade em décimos de milésimo: 10000 = 100%, faixa D2 95–105%. O **valor nunca é salvo**: valor =
  base do atributo × multiplicador da raridade × `q`/10000 × (1 se equipada, 0,2 se desequipada). Mudar a base ou o
  multiplicador muda o valor sem migração e preserva o sorteio.
- Quantidade de substats = `#stats`. Raridade, elemento e dano vêm sempre da definição, nunca do perfil.
- **Leitura defensiva (A, em `ProfileSchema.normalize`):** `q` fora da faixa é limitado e arredondado; stat
  desconhecido ou repetido é descartado; `Roll` sem stats válidos é descartado; `rolls`, `testRolls` ou
  com formato inválido são descartados. Pendências **nunca** são descartadas nem corrigidas na leitura (C1, seção 9.1):
  a inválida fica salva como está, vai para `repairs` e o runtime a lê só por `ProfileSchema.validatePending`. Nada disso
  torna o documento `Corrupt`.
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
  - a pendência de teste fica em `testPendingReroll` (C1): com DevMode desligado é ignorada, não bloqueia reroll real e não
    é apagada;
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
| 2026-11-18 | P-B integrada na `main` (conferida com a seção 8). Seção 9 (etapa C, reroll) revisada pelo CLI | CLI |
| 2026-11-18 | C1 aprovado: `abilities.testPendingReroll`; pendências nunca descartadas automaticamente; um reroll por vez no ambiente; V3 mantida. `ProfileSchema.validatePending` e testes de persistência entregues (CLI) | dono (C1) |
| 2026-11-18 | Etapa C integrada; revisão de segurança (9.7: sem falha crítica); rascunho da seção 10 (etapa D) | CLI |
| 2026-11-18 | Seção 10 aprovada. C2 (recusar pendência inutilizável com identidade legível) e S2 (revisão `abilities.rerollRev` contra `Start` antigo) aprovados: seção 9.8. Persistência (`ProfileSchema.pendingIdentity`, `rerollRevision`) entregue pelo CLI; `RerollService` e interface com o Desktop (etapa D). S3 mantido | dono (C2, S2, S3) |
| 2026-11-18 | Etapa D integrada; revisão final de segurança sem falha crítica; validação final pelo MCP; **Fase 1 concluída** (`PHASE1_COMPLETION.md`) | CLI |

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

## 9. Etapa C: reroll de substats (revisão 2026-11-18; C1 aprovado)
Base: `GAME_DESIGN_V2.md` §5, D3, D7, D9, P2, P4; seções 2, 3.1, 4 e 8.3 deste contrato. Valores PROVISÓRIOS (D3).
Etapa do Desktop sobre a `main` com A, B, P-A e P-B integradas.

### 9.1 Pendências (C1, aprovado pelo dono; persistência entregue pelo CLI)
- Dois campos, como `rolls` × `testRolls` (D5): `abilities.pendingReroll` (oficial) e `abilities.testPendingReroll`
  (skills `Test<Raridade>`). `ProfileSchema.PENDING_FIELDS` lista os dois. Formato `Pending` da seção 2, sem `test`.
- **Identidade e idempotência pelo formato:** `txn` (GUID do servidor) identifica a tentativa paga; `abilityId` a skill;
  `v` + `stats` o candidato sorteado, exatamente o que foi pago; `at` o momento. Resolver = remover a pendência cujo `txn`
  é o informado, na mesma `update` que aplica (ou não) o candidato: um segundo aceite/recusa com o mesmo `txn` não acha
  nada e não muda nada; iniciar com pendência existente nunca sorteia nem cobra de novo.
- `ProfileSchema.validatePending(value) -> (Pending?, motivo?)`: cópia limpa só se **exatamente** válida (ids de 1 a 100
  caracteres, `v` ≥ 1 e `at` ≥ 0 inteiros, 1 a 7 stats conhecidos sem repetição, `q` inteiro em 9500..10500, sem `test`);
  senão `nil` e `NotATable` / `Identity` / `Header` / `TestFlag` / `Stats`. Nada é limitado nem descartado: o candidato
  não pode mudar depois de pago.
- **Nenhuma pendência é descartada automaticamente:** nem na leitura (a inválida fica salva como está e vai para
  `repairs`), nem por perda de elegibilidade, remoção da skill, DevMode, sistema desligado ou reconexão. Só a decisão do
  jogador (aceitar/recusar) ou `ClearPendingReroll` (painel, confirmação) a retiram.
- **Um reroll por vez no ambiente:** as pendências visíveis são a oficial e, com DevMode ligado, a de teste. Iniciar
  qualquer reroll com alguma pendência visível (válida ou não) é recusado (`Pending`, devolvendo a válida). Com DevMode
  desligado a de teste fica salva, invisível, e não bloqueia o sistema oficial.
- **Pendência inutilizável** (`validatePending` falha): bloqueia novos rerolls (`PendingUnusable`) e não pode ser aceita.
  Com identidade legível o jogador pode recusá-la (C2, 9.8); sem identidade, só `ClearPendingReroll` a retira.
- Compatibilidade: continua V3. Campos desconhecidos já eram preservados; as duas pendências sobrevivem a outras
  mudanças da seção e ao save (teste em `PlayerData.spec`).

### 9.2 Configuração (Desktop)
- `Config/Substats.Reroll = { Resource = "ReforgeCrystal", Crystals = 1, Coins = { Common = 100, Uncommon = 200, Rare = 350,
  Epic = 600, Legendary = 1000, Mythic = 1500 } }` (D3, PROVISÓRIO; sem aumento por rerolls anteriores).
- `GameConfig.Skills.RerollCooldown`: intervalo por jogador entre pedidos de reroll (valor proposto pelo Desktop).
- Depois da integração, o CLI tira `RerollCoins` de `tools/sim/params` e passa a ler `Config/Substats.Reroll`.

### 9.3 Operações (servidor, `server/RerollService`)
- **Elegibilidade:** a de 8.3 (oficial possuída com rolagem e raridade de `Config/Substats`, sistema ligado; nunca inicial
  nem Energy Blast/provisória; `Test<Raridade>` só com DevMode e rolagem em `testRolls`), seja qual for o papel (ativa,
  passiva, nenhum). Conferida ao iniciar **e de novo ao aceitar**.
- **Iniciar `start(player, abilityId, rev)`** (`rev`: 9.8), nesta ordem, sem gastar nada nas recusas: rate limit; perfil pronto; sistema
  ligado; `InCombat` (`ArenaService.getBossFor`, P2); `NotPersistent` (D7, antes de sortear); posse e elegibilidade;
  alguma pendência visível (9.1) → recusa `Pending` **devolvendo a pendência salva** (repetir o pedido nunca cobra
  duas vezes) ou `PendingUnusable`. Então:
  1. sorteia o candidato com `SubstatRoller.roll` (regra atual, `v` atual) **fora** da transação;
  2. `PlayerDataService.transact(player, { coins = Coins[rarity], resources = { ReforgeCrystal = Crystals } },
     "abilities", mutate)`, em que `mutate` confere de novo que não há pendência visível e só grava `{ abilityId, txn =
     GUID do servidor, v, stats, at }` em `pendingReroll` (oficial) ou `testPendingReroll` (`Test<Raridade>`). Débito e
     pendência ficam no mesmo documento: são salvos juntos ou não são salvos;
  3. `flush(player)`: `true` → `{ ok = true, pending }`; `false` → `{ ok = false, reason = "NotConfirmed", pending }`. O
     estado em memória continua consistente e é salvo na próxima oportunidade; nunca se anuncia sucesso sem `flush`.
- **Aceitar `accept(player, txn)`:** recusas sem mudança: `TooFast`, `NotReady`, `SystemOff`, `InCombat`, `NoPending`
  (nenhuma pendência visível com esse `txn`: repetir um aceite já feito não tem efeito), `PendingUnusable`, `NotEligible`
  (skill não é mais elegível ou não é mais possuída; a pendência fica salva). Sucesso, numa única `update("abilities")`: `rolls[id]` (ou `testRolls[id]`) = `{ v, stats }` do
  candidato e a pendência vira nil; save importante; **recálculo imediato** da fonte `Substats` antes de responder (o papel
  da skill não muda: ativa ×1, passiva em slot aberto × `PassiveShare`, nenhum 0); estado publicado; `flush` →
  `{ ok = true, confirmed = boolean }`.
- **Recusar `decline(player, txn)`:** mesmas recusas menos `NotEligible` (pode recusar a pendência de uma skill perdida); pendência vira nil, rolagem atual intacta, save
  importante, `flush` → `confirmed`. Custo nunca é devolvido.
- **Consultar `get(player)`:** pendências visíveis do jogador (a de teste só com DevMode), para a interface reabrir exatamente o
  candidato salvo. Nunca dados de outro jogador.
- **Não muda nada nos slots:** reroll não equipa, não desequipa e não mexe em `passives`.
- **Desconexão / falha:** ao reconectar a pendência volta como salva (sem novo sorteio, sem devolução). Queda do servidor
  antes de qualquer save = nada aconteceu (o jogador não recebeu sucesso confirmado).
- **Skill removida pelo painel** (`SkillRemoved`): a pendência dela **continua salva** (nada é descartado
  automaticamente); aceitar dá `NotEligible`, recusar é permitido.
- **Sistema desligado (D8):** iniciar/aceitar/recusar dão `SystemOff`; pendência e rolagens intactas.

### 9.4 Interfaces
- Remote `Reroll` (RemoteFunction) `(action, arg, rev)` (`rev` só em `Start`, 9.8): `action` ∈ `"Get"`, `"Start"` (arg = abilityId, string ≤ 100 chars do
  catálogo), `"Accept"`/`"Decline"` (arg = txn, string ≤ 64 chars); qualquer outro tipo recusado sem gasto. Resposta
  `{ ok, reason?, pending?, confirmed? }`, `pending = { abilityId, txn, current = stats, candidate = stats }` (só `stat`/`q`;
  o cliente nunca envia custo, valor nem rolagem). Declarado em `default.project.json`, ligado só em `Main.server`,
  classificado em `Remotes.spec` (argumentos hostis); `rojo serve` reiniciado.
- Motivos: `TooFast`, `NotReady`, `SystemOff`, `InCombat`, `NotPersistent`, `NotOwned`, `NotEligible`, `Pending`,
  `PendingUnusable`, `NoPending`, `InsufficientCoins`, `InsufficientResource`, `NotConfirmed`, `InvalidRequest`. Recusas esperadas = log debug;
  `REROLL_STARTED` / `REROLL_ACCEPTED` / `REROLL_DECLINED` = info; `NotConfirmed` = warn.
- Owner Panel: `info.pendingReroll` no retrato; ação `ClearPendingReroll` (destrutiva, confirmação, sem devolução),
  ADMINISTRATION ONLY, para restaurar perfis de teste.

### 9.5 Propriedade de arquivos
| Arquivo | Dono |
|---|---|
| `server/Data/ProfileSchema` (`testPendingReroll`, `validatePending`: **entregue**), `PlayerData.spec`, `docs/PERSISTENCE.md`, `tools/sim/*`, `Simulation.spec` | CLI |
| `server/RerollService` (novo), `Config/Substats` (`Reroll`), `GameConfig` (`RerollCooldown`), `default.project.json` (`Reroll`), `Main.server`, `Remotes.spec`, `AdminService` (`info.pendingReroll`), `Admin/SkillActions`, `Reroll.spec` (novo) | Desktop |

### 9.6 Testes exigidos da C
- Débito de moedas e cristal e gravação da pendência juntos; saldo insuficiente de cada um não muda nada.
- Idempotência: `Start` repetido devolve a mesma pendência sem cobrar; `Accept`/`Decline` repetidos ou com `txn` antigo não
  mudam nada.
- Persistência e reconexão com pendência; `flush` falho → `NotConfirmed` e estado consistente salvo depois.
- `InCombat` em iniciar, aceitar e recusar, com a pendência preservada; `NotPersistent` sem gasto.
- Elegibilidade: não possuída, inicial, Energy Blast, `Test*` com e sem DevMode, elegibilidade perdida antes do aceite.
- Aceitar com a skill ativa, passiva em slot aberto, passiva em slot fechado e sem papel: atributos recalculados na hora,
  sem dupla contagem; slots inalterados.
- Isolamento do teste: pendência de teste invisível e não bloqueante com DevMode desligado, nunca apagada; com DevMode
  ligado, um reroll por vez entre as duas. `PendingUnusable`. Nenhuma pendência some por `SkillRemoved`, sistema
  desligado ou reconexão; remote hostil e rate limit; `ClearPendingReroll`
  exige confirmação.
- `Simulation.spec` verde sem edição.

### 9.7 Revisão de segurança do CLI na integração (2026-11-18)
Sem falha crítica. Registro completo: `docs/studio-validation/2026-11-18-reroll-integration-mcp.md`.
- **S1 (médio, disponibilidade; decisão do dono, C2):** uma pendência inutilizável só sai pelo Owner Panel; `Get` devolve
  `PendingUnusable` sem o `txn`, então o jogador fica sem reroll até o dono agir. Hoje só nasce de dado corrompido; no
  futuro, também de mudança de config (stat renomeado ou removido, faixa de qualidade estreitada). **Proposta, não
  aplicada:** permitir `Decline` de uma pendência inutilizável cuja identidade (`abilityId`, `txn`) seja legível, sem
  devolução, e `Get` devolver `{ txn, unusable = true }`.
- **Decline com a skill não elegível (pergunta do dono):** manter. É a única saída sem o painel, não dá ganho (sem
  devolução, rolagem intacta), exige o `txn` atual e é idempotente.
- **S2 (baixo):** um `Start` repetido de propósito depois que a pendência foi resolvida cobra outra tentativa: o servidor
  não distingue um pedido atrasado de um pedido novo (o Roblox não repete `InvokeServer` sozinho). Mitigação na etapa D:
  botão desabilitado enquanto um pedido está em andamento e confirmação explícita do gasto.
- **S3 (baixo):** com DevMode ligado e as duas pendências salvas, `Get` mostra só a oficial; a de teste aparece depois de
  resolvida a oficial. Nada se perde.
- Atomicidade, `flush` antes do sucesso, `NotConfirmed`, concorrência (`transact`/`update` não cedem; o mutador confere de
  novo), `txn` antigo (`NoPending`), combate (nenhuma espera entre a checagem `InCombat` e a gravação; o `flush` vem
  depois) e isolamento teste/oficial: conformes.

### 9.8 C2 e S2 (aprovados pelo dono, 2026-11-18; persistência entregue pelo CLI, runtime na etapa D pelo Desktop)
**S2: revisão monotônica `abilities.rerollRev`** (escolhida em vez de um histórico de pedidos: um inteiro por jogador).
- Dados:
  - `rerollRev` é um inteiro ≥ 0; ausente = 0;
  - leitura por `ProfileSchema.rerollRevision(section)`;
  - na leitura do perfil, um valor ilegível é arredondado **para cima** ou, se não houver número, vira ausente; a revisão
    nunca desce para um valor que um pedido antigo possa ter visto. Registrado em `repairs`;
  - salva no perfil, ela vale depois de reconectar e de trocar de servidor;
  - continua V3.
- Toda mudança do estado de reroll sobe a revisão em 1, **na mesma gravação** da mudança:
  - `Start` aceito (dentro da `transact`, com o débito e a pendência);
  - `Accept` e `Decline`;
  - `ClearPendingReroll`.
- O servidor devolve `rev` em toda resposta do remote `Reroll` (`Get`, recusas, sucessos) e em `GetSkillDetails`.
- `Start` exige `rev` (inteiro ≥ 0) igual à revisão atual:
  - `rev` diferente → recusa `StaleRequest`, sem sorteio nem cobrança, devolvendo a revisão e a pendência visível atuais;
  - `rev` ausente ou inválido → `InvalidRequest`;
  - a comparação é refeita dentro do mutador da `transact`, junto com a checagem de pendência.
- Efeito: um `Start` antigo (atrasado, repetido ou de antes de uma reconexão) carrega uma revisão já ultrapassada e
  nunca cobra outra vez. Uma nova tentativa intencional usa a revisão recebida na última resposta e funciona
  normalmente.
- `Accept`/`Decline` continuam idempotentes pelo `txn`, sem `rev`.

**C2: recusar uma pendência inutilizável**
- Identidade recuperável = `ProfileSchema.pendingIdentity(raw)` devolve `abilityId` e `txn` válidos, mesmo que o candidato
  seja inválido.
- `Get` (e `GetSkillDetails`) passa a devolver, para ela, `pending = { abilityId, txn, unusable = true }`, sem `current` e
  sem `candidate`.
- `Decline(txn)` com `txn` igual à identidade da pendência visível inutilizável:
  - remove a pendência e sobe `rerollRev`, numa `update` com save importante e `flush`;
  - não devolve moedas nem cristal;
  - não toca nas rolagens;
  - log info `REROLL_DECLINED` com `unusable = true`.
- `Accept` continua recusado (`PendingUnusable`).
- Mesmas recusas de antes: `InCombat` (P2), `SystemOff`, `NotReady`, `TooFast`.
- Isolamento:
  - só a pendência **visível** pode ser recusada: a de teste só com DevMode;
  - a de teste nunca é tocada por um pedido sobre a oficial, e vice-versa.
- **Sem identidade recuperável:**
  - continua `PendingUnusable` e só o painel recupera (`ClearPendingReroll`, destrutiva, com confirmação);
  - antes de remover, o painel registra em log warn `REROLL_PENDING_RECOVERED` o campo e o conteúdo bruto truncado (até
    500 caracteres de `JSONEncode`, ou o tipo quando não for serializável);
  - a remoção sobe `rerollRev`;
  - nada é removido sem esse registro, e nada é descartado sozinho.

## 10. Etapa D: interface provisória de skills, substats e reroll (aprovada pelo dono em 2026-11-18, com C2 e S2 da seção 9.8)
Base: seções 8 e 9, `GAME_DESIGN_V2.md` §4–§6 e §21. Etapa do Desktop. Interface **provisória e clara**, sem redesign
definitivo da HUD, sem arte nova, sem asset id inventado. Nenhum número de balanceamento no cliente.

### 10.1 Dados para o cliente (servidor, só leitura)
Hoje o cliente só recebe ids (`Skills`, `Loadout`, `Passives`), atributos finais (`Stat_*`) e `Resource_ReforgeCrystal`;
os substats por skill não chegam. A etapa D acrescenta uma leitura no servidor, montada a partir dos módulos reais:
- `SkillService.describe(player)` (ou equivalente do Desktop), exposto pelo remote `GetSkillDetails` (RemoteFunction, sem
  argumentos, rate limit próprio em `GameConfig`). Ele devolve:
  - `skills`: para cada skill possuída:
    - `id` e `rarity`;
    - `role`: `active`, `passive`, `passiveClosed` ou `none`;
    - `slot`, se tiver;
    - `eligible`: se pode ser passiva ou receber reroll;
    - `stats`: lista de `{ stat, q, full, applied }`, em que `full` é o valor a 100% e `applied` o valor efetivo
      (100%, `PassiveShare` ou 0), calculados por `SubstatMath`;
    - `share`: 1, 0,2 ou 0.
  - `milestones`, por raridade: `owned`, `reached`, `next` (quantas faltam para o próximo marco) e os modificadores atuais
    (de `SubstatMath.milestoneModifiers`).
  - `slots`: ativos e passivos abertos e o nível que abre o próximo (`SlotLevels` / `PassiveSlotLevels`).
  - `reroll`:
    - custo por raridade (`Config/Substats.Reroll`);
    - cristais do jogador;
    - `saved` (= `isPersistent`; sem ele o reroll é recusado);
    - a pendência visível no formato de `RerollService.get` (com `unusable = true` no caso C2);
    - `rev` (S2), que o cliente envia no próximo `Start`.
- Nunca dados de outro jogador. O cliente nunca envia valor, parcela, custo nem rolagem. Formatação (% e casas decimais)
  no cliente; números, só os do servidor.
- O remote é declarado em `default.project.json`, ligado só em `Main.server` e classificado em `Remotes.spec`. O `rojo
  serve` e o plugin precisam ser reconectados.

### 10.2 Janela Skills (provisória)
- Lista das skills com raridade e papel (ativa Z/X/C/V, passiva N, slot fechado, sem papel).
- Detalhe da skill escolhida: cada substat com a qualidade (q em %), o valor a 100% e o **valor aplicado**, com o rótulo
  100%, 20% ou 0%. Skill sem papel mostra que não dá bônus agora.
- Gerenciamento:
  - equipar em Z/X/C/V e colocar ou tirar das passivas, pelos remotes existentes (`EquipSkill`, `SetPassive`);
  - slots fechados mostram o nível que os abre;
  - a movimentação ativa ↔ passiva segue P1.
  Substitui o botão provisório da P-B.
- Marcos de coleção por raridade: possuídas, marcos alcançados, próximo marco, bônus atual.
- Cristais e custo do reroll da raridade da skill escolhida (moedas + cristal). O botão "Reroll" fica desabilitado para
  skill não elegível, sem saldo, em sessão sem salvamento ou com pedido em andamento (S2). Ele pede confirmação explícita
  do gasto.
- **Comparação:** atuais × candidato lado a lado, com valores aplicados conforme o papel atual da skill. Botões "Aceitar
  novos" e "Manter atuais" (Decline). Reabrir a janela ou reconectar pede `Get` e reabre exatamente o candidato salvo.
  Substitui o aviso provisório de `Interface.client`.
- **Respostas:**
  - `NotConfirmed` em `Start`: "Pago; candidato salvo, confirmação do salvamento pendente", mostrando a comparação (não é
    falha sem custo);
  - `confirmed = false` em `Accept`/`Decline`: aplicado, salvamento a confirmar;
  - pendência inutilizável (C2): mostrar "Esta escolha não pode ser aplicada" e só o botão "Descartar (sem devolução)", que
    envia `Decline(txn)`;
  - `StaleRequest` (S2): atualizar a janela com a revisão nova, sem repetir o `Start` sozinho; o jogador confirma de novo
    se quiser outra tentativa;
  - mensagens curtas para `Pending` (abre a comparação), `PendingUnusable` sem identidade (contatar o suporte), `InCombat`,
    `InsufficientCoins`, `InsufficientResource`, `NotEligible`, `NotOwned`, `NotPersistent`, `SystemOff`, `NoPending`
    (atualiza a janela) e `TooFast` (uma nova tentativa automática após o intervalo, só para leitura).
- **Correção de layout:** a lista de skills (`ScrollingFrame`) termina por cima dos botões de slot. Visto no MCP: último
  item em y 356–386 e botões em y 358–398. A lista não pode invadir a área dos slots em nenhuma resolução testada.
- Depois de cada mudança aceita, a janela é atualizada a partir do servidor, sem calcular nada localmente.

### 10.3 Propriedade de arquivos
| Arquivo | Dono |
|---|---|
| `client/Ui/SkillsWindow`, `client/Interface.client`, outros `client/Ui/*` necessários | Desktop |
| `server/RerollService`, `Admin/SkillActions` (C2 e S2, seção 9.8), `Reroll.spec` | Desktop |
| `ProfileSchema` (`rerollRevision`, `pendingIdentity`: **entregue**), `PlayerData.spec` | CLI |
| `SkillService` / `ProgressionService` (leitura `describe`), `GameConfig` (rate limit), `default.project.json`, `Main.server`, `Remotes.spec`, spec novo da leitura | Desktop |
| `tools/sim/*`, `Simulation.spec` | CLI (sem mudança prevista) |

### 10.4 Testes exigidos da D
- Harness:
  - a leitura devolve, para os papéis ativa, passiva aberta, passiva fechada e sem papel, `applied` igual ao que
    `PlayerStatsService` aplica (soma conferida);
  - os marcos batem com `SubstatMath`;
  - a pendência é a de `RerollService.get`;
  - S2:
    - `Start` com revisão antiga → `StaleRequest`, sem cobrança, inclusive depois de reconectar e depois de aceitar ou
      recusar;
    - `Start` com a revisão atual funciona;
    - a revisão sobe em `Start`, `Accept`, `Decline` e `ClearPendingReroll`, e é salva junto da mudança;
    - dois `Start` simultâneos com a mesma revisão cobram uma vez;
  - C2:
    - recusar uma pendência inutilizável com identidade: nada devolvido, rolagens intactas;
    - recusado em combate;
    - a pendência de teste fica invisível e intocada com DevMode desligado;
    - `Accept` dela recusado;
    - sem identidade: só o painel, com o log `REROLL_PENDING_RECOVERED`;
  - não vaza a pendência de teste com DevMode desligado;
  - remote hostil e rate limit.
- TESTE MANUAL (MCP, universo de teste, sem salvar o place):
  - fluxo completo na janela: ver valores 100/20/0, equipar e colocar passiva, reroll com confirmação, comparação,
    aceitar, manter, reconectar com pendência;
  - mensagens de recusa;
  - layout sem sobreposição.
