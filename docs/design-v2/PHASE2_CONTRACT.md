# Contrato da Fase 2: Mastery elemental, eventos de combate e nova curva de XP

**CONGELADO em 2026-11-19**: direção aprovada pelo dono, com as decisões A1–A4 e as condições do V4 (seção 11).
Base `main@d872e98`. Mudança daqui em diante: nova linha na seção 12, aprovada pelo dono.
Regras de design: `GAME_DESIGN_V2.md` §22 (decisões do dono de 2026-11-19), §2 e §7. Fase 1 intacta (`PHASE1_COMPLETION.md`).

Marcas:
- **REGRA**: decisão do dono.
- **PROPOSTA**: decisão técnica do CLI; fica valendo se o dono aprovar o contrato.
- **PROVISÓRIO**: valor de balanceamento.
- **ABERTO**: decisão pendente (seção 11).

## 1. O que existe hoje (verificado no código em d872e98)
| Peça | Situação | Uso na Fase 2 |
|---|---|---|
| `GameEvents` (on/fire, só servidor) | `DamageDealt { amount, ability }` (sem overkill), `SkillUsed`, `BossDefeated` (só jogadores premiados, com `duration`, `died`, `damageTaken`, `category`), `LevelChanged`, `SkillUnlocked`, `WorldInteraction`, `RegionEntered` | base dos fatos de combate (seção 3) |
| `CombatService.damageBoss` / `damagePlayer` | todo dano passa por eles; `damageTaken` por jogador guardado no boss | ponto único dos fatos de dano |
| `StatusEffects` | só DoT (Burn da Fireball), creditado à skill | `StatusApplied`, dano `Status` |
| `BossAbilityService` | telegraph → windup → checagem de área no servidor | detecção de esquiva |
| `Skills/Dash` | o cliente move; o servidor decide o acerto; **sem invulnerabilidade** | esquiva = sair da área durante o windup |
| `ArenaService` | `encounter.id` (contador por servidor), `share` (5%) | identidade do encontro; ledger |
| `EncounterScaling` | `getPlayerPower`, `(healthMult, damageMult)` pelo poder somado | normalização (seção 4.4) |
| `PlayerStatsService.setSource` | fontes nomeadas que se substituem; `flat`/`percent`/`multiplier` | buffs de Mastery (fonte `"Mastery"`) |
| `Quests/ObjectiveTypes` + `QuestLogic` | tipos Counter/Unique/Sequence/Live sobre `GameEvents` | motor das provas (seção 6) |
| `ProfileSchema` V3 | seção `mastery = {}` reservada; migrações por versão | V4 (seção 5) |
| `Config/Progression.Xp` | curva linear `100 + 20 × (L-1)` | nova curva (seção 7) |
| `RewardConfig.Xp` | `floor(50 × CategoryMult × xpMultiplier)`; só `Standard = 1` | multiplicadores da §22 |
| Elementos | `Config/Elements` (6); nenhum campo de elemento derivado | `Config/DerivedElements` (novo) |
| Skills oficiais | só **Fireball** (Fire, inicial, Burn, explosão). Energy Blast e as skills de teste não têm elemento | só a Mastery de Fire progride legitimamente no Studio |

Não existem hoje: cura, escudo/absorção, buffs e debuffs temporários de combate, congelamento/controle, interrupção,
Enhanced/Ascended, Guardiões, relíquias, encontros simultâneos, modificadores e arenas das provas supremas.

## 2. Divisão de trabalho, etapas e donos de arquivos
Regra: um dono por arquivo em cada etapa; a outra sessão pede a mudança, não edita.

| Etapa | Sessão | Conteúdo | Pode rodar em paralelo com |
|---|---|---|---|
| **E-A** | Desktop (`gameplay`) | fatos de combate com autoria, ledger do encontro, atribuição de buff/debuff (gancho), `soloHealth`, capacidades (seções 3 e 4) | X-A, M-A |
| **X-A** | CLI (`content`) | nova curva de XP, migração V3→V4 com conversão única, multiplicadores, simulação de XP (seções 7 e 8) | E-A, M-A |
| **M-A** | CLI (`content`) | Mastery: config, persistência, `MasteryMath`, `MasteryService`, motor de provas, buffs; testes com fatos sintéticos no formato da seção 3 (seções 4 a 6) | E-A |
| **M-B** | CLI | depois de E-A na `main`: ligar as fontes aos fatos reais, remote de leitura `GetMastery`, ações do Owner Panel, validação MCP da Mastery de Fire | — |
| **M-C** | Desktop | aba Mastery provisória (só leitura) | — |
| Catálogo | dono | provas oficiais (`Config/Mastery.Proofs`) | qualquer etapa |

