# Contrato da Fase 3: economia básica, consumíveis, mercadores, diárias e calendário

- **Estado:** **CONGELADO** em 2026-11-19. Decisões B1–B6 aprovadas pelo dono com ajustes; o teto de ganho por poção
  foi rejeitado.
- **Base:** `main` `faef50e`. Planejamento em `content` `5f59849`.
- **Decisões:** `GAME_DESIGN_V2.md` §24 e §25. Simulação: `SIMULATION_ECONOMY_2026-11-19.md` (`tools/sim/economy`).
- **Marcas:** REGRA (dono), PROVISÓRIO (valor que ainda pode mudar), ABERTO.
- **Mudanças neste contrato:** valores marcados PROVISÓRIO podem mudar sem nova aprovação. Formatos, APIs e regras
  marcadas REGRA exigem decisão do dono e uma linha no histórico (seção 14).

## 1. O que existe hoje (verificado em `faef50e`)

| Peça | Estado |
|---|---|
| Moedas | `currencies.coins`; `PlayerDataService.addCoins` / `spendCoins` / `transact` |
| Fontes de moedas | Bosses (`RewardService.computeCoins`: `10 + vida × 0,05 + raridade dos itens`, igual em todas as categorias) e missões (`QuestRewards`) |
| Gastos | Só reroll (`Config/Substats.Reroll`: 1 cristal + 100 / 200 / 350 / 600 / 1000 / 1500) |
| Recursos empilháveis | `Config/Resources` (só `ReforgeCrystal`), `ResourceService` (fontes `Admin`, `Quest`) |
| Custo atômico | `PlayerDataService.transact(player, cost, section, mutate, important)`: paga e muda uma seção. Não concede |
| Idempotência | `receipts` + `applyReceipt`; `txn` no reroll; `rewardedUserIds` por boss |
| Tempo | `os.time()` isolado. Não há serviço temporal. O harness falsifica `os.time` (época 1.700.000.000 + relógio virtual) e `os.date` (texto fixo) |
| Objetivos | `Quests/ObjectiveTypes` + `QuestLogic` (também usados pela Mastery) |
| Fatos | `GameEvents` + `CombatFacts` (dano com autoria e normalizado, golpe final, esquiva, status, `EncounterEnded`) |
| Perfil | V4. O `normalize` não percorre chaves desconhecidas (são preservadas); seção ausente da lista nasce vazia (precedente: `quests`) |
| Owner Panel | `AdminService.ACTION_MODULES` lista os arquivos `Admin/*Actions` |

## 2. Divisão de trabalho e arquivos (REGRA de organização)

**Princípio:** nenhum arquivo tem dois donos ao mesmo tempo. Os arquivos compartilhados (registro de remotes, perfil,
recompensas) ficam com o CLI durante toda a Fase 3. O CLI entrega antes, na fundação, os pontos de encaixe de que o
Desktop precisa, para o Desktop nunca editar um arquivo do CLI.

### 2.1 CLI (`content`)

| Etapa | Arquivos | Entrega |
|---|---|---|
| **F-CLI** (fundação) | `server/TimeService`, `Config/Calendar`, `tests/harness/*` (`jumpClock`) | Calendário |
| | `Data/ProfileSchema`, `PlayerDataService` (seções `daily` / `boosts` / `shop`, `exchange`), `docs/PERSISTENCE.md` | Persistência |
| | `server/Economy/GainModifiers` + chamadas em `RewardService` (moedas, XP, drop) e `MasteryService` (MXP) | Pontos de bônus (multiplicador 1 até o Desktop registrar fontes) |
| | `RewardConfig.Coins` + `RewardService.computeCoins` | Moedas por categoria (B1) |
| | `Config/Substats.Reroll.Coins` (só os preços; a lógica do reroll não muda) | Reroll (B5) |
| | `Config/Resources` (12 poções; fontes `Shop` e `Daily`) | Itens das poções |
| | `default.project.json`, `Main.server`, `Remotes.spec` | Todos os remotes da Fase 3, inclusive os do Desktop |
| | `server/Economy/BoostService` e `server/Economy/ShopService` | **Esqueletos** com a API da seção 8.5, que respondem `NotAvailable`. Passam ao Desktop na integração da F-CLI |
| **D-A** (diárias) | `Config/Daily`, `server/Daily/*`, `tests/specs/Daily*.spec` | Diárias e ciclo |
| **X-A** (fim da fase) | `AdminService.ACTION_MODULES`, `Admin/DailyActions`, `Admin/EconomyActions` (com as ações pedidas pelo Desktop) | Owner Panel e validação MCP de dados |
| Sempre | `tools/sim/economy*`, `Simulation.spec`, docs de estado | Simulação e docs |

