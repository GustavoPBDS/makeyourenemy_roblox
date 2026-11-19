# Contrato da Fase 3: economia básica, consumíveis, mercadores, diárias e calendário

- **Estado:** RASCUNHO do CLI (2026-11-19), aguardando as decisões da seção 13.
- **Base:** `main` `faef50e`, 476 testes.
- **Decisões do dono:** `GAME_DESIGN_V2.md` §24, que complementa §5, §9, §13, §14 e §15.
- **Simulação:** `SIMULATION_ECONOMY_2026-11-19.md` (`tools/sim/economy`).
- **Marcas:** REGRA (dono), PROPOSTA (CLI, aguarda aprovação), ABERTO.
- **Escopo desta rodada:** só planejamento, documentação e simulação. O runtime não foi alterado.

## 1. O que existe hoje (verificado em `faef50e`)

| Peça | Estado |
|---|---|
| Moedas | `currencies.coins` no perfil. `PlayerDataService.addCoins` / `spendCoins` / `transact` |
| Fontes de moedas | Só bosses (`RewardService.computeCoins`: `10 + vidaDoBoss × 0,05 + raridade dos itens`, **igual em todas as categorias**) e recompensas de missão (`QuestRewards`) |
| Gastos de moedas | Só o reroll (`Config/Substats.Reroll.Coins`: 100 / 200 / 350 / 600 / 1000 / 1500, mais 1 cristal) |
| Recursos empilháveis | `Config/Resources` (só `ReforgeCrystal`) e `ResourceService` (fontes `Admin` e `Quest`) |
| Custo atômico | `PlayerDataService.transact(player, cost, section, mutate, important)`: paga moedas e recursos e muda uma seção numa só operação. **Não concede** recursos |
| Idempotência | `receipts` + `applyReceipt`; `txn` no reroll; `rewardedUserIds` por boss |
| Tempo | `os.time()` em pontos isolados (lock, recibos, reroll). **Não existe serviço temporal (F5)**. O harness já falsifica `os.time` (época fixa 1.700.000.000 + relógio virtual) e `os.date` (texto fixo) |
| Objetivos reutilizáveis | `Quests/ObjectiveTypes` (DefeatBoss, DealDamage, FinalBlow, UseSkill, ReachLevel, UnlockSkills, OwnSkills, Interact, InteractRepeat, InteractSequence, Discover) e `QuestLogic`, já usados pelas provas da Mastery |
| Fatos confiáveis | `GameEvents` + `CombatFacts` (Fase 2): dano com autoria e normalizado, golpe final, esquiva, status, `EncounterEnded` |
| Bônus de combate | `PlayerStatsService.setSource` (atributos). **Não serve** para bônus de recompensa: os consumíveis não dão atributo |
| Mundo | `WorldInteractionService` (tag + atributo), E = interação |
| Perfil | V4. Seções desconhecidas são preservadas; seção nova ausente nasce vazia (precedente: `quests`, sem subir a versão) |

## 2. Divisão de trabalho e donos de arquivos (PROPOSTA)

| Etapa | Dono | Conteúdo | Depende de |
|---|---|---|---|
| **T-A** | CLI | `server/TimeService`, `Config/Calendar` e o salto de relógio no harness | — |
| **P-A** | CLI | Seções novas do perfil (`daily`, `boosts`, `shop`), `PlayerDataService.exchange` (custo + ganho atômicos) e testes em `PlayerData.spec` | — |
| **B-A** | CLI | `Config/Consumables`, poções em `Config/Resources`, `server/Economy/BoostService`, `server/Economy/GainModifiers`, aplicação em `RewardService` (moedas, XP, drop) e em `MasteryService` (MXP) | T-A, P-A |
| **S-A** | CLI | `Config/Shop`, `server/Economy/ShopService`, mercador viajante (slot, estoque, local por tag) | T-A, P-A, B-A |
| **D-A** | CLI | `Config/Daily`, `server/Daily/*` (geração, ciclo, recompensas), sobre `ObjectiveTypes` / `QuestLogic` | T-A, P-A |
| **C-A** | CLI | `RewardConfig.Coins` (multiplicador por categoria), se o dono aprovar (seção 13, B1) | — |
| **R-A** | Desktop | Preços do reroll em `Config/Substats.Reroll.Coins` (Desktop é dono do reroll), se aprovados | — |
| **U-A** | Desktop | Interfaces provisórias e NPC provisório; validação MCP das interfaces | contrato de remotes (seção 8.4) |
| **X-A** | CLI | Ações do Owner Panel (`Admin/EconomyActions`) e validação MCP de dados | B-A, S-A, D-A |