| Arquivo / área | E-A (Desktop) | X-A + M-A + M-B (CLI) |
|---|---|---|
| `server/GameEvents` (nomes e documentação dos eventos) | **dono** | só escuta |
| `server/CombatService`, `StatusEffects`, `Skills/*`, `AbilityService`, `BossAbilityService`, `BossAI` | **dono** | — |
| `server/ArenaService`, `server/EncounterScaling` | **dono** | — |
| `server/Progression/StatFormulas` (fórmula de atribuição) | **dono** | — |
| `Config/GameConfig` | **dono** (se precisar de config de combate) | não toca na fase (a chave da Mastery fica em `Config/Mastery`) |
| `server/Combat/*` (novo: `EncounterLedger`, `CombatFacts`) | **dono** | só leitura pela API |
| `tests/harness/Fake.luau` | **dono** | pede mudança |
| `tests/specs/CombatEvents.spec` (novo), `Combat.spec`, `Arena.spec`, `Boss.spec`, `Fireball.spec` | **dono** | — |
| `server/Data/ProfileSchema`, `PlayerDataService`, `tests/specs/PlayerData.spec` | — | **dono** |
| `Config/Progression`, `Progression/LevelMath`, `Progression/StepCurve` (novo), `ProgressionService`, `tests/specs/Progression.spec` | — | **dono** |
| `server/RewardConfig` (só `Xp`) | — | **dono** |
| `Config/Mastery`, `Config/DerivedElements` (novos), campo `derivedElement` em `Config/Abilities` (documentação e validação) | — | **dono** |
| `server/MasteryService`, `server/Mastery/*` (novos), `tests/specs/Mastery.spec` (novo), `Config.spec` | — | **dono** |
| `server/Quests/*` (tipos de objetivo e escopo das provas), `Quests.spec` | — | **dono** |
| `Main.server`, `default.project.json`, `Remotes.spec`, `server/Admin/MasteryActions` (novo), `Admin.spec` | não toca na fase | **dono** (M-B) |
| `tools/sim/*`, `Simulation.spec` | — | **dono** |
| `client/UI/*` | **dono** (M-C) | — |
| `RewardService` (elegibilidade de drops) | não muda nesta fase | não muda nesta fase |
| docs de estado (`DEV_STATUS`, `WORK_IN_PROGRESS`, `PROJECT_HANDOFF`) | registra a própria linha | quem integra |

Compatibilidade entre E-A e M-A: `DamageDealt` mantém `amount` e `ability`. Os campos novos são opcionais para quem
escuta. `MasteryService` só se registra em eventos que existem em `GameEvents.Names`; os demais tornam a fonte ou a prova
indisponível (seção 6.4). Por isso M-A funciona antes de E-A, e M-B só liga o que E-A entregou.

## 3. Fatos de combate (E-A, Desktop)
### 3.1 Princípios
- Só o servidor produz fatos, no ponto em que o efeito já aconteceu e foi medido. Nada vem do cliente. A posição do
  personagem nunca prova nada sozinha.
- Mede-se o **impacto efetivo**:
  - dano sem overkill;
  - cura sem overheal;
  - absorção só do dano que de fato chegaria;
  - buff e debuff pelo dano adicional que causaram;
  - esquiva e interrupção só quando o ataque existia e foi evitado ou cancelado.
- Um efeito gera **um** fato. Um acerto que mata é um único `DamageDealt` com `killing = true`; cada tique de DoT é um
  fato; uma área gera um fato por alvo.
- Quem consome (Mastery, missões, ledger) nunca soma o mesmo fato em duas fontes (seção 4.3).
- Os listeners não cedem (`yield`) antes de terminar com o payload (regra atual do `GameEvents`).

### 3.2 Campos comuns (`CombatContext`, PROPOSTA)
Todo fato de combate tem:
- `factId`: inteiro crescente por servidor; serve para log e deduplicação.
- `encounterKey`: `"<run>:<encounter.id>"`, em que `run` é o `JobId` ou um GUID gerado no início do servidor (no Studio o
  `JobId` é vazio). É único fora deste servidor.
- `category`: `"Standard"`, … (do boss); `encounterKind`: tipo do encontro (sempre). `kind` também traz o tipo do encontro,
  exceto em `StatusApplied`, onde é o tipo do status (`"DoT"`). **Consumidores leem `encounterKind`/`category` para o encontro
  e `statusId`/`delivery` para o status; nunca `kind`** (resolvido na integração E-A, 2026-11-19).
- `abilityId`: `nil` para o M1, `"Dash"` para o Dash; `ability`: definição.
- `element`: elemento principal da skill; `derived`: elemento derivado ou `nil`.
- `target`: `"Boss"` | `Player`; `beneficiary`: `Player` em cura, absorção e buff.
- `soloHealth`: vida que o boss teria contra o autor sozinho (seção 4.4).
- `at`: `os.clock()` do servidor.

O jogador do `GameEvents.fire(name, player, payload)` é sempre o **autor**.

### 3.3 Eventos
| Evento | Quando | Payload, além do contexto | E-A |
|---|---|---|---|
| `DamageDealt` (existe; estendido) | vida realmente removida do boss | `amount` (sem overkill), `ability` (compatível), `delivery` = `"Hit"`/`"Area"`/`"Status"`, `statusId`, `critical`, `killing`, `normalized` = `amount / soloHealth`, `attributed = { { userId, kind = "buff"/"debuff", amount } }` | **implementar** (`attributed` vazio em produção) |
| `PlayerDamaged` | dano recebido do boss, depois da redução | `amount`, `bossAbilityId`, `prevented` (só informativo) | **implementar** |
| `StatusApplied` | efeito aplicado a um alvo vivo, não imune | `statusId`, `kind` (`"DoT"`, …), `duration` | **implementar** (Burn) |
| `Dodged` | ataque de área do boss evitado (regra abaixo) | `bossAbilityId`, `windup`, `viaAbilityId` (`"Dash"` ou a skill de movimento usada), `element`/`derived` dessa skill (`nil` para o Dash); o `factId` identifica a esquiva | **implementar** |
| `EncounterEnded` | fim do encontro, uma vez por participante | `result` = `"Victory"`/`"Wipe"`/`"Ended"`, `duration`, resumo do ledger do jogador (seção 3.4) | **implementar** |
| `HealDone` | cura efetiva em um jogador | `beneficiary`, `amount` = `min(cura, vida faltante, poço curável)`, `normalized` = `amount / MaxHealth do beneficiário` | só contrato (não há cura) |
| `DamageAbsorbed` | escudo absorve dano que chegaria | `beneficiary`, `amount`, `normalized` | só contrato |
| `Interrupted` | um cast do boss é cancelado antes de resolver | `bossAbilityId` | só contrato |
| `BuffApplied` / `DebuffApplied` | só informativo; o impacto vem de `attributed` | `statusId`, `beneficiary`/alvo | só contrato |