### 2.2 Desktop (`gameplay`), depois da integração da F-CLI na `main`

| Etapa | Arquivos | Entrega |
|---|---|---|
| **B-A** | `server/Economy/BoostService` (preenche o esqueleto), `Config/Consumables`, `tests/specs/Boosts.spec` | Consumíveis; chama `GainModifiers.setSource` e usa a seção `boosts` pela API do `PlayerDataService` |
| **S-A** | `server/Economy/ShopService` (preenche), `Config/Shop`, `tests/specs/Shop.spec` | Mercador permanente e viajante (`TimeService`, seção `shop`, `exchange`) |
| **U-A** | `client/*` (janelas provisórias, cronômetros das poções, aviso do viajante, contagens) | Interfaces provisórias; validação MCP das interfaces |

- O Desktop pode começar **já** o que não depende da fundação: `Config/Consumables`, `Config/Shop` e o cliente, usando os
  formatos da seção 8.
- **Pedidos do Desktop ao CLI** (remote novo, campo novo, ação do painel): por `WORK_IN_PROGRESS.md`. O Desktop nunca
  edita esses arquivos.
- **Prompt do Desktop:** `PROMPT_DESKTOP_PHASE3.md`.

## 3. TimeService (F-CLI; REGRA de calendário)

### 3.1 Princípios
- **Autoridade:** `os.time()` do servidor (UTC). Nunca o relógio do cliente, nem `os.date` ou `DateTime`.
- **Exibição no cliente:** só a partir dos limites (`endsAt`) que o servidor envia, com `workspace:GetServerTimeNow()`.
- **Fuso:** `Config/Calendar.UtcOffsetSeconds = -10800` (Brasília, fixo, sem horário de verão). É a única constante de fuso.
- **Contas:** só aritmética inteira: local = `t + OFFSET`; dia = `floor(local / 86400)`.
- **Testes:** o `TimeService` lê `os.time()`, que o harness controla. `env.jumpClock(seconds)` desloca o relógio sem
  executar quadros. Nada de teste vai para `src/`.

### 3.2 API

| Função | Retorno |
|---|---|
| `now()` | segundos Unix |
| `dayId(t?)` / `dayStart(dayId)` | dia de Brasília desde 1970-01-01 / Unix do 00h desse dia |
| `weekday(t?)` | 1 = segunda … 7 = domingo |
| `weekId(t?)` / `weekStart(weekId)` | `floor((dayId + 3) / 7)`, semana começando segunda 00h |
| `slotId(seconds, t?)` | `floor(local / seconds)` |
| `period(kind, t?)` | `{ kind, id, startsAt, endsAt }`; `kind` = `Day`, `Week` ou `MerchantSlot` |
| `merchantWindow(t?)` | `{ slotId, active, opensAt, closesAt }`; aberto em `[início do slot, + Calendar.MerchantOpenSeconds)` |
| `isAwakeningDay(t?)` | domingo ou dia em `Calendar.AwakeningDays` (exceções). Só preparado; o Awakening é da Fase 9 |
| `onBoundary(kind, callback)` | uma vez por limite, por servidor (agendado no próximo `endsAt`); devolve a conexão |

**Exemplos verificados:**

| Momento (Brasília) | Unix | `dayId` | `weekId` | `weekday` | `slotId` (4 h) |
|---|---|---|---|---|---|
| 2026-11-19 (qui) 00h | 1795057200 | 20776 | 2968 | 4 | 124656 |
| 2026-11-19 04h | 1795071600 | 20776 | 2968 | 4 | 124657 |
| 2026-11-22 (dom) 00h | 1795316400 | 20779 | 2968 | 7 | 124674 |
| 2026-11-23 (seg) 00h | 1795402800 | 20780 | 2969 | 1 | 124680 |

### 3.3 Monotonicidade e bordas
- Cada seção guarda o último período processado e **nunca retrocede**: com `dayId(now) < guardado`, vale o guardado.
- Um fato conta no dia do momento em que o servidor o processa.
- Validação e mudança acontecem no mesmo quadro, sem yield, com o `now()` desse quadro.

## 4. Moedas e bônus

### 4.1 Fórmula (B1, REGRA; valores PROVISÓRIOS)
- **Moedas por vitória:** `floor((10 + vida × 0,05 + raridades) × Scale × CategoryMult[categoria])`.
  - `Scale = 0,5`.
  - `CategoryMult`: Standard 1, Enhanced 10, Ascended 30, Guardian 45.
  - O valor 45 é o do **Guardião avançado**. Guardiões de Early e Mid usarão o multiplicador da dificuldade equivalente,
    quando existirem (§23).
  - O bônus de Wealth entra depois (4.2).