- **Arquivos compartilhados com um único dono na Fase 3 (CLI):** `default.project.json`, `Main.server`, `Remotes.spec`,
  `ProfileSchema`, `PlayerDataService`, `RewardService`, `tests/harness/*`.
- **O Desktop só toca** `client/*`, `Config/Substats.Reroll` e os docs da própria validação.
- U-A pode começar com o contrato de remotes da seção 8.4 antes do backend existir.

## 3. TimeService (T-A, CLI; REGRA de calendário, API PROPOSTA)

### 3.1 Princípios
- **A autoridade é o servidor:** `os.time()` em UTC.
  - Nunca se usa o relógio do cliente, nem `os.date` (o harness o falsifica como texto) ou `DateTime`.
  - O cliente só **exibe** contagens com `workspace:GetServerTimeNow()`, a partir dos limites (`endsAt`) que o servidor
    envia.
- **Fuso:** `Config/Calendar.UtcOffsetSeconds = -10800`, Brasília fixo, sem horário de verão. É a única constante de fuso
  do jogo.
- **Aritmética inteira:** sem tabelas de datas.
  - local = `t + OFFSET`;
  - dia = `floor(local / 86400)`.
- **Relógio injetável:** o `TimeService` lê `os.time()`, que o harness já controla. A T-A acrescenta ao harness
  `env.jumpClock(seconds)`, que desloca `os.time` sem executar quadros, para testar fronteiras de dias e semanas sem
  esperar. Nada de teste vai para `src/`.

### 3.2 API (PROPOSTA)

| Função | Retorno |
|---|---|
| `now()` | segundos Unix do servidor |
| `dayId(t?)` | inteiro: dias desde 1970-01-01 em Brasília |
| `dayStart(dayId)` | Unix do 00h de Brasília desse dia |
| `weekday(t?)` | 1 = segunda … 7 = domingo |
| `weekId(t?)` | `floor((dayId + 3) / 7)`, com a semana começando na segunda 00h |
| `weekStart(weekId)` | Unix da segunda 00h |
| `slotId(seconds, t?)` | `floor(local / seconds)`; o mercador usa `seconds = 14400` |
| `period(kind, t?)` | `{ kind, id, startsAt, endsAt }` para `Day`, `Week`, `MerchantSlot`, `Awakening` |
| `merchantWindow(t?)` | `{ slotId, active, opensAt, closesAt }`, aberto em `[início do slot, + 1800 s)` |
| `isAwakeningDay(t?)` | domingo, ou dia listado em `Config/Calendar.Exceptions` |
| `onBoundary(kind, callback)` | chamado uma vez por servidor ao cruzar o limite (agendado para o próximo `endsAt`, não por polling contínuo) |

- **Identificadores estáveis:** inteiros por tipo, salvos em campos com o nome do tipo. Recibos usam texto,
  por exemplo `daily:20776:3` e `shop:124656:SuperiorWealth`.
- **Exemplos verificados:**

  | Momento (Brasília) | Unix | `dayId` | `weekId` | `weekday` | `slotId` |
  |---|---|---|---|---|---|
  | 2026-11-19 (qui) 00h | 1795057200 | 20776 | 2968 | 4 | 124656 |
  | 2026-11-19 04h | 1795071600 | 20776 | 2968 | 4 | 124657 |
  | 2026-11-22 (dom) 00h | 1795316400 | 20779 | 2968 | 7 | 124674 |
  | 2026-11-23 (seg) 00h | 1795402800 | 20780 | 2969 | 1 | 124680 |

- **Awakening:** edição = `dayId` do dia do evento (domingo, ou dia comemorativo da lista de exceções). Fica pronto para a
  Fase 9; nada de Awakening é implementado agora.
- **Weekly Blessing:** `expiresAt = weekStart(weekId + 1)` (Fase 8).

### 3.3 Monotonicidade e bordas
- Relógios de servidores diferentes podem divergir alguns segundos. Cada seção que depende do dia guarda o último `dayId`
  processado e **nunca retrocede**: se `dayId(now) < guardado`, vale o guardado.
- **Fato perto da meia-noite:** conta para o dia do momento em que o servidor processou o fato. Um encontro iniciado às
  23h59 e vencido às 00h01 conta para o dia novo.
- **Ação de compra ou uso perto do reset:** a validação e a mudança acontecem no mesmo quadro, sem yield, com o `now()`
  daquele quadro.

## 4. Economia de moedas (C-A; PROPOSTA calibrada pela simulação)