Regras:
- **Esquiva válida** (`Dodged`), tudo checado no servidor:
  - o jogador estava dentro da área quando o telegraph começou;
  - usou o Dash ou uma skill de movimento, registrados pelo servidor, durante o windup;
  - a área resolveu sem acertá-lo;
  - conta no máximo uma vez por cast e por jogador.

  Teleportar não ganha mais do que o cooldown do Dash permite. Sem ataque real do boss não há `Dodged`, então
  movimentação sem ameaça nunca gera fato. O crédito para Wind é regra da Mastery (4.3, A2).
- **Poço curável:**
  - cura só conta até o dano hostil que o beneficiário recebeu **neste encontro** e que ainda não foi curado;
  - regeneração do atributo HealthRegen não é cura de skill;
  - assim, autocura fabricada não gera nada.
- **Atribuição de buff e debuff** (fórmula em `StatFormulas`):
  - o dano atribuível a modificadores temporários com autor é `removido × (1 − 1/M)`, em que `M` é o produto dos
    multiplicadores esperados deles (crítico entra pela expectativa, não pelo sorteio);
  - a divisão entre autores é proporcional a `ln(mᵢ)`;
  - nunca passa do dano removido;
  - o próprio autor não gera crédito de suporte para si.

  Não existem buffs hoje: E-A entrega o gancho e o testa com um modificador sintético **só no harness**.
- Os campos de payload só crescem; nada existente muda de significado.

### 3.4 Ledger do encontro (`server/Combat/EncounterLedger`, Desktop)
- Por encontro e por jogador, só em memória, em unidades **normalizadas** (fração de `soloHealth` ou da vida do
  beneficiário):
  - dano causado, total e por elemento;
  - dano recebido e mortes;
  - golpe final;
  - cura efetiva, separando a si mesmo e os outros;
  - absorção;
  - dano atribuído por buff e por debuff;
  - esquivas;
  - interrupções;
  - suporte recebido, por autor;
  - foto no início: poder e nível do jogador, poder total e categoria do encontro.
- Entregue a `EncounterEnded` e consultável por `EncounterLedger.get(encounterKey, userId)`.
- **Não muda a elegibilidade de drops.** `RewardService` e o `share` de 5% continuam como hoje.

### 3.5 Contribuição de suporte (hipótese futura; nada decidido)
O ledger guarda o **impacto real**, não a aplicação. Um buff de 1% num aliado que causa 50% do dano rende cerca de 0,5% de
contribuição atribuída, não 50%. A fórmula futura poderá usar a soma dos impactos normalizados e a foto de poder e nível
(proporcionalidade). A fórmula de elegibilidade fica para uma fase autorizada.

### 3.6 Capacidades
`CombatFacts.Capabilities` (Desktop) lista os fatos implementados, por exemplo
`{ Damage = true, Burn = true, Dodge = true, Heal = false, … }`. Fonte ou prova que dependa de capacidade ausente fica
**indisponível** (seção 6.4).

## 4. Mastery: progressão (M-A, CLI)
### 4.1 Níveis e curva (PROPOSTA; valores PROVISÓRIOS)
- Seis Masteries independentes, níveis 0–100. Elementos derivados creditam o principal, via `Config/DerivedElements`:
  - Lightning e BlueFire → Fire;
  - Ice e Healing → Water;
  - Lava → Earth.
- `Config/Mastery.Curve.Anchors` guarda a XP acumulada em horas × `RefRate`. `RefRate` = 1000 MXP por hora de uso
  frequente; é uma unidade de calibração.

| Nível | 5 | 10 | 20 | 30 | 40 | 50 | 60 | 70 | 80 | 90 | 100 |
|---|---|---|---|---|---|---|---|---|---|---|---|
| Horas (§22) | 0,5 | 2 | 5 | 12 | 25 | 45 | 75 | 110 | 160 | 230 | 320 |
| MXP acumulada | 500 | 2.000 | 5.000 | 12.000 | 25.000 | 45.000 | 75.000 | 110.000 | 160.000 | 230.000 | 320.000 |
| MXP por nível no trecho | 100 | 300 | 300 | 700 | 1.300 | 2.000 | 3.000 | 3.500 | 5.000 | 7.000 | 9.000 |

- Forma **Step**: XP por nível constante dentro de cada trecho entre âncoras, inteira, com o resto no último nível do
  trecho.
- Validação de config: âncoras crescentes, XP por nível não decrescente, `need(100) = 0`.

### 4.2 Provas e reserva: regra exata (PROPOSTA sobre a REGRA da §22)
- **Estado por elemento:**
  - `level`;
  - `xp`, a XP acima de `cum(level)`, incluindo a reserva;
  - `gate`, o maior marco cuja prova foi concluída (0, 5, …, 100).
- `need(L)` é a MXP de L para L+1; `cum(L) = Σ need(0..L-1)`.
- **Gate bloqueante:** `B = gate + 5`, ou nenhum se `gate = 100`. Nível máximo atual: `maxLevel = min(100, B − 1)`.
- **Prova aberta:** a do marco `B`, aberta quando `level ≥ B − 5`. Há só uma prova aberta por elemento.
  - Ela pode ser concluída antes de a XP chegar a `B − 1`.
  - Para **alcançar** o nível `B` são exigidas a XP e a prova (REGRA).