- **Sem mudança em:** XP, Mastery XP, `EncounterScaling` e chances de drop.
- **End otimizado:** chega a 8–12 mil moedas/h só com bônus. Aceito pelo dono; sem aumento extra dos multiplicadores.
- **Valores fixos:** missões, diárias, contratos, eventos e códigos dão valores fixos por configuração.

### 4.2 Onde os bônus entram (B6, REGRA)
**Módulo:** `server/Economy/GainModifiers` (CLI).
- `setSource(player, sourceId, kind, bonus)` / `clearSource(player, sourceId)`;
- `multiplier(player, kind) = 1 + Σ bônus` das fontes;
- `kind`: `Coins`, `Xp`, `DropChance` ou `Mastery`;
- fontes: `Potion` (Desktop) e, no futuro, `Blessing` (Fase 8);
- limpa ao sair.

| Kind | Multiplica | Nunca multiplica |
|---|---|---|
| `Coins` (Wealth) | moedas de vitória em combate (`RewardService.grantBossDefeat`) | missões, diárias, ciclo, contratos, códigos, concessões administrativas |
| `Xp` (Experience) | XP de vitória em combate | XP fixa das mesmas fontes acima |
| `DropChance` (Fortune) | chance de drop aleatório elegível: `min(base × mult, 1)` | drop garantido (pity), elegibilidade, recompensas garantidas |
| `Mastery` | MXP natural de ações efetivas (as fontes de `MasterySources`) | provas, ações do painel, trilha de teste por comando |

O arredondamento é `floor` no fim de cada concessão. O multiplicador é lido no momento da concessão.

### 4.3 Reroll (B5, REGRA; valores PROVISÓRIOS)
- **Moedas:** Common 100, Uncommon 250, Rare 500, Epic 1.250, Legendary 5.000, Mythic 15.000.
- **Cristal:** continua 1 Reforge Crystal por tentativa.
- **Lógica:** pendência, revisão (`rerollRev`), atomicidade e a opção de manter o resultado anterior continuam
  **intocadas**. Só mudam os números de `Config/Substats.Reroll.Coins`.

## 5. Consumíveis (B4, REGRA; Desktop)

### 5.1 Itens
- **Doze recursos empilháveis** em `Config/Resources` (CLI), com ids `<Tipo><Categoria>`:

  | Tipo | Ids |
  |---|---|
  | Experience | `ExperienceBasic`, `ExperienceAdvanced`, `ExperienceSuperior` |
  | Fortune | `FortuneBasic`, `FortuneAdvanced`, `FortuneSuperior` |
  | Wealth | `WealthBasic`, `WealthAdvanced`, `WealthSuperior` |
  | Mastery | `MasteryBasic`, `MasteryAdvanced`, `MasterySuperior` |

- **Efeito e dose** em `Config/Consumables` (Desktop):

  | Tipo | Básica | Avançada | Superior |
  |---|---|---|---|
  | Experience | +10% | +25% | +50% |
  | Fortune | +5% relativa | +15% | +25% |
  | Wealth | +10% | +25% | +50% |
  | Mastery | +10% | +20% | +35% |

- **Dose:** 30 min (1800 s).
- **Sem teto de ganho:** cada poção dá o bônus inteiro durante todo o tempo restante, sem limite de moedas, XP, MXP ou
  drops (B4).
- **Nenhum atributo de combate.**

### 5.2 Ativação
- **Entrada:** `UseConsumable(resourceId)`.
- **Validação:** posse, perfil persistente e as regras abaixo.
- **Operação única:** `transact` paga 1 unidade e altera a seção `boosts`. Uma recusa não gasta nada.

| Situação (mesmo tipo) | Resultado |
|---|---|
| Nenhuma ativa | `remaining = 1800`, categoria = a usada |
| Mesma categoria | `remaining + 1800` (estende, sem acumular intensidade) |
| Categoria mais forte | **substitui**: `remaining = floor(remaining_antiga × bônus_antigo / bônus_novo) + 1800` (conversão por valor) |
| Categoria mais fraca com uma mais forte ativa | recusada (`StrongerActive`), sem consumir |
| Resultado acima de 7200 s (120 min) | recusada (`DurationCap`), sem consumir |

- **Tipos diferentes** funcionam simultaneamente, cada um com o próprio tempo.
- **Conversão sem exploit nem desperdício:**
  - o valor `segundos × bônus` é preservado; o `floor` perde menos de 1 s;
  - a conversão só sobe de categoria, porque descer é recusado;
  - com os bônus aprovados, ela **nunca** passa de 120 min: o pior caso é Fortune Avançada → Superior, com 7200 × 15/25 +
    1800 = 6120 s.