### 4.1 Diagnóstico
A fórmula atual dá 531–1.153 moedas/h no Early, acima da meta de 200–500, e não distingue categorias. Quando
Enhanced, Ascended e Guardiões existirem, Mid e End renderiam **menos** que o Early, porque as lutas demoram mais e a
recompensa é a mesma.

### 4.2 Fórmula proposta (B1)
- **Fórmula:** moedas por vitória = `floor(fórmulaAtual × Scale × CategoryMult[categoria])`.
  - `Scale = 0,5`.
  - `CategoryMult`: Standard 1, Enhanced 10, Ascended 30, Guardian 45.
  - A vida e a raridade dos itens continuam pesando. Só `RewardConfig.Coins` ganha esses dois campos.
- **Resultado** (moedas/h; casual / eficiente / otimizado):

  | Estágio | Casual | Eficiente | Otimizado |
  |---|---|---|---|
  | Early | 265 | 380 | 576 |
  | Mid | 1.080 | 1.525 | 2.239 |
  | End | 3.250 | 4.705 | 6.978 |

- **End otimizado:** a meta de 8–12 mil foi lida como "com bônus": com Wealth Superior + Weekly Blessing Wealth, chega a
  11.862. Se o dono quiser essa meta sem consumíveis, Ascended e Guardian sobem cerca de 15–20%.
- **Guardiões por dificuldade (§23):** o multiplicador de cada Guardião segue a categoria equivalente (Lesser = Standard
  etc.). O valor de `Guardian` vale até essa divisão existir.
- **Fixos:** missões, diárias, contratos e eventos dão valores fixos por configuração, nunca proporcionais à luta.

### 4.3 Onde os bônus de recompensa entram (B6, PROPOSTA)
`server/Economy/GainModifiers.multiplier(player, kind)` soma as fontes do jogador:
- `kind`: `Coins`, `Xp`, `DropChance` ou `Mastery`;
- fontes: poção ativa e, no futuro, a Weekly Blessing, cada uma com nome próprio, como no `setSource`;
- forma: `1 + Σ bônus`, aditivos entre fontes diferentes.

| Bônus | Aplica-se a | Não se aplica a |
|---|---|---|
| Wealth (`Coins`) | moedas de vitória sobre boss e Guardião | missões, diárias, contratos, eventos, vendas |
| Experience (`Xp`) | XP de vitória sobre boss e Guardião | XP fixa de missões, diárias e contratos |
| Fortune (`DropChance`) | chance de drop elegível: `min(base × mult, 1)` | pity (o contador não muda) e tabelas de elegibilidade |
| Mastery (`Mastery`) | MXP de todas as fontes de combate (dano, golpe final, status, esquiva) | provas; reserva: o excedente continua descartado |

O bônus é aplicado só em `RewardService` e `MasteryService`. O arredondamento é `floor` no fim.

### 4.4 Reroll (B5; o dono propôs, o CLI simulou)
- **Preços propostos:** Common 100, Uncommon 250, Rare 500, Epic 1.250, Legendary 5.000, Mythic 15.000; 1 cristal por
  tentativa.
- **Early e Mid:** o reroll consome cerca de 2–3% da renda semanal. O limite real é o cristal.
- **End:** consome 15–28% com Legendary e Mythic, um sumidouro relevante e sustentável.
- **Recomendação:** aprovar como estão. Um Mythic custa cerca de 3 h de End eficiente por tentativa, o que é coerente com
  a raridade. A mudança cabe ao Desktop, em `Config/Substats.Reroll.Coins`.

### 4.5 Cristais por semana (simulação)
- **Ciclo diário:** jogando todo dia, 1 a cada 7 dias. Jogando 85% dos dias, 1 a cada 8,7; 70%, 1 a cada 16; 55%, 1 a
  cada 37.
- **Contrato semanal:** +1 por semana no End, a partir do nível 60.
- **End eficiente:** cerca de 2,1 cristais por semana, contando drops raros hipotéticos (ABERTO).
- **Achado:** a regra de duas faltas quase exclui do cristal quem joga 2 dias por semana. É consequência da regra
  aprovada e fica registrada, não proposta.

## 5. Consumíveis (B-A)

### 5.1 Itens
- Doze recursos empilháveis em `Config/Resources`: `<Tipo><Categoria>`, por exemplo `WealthSuperior`.
  - Tipos: Experience, Fortune, Wealth, Mastery.
  - Categorias: Basic, Advanced, Superior.
- Efeito e duração ficam em `Config/Consumables`.
- Novas fontes de recurso: `Shop`, `Daily` e `Admin`.