- **Ganho de XP**, `grant(amount)` com `amount` inteiro ≥ 1:
  1. `xp += amount`;
  2. enquanto `level < maxLevel` e `xp ≥ need(level)`: `xp −= need(level)`, `level += 1`;
  3. se `level = 100`: `xp = 0`;
  4. senão, teto: `xp ≤ cum(min(B + 5, 100)) − cum(level)`. O que passar é **descartado** e devolvido como `discarded`
     (log debug; a UI mostra "reserva cheia").
- **Reserva** = `xp − need(B − 1)` quando `level = B − 1`.
  - O limite dela é a XP para ir de `B` a `B + 5` (o próximo marco), conforme a REGRA.
  - No marco 100 a reserva é 0: a barra cheia em 99 é o máximo.
- **Conclusão da prova `B`**:
  1. `gate = B`;
  2. o laço do passo 2 roda de novo com o novo `maxLevel = min(100, B + 4)`.

  Por construção a reserva leva no máximo até `B + 4` com a barra cheia, de novo bloqueada em `B + 5`, sem excedente
  novo. Na prova 100, o nível vai a 100 e `xp = 0`.
- **Vários eventos:**
  - cada fato é processado inteiro (progresso de prova, depois XP) antes do próximo;
  - nenhum passo cede, então é atômico no servidor;
  - um fato que conclui a prova e dá XP aplica a XP já com o novo teto, sem perda.
- **Reconexão:**
  - `level`, `xp`, `gate`, `trial` e `counters` são salvos juntos;
  - conclusão de prova e mudança de marco pedem save importante (`requestSave`), na **mesma** `update` que aplica a
    reserva;
  - ganhos comuns vão no autosave, como as missões; o que vier depois do último save pode se perder numa queda do
    servidor (risco aceito hoje para missões);
  - na leitura, `normalize` aplica os mesmos tetos, então recarregar dá o mesmo estado.
- **Mudança futura de curva:** o nível é mantido e `xp` é cortado ao teto novo, como no nível do personagem.

### 4.3 Fontes de MXP (`Config/Mastery.Sources`, PROPOSTA; constantes K calibradas pela simulação)
- Cada regra tem: `element`, `fact` (evento), filtro (`delivery`, `statusId`, `killing`, …), `xp` (K por unidade
  normalizada ou por contagem) e `capPerEncounter` opcional.
- **Um fato casa com no máximo uma regra de cada elemento:** vence a mais específica (Burn > Area > dano genérico). Golpe
  final é um bônus à parte, por contagem.
- O elemento vem de `element`/`derived` do fato, com reserva `ability.element`. Sem elemento (M1, Energy Blast, skills de
  teste), não há MXP.
- Cast sem efeito não gera fato, logo não gera MXP. `SkillUsed` nunca é fonte.
- **Esquiva e Wind (A2, REGRA):** o Dash universal sozinho não dá MXP de Wind. Uma esquiva credita Wind uma única vez
  quando:
  - `Dodged.element` (ou o principal do `derived`) é Wind, porque a esquiva veio de uma skill de Wind; ou
  - o mesmo autor causa um `DamageDealt` efetivo de Wind até `Config/Mastery.WindDodgeWindow` segundos depois
    (inicialmente 3).

  Esse primeiro acerto consome a esquiva: um acerto credita no máximo uma esquiva, e uma esquiva nunca credita duas vezes.
  Esquivas pendentes são só memória, expiram na janela e somem no fim do encontro.

| Elemento | Fontes com fato existente após E-A | Fontes que esperam mecânica (indisponíveis) |
|---|---|---|
| Todos | dano efetivo da skill do elemento (`DamageDealt`, normalizado) | — |
| Fire | Burn (`Status`/`Burn`), explosão (`Area`), golpe final | combos ofensivos (bônus futuro) |
| Water | — | cura efetiva/autocura (`HealDone`), congelamento, recuperação crítica, sobrevivência |
| Wind | esquiva (`Dodged`) com a regra A2 abaixo; dano de Wind | mobilidade, reposicionamento, ataque em movimento |
| Earth | — | absorção (`DamageAbsorbed`), barreiras, proteção, interrupção, controle de posição |
| Light | — | dano atribuído por buff, precisão, suporte, janelas de vulnerabilidade |
| Darkness | — | dano atribuído por debuff, redução de defesa/dano, controle |

### 4.4 Normalização (PROPOSTA)
- `normalized = amount / soloHealth`, em que `soloHealth` é a vida que o boss teria contra o autor sozinho. A função vai
  em `EncounterScaling` (Desktop).
- Efeito:
  - matar um boss sozinho vale cerca de 1,0, em qualquer poder;
  - num grupo equilibrado, cada um faz cerca de 1,0 do seu `soloHealth`;
  - o grupo não divide a MXP, e um jogador forte não infla a XP dos fracos.
- Cura e absorção usam a vida máxima do beneficiário.
- **Multiplicador de categoria na MXP (A4; valores da Proposta A, aprovados em 2026-11-19 depois da simulação F2):**
  `Config/Mastery.CategoryMult = { Standard = 1, Enhanced = 2, Ascended = 3.5, Guardian = 5 }`. Aplica-se à MXP de contribuição efetiva em encontro e é independente
  do `RewardConfig.Xp.CategoryMult` do personagem. Categoria desconhecida conta como 1. A simulação compara, mas nunca
  altera esses valores sozinha (seção 8).