- **Overflow:** nunca se corta tempo em silêncio. Uma dose que passaria de 120 min é recusada e o item fica com o jogador,
  que pode usá-la quando o restante for de no máximo 90 min.

### 5.3 Tempo
- **Corre só online,** inclusive no HUB. Pausa ao desconectar.
- **Formato salvo:** a seção guarda, por tipo, `{ tier, remaining }`.
- **Desconto:** o servidor desconta o tempo online (`now - since`, em segundos inteiros) no autosave (120 s), na saída e no
  encerramento. Quando `remaining ≤ 0`, a fonte é limpa.
- **Reconectar ou trocar de servidor não restaura tempo:**
  - a saída salva o restante;
  - a trava de sessão impede outro servidor de carregar antes disso.
- **Queda de servidor:** o perfil inteiro volta ao último save, inclusive moedas e XP do intervalo. Não há ganho líquido,
  e o jogador não consegue provocar a queda.

### 5.4 Preços e estoques (B5)
- **Preços (PROVISÓRIOS):**

  | Tipo | Básica | Avançada | Superior |
  |---|---|---|---|
  | Experience | 10 | 110 | 710 |
  | Fortune | 5 | 70 | 350 |
  | Wealth | 10 | 110 | 710 |
  | Mastery | 10 | 90 | 490 |

  Experience e Wealth seguem os valores propostos; Fortune e Mastery seguem a mesma regra, 0,6 × bônus × 30 min de renda
  eficiente do estágio da categoria.
- **Estoques (REGRA):**
  - básicas ilimitadas;
  - avançadas: 2 por tipo, por dia, por jogador;
  - viajante: 3 ofertas rotativas, 1 unidade por oferta, por jogador, a cada 4 h por 30 min;
  - trocar de servidor não renova.
- **Uso frequente, inclusive de básicas por jogadores avançados:** aceito (B4). Na simulação (seção 7 do relatório),
  as poções ficam quase neutras em moedas e nunca são obrigatórias para progredir.

## 6. Mercadores (S-A, Desktop)

### 6.1 Permanente
- **No HUB:** um objeto do mapa com tag `Merchant` e atributo `MerchantId = "Permanent"`. O lugar é do dono. Até o mapa
  definitivo, vale o NPC provisório perto do spawn do HUB (`Config/Shop.Placement`), aprovado pelo dono em 2026-11-19.
- **Venda (esclarecido pelo dono em 2026-11-19):** as 8 poções básicas e avançadas; básicas sem limite e avançadas pelo
  estoque diário (`shop.dayId`). **Superiores só no viajante** e, no futuro, por recompensas de outros conteúdos.

### 6.2 Viajante
- **Janela:** abre nos slots `slotId(14400)` por 30 min (`TimeService.merchantWindow`).
- **Ofertas:** 3, sorteadas com `seed(slotId)` de `Config/Shop.Traveling.Pool` (hoje as 4 superiores). Iguais em todos os
  servidores.
- **Local:** sorteado com `seed(slotId)` entre as partes com tag `MerchantSpot`, o mesmo em todos os servidores. Sem
  pontos no mapa, usa os pontos provisórios em volta do spawn do HUB (`Config/Shop.Placement.TravelingOffsets`,
  aprovados pelo dono em 2026-11-19). Sem nenhum ponto, não aparece (log `MERCHANT_NO_SPOT`). Local definitivo depende
  do mapa.
- **Aviso:** ao abrir, `EconomyEvent { kind = "MerchantOpened", closesAt }` para todos, **sem o local**. Ao fechar,
  `MerchantClosed`.
- **Estoque individual:** em `shop.traveling[offerId]` com `shop.slotId`. Ao mudar de slot, os registros antigos são
  descartados.
- **Futuro:** modificadores e pistas (Fases 4 e 9).

### 6.3 Compra
- **Entrada:** `ShopAction("Get" | "Buy", offerId, quantity)`.
- **O servidor valida:**
  - oferta e janela ou dia;
  - estoque restante;
  - preço só do config;
  - saldo;
  - perfil persistente;
  - limite de taxa;
  - no viajante, distância do NPC no servidor (barreira de uso, não prova de posição).
- **Atomicidade:** `exchange` paga moedas, concede o recurso e incrementa o estoque numa só operação. O estoque é
  conferido dentro dela, o que cobre o duplo clique.

## 7. Missões diárias (D-A, CLI)

### 7.1 Catálogo (`Config/Daily`; conteúdo final do dono)