### 5.2 Ativação (REGRA + PROPOSTA)
- Remote `UseConsumable(resourceId)`. O servidor valida posse, perfil persistente e as regras abaixo.
- **Uma operação atômica:** `transact`, que paga 1 unidade e altera a seção `boosts`.
- **Tipos diferentes:** funcionam juntos (REGRA).
- **Mesmo tipo, mesma categoria:** **estende** a duração em +30 min.
- **Mesmo tipo, categoria mais forte:** **substitui**. O tempo restante da mais fraca é convertido pelo valor
  (`minutos × bônus`) em minutos da mais forte, arredondados para baixo. Exemplo: 20 min de +10% viram 8 min de +25%,
  somados aos 30 da nova.
- **Mesmo tipo, categoria mais fraca com uma mais forte ativa:** recusada com uma mensagem (`StrongerActive`). Nada é
  gasto.
- **Teto de duração por tipo:** 120 min acumulados. Uma ativação que passaria disso é recusada sem gasto (`DurationCap`).

### 5.3 Teto de ganho por ativação (PROPOSTA, B4)
- **Problema:** a básica tem estoque ilimitado e custa cerca de 10 moedas. Sem teto, vira um bônus permanente e quase
  grátis para o End: +10% de renda por 10 moedas, ou seja, obrigatória.
- **Teto:** cada ativação de Experience, Wealth ou Mastery tem um ganho máximo em unidades do próprio recurso.
  - Valor: `1,5 × bônus × 30 min` da renda **otimizada** do estágio da categoria.
  - Wealth: Básica 45, Avançada 420, Superior 2.600 moedas.
  - A poção acaba quando o tempo **ou** o teto termina.
- **Fortune:** sem teto, porque a chance é relativa e limitada a 1, e o pity não muda.
- **Efeito:** a poção continua útil no seu estágio e inofensiva acima dele.

### 5.4 Tempo
- O tempo diminui só com o jogador online, inclusive no HUB (REGRA).
- A seção guarda `remaining` (segundos) por tipo. O servidor desconta `now - since` ao salvar, ao sair e a cada
  autosave.
- Se o servidor cair, o jogador pode ganhar no máximo um intervalo de autosave (aceito, documentado).
- Offline o tempo não corre (REGRA). Não há pausa manual (PROPOSTA).

### 5.5 Preços (PROPOSTA, B5)
- **Fórmula:** preço = `0,6 × bônus × 30 min` da renda eficiente do estágio da categoria: Básica = Early, Avançada = Mid,
  Superior = End.

  | Poção | Básica | Avançada | Superior |
  |---|---|---|---|
  | Experience | 10 | 110 | 710 |
  | Fortune | 5 | 70 | 350 |
  | Wealth | 10 | 110 | 710 |
  | Mastery | 10 | 90 | 490 |

- **Ganho líquido estimado** (Wealth Superior, por ativação):
  - casual: +103;
  - eficiente: +466;
  - otimizado: +1.034.
- **Útil sem ser obrigatória:** a superior é limitada pelo estoque do viajante; a avançada, pelo estoque diário; a
  básica, pelo teto de ganho.
- **Wealth Superior é a única com retorno líquido em moedas,** e só para quem joga ativamente. O casual quase empata, e o
  estoque limitado impede uso permanente.

## 6. Mercadores (S-A)

### 6.1 Permanente
- **Básicas:** estoque ilimitado.
- **Avançadas:** estoque **diário por jogador** (PROPOSTA: 2 de cada tipo por dia, ou seja, 1 h por tipo), renovado no
  `dayId` seguinte.
- **Lugar:** fixo no HUB, objeto do mapa com tag (sem script por objeto).

### 6.2 Viajante
- **Janela:** abre nos slots de 4 h (00h, 04h, 08h, 12h, 16h e 20h de Brasília) por 30 min (REGRA).
- **Oferta do slot:** sorteada por `seed(slotId)` a partir de `Config/Shop.Traveling.Pool`.
  - PROPOSTA: 3 ofertas de superiores, 1 unidade de cada por jogador.
  - É **igual em todos os servidores,** sem ganho em trocar de servidor.
- **Local:** sorteado por `seed(slotId)` entre os pontos com a tag `MerchantSpot`, o mesmo em todos os servidores.
  Sem pontos no mapa, o mercador não aparece e o log avisa.
- **Notificação:** ao abrir, o servidor avisa todos os jogadores, **sem** o local. Envia `closesAt` para a contagem.
- **Estoque individual:** guardado na seção `shop` por `slotId`. Trocar de servidor não renova (REGRA). Ao mudar de
  slot, os registros antigos são descartados.
- **Futuro:** modificadores e pistas especiais (Fases 4 e 9), sem implementação agora.