### 4.5 Buffs (REGRA; valores PROVISÓRIOS)
- `marcos = floor(level / 5)`. Uma fonte `"Mastery"` em `PlayerStatsService.setSource`, com os seis elementos somados.
  É recalculada só quando um nível de marco muda, nunca é salva e não duplica.

| Elemento | Modificador por marco | No 100 |
|---|---|---|
| Fire | `Damage` flat 0,02 | +40% |
| Water | `MaxHealth` percent 0,05 | +100% |
| Wind | `Speed` flat 0,25 | +5 |
| Earth | `CritChance` flat 0,005 | +10 p.p. |
| Light | `HealthRegen` flat 0,0002 | +0,4 p.p./s |
| Darkness | `CritDamage` flat 0,03 | +60 p.p. |

- Damage Reduction fica fora.
- Os limites atuais de `Config/PlayerStats` comportam o nível 100: Speed 21 ≤ 32 e HealthRegen 0,0041 ≤ 0,05.

## 5. Persistência (X-A + M-A, CLI): perfil V4
- `VERSION` 3 → 4. Migração `[3]`: só a conversão de XP do personagem (seção 7.3). A Mastery usa a seção já reservada;
  campos novos não pedem versão, mas entram no mesmo V4.
- Um servidor antigo recusa um documento V4 (`NewerVersion`, regra atual) e não carrega nem salva o perfil. Assim, ele
  nunca sobrescreve um V4. A publicação exige trocar todos os servidores; isso entra em `docs/PERSISTENCE.md` na
  implementação.
- **Condições do dono para o V4:**
  - migração segura;
  - nível e porcentagem preservados (arredondamento para baixo);
  - conversão única;
  - todos os dados da Fase 1 intactos (`abilities`, `resources`, rolagens, pendências, `rerollRev`);
  - constantes da curva antiga preservadas na migração;
  - migrações sequenciais V1→V4 testadas;
  - idempotência: ler e salvar um V4 de novo não reconverte.
- Formato:
```
mastery = {
  activatedAt = <unix s>,              -- primeira carga com a trilha oficial ligada; início da retroatividade
  elements = {
    [Element] = {                      -- ausente = nível 0
      level = 0..100,                  -- inteiro
      xp = inteiro >= 0,               -- acima de cum(level), com a reserva (4.2)
      gate = 0, 5, ..., 100,           -- maior marco com prova concluída
      trial = { id, progress, openedAt }?, -- só objetivos situacionais da prova aberta
      counters = { progress, found },  -- estado QuestLogic dos objetivos cumulativos ("<proofId>/<objId>"), desde activatedAt
    },
  },
  test = { activatedAt, elements },    -- trilha de teste (DevMode, 6.5); mesmo formato, nunca lida sem DevMode
}
```
- **Leitura defensiva** (`normalize`, com `repairs`):
  - `level` inteiro limitado a 0–100;
  - `gate` múltiplo de 5 dentro de `[floor(level/5)×5, floor(level/5)×5 + 5]`. Abaixo disso, é **elevado**, porque o
    nível prova as provas anteriores; acima, é rebaixado, porque é impossível;
  - `xp` cortado ao teto de 4.2;
  - `trial` cujo `id` não é a prova aberta é descartado (só progresso situacional; os contadores ficam);
  - contadores não finitos ou negativos são removidos; chaves desconhecidas são mantidas (conteúdo futuro).
- Elemento desconhecido é mantido e ignorado. Elemento sem dados = nível 0. Atributos derivados nunca são salvos.
- Só `MasteryService` muda a seção, pela API do `PlayerDataService`.

## 6. Provas de domínio (M-A, CLI; catálogo do dono)
### 6.1 Formato (`Config/Mastery.Proofs[Element][marco]`)
```
{ id, name, description, stage (derivado do marco), objectives = { ... }, requires = { content tags }?,
  solo = true|false, supreme = true|nil, test = true|nil }
```
- Os 20 marcos por elemento são 5, 10, …, 100. Estágios: 1–20 Apprentice, 21–40 Adept, 41–60 Expert, 61–80 Master,
  81–100 Grandmaster.
- O marco 100 é a prova suprema (`supreme = true`):
  - Fire: Trial of Destruction;
  - Water: Trial of Preservation;
  - Wind: Trial of Freedom;
  - Earth: Trial of Fortitude;
  - Light: Trial of Radiance;
  - Darkness: Trial of Corruption.

  Todas pedem a tag de conteúdo `SupremeTrial`.
- **Provas de teste (A3, REGRA):** catálogo à parte, `Config/Mastery.TestProofs`, usado só em DevMode. Isolamento total
  (seção 6.5).

### 6.2 Objetivos
- Reusam os comportamentos de `Quests/ObjectiveTypes` (Counter/Unique/Sequence/Live), com um campo novo, `scope`:
  - `cumulative`: lê `counters` desde a ativação (retroatividade parcial, REGRA);
  - `open`: só conta com a prova aberta;
  - `encounter`: precisa acontecer dentro de um encontro; zera em `EncounterEnded`.
- Tipos novos (CLI) sobre os fatos da seção 3. Exemplos de formato, não catálogo:
  - dano normalizado por elemento ou entrega;
  - golpes finais;
  - vitória por categoria com condições (sem morrer, duração, dano recebido);
  - esquivas;
  - combo (Sequence de skills dentro de N s);
  - e, quando existirem, cura, absorção, atribuição e interrupções.
- Progresso automático, sem aceitar nem resgatar. A conclusão chama `MasteryService.completeProof`, que aplica 4.2.