```lua
Revision = 1,                      -- muda a semente quando o catálogo muda de forma incompatível
DevPool = { [id] = Entry },        -- catálogo provisório, só com DevMode
Pool = {},                          -- catálogo oficial (dono); vazio = diárias desligadas fora do DevMode
Entry = {
  objective = { type = "DefeatBoss", ... }, -- tipos de ObjectiveTypes, sobre fatos existentes
  targetByStage = { Early = 2, Mid = 2, End = 1 },
  minutes = 3,        -- duração solo estimada
  group = "Defeat",   -- no máximo uma missão por grupo no dia
  requires = { capabilities?, content?, requirements? },
  weight = 1,
}
```

- **Filtro de geração:** uma entrada só entra se **todo** requisito estiver disponível agora:
  - mecânica existente (`CombatFacts.Capabilities`);
  - conteúdo lançado (tags);
  - skills e requisitos do jogador (`Quests/Requirements`);
  - progressão não maximizada.
- **Nunca entram:**
  - a Mastery oficial (desligada);
  - recursos pagos (nenhum tipo de objetivo de gasto existe ou será aceito);
  - skill que o jogador não tem.
- **Modelos do catálogo provisório (DevMode),** só sobre fatos existentes:
  - derrotar bosses;
  - causar dano normalizado acumulado;
  - golpe final;
  - acertar com skill;
  - derrotar boss de um elemento (os itens iniciais cobrem os seis);
  - esquivar (`Dodged`);
  - aplicar Burn (exige possuir a Fireball; a geração olha a coleção, ver 7.2).

### 7.2 Geração (REGRA de estabilidade)
- **Quando:** no primeiro acesso do jogador no `dayId`, ou na virada do dia com ele online.
- **Semente:** `hash(userId, dayId, Revision)`. O conjunto gerado é **salvo**.
  - Reconectar, trocar de servidor ou mudar o loadout **não** regenera.
  - A geração olha a **coleção** de skills, nunca o loadout. Assim, trocar skills não muda o sorteio, e quem tem a skill
    pode equipá-la para cumprir.
- **Restrições:**
  - 4 missões de grupos distintos;
  - soma de `minutes` entre 5 e 10;
  - **pelo menos 3 realizáveis:** toda entrada filtrada é realizável, então as 4 são;
  - se o catálogo filtrado tiver menos de 3 entradas, as diárias do dia **não** são geradas (log `DAILY_POOL_SHORT`) e o
    dia não vira falta (7.4);
  - com 3 entradas, são geradas 3, e o dia conta com as 3.
- **Estágio fixado na geração:** alvos e recompensas não mudam se o jogador mudar de estágio durante o dia.
- **Catálogo alterado durante o dia:** o conjunto salvo continua. Uma missão cujo tipo deixou de existir é marcada como
  concluída **sem** recompensa, para não travar o dia.

### 7.3 Recompensas (B2, REGRA; valores PROVISÓRIOS)
- **Concessão automática** ao concluir, sem botão de resgate.
- **Recibos contra duplicação:**
  - `daily:<dayId>:m<i>` (missão);
  - `daily:<dayId>:day` (dia contado);
  - `cycle:<n>:d<k>` (bônus do dia k do ciclo n).
- **Recompensa de cada missão** (as 4, inclusive a quarta opcional):

  | Estágio na geração | Moedas | XP |
  |---|---|---|
  | Early (nível 1–29) | 25 | 65 |
  | Mid (30–59) | 100 | 85 |
  | End (60+) | 310 | 120 |

- **Bônus do dia do ciclo,** concedido junto com a 3ª missão concluída no dia:

  | Dia do ciclo | Early | Mid | End | Item |
  |---|---|---|---|---|
  | 1 | 40 moedas + 100 XP | 150 + 130 XP | 470 + 180 XP | — |
  | 2 | 40 + 100 XP | 150 + 130 XP | 470 + 180 XP | 1 `ExperienceBasic` |
  | 3 | 40 + 100 XP | 150 + 130 XP | 470 + 180 XP | — |
  | 4 | 40 + 100 XP | 150 + 130 XP | 470 + 180 XP | 1 `FortuneBasic` |
  | 5 | 40 + 100 XP | 150 + 130 XP | 470 + 180 XP | — |
  | 6 | 40 + 100 XP | 150 + 130 XP | 470 + 180 XP | 1 `WealthBasic` |
  | 7 | — | — | — | **1 Reforge Crystal** (recompensa do ciclo) |

- **Dia com 3 / 4 missões** (dias 1–6): Early 115 / 140 moedas; Mid 450 / 550; End 1.400 / 1.710.
- **Nenhum bônus multiplica essas recompensas** (4.2).
- **Base dos valores:** missão = 4 min e bônus = 6 min de rendimento eficiente do estágio. As diárias dão cerca de 12% da
  renda semanal do eficiente.