### 6.3 Compra
- Remote `ShopAction("Get" | "Buy", offerId, quantity)`.
- **O servidor valida:**
  - oferta existente e disponível agora (janela e `dayId`);
  - estoque restante do jogador;
  - preço vindo do config, nunca do cliente;
  - saldo;
  - perfil persistente;
  - limite de taxa;
  - para o viajante, proximidade do NPC no servidor. É só uma barreira de uso: não prova posição, mas evita compra
    remota trivial.
- **Atomicidade:** `exchange` (seção 8.2) paga moedas, concede o recurso e incrementa o contador do estoque numa só
  operação.
- **Duplo clique:** o estoque é conferido dentro da operação. A quantidade é um inteiro de 1 até o restante.

## 7. Missões diárias (D-A)

### 7.1 Formato do catálogo (`Config/Daily`, PROPOSTA; o conteúdo final é do dono)

```lua
Pool = {
  [id] = {
    objective = { type = "DefeatBoss", ... }, -- tipos existentes de ObjectiveTypes
    targetByStage = { Early = 2, Mid = 2, End = 1 },
    minutes = 3,       -- estimativa de duração solo
    group = "Defeat",  -- no máximo uma missão por grupo no dia
    requires = { ... },-- capacidades / tags de conteúdo / requisitos do jogador
    weight = 1,
  },
}
Rewards = { [stage] = { missionCoins, missionXp, bonusCoins, bonusXp } }
DayPotions = { [2] = "ExperienceBasic", [4] = "FortuneBasic", [6] = "WealthBasic" }
```

- **Modelos de objetivo** (PROPOSTA, B3), todos sobre fatos que já existem:
  - derrotar bosses;
  - causar X de dano normalizado acumulado;
  - dar o golpe final;
  - acertar inimigos com skills (dano por skill, não lançamento vazio);
  - derrotar um boss de um elemento (os itens iniciais cobrem os seis);
  - esquivar N ataques (`Dodged`);
  - aplicar um status (Burn);
  - interagir com objetos do mundo (só se existirem).
- Nenhum modelo exige gastar recursos (REGRA).

### 7.2 Geração
- **Quando:** no primeiro acesso do jogador em cada `dayId`, ou no reset enquanto ele está online.
- **Determinística:** `seed = hash(userId, dayId, Config.Daily.Revision)`. Reentrar ou trocar de servidor não sorteia de
  novo, e o conjunto gerado é salvo.
- **Filtros:**
  - requisitos e capacidades (`CombatFacts.Capabilities`, tags de conteúdo);
  - estágio do jogador **na geração**;
  - sem objetivos de progressão já maximizada (por exemplo, nível ou Mastery no teto);
  - nada indisponível.
- **Restrições:**
  - 4 missões distintas, de grupos diferentes;
  - soma de `minutes` entre 5 e 10, já contando que um boss pode avançar várias missões;
  - se o catálogo não fechar 4, o servidor usa o que fechar e registra `DAILY_POOL_SHORT`.
- **Mudança de estágio durante o dia:** o conjunto e as recompensas ficam como foram gerados. Isso impede gerar no
  estágio mais alto para ganhar mais.

### 7.3 Recompensas (PROPOSTA, B2)
- **Concessão automática** ao concluir, sem botão de resgate.
  - Missão: moedas e XP.
  - Terceira missão do dia: bônus do dia e avanço do ciclo.
  - A quarta missão: só a recompensa dela.
  - Assim, nada se perde por desconexão ou reset, e um recibo por chave impede duplicar.
- **Valores (PROPOSTA):** missão = 4 min e bônus do dia = 6 min de rendimento eficiente do estágio.

  | Estágio | Moedas/missão | XP/missão | Bônus (moedas / XP) | Dia com 3 / 4 missões (moedas) |
  |---|---|---|---|---|
  | Early | 25 | 65 | 40 / 100 | 115 / 140 |
  | Mid | 100 | 85 | 150 / 130 | 450 / 550 |
  | End | 310 | 120 | 470 / 180 | 1.400 / 1.710 |

- **Poções:** dia 2 Experience Básica, dia 4 Fortune Básica, dia 6 Wealth Básica.
- **Dia 7:** 1 Reforge Crystal (REGRA), concedido automaticamente com o recibo `cycle:<n>`.
- **Escala:** as diárias somam cerca de 20 min de rendimento por 5–10 min de jogo. Incentivam sem dominar a renda: cerca de
  12% da renda semanal do eficiente, mais para o casual.