### 6.3 Requisitos e ciclos
- `requires` pode usar as chaves de `Quests/Requirements` (nível, posse de skill…), mais a chave `mastery`.
- O validador de config (`Config.spec`) recusa ciclos entre provas de Mastery e aquisição de skills, por exemplo:
  - prova Fire 40 exige a skill S;
  - S exige Fire ≥ 40.

  Uma prova do marco G de E só pode exigir uma skill cujos requisitos de Mastery em E sejam < G. Ciclos entre elementos
  são checados no grafo.
- **Mastery como requisito de skill (REGRA, 2026-11-19):** é seletivo e nunca derivado da raridade. O formato é
  `Abilities[id].requirements.mastery = { [elemento] = nível }`. Intervalos de referência (exemplos, não regras):
  - starters e convencionais: nenhum;
  - elementais especializadas: 10–30;
  - secretas: 30–60;
  - avançadas: 60–90;
  - supremas: possivelmente 100.

  A exigência no desbloqueio entra com a primeira skill que a usar.
- Viável em solo sempre que possível: `solo = false` exige motivo no config.

### 6.4 Disponibilidade, sem conclusão falsa
- Uma prova fica **indisponível** quando:
  - falta no catálogo ("Prova ainda não definida");
  - usa evento fora de `GameEvents.Names` ou capacidade ausente;
  - ou exige tag de conteúdo desligada em `Config/Mastery.Content`: `Guardians`, `Relics`, `Enhanced`, `Ascended`,
    `Simultaneous`, `Modifiers` e `SupremeTrial`, todas `false` hoje.
- Uma prova indisponível nunca é concluída. O elemento fica bloqueado naquele marco, acumulando a reserva, e a UI mostra o
  motivo.
- Consequência: sem catálogo, toda Mastery para no nível 4 com a reserva cheia. Isso é esperado e honesto.

### 6.5 Chave, trilhas e ativação
- `Config/Mastery.Enabled` (oficial; `false` por enquanto) e `Config/Mastery.DevTrack` (`true`). Ficam em
  `Config/Mastery` para não tocar no `GameConfig`.
- **Duas trilhas isoladas (A3):**
  - **Com DevMode**, a Mastery usa só a trilha de teste:
    - estado em `mastery.test` (mesmo formato de `mastery`, com `activatedAt` e `elements` próprios);
    - provas de `TestProofs`;
    - buffs pela fonte `"MasteryTest"`.

    A trilha oficial não recebe nada.
  - **Sem DevMode**, só a trilha oficial (`mastery.activatedAt` / `mastery.elements`, provas oficiais, fonte
    `"Mastery"`), e só se `Enabled`.

    A trilha de teste fica salva, invisível, sem efeito e sem buff. Desligar o DevMode nunca dá benefício de produção
    vindo dela.
- Com a trilha desligada:
  - não há MXP, contadores nem `activatedAt` nela;
  - a fonte de buff dela é zerada;
  - os dados salvos ficam intactos.
- Habilidades oficiais novas não são criadas para validar a Mastery. O harness usa catálogos e fatos sintéticos para os
  seis elementos; o Studio usa a Fireball e os fatos reais.

## 7. Nova curva de XP do personagem (X-A, CLI)
### 7.1 Regras (REGRA, §22)
- Máximo 100: Early 1–29, Mid 30–59, End 60–100.
- Sem perda de XP ao morrer, sem limite diário e sem gate de missão.
- O nível não dá atributos.
- Slots ativos e passivos continuam presos ao nível. Como o nível é preservado, os desbloqueios ficam como estão.

### 7.2 Formato e fórmula (PROPOSTA)
- `Config/Progression.Xp.Anchors = { [1] = 0, [10] = A10, [20] = A20, …, [100] = A100 }`, com XP acumulada e forma
  **Step** (como 4.1), validada não decrescente.
- `Aₙ = Σ (horas do trecho × RefXpRate × m(estágio))`, em que `m` é a eficiência relativa esperada do conteúdo de cada
  estágio (Enhanced no Mid, Ascended no End). `RefXpRate` é a XP/h do laço Early de referência (Standard solo). Os dois
  saem da simulação (seção 8).
- Ilustração só para mostrar a forma, não proposta de valores: `RefXpRate` = 1200, `m` = 1 / 2 / 4.

| Nível | 10 | 20 | 30 | 40 | 50 | 60 | 70 | 80 | 90 | 100 |
|---|---|---|---|---|---|---|---|---|---|---|
| Horas (§22) | 1 | 3 | 6 | 21 | 46 | 86 | 111 | 146 | 196 | 266 |
| XP acumulada (ilustr.) | 1.200 | 3.600 | 7.200 | 43.200 | 103.200 | 199.200 | 319.200 | 487.200 | 727.200 | 1.063.200 |
| XP por nível (ilustr.) | 133 | 240 | 360 | 3.600 | 6.000 | 9.600 | 12.000 | 16.800 | 24.000 | 33.600 |

- Com **só Standard** (o conteúdo de hoje), essa mesma curva daria cerca de 166 h até o 60 e 886 h até o 100.
- **Suavização aprovada (2026-11-19):** uma âncora pode ter `slope`, e então o trecho que termina nela vira uma rampa
  linear com o mesmo total. 50–60 e 60–70 usam −51 por nível (5.230 → 4.260), no lugar do degrau de −10% no 60. As âncoras e
  os tempos acumulados não mudam. Comparação e avaliação de persistência em `PHASE2_APPROVED_TUNING_2026-11-19.md`:
  nenhuma migração é necessária, porque nenhum perfil salvo está entre 50 e 69. A fórmula congelada de 7.3 não muda.