### 7.4 Ciclo (REGRA; definição exata)
- **Estado:** `cycle = { number, n, missed, lastDayId }`.
  - `number`: ciclo atual, começando em 1;
  - `n`: dias concluídos no ciclo, de 0 a 6;
  - `missed`: faltas no ciclo, de 0 a 2;
  - `lastDayId`: último dia já **processado**.
- **Dia concluído:** 3 missões do conjunto daquele `dayId` concluídas dentro desse dia.
  - Na 3ª: `n += 1`, recibo `daily:<dayId>:day`, bônus do dia `n`.
  - Se `n` chega a 7: concede o cristal (`cycle:<number>:d7`), `number += 1`, `n = 0`, `missed = 0`.
  - Uma 4ª missão no mesmo dia dá só a recompensa dela: o recibo `:day` já existe.
- **Início do ciclo:** é o primeiro dia concluído (`n` passa de 0 a 1). Com `n = 0`, dias não concluídos **não** são
  faltas.
- *- **Processamento das faltas** (ao carregar o perfil e em cada virada de dia, com `hoje = dayId(now)`):
  - se `hoje > lastDayId`, os dias de `lastDayId` até `hoje − 1` são avaliados de uma vez;
  - faltas novas = `(hoje − lastDayId) − (1 se lastDayId foi concluído, senão 0)`, limitadas a 3;
  - elas só contam se `n > 0` depois do processamento de `lastDayId`: um ciclo fechado ou ainda não começado não acumula
    faltas;
  - se `missed + novas > 2`: o ciclo reinicia (`n = 0`, `missed = 0`); recompensas já dadas ficam;
  - senão: `missed += novas`;
  - em seguida, `lastDayId = hoje` (só avança), e o dia de hoje só é avaliado quando termina;
  - dias sem catálogo suficiente (7.2) são descontados das faltas e registrados em `daily.skipped`.
*Um dia nunca conta duas vezes:**
  - `lastDayId` só avança;
  - o recibo `daily:<dayId>:day` é único;
  - um relógio atrasado não retrocede (3.3).
- **Transição entre ciclos:** o dia que completa o 7º fecha o ciclo e concede o cristal. O dia seguinte já pertence ao
  ciclo novo, com `n = 0` e sem faltas até o primeiro dia concluído.
- **Exemplo da §13:** seg ✓, ter ✓, qua ✗, qui ✓, sex ✓, sáb ✗, dom ✓ dão 5/7 com 2/2 faltas; uma 3ª falta antes de dois
  dias concluídos reinicia.
- **Dia parcialmente concluído** (1–2 missões): é falta. As recompensas das missões feitas ficam.
- **Sem recuperação por Robux** e sem flexibilizar a regra para quem joga pouco (dono, B2).

### 7.5 Casos de borda

| Caso | Regra |
|---|---|
| Desconexão no meio | progresso salvo; recompensa e recibo no mesmo quadro |
| Troca de servidor no dia | mesmo conjunto e progresso (semente + salvo + trava de sessão) |
| Virada com o jogador online | o servidor processa o ciclo, gera o novo conjunto e envia `DailyUpdate { kind = "Refresh" }` |
| Muito tempo offline | faltas = `min(..., 3)`; nada retroativo |
| Sessão sem salvamento | diárias desligadas (`NotPersistent`) |
| Relógio de outro servidor atrasado | `lastDayId` e `dayId` salvos não retrocedem |
| Fato perto da meia-noite | conta no dia em que o servidor o processa; o conjunto novo é gerado na hora, se preciso |

## 8. Persistência e atomicidade (F-CLI)

### 8.1 Seções novas no perfil V4, sem V5 (REGRA)
- `daily`, `boosts` e `shop` entram na lista de seções do `ProfileSchema` e nascem vazias quando ausentes.
- **Sem conversão:** nenhum dado existente muda ou é apagado.
- **Garantias de preservação** (cada uma com teste em `PlayerData.spec`):
  - **carregamento:** um documento V4 sem as seções ganha `{}`; com elas, mantém o conteúdo;
  - **sanitização:** só o formato de cada seção é reparado (valor inválido vira padrão, com registro em `repairs`);
    seção que não é tabela = `Corrupt`, como as outras;
  - **transações:** `transact` e `exchange` só tocam a seção pedida;
  - **salvamento:** documento inteiro; um servidor sem a Fase 3 preserva as seções, porque não percorre chaves
    desconhecidas.
- Cada seção tem um `v` próprio, para migração local futura.

```lua
daily  = { v = 1, dayId, rev, stage, missions = { { id, target, value, done, rewarded } }, counted,
           cycle = { number, n, missed, lastDayId }, skipped = { dayId... (últimos 7) } }
boosts = { v = 1, [kind] = { tier = 1|2|3, remaining = segundos } }
shop   = { v = 1, dayId, daily = { [offerId] = comprados }, slotId, traveling = { [offerId] = comprados } }
```