### 7.4 Ciclo (REGRA; detalhes operacionais PROPOSTA)
- **Estado:** `cycle = { n = dias concluídos (0–6), missed = 0–2, lastDayId, number }`.
- **Início:** o ciclo começa no primeiro dia concluído. Falta antes disso não conta (proposta da §13).
- **Ao virar o dia, ou ao carregar depois de dias offline:**
  - os dias entre `lastDayId` e hoje, exclusive, sem conclusão são faltas, se o ciclo começou;
  - acima de 2 faltas, o ciclo reinicia (`n = 0`, `missed = 0`);
  - a conta é `min(intervalo, 3)`, então não é preciso iterar meses offline;
  - o dia de hoje só vira falta quando termina.
- **Ao completar o 7º dia:** concede o cristal e abre um novo ciclo (`number + 1`).
- **Garantias:**
  - recompensas já recebidas nunca são retiradas;
  - um dia não conta duas vezes (`lastDayId` + recibo `daily:<dayId>:day`);
  - sem recuperação por Robux (REGRA).
- **Dia parcialmente concluído** (1–2 missões): conta como falta, e as recompensas das missões feitas ficam.

### 7.5 Casos de borda

| Caso | Regra |
|---|---|
| Desconexão no meio de uma missão | o progresso é salvo na seção; se a missão acabou, recompensa e recibo saíram no mesmo quadro |
| Troca de servidor no mesmo dia | mesmo conjunto (seed + salvo) e mesmo progresso; trava de sessão existente |
| Reset enquanto online | o servidor fecha o dia (faltas e ciclo) e gera o novo conjunto; o cliente recebe `Refresh` |
| Muito tempo offline | faltas = `min(dias, 3)`; reinicia se passar de 2; nada é concedido retroativamente |
| Sessão sem salvamento (DataStore fora) | diárias, compras e poções **desligadas** (`NotPersistent`), sem ganho que some nem duplicação |
| Relógio de outro servidor atrasado | `lastDayId` não retrocede (3.3) |
| Catálogo alterado no meio do dia | o conjunto salvo continua; uma missão cujo tipo deixou de existir conta como concluída sem recompensa, para não travar o dia (PROPOSTA) |

## 8. Persistência e atomicidade (P-A)

### 8.1 Seções novas, sem V5 (PROPOSTA)
- **Seções:** `daily`, `boosts` e `shop` entram na lista de seções do `ProfileSchema` e nascem vazias quando ausentes.
  Mesmo padrão da `quests`, que entrou sem subir versão.
- **Por que não há V5:**
  - nenhuma conversão de dados existentes;
  - documentos V4 antigos carregam sem perda;
  - um servidor antigo preserva as seções desconhecidas, porque o `normalize` não percorre chaves desconhecidas. Isso
    foi verificado no código.
- **Formato:** cada seção tem um `v` interno para migração local futura.
- Normalização com reparo registrado, testes em `PlayerData.spec` e documentação em `docs/PERSISTENCE.md`.

```lua
daily = { v = 1, dayId = n, rev = n, missions = { { id, state, done, rewarded } x4 }, dayCounted = bool,
          cycle = { n, missed, lastDayId, number } }
boosts = { v = 1, Experience = { tier, remaining, gained }, ... }   -- gained: soma para o teto (5.3)
shop = { v = 1, dayId = n, daily = { [offerId] = comprados }, slotId = n, traveling = { [offerId] = comprados } }
```

### 8.2 Operações
- **`PlayerDataService.exchange(player, cost, gain, section, mutate)`** (novo; CLI): paga, concede moedas e recursos e
  muda a seção numa só operação.
  - Falha sem alterar nada: `InsufficientCoins`, `InsufficientResource`, `NotPersistent`, `InvalidCost` ou o veto do
    `mutate`.
  - Generaliza o `transact`, que continua existindo.
- **Concessões automáticas** (diárias, ciclo): no mesmo quadro, sem yield, marcam o recibo e concedem.
  - A XP passa por `ProgressionService.grantXp` logo depois, também sem yield.
  - O documento é salvo inteiro, então nunca persiste meio estado.
  - Evento importante (cristal, compra superior) pede `requestSave`.
- **Economia só com perfil persistente:** compras, poções e diárias são recusadas com `NotPersistent`, como o reroll da
  Fase 1.

### 8.3 Limites de taxa
`GameConfig.Economy`, PROPOSTA:
- `ShopCooldown` 0,3 s;
- `UseCooldown` 0,5 s;
- `DailyGetCooldown` 1 s.

Rejeições esperadas vão para o log em debug.

### 8.4 Remotes (PROPOSTA; o Desktop pode desenhar a interface com isto)