- **A1 (REGRA):** a curva é calibrada pelo conteúdo planejado:
  - Early: Standard predominante;
  - Mid: Standard e Enhanced;
  - End: Enhanced, Ascended e Guardiões.

  Até esse conteúdo existir, Mid e End ficam mais lentos que a meta; isso é esperado e documentado.
- Multiplicadores (REGRA, PROVISÓRIOS) em `RewardConfig.Xp.CategoryMult = { Standard = 1, Enhanced = 3, Ascended = 7,
  Guardian = 10 }`.
  - Só Standard existe; as outras categorias ficam inertes até existirem.
  - Diárias e contratos têm recompensa própria (fase futura).
  - Modificadores: o campo `xpMultiplier` do boss já existe; o valor ainda está para definir.

### 7.3 Conversão única (V3 → V4)
- A migração `[3]` guarda a curva antiga como **constantes congeladas**, `old(L) = max(1, floor(100 + 20 × (L − 1)))`,
  sem ler `Config`.
- Para `level < 100`: `xp' = clamp(floor(xp × new(L) / old(L)), 0, new(L) − 1)`. O nível é igual e a porcentagem é
  preservada, com arredondamento para baixo.
- Nível 100 → `xp = 0`.
- Roda uma vez só: o documento passa a `version = 4` na mesma gravação; perfil novo nasce V4; servidor antigo não lê V4.
- Testes em `PlayerData.spec`:
  - porcentagem preservada em vários níveis;
  - nível e loadout intactos;
  - uma segunda leitura não reconverte;
  - V4 recusado por `VERSION` 3;
  - XP corrompida tratada pela leitura defensiva atual;
  - migração sequencial V1→V4;
  - todos os campos da Fase 1 iguais depois da migração.

## 8. Plano de simulação (CLI, `tools/sim`; hipóteses até haver telemetria)
- **XP do personagem:**

  `XP/h = 3600 × p × X / (p × T_vitória + (1 − p) × T_derrota + T_fixo)`

  - `p`: taxa de vitória;
  - `X`: XP da vitória, `50 × CategoryMult × xpMultiplier`;
  - `T`: duração da luta pela dificuldade;
  - `T_fixo`: fila, portão, deslocamento e respawn.

  Grade:
  - categoria;
  - poder do jogador em relação ao boss (`EncounterScaling` real);
  - perfil casual × dedicado;
  - mistura de conteúdo por estágio.

  Saídas:
  - horas até cada âncora, contra a meta;
  - sensibilidade a `p` e `T`;
  - `m(estágio)` necessário para manter a meta.
- **Mastery:**
  - cenários de build puro, dois elementos e misto;
  - fração do dano por elemento;
  - fontes por encontro;
  - MXP/h por elemento, contra `RefRate`;
  - calibra as constantes K de 4.3;
  - verifica as metas da §22 por elemento e o tamanho da reserva em horas.
- **Comparação por categoria (A4):** XP e MXP por hora de Standard, Enhanced, Ascended e Guardian considerando:
  - duração da luta;
  - contribuição individual;
  - dificuldade;
  - taxa de vitória.

  Verificar se derrotar inimigos muito fracos (poder do jogador ≫ boss) fica desproporcionalmente eficiente. A
  normalização por `soloHealth` e a escala do boss pelo poder do jogador são as defesas atuais; a simulação mede quanto
  sobra.
- **Perfis de jogador:** casual, eficiente e altamente otimizado (tempo fixo, taxa de vitória, poder e fração de uso do
  elemento).
- Nada é ajustado sozinho a partir dos resultados: valores mudam só com decisão do dono.
- Usa os módulos reais (curva, `MasteryMath`, `EncounterScaling`) via `Model.withConfig`. `Simulation.spec` confere a
  correspondência.
- Os resultados são **hipótese**: nenhuma meta de duração vira resultado confirmado sem conteúdo e dados reais.
- **Telemetria futura** (fase autorizada): `Log.info` de duração, resultado, categoria e poder no fim do encontro.

## 9. O que pode ser testado legitimamente
| Verificação | Harness | Studio (MCP, universo de teste) |
|---|---|---|
| Fatos de dano, golpe final, Burn, explosão, dano recebido, fim do encontro | sim | sim, com Fireball e boss Standard |
| Esquiva (Dash fora da área no windup) | sim | sim, após E-A |
| Atribuição de buff/debuff, cura, absorção, interrupção | só com fatos/modificadores sintéticos | não (sem mecânica) |
| Curva nova, conversão V3→V4, multiplicadores de categoria | sim | nível e porcentagem do perfil de teste após a conversão |
| Mastery de Fire: MXP, reserva, prova, buff, reconexão | sim | sim, com provas definidas (A3) |
| Mastery dos outros cinco elementos | sim (skills sintéticas) | não (sem skill oficial do elemento) |
| Provas com Guardiões, relíquias, Enhanced/Ascended, simultâneos, modificadores, supremas | só como **indisponível** | só como indisponível |

## 10. Testes exigidos
- **E-A (`CombatEvents.spec`):**
  - sem overkill;
  - um fato por efeito (`killing` no mesmo fato);
  - DoT por tique;
  - área por alvo;
  - `encounterKey` único;
  - `soloHealth` e `normalized`;
  - esquiva válida e as inválidas: fora da área, sem Dash, atingido, repetida;
  - `PlayerDamaged` depois da redução;
  - `EncounterEnded` uma vez por participante, com ledger;
  - atribuição sintética: soma ≤ removido, divisão por `ln`, sem autocrédito;
  - fatos só do servidor;
  - listeners das missões continuam funcionando;
  - elegibilidade de drops inalterada.