### 8.2 Operações
- **`PlayerDataService.exchange(player, cost, gain, section, mutate)`:** paga moedas e recursos, concede moedas e
  recursos e altera a seção numa só operação.
  - Falha sem mudar nada: `NotReady`, `NotPersistent`, `InvalidCost`, `InvalidGain`, `InsufficientCoins`,
    `InsufficientResource`, ou o veto do `mutate`, que devolve `false, motivo`.
  - O `transact` continua.
- **Concessões automáticas** (diárias): `exchange` com custo vazio.
  - Recibo, recursos e moedas no mesmo quadro; a XP passa por `ProgressionService.grantXp` logo depois, sem yield.
  - Evento importante (cristal, superior) pede `requestSave`.
- **Economia só com perfil persistente:** caso contrário, `NotPersistent`.

### 8.3 Limites de taxa
`GameConfig.Economy`: `ShopCooldown` 0,3 s, `UseCooldown` 0,5 s, `DailyCooldown` 1 s. Rejeições esperadas vão para o log
em debug.

### 8.4 Remotes (todos declarados pelo CLI na F-CLI)

| Remote | Tipo | Dono do handler | Entrada → saída |
|---|---|---|---|
| `GetDaily` | RF | CLI (`Daily/DailyService.request`) | — → `{ ok, now, dayEndsAt, stage, missions = { { id, text, progress = { value, target, format }, done, reward = { coins, xp } } }, cycle = { number, n, missed, maxMissed, length, nextBonus } }` |
| `DailyUpdate` | RE servidor → cliente | CLI | `{ kind = "Progress" \| "Completed" \| "DayCounted" \| "CycleCompleted" \| "Refresh", ... }` |
| `UseConsumable` | RF | Desktop (`Economy/BoostService.use`) | `resourceId` → `{ ok, reason?, boosts = { [kind] = { tier, remaining } } }` |
| `ShopAction` | RF | Desktop (`Economy/ShopService.handle`) | `"Get"` → `{ ok, now, coins, permanent, daily, traveling = { active, closesAt?, offers? } }`; `"Buy", offerId, quantity` → `{ ok, reason?, coins, granted }` |
| `EconomyEvent` | RE servidor → cliente | Desktop | `{ kind = "Boosts" \| "MerchantOpened" \| "MerchantClosed", ... }`, sem local |

### 8.5 API dos esqueletos entregues ao Desktop

```lua
BoostService.use(player, resourceId) -> table      -- handler de UseConsumable
BoostService.get(player) -> { [kind] = { tier, remaining } }
BoostService.start()                                -- chamado por Main.server
ShopService.handle(player, action, offerId, quantity) -> table
ShopService.start()
```

## 9. Simulação
- **Ferramenta:** `tools/sim/economy*.luau`, conferida por `Simulation.spec`.
- **Resultados:** `SIMULATION_ECONOMY_2026-11-19.md` (revisado sem teto), com:
  - as doze poções;
  - uso frequente;
  - diárias;
  - ciclo;
  - reroll;
  - conteúdo inferior;
  - bot.
- **Achado:** o End acumula moedas (cerca de 36 mil líquidas por dia no otimizado). Os gastos das Fases 4, 7 e 9 são
  necessários.

## 10. Exploits e mitigação

| # | Exploit | Mitigação |
|---|---|---|
| 1 | Reentrar, trocar de servidor ou mudar o loadout para sortear diárias | semente fixa + conjunto salvo; geração pela coleção, não pelo loadout |
| 2 | Trocar de servidor para renovar estoque | estoque por `dayId` e `slotId` no perfil; ofertas iguais em todos os servidores |
| 3 | Gerar diárias no estágio mais alto | estágio fixado na geração |
| 4 | Empilhar a mesma poção | sem intensidade acumulada; teto de 120 min com recusa |
| 5 | Converter para ganhar tempo | conversão preserva `segundos × bônus`; só sobe de categoria |
| 6 | Wealth ou Experience sobre recompensas fixas | só fontes de combate (4.2) |
| 7 | Fortune burlando pity ou elegibilidade | `min(base × mult, 1)`; pity e elegibilidade intocados |
| 8 | Restaurar tempo de poção por reconexão | restante salvo na saída; trava de sessão |
| 9 | Duplo clique ou replay | estoque e saldo conferidos dentro da operação; limite de taxa |
| 10 | Relógio do cliente ou de outro servidor | só `os.time()` do servidor; períodos salvos não retrocedem |
| 11 | Sessão sem salvamento | economia desligada |
| 12 | Leech de 5% (bots incluídos) | ABERTO: modelo de contribuição A5 (Fase 4) |
| 13 | Monopolização da arena por bots | decisão futura (§25): revisar filas, reservas, encontros abandonados e automação |
| 14 | Itens raros de pouca vida para mais moedas | efeito pequeno; reavaliar com itens End reais |
| 15 | Preço ou estoque vindos do cliente | só `offerId` e quantidade |
| 16 | Compra remota do viajante | distância conferida no servidor |
| 17 | Recompensa diária duplicada após reset, queda ou retry | recibos por chave (7.3) |