| Remote | Tipo | Entrada | Saída |
|---|---|---|---|
| `GetDaily` | RemoteFunction | — | `{ ok, now, dayEndsAt, missions = { { id, text, progress = { value, target, format }, done, reward } }, cycle = { n, missed, maxMissed, length, dayReward, crystalDay } }` |
| `ShopAction` | RemoteFunction | `"Get"` ou `"Buy"`, `offerId?`, `quantity?` | `Get`: `{ ok, now, permanent = {...}, daily = {..., left}, traveling = { active, closesAt?, offers? } }`; `Buy`: `{ ok, reason?, coins, granted }` |
| `UseConsumable` | RemoteFunction | `resourceId` | `{ ok, reason?, boosts }` |
| `EconomyEvent` | RemoteEvent (servidor → cliente) | — | `{ kind = "Daily" \| "Boosts" \| "MerchantOpened" \| "MerchantClosed" \| "DayReset", ... }`, sem o local do mercador |

Todos são registrados em `default.project.json`, ligados em `Main.server` e classificados em `Remotes.spec`. Remote novo
exige reiniciar o `rojo serve`.

## 9. Simulação (feita nesta rodada)
- **Ferramenta:** `tools/sim/economy.luau`, `economy_model.luau` e `economy_params.luau`, conferidos por
  `Simulation.spec` (parâmetros sem cópia do runtime; moedas atuais iguais à fórmula do `RewardService`; regra do ciclo).
- **Resultados:** `SIMULATION_ECONOMY_2026-11-19.md`:
  - moedas por vitória e por hora, hoje × proposta × meta;
  - diárias;
  - ciclo (Monte Carlo);
  - cristais e peso do reroll;
  - preço e retorno das poções;
  - jogador avançado em Standard;
  - bot.

## 10. Possíveis exploits e mitigação

| # | Exploit | Mitigação |
|---|---|---|
| 1 | Reentrar ou trocar de servidor para sortear outras diárias | seed `(userId, dayId, rev)` + conjunto salvo |
| 2 | Trocar de servidor para renovar o estoque do viajante | estoque por `slotId` no perfil; oferta igual em todos os servidores |
| 3 | Gerar diárias no estágio mais alto | conjunto e recompensas fixados na geração |
| 4 | Poção básica barata como bônus permanente no End | teto de ganho por ativação (5.3) |
| 5 | Empilhar o mesmo tipo | sem acumular intensidade; conversão por valor; teto de 120 min |
| 6 | Wealth sobre recompensas fixas (laços com diárias e contratos) | Wealth só sobre moedas de vitória (4.3) |
| 7 | Fortune burlando o pity ou a elegibilidade | multiplicador limitado a 1; pity e elegibilidade intocados |
| 8 | Desconectar para pausar uma poção | é a regra (offline não corre); conectado no HUB corre |
| 9 | Servidor cair antes do save | ganho máximo de um intervalo de autosave de tempo de poção; nenhuma duplicação de compra (operação única no documento) |
| 10 | Duplo clique ou replay em compra | estoque conferido dentro da operação; limite de taxa; quantidade validada |
| 11 | Relógio do cliente | ignorado; só `os.time()` do servidor |
| 12 | Relógio divergente entre servidores | `lastDayId` monotônico; recibo por dia |
| 13 | Sessão sem salvamento | economia desligada (`NotPersistent`) |
| 14 | Leech de 5% no boss de outro jogador (bots incluídos) | ABERTO: depende do modelo de contribuição A5 (Fase 4). Registrado, sem mudança agora |
| 15 | Bot ocupando a arena pública única | expiração de reserva existente; impacto medido (seção 9), sem limite de tempo jogado (REGRA) |
| 16 | Montar o boss com itens raros de pouca vida para ganhar mais moedas | efeito pequeno (raridade soma de 3 a 40); reavaliar quando houver itens End reais |
| 17 | Preço ou estoque vindos do cliente | só `offerId` e quantidade; o resto vem do config |
| 18 | Compra remota do viajante | proximidade conferida no servidor (barreira de uso, não prova) |
| 19 | Ganho da quarta missão repetido após o reset | recibo `daily:<dayId>:<índice>` |

**Sem trading (REGRA):** moedas de bot não circulam. O risco econômico do farm automatizado fica restrito à própria conta
e à ocupação da arena.

## 11. Implementável agora × dependente de conteúdo futuro