- **X-A:**
  - curva válida e não decrescente;
  - conversão única;
  - slots inalterados;
  - multiplicadores;
  - `Simulation.spec`.
- **M-A (`Mastery.spec`):**
  - 4.2 inteiro: ganho, vários níveis, bloqueio, reserva, teto, descarte, prova antecipada, aplicação da reserva, marco
    100, nível 100;
  - eventos em sequência;
  - reconexão;
  - normalize;
  - derivados → principal;
  - sem elemento = 0;
  - uma regra por fato;
  - provas indisponíveis nunca concluídas;
  - escopos cumulativo, aberto e encontro;
  - ciclos recusados;
  - buffs via `setSource` sem duplicar;
  - chave desligada;
  - esquiva e Wind (A2): Dash sozinho = 0, skill de Wind, acerto de Wind em ≤ 3 s, consumo único, expiração;
  - multiplicador de categoria;
  - trilha de teste isolada: DevMode usa só `mastery.test`, sem DevMode ela fica invisível e sem buff, a oficial nunca
    recebe nada dela.
- **M-B:** remote `GetMastery` (argumentos hostis, rate limit, só leitura), ações do painel com confirmação, validação MCP.

## 11. Decisões do dono (2026-11-19)
- **A1:** curva de XP calibrada pelo conteúdo planejado: Standard no Early, Standard + Enhanced no Mid, Enhanced +
  Ascended + Guardiões no End (seção 7.2).
- **A2:** o Dash sozinho não dá MXP de Wind. Uma esquiva credita Wind se veio de skill de Wind ou se foi seguida de acerto
  efetivo de Wind em até 3 s (configurável). Sem contagem dupla e sem progresso sem ameaça real (seção 4.3).
- **A3:** provas temporárias só em DevMode, com isolamento total da trilha oficial (seção 6.5). Harness com catálogos
  sintéticos para os seis elementos; Studio com Fireball e fatos reais. Sem skill oficial nova.
- **A4:** MXP por categoria, independente da XP do personagem e configurável; a simulação não altera os valores (seção
  4.4). Valores iniciais: Standard 1, Enhanced 1,5, Ascended 2,5, Guardian 3.
  - **F2 (2026-11-19):** Proposta A: 1 / 2 / 3,5 / 5. Mastery 100 em cerca de 271 h no End (efficient), aceito; a curva
    da Mastery não foi aumentada para voltar às 320 h.
- **F3 (2026-11-19):** escolhida a F3-a, ainda não implementada: a vida teórica do boss sem o teto de escala serve de
  referência para reduzir a XP e a MXP de quem está muito acima do poder esperado.
  - Ela depende da revisão da avaliação de poder no `EncounterScaling` (Desktop). Requisitos dessa revisão em
    `PHASE2_APPROVED_TUNING_2026-11-19.md` seção 3.
  - Nunca usar o nível isolado, não punir quem joga bem nem o iniciante que contribui, e nunca mexer nas chances de drop.
- **Curva de XP (2026-11-19):** suavização 50–70 aprovada (seção 7.2).
- **V4:** aprovado com as condições da seção 5.
- **Contribuição:** impacto efetivo, autoria e contexto do encontro. A regra de 5% do dano não muda.
- **A5 (futuro):** fórmula de elegibilidade por contribuição híbrida, fora desta fase.

## 12. Histórico
| Data | Mudança | Quem |
|---|---|---|
| 2026-11-19 | Rascunho | CLI |
| 2026-11-19 | Congelado com A1–A4 e as condições do V4 | dono |
| 2026-11-19 | Esclarecimentos de implementação (X-A, M-A), sem mudar regra: `Progression/StepCurve` comum às duas curvas; `counters` e `trial` guardam estados `QuestLogic`; `DealDamage` ganha `normalized`/`delivery`/`status` e há o tipo `FinalBlow`; `requires` das provas só com tags de conteúdo nesta etapa, e o validador de ciclos entra em M-B junto com a chave `mastery` dos requisitos (antes disso nenhuma skill pode exigir Mastery, logo não há ciclo possível); `MasteryService` só é ligado no `Main.server` em M-B | CLI |
| 2026-11-19 | Integração E-A + M-B: `kind` × `encounterKind` resolvido no consumidor (seção 3); `requires` aceita tags de conteúdo **e** capacidades de `CombatFacts.Capabilities` (motivo `Capability:<nome>`); condições do jogador vão em `requirements` (chaves de `Quests/Requirements` + `mastery`) e são checadas na conclusão; validador de ciclos em `MasteryProofs.cycles` (lê `Abilities[id].requirements.mastery`; a exigência no desbloqueio da skill fica para quando a primeira skill a usar); memória de encontro zerada em `EncounterEnded`; remote `GetMastery` e ações `AddMasteryXp<E>`/`CompleteMasteryProof<E>`/`ResetMastery`; contrato de leitura em `PROMPT_DESKTOP_MASTERY_UI.md` | CLI |
| 2026-11-19 | Decisões do dono depois da simulação F2/F3: `CategoryMult` da Mastery = Proposta A; F3-a escolhida e adiada, com requisitos para a revisão do poder; suavização 50–70 da curva por `slope` no `StepCurve`, sem migração (`PHASE2_APPROVED_TUNING_2026-11-19.md`); Mastery como requisito seletivo de skills | dono / CLI |