Sem trading (REGRA): moedas de bot não circulam.

## 11. Implementável agora × dependente de conteúdo

| Agora | Depende de conteúdo ou fase futura |
|---|---|
| TimeService, calendário, exceções | Datas comemorativas reais |
| Seções do perfil, `exchange`, `GainModifiers` | Weekly Blessing (fonte `Blessing`, Fase 8), contratos |
| Fórmula de moedas, preços do reroll | Guardiões por dificuldade (multiplicadores próprios) |
| Diárias com catálogo provisório em DevMode | Catálogo oficial do dono |
| Consumíveis e mercadores (Desktop) | Pontos `MerchantSpot` e NPC do mapa (dono); modificadores e pistas |
| Ciclo e cristal do dia 7 | Drops de cristal (taxas ABERTAS), códigos promocionais (futuro) |

## 12. Testes exigidos
- **TimeService:**
  - exemplos da 3.2;
  - viradas de dia, semana e slot com `jumpClock`;
  - janela de 30 min;
  - domingo e exceções;
  - `onBoundary` uma vez;
  - nenhum uso de `os.date`.
- **Perfil:**
  - seções novas em V4 antigo;
  - reparo;
  - preservação por um servidor antigo;
  - `exchange` em cada falha, sem mudança parcial;
  - nenhum dado existente alterado.
- **Moedas:**
  - fórmula por categoria;
  - XP, MXP e drop inalterados;
  - multiplicador 1 sem fontes;
  - bônus só nas fontes de combate.
- **Reroll:** preços novos; pendência, revisão e manter o anterior, tudo como antes.
- **Diárias:**
  - semente estável (reentrada, troca de servidor, loadout);
  - filtros;
  - pelo menos 3;
  - catálogo curto;
  - avanço simultâneo;
  - concessão única;
  - 3 de 4 contam o dia;
  - ciclo com 2 faltas e reinício na 3ª;
  - offline longo;
  - virada online;
  - transição de ciclo;
  - estágio fixado;
  - catálogo alterado;
  - sessão sem salvamento.
- **Consumíveis e lojas (Desktop):** todos os casos de 5.2, 5.3 e 6.
- **Remotes:** argumentos hostis, limite de taxa e `Remotes.spec`.
- **MCP:** só no universo 10776742534. Interface é **TESTE MANUAL**.

## 13. Decisões do dono (2026-11-19)

| # | Decisão |
|---|---|
| B1 | Aprovada: metade da fórmula × 1 / 10 / 30 / 45 (Guardião avançado); sem +15–20%; End otimizado depende de bônus |
| B2 | Aprovada: concessão automática com proteção contra duplicação; regra do ciclo sem flexibilização |
| B3 | Aprovada: catálogo configurável sobre fatos existentes; provisório em DevMode; pelo menos 3 realizáveis; geração estável |
| B4 | Aprovada com ajuste: **sem teto de ganho**; dose de 30 min, teto de 120 min por tipo, extensão, substituição por valor, recusa da mais fraca |
| B5 | Aprovada: preços do reroll; estoques; preços das poções provisórios |
| B6 | Aprovada: bônus só sobre fontes elegíveis de combate |

Decisões futuras (§25): códigos promocionais, resistência à monopolização da arena, redução de moedas por dificuldade
relativa (não aprovada). Não haverá trading no lançamento.

## 14. Histórico

| Data | Mudança |
|---|---|
| 2026-11-19 | Rascunho do CLI |
| 2026-11-19 | **Congelado:** B1–B6 aprovadas; teto de ganho removido; conversão e overflow definidos; ciclo exato; tabela de recompensas; divisão CLI × Desktop com fundação do CLI e esqueletos para o Desktop |
| 2026-11-19 | F-CLI e D-A implementadas e integradas na `main` (`b593131`) |
| 2026-11-19 | X-A: `Admin/DailyActions` (perfil real + sandbox isolado com relógio próprio) e `Admin/EconomyActions` (leitura) na `content` |
| 2026-11-19 | Integração final: B-A, S-A, U-A (Desktop) + X-A completa (prévia de poções e do mercador, `EndPotions` confirmada). Esclarecido: permanente vende básicas e avançadas; superiores só no viajante; NPCs provisórios. Tique das poções sem escrita quando não há poção ativa |