| Agora (sem conteúdo do dono além de valores provisórios) | Depende de conteúdo ou fase futura |
|---|---|
| TimeService, calendário, `jumpClock`, exceções | Eventos comemorativos reais (datas) |
| Seções do perfil e `exchange` | Contratos semanais e Weekly Blessing (Fase 8) |
| Consumíveis (12 poções, regras, teto, tempo online) | Modificadores (Fase 4) |
| `GainModifiers` em moedas, XP, drop e MXP | Fortune em drops de Enhanced, Ascended e Guardião (as categorias ainda não existem) |
| Mercador permanente (HUB com tag; o objeto do mapa é do dono) | Pistas e informações (Fase 9), oferendas e rituais (Fases 7 e 9) |
| Mercador viajante (slot, estoque, notificação, sorteio de local por tag) | Pontos `MerchantSpot` no mapa real (dono) e NPC definitivo |
| Diárias com o motor completo e catálogo provisório em DevMode | Catálogo oficial das diárias (dono, B3) |
| Ciclo e cristal do dia 7 | Drops raros de cristal (taxas ABERTAS) |
| Nova fórmula de moedas (se aprovada) | Valores finais com telemetria |
| Novos preços do reroll (Desktop, se aprovados) | Awakening (Fase 9): o TimeService já entrega as edições |

## 12. Testes exigidos (harness; MCP só no universo 10776742534)
- **TimeService:**
  - IDs nos exemplos da 3.2;
  - viradas de dia, semana (segunda 00h) e slot de 4 h, com `jumpClock`;
  - janela de 30 min;
  - domingo e exceções;
  - nada depende de `os.date`;
  - `onBoundary` uma vez por limite.
- **Perfil:**
  - seções novas em perfil V4 antigo (vazias);
  - reparo de lixo;
  - servidor antigo preserva as seções;
  - `exchange` atômico em cada falha.
- **Consumíveis:**
  - ativação e recusa sem gasto (`StrongerActive`, `DurationCap`, `NotPersistent`);
  - extensão e conversão por valor;
  - tempo só online, inclusive no HUB;
  - preservado ao sair;
  - teto de ganho;
  - bônus aplicado só onde a 4.3 manda;
  - Fortune limitada a 1 sem mexer no pity.
- **Mercador:**
  - estoque diário com virada;
  - janela do viajante;
  - oferta igual em dois servidores falsos;
  - estoque preservado ao trocar de servidor;
  - preço do config;
  - duplo clique;
  - proximidade;
  - notificação sem local.
- **Diárias:**
  - geração determinística (reentrada e troca de servidor);
  - filtros e restrições;
  - avanço simultâneo;
  - concessão automática única;
  - 3 de 4 contam o dia, e a quarta só dá a dela;
  - ciclo com 2 faltas e reinício na 3ª;
  - offline longo;
  - reset online;
  - estágio fixado;
  - catálogo alterado;
  - sessão sem salvamento.
- **Remotes:** argumentos hostis, limite de taxa e classificação em `Remotes.spec`.
- **Simulação:** `Simulation.spec`, já existente.
- **MCP:** compra, uso, contagem regressiva, notificação, virada simulada pelo painel. É **TESTE MANUAL** para tudo que
  é interface.

## 13. Decisões do dono

**Bloqueiam a etapa indicada:**

| # | Decisão | Proposta do CLI | Bloqueia |
|---|---|---|---|
| B1 | Fórmula de moedas por categoria | `Scale` 0,5 e `CategoryMult` 1/10/30/45; End otimizado com bônus | C-A |
| B2 | Recompensas das diárias e do ciclo: concessão automática ou resgate manual | automática, com recibo | D-A |
| B3 | Catálogo das diárias (modelos e alvos por estágio) | modelos da 7.1, catálogo provisório em DevMode até o oficial | catálogo oficial da D-A |
| B4 | Regras de poção: extensão, substituição por conversão de valor, recusa da mais fraca, teto de 120 min, teto de ganho | como na 5.2 e na 5.3 | B-A |
| B5 | Preços (poções, estoque diário 2/tipo, viajante 3 ofertas × 1) e reroll | 5.5, 6.1, 6.2, 4.4 | S-A e R-A (valores provisórios aceitáveis) |
| B6 | Onde cada bônus se aplica | só recompensa de combate (4.3) | B-A |

**Não bloqueiam (adotadas por padrão, podem ser revistas):**
- seções `daily`, `boosts` e `shop` sem V5;
- local e oferta do viajante iguais em todos os servidores;
- ciclo começa no primeiro dia concluído;
- dia parcialmente concluído é falta;
- proximidade como barreira de compra;
- recompensas da Wealth e da Blessing somadas.

## 14. Histórico

| Data | Mudança |
|---|---|
| 2026-11-19 | Rascunho do CLI: TimeService, economia, consumíveis, mercadores, diárias, persistência, simulação, exploits, divisão de trabalho e decisões B1–B6 |
