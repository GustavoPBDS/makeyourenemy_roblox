# Contrato da Fase 4: integração Desktop × CLI (bosses, categorias, contribuição, cargas)

- **Estado:** **CONGELADO** em 2026-11-20.
  - O dono aprovou D1–D11, os oito pontos que estavam em aberto e a regra de dano bruto uniforme.
  - A etapa 4.A espera o CLI integrar este contrato e a correção de segurança da seção 5.1.
- **Base:** `gameplay` `4c67377`. Arquitetura em `PHASE4_ARCHITECTURE.md` (decisões e lista de regras × coeficientes na
  seção 14).
- **Marcas:**
  - REGRA: regra definitiva do dono.
  - PROPOSTA: desenho técnico aprovado; o formato pode ser refinado na implementação, respeitando as regras.
  - PROVISÓRIO: coeficiente sujeito a calibração.
- **Mudanças neste contrato:**
  - Valores PROVISÓRIO mudam sem nova aprovação.
  - Formatos, APIs e REGRAS exigem decisão do dono e uma linha no histórico (seção 14).
- **Nada aqui está implementado.**

## 1. Princípios

1. **Um dono por arquivo de cada vez.**
   - Os arquivos compartilhados de dados, economia e recompensa ficam com o CLI.
   - Brain, corpo, arena e combate ficam com o Desktop.
   - Quando um lado precisa de algo no arquivo do outro, quem entrega é o dono, na própria fundação.
2. **Fatos aditivos.** Nenhum campo existente de fato ou do ledger muda de significado.
3. **O servidor decide tudo.** O cliente não informa categoria efetiva, contribuição, recompensa, carga nem
   personalidade.
4. **A personalidade nunca toca a recompensa (REGRA D2).** O `RewardService` não lê nenhum campo de personalidade.
5. **Pesos de personalidade só no servidor (REGRA D11).** Nenhuma resposta ao cliente comum leva pesos, vetores ou
   porcentagens.
6. **Dano bruto uniforme (REGRA).** Nenhum dano do boss depende da defesa de quem o recebe (seção 5.1).

## 2. Divisão de trabalho e arquivos

### 2.1 Desktop (`gameplay`)

| Área | Arquivos |
|---|---|
| Brain e corpo | `server/BossBrain/*`, `server/BossBody/*`, `server/BossBrainConfig`, `Config/BossBrain`, `Config/BodyTypes`, `Config/BodyFamilies` |
| Modificadores (comportamento) | `server/BossModifiers/*`, `server/ArenaHazards`, `Config/BossModifiers` (catálogo, `avoid`, requisitos) |
| Boss e combate | `server/Boss`, `BossAbilityService`, `BossBuilder`, `BossAppearance`, `Config/BossAbilities`, `Config/Items` (campos de elemento e vertente) |
| Arena | `server/ArenaService` (`setup`, gate de criação, janela, chamadas às APIs do CLI, `endReason`) |
| Fatos | `server/Combat/CombatFacts`, `server/Combat/EncounterLedger` |
| Cliente e admin | `client/UI/*` (Boss Gate, BossBar), `client/Vfx/Effects/*`, `server/Admin/ArenaActions`, `client/OwnerPanel.client` |
| Remotes | `default.project.json` + `Main.server` + `Remotes.spec`, para o `PreviewBoss` (aprovado, seção 3.3) |

### 2.2 CLI (`content`)

| Área | Arquivos |
|---|---|
| Escala | `server/EncounterScaling` |
| Regras de arena compartilhadas | `Config/GameConfig` (**dono exclusivo nesta fase**, REGRA O1): `Arena.Categories`, `Arena.JoinWindow`, multiplicadores |
| Recompensa | `server/RewardService`, `server/RewardConfig` (por nível, bônus ≤ 15%, bônus de modificador, `Drops`) |
| Contribuição | fórmula A5 e elegibilidade (módulo do CLI) |
| Persistência | `server/Data/ProfileSchema`, `server/PlayerDataService`, serviço de cargas (`ModifierCharges`) |
| Conteúdo | `Config/Daily`, `Config/Quests` (revisão do D7) |

## 3. O que o Desktop expõe

### 3.1 `boss.config` (servidor; leitura para o CLI)

| Campo | Tipo | Hoje | Fase 4 |
|---|---|---|---|
| `familyId`, `itemIds`, `element`, `maxHealth`, `damage`, `speed`, `abilityIds` | — | existem | sem mudança |
| `category` | `"Standard" \| "Enhanced" \| "Ascended"` | ausente (o código usa `or "Standard"`) | sempre presente |
| `modifierIds` | `{ string }` | ausente | sempre presente (vazio sem modificadores) |
| `bodyType` | `string` | ausente | sempre presente (`"Humanoid"`) |
| `summonerUserId` | `number` | (`boss.owner`) | presente |
| `personality` | — | — | **não** fica no `config`; vive em `boss.brain` (servidor) e o CLI não lê |

`boss.encounter = { id, key, kind, category }` já existe e não muda.

### 3.2 `CreateBoss` (mesmo remote, argumento opcional)

```
CreateBoss(familyId: string, itemIds: { string }, setup: Setup?)
Setup = {
	category: "Standard" | "Enhanced" | "Ascended"?,   -- nil = Standard
	modifierIds: { string }?,                            -- distintos, conhecidos, compatíveis, requisitos atendidos
	parts: { [role: string]: string }?,                  -- peças por papel do tipo (futuro)
}
```

**Validação no servidor, nesta ordem, sem yield antes do commit:**
1. Tipos.
2. Chaves desconhecidas → `InvalidSetup`.
3. Família e itens (regras atuais).
4. Nível do invocador ≥ `Arena.Categories[category].createLevel` → senão `CategoryLocked`.
5. `#modifierIds ≤ maxModifiers` → senão `TooManyModifiers`.
6. Catálogo e compatibilidade → `InvalidModifier` / `IncompatibleModifiers`.
7. `ModifierCharges.canConsume` → `NoCharges`.
8. Peças: enquanto não existir inventário de peças, `parts` precisa ser nil ou vazio → senão `PartsUnavailable`.

**Resposta:**
- `{ ok = true, boss = BossBuilder.publicView(config) }`.
- É uma **projeção pública**: elemento, família, itens, categoria, modificadores e os rótulos de personalidade
  (`dominant`, `secondary?`).
- **Mudança aprovada por este contrato:** hoje a resposta devolve o `config` cru. A projeção impede que dados do
  servidor vazem.

### 3.3 Prévia da personalidade (D11): `PreviewBoss` (REGRA P1, aprovado)

- **Por que um remote novo:** a prévia precisa do resultado da seção 5.3 da arquitetura (os rótulos), e os pesos só
  existem no servidor. Ela não dá para calcular no cliente.
- **Forma:** `RemoteFunction` **somente de leitura** `PreviewBoss(familyId, setup)`.
  - Valida como o `CreateBoss` (tipos, chaves desconhecidas, família, posse das peças), sem reserva, consumo, commit nem
    escrita de dado.
  - Devolve só `{ ok = true, dominant, secondary? }` ou `{ ok = false, reason }`.
  - Rate limit de 1 pedido a cada 0,5 s por jogador (PROVISÓRIO). Recusas por excesso viram log de debug.
- **Classificação:** `Remotes.spec`, categoria de leitura. Exige reiniciar o `rojo serve`.
- **Quando entra:** etapa 4.C.

### 3.4 Atributos do modelo do boss (replicados)

| Atributo | Situação |
|---|---|
| `OwnerUserId`, `Element`, `Damage`, `FamilyId`, `EncounterId` | já existem |
| `Category` | novo |
| `PersonalityDominant`, `PersonalitySecondary` | novos; ids de rótulo, sem pesos |

## 4. Fatos de combate (Desktop → CLI)

O contexto comum de todo fato não muda: `factId`, `encounterKey`, `category`, `kind`, `encounterKind`, `abilityId`,
`element`, `derived`, `target`, `soloHealth`, `at`.

### 4.1 Campos novos em fatos existentes

| Fato | Campo novo | Significado |
|---|---|---|
| `PlayerDamaged` | `bossCastId: number` | id crescente da execução de ataque do boss (o ataque básico também tem) |
| | `intended: boolean` | o jogador estava entre os alvos escolhidos daquela execução |
| | `bossAbilityOrigin: "Item" \| "Body" \| "Modifier" \| "Basic"` | de onde veio o ataque |
| `Dodged` | `bossCastId`, `intended` | iguais aos de cima |
| `EncounterEnded` | `endReason: EndReason` | ver 4.3; o `result` atual (`Victory` / `Wipe` / `Ended`) continua igual |

### 4.2 Fatos novos

| Fato | Autor (`Player` do `GameEvents`) | Campos | Quando |
|---|---|---|---|
| `BossTargeted` | o jogador escolhido como alvo | `bossCastId`, `bossAbilityId`, `bossAbilityOrigin` | um por alvo, quando o telegraph definitivo é enviado. Preparações (*tells*) não geram |
| `BossShieldDamaged` | quem acertou o escudo | `amount` (absorvido pelo escudo, sem excesso), `normalized = amount / soloHealth`, `shieldId`, `modifierId`, `broke: boolean` | cada golpe que reduz um escudo de Absorption |
| `MechanicResolved` | quem resolveu | `mechanicId` (ex.: `"AbsorptionBreak"`, `"CounterPostureBreak"`), `modifierId` | quando um jogador resolve uma mecânica de modificador |

**Garantias:**
- `BossTargeted` chega antes de qualquer `PlayerDamaged` ou `Dodged` do mesmo `bossCastId`.
- No máximo 1 `BossTargeted` e 1 `Dodged` por `(bossCastId, jogador)`.
- `PlayerDamaged` pode se repetir no mesmo `bossCastId` (Barrage).
- `DamageDealt` continua significando **vida removida do boss**. O dano ao escudo **não** gera `DamageDealt` (REGRA C1):
  - conta para a contribuição (A5 / `share`) e para o Threat;
  - **não** conta para a Mastery natural (`MasterySources`) nem para as missões normais de dano (`DealDamage` em
    `ObjectiveTypes`), que continuam lendo só `DamageDealt`;
  - nenhum consumidor do CLI assina `BossShieldDamaged` para Mastery ou missões.

`CombatFacts.Capabilities` ganha `Targeting`, `BossShield` e `Mechanic`. Cada um vira `true` só quando a função real
existir.

### 4.3 `EndReason`

| `endReason` | Quando | `result` atual | Falha do servidor? (D10) |
|---|---|---|---|
| `Victory` | boss derrotado | `Victory` | não |
| `Wipe` | todos morreram | `Wipe` | não |
| `EmptyTimeout` | arena vazia por `EmptyTimeout` | `Ended` | não |
| `AdminEnded` | `forceEnd` pelo Owner Panel | `Ended` | não (REGRA R2) |
| `BossLost` | modelo do boss removido sem morte validada (queda no vazio, remoção externa) | `Ended` | **sim** (REGRA R1) |
| `ServerShutdown` | o servidor fecha com o encontro ativo | — | **sim** |
| `InternalError` | erro capturado na fronteira do encontro (Brain, modificador) que encerra a luta | `Ended` | **sim** |

Hoje todos os fins sem vitória e sem wipe viram `Ended`. A separação dos motivos é da etapa 4.D.

### 4.4 Ledger (`EncounterLedger.get` / `close`)

| Campo novo | Conteúdo |
|---|---|
| `attacksDrawn` | quantidade de `BossTargeted` recebidos |
| `attention` | segundos como foco do boss enquanto **não ocioso** (`presence.lastActive`, mesma regra da escala) |
| `shieldDamage` | soma de `BossShieldDamaged.normalized` |
| `mechanics` | `{ [mechanicId]: quantidade }` |

O snapshot de entrada (`join`) já traz `power`, `level`, `totalPower` e `category`.

### 4.5 Contribuição: regra de transição

- **Até a A5 do CLI existir:** o `share` do `ArenaService` (5%) soma o dano ao escudo, normalizado pela vida máxima
  daquele momento, com a mesma conta do dano à vida.
- **Quando a A5 existir:** o `ArenaService` troca o teste de `share` por `Contribution.isEligible(encounterKey, userId)`
  (API do CLI, seção 6).

## 5. Escala por categoria (CLI → Desktop)

```
EncounterScaling.compute(totalPower: number, category: string?) -> (healthMult, damageMult)   -- nil = Standard
EncounterScaling.soloHealth(baseHealth: number, player: Player?, category: string?) -> number
```

- Funções puras, sem yield.
- Com `category = nil` ou `"Standard"`, o resultado é idêntico ao de hoje.
- O Desktop passa `boss.config.category` no `applyScaling` e no `CombatFacts`, na etapa 4.D.
- Os números são do CLI.

### 5.1 Dano bruto uniforme (REGRA; correção de segurança do CLI antes da 4.A)

**Rejeitado por completo:** escalar o dano do boss pela defesa individual dos jogadores. Saem o fator defensivo
individual e o expoente β = 0,3.

| Regra | Consequência no código |
|---|---|
| O mesmo ataque tem o mesmo dano bruto para todos os alvos nas mesmas condições de execução | `dano bruto = config.damage × ability.damageMult × boss.damageMult` no instante da resolução, calculado uma vez por execução e igual para cada alvo |
| A defesa só reduz o dano **efetivo** de quem a tem | a redução acontece só em `CombatService.damagePlayer` → `StatFormulas.incomingDamage` (DR); barreiras e proteções futuras também entram no alvo, nunca no boss |
| O investimento em defesa nunca aumenta o dano bruto do boss | `damageMult` (`EncounterScaling.compute`) não usa nenhum atributo defensivo: nem fator por alvo, nem o termo `survival ^ SurvivalWeight` do poder. Se a sobrevivência um dia entrar no poder, só pode afetar a vida (`healthMult`) |
| O BossBrain adapta estratégia, nunca compensa defesa com dano | invariante I6/I12 da arquitetura; o Brain não escreve em `damageMult` nem no dano de execução |

**Assinatura que separa as duas partes:** `compute` recebe o poder ofensivo do grupo para o dano. A forma exata é do
CLI, desde que o dano não leia atributo defensivo.

**Testes obrigatórios:**
- **CLI:**
  - mudar a DR, a vida máxima ou qualquer atributo defensivo de um participante não muda o `damageMult`;
  - não existe nenhum fator por alvo.
- **Desktop:**
  - dois alvos com DR diferentes, atingidos pela mesma execução, têm o mesmo `amount + prevented` em `PlayerDamaged`.

**Estado em `gameplay` `4c67377`:**
- Hoje não há fator por alvo, e o `SurvivalWeight` é 0.
- O fator β = 0,3 não existe nesta branch: é trabalho do CLI, que remove a dependência na própria branch.
- A 4.A só começa depois dessa correção integrada.

## 6. Recompensa e contribuição (CLI)

- **Ponto de entrada (sem mudança):**
  - `RewardService.grantBossDefeat(player, boss)`, chamado pelo `ArenaService` uma vez por jogador elegível.
  - O evento `BossDefeated` continua saindo de lá.
- **Recompensa por nível (REGRA D8; fórmula do CLI):**
  - `rewardCategory = min(boss.config.category, maior categoria que o nível do jogador permite criar)`.
  - Bônus de até 15% (definido pelo CLI).
  - **Recomendação:** usar o nível do snapshot de entrada no ledger, para que subir de nível no meio da luta não mude
    a conta.
- **Elegibilidade (REGRA):**
  - A contribuição é obrigatória.
  - API para o Desktop: `Contribution.isEligible(encounterKey: string, userId: number) -> boolean`.
  - Lê o ledger fechado, que já está disponível quando `finishEncounter` roda.
- **Bônus de modificador (REGRA D10):**
  - Para todos os participantes elegíveis.
  - Valores por tier em `RewardConfig` (CLI). O `RewardService` lê `boss.config.modifierIds` e o tier do
    `Config/BossModifiers`.
  - O hook `bossConfig.xpMultiplier` atual pode ser substituído.
- **Proibido:** ler `boss.brain`, a personalidade ou os rótulos. Teste do CLI: duas personalidades com o mesmo `config`
  dão a mesma recompensa.

## 7. Cargas de modificador (CLI; regras D10)

### 7.1 API

```
ModifierCharges.count(player, modifierId) -> number
ModifierCharges.canConsume(player, modifierIds) -> (boolean, string?)          -- sem yield; usado na validação do summon
ModifierCharges.consume(player, modifierIds, encounterKey) -> boolean           -- idempotente por encounterKey
ModifierCharges.settle(player, encounterKey, endReason: EndReason) -> ()        -- idempotente
```

### 7.2 Momento (Desktop, `ArenaService.summon`)

```
validação (canConsume) → commit da reserva → Boss.new (yield)
  ├─ falhou (SpawnFailed) → nada consumido
  └─ sucesso → consume(...) antes de o Brain agir (dentro do StartDelay)
        ├─ true  → modificadores anexados
        └─ false → modificadores retirados do encontro (log MODIFIER_CHARGE_FAILED); luta segue sem eles e sem o bônus
fim do encontro → settle(summoner, encounterKey, endReason)
```

### 7.3 Reembolso: só por falha comprovada (REGRA)

**Quando há reembolso:**
- `settle` devolve as cargas **só** quando `endReason ∈ { ServerShutdown, InternalError, BossLost }` (lista fechada,
  em config).
- `Victory`, `Wipe`, `EmptyTimeout`, `AdminEnded` (encerramento normal pelo Owner Panel), abandono pelo invocador,
  curta duração e ausência de dano **nunca** reembolsam.

**Prova de falha (REGRA):**
- Só conta como prova um `settle` chamado pelo servidor que **observou** a falha, com o motivo registrado:
  - `BindToClose` com o encontro ativo;
  - erro capturado na fronteira do encontro;
  - boss removido sem morte validada.
- **Um consumo pendente não é prova automática de falha.**

**Registro e recuperação (PROPOSTA; o mecanismo é do CLI):**
- `consume` grava por `encounterKey` `{ modifierIds, state = "consumed", at }` na mesma escrita que desconta as cargas
  e pede `requestSave`.
- `settle` muda o estado para `"settled"` ou `"refunded"`. Repetir a chamada não tem efeito.
- O registro é limitado aos N encontros mais recentes (PROVISÓRIO 20).
- Um registro ainda em `"consumed"` no **carregamento do perfil** (o servidor caiu sem chegar a `settle`) é **situação
  ambígua**:
  - é fechado como `"settled"`, sem reembolso;
  - gera `Log.warn("MODIFIER_CHARGE_UNSETTLED", ...)`;
  - a recuperação é idempotente: fechar duas vezes não muda nada, e nunca reembolsa.
- Se o invocador sair durante a luta, o estado continua `"consumed"`, e o `settle` do fim do encontro fecha sem
  reembolso. Se o servidor cair depois disso, vale a regra de situação ambígua.
- **Desligamento:** no `BindToClose`, o `settle(..., "ServerShutdown")` do encontro ativo precisa ser gravado antes do
  salvamento final. Essa ordem é responsabilidade do CLI. Se não der tempo de gravar, o caso fica ambíguo e não há
  reembolso.

### 7.4 Dados

- Recurso empilhável por modificador.
- Pacotes de Common 5, Advanced 3, Special 1 usos (REGRA).
- Como os pacotes são obtidos (loja, recompensa) é economia do CLI.
- Campo novo no perfil: `ProfileSchema` + `PlayerData.spec`, seguindo `docs/PERSISTENCE.md`.

## 8. Configuração compartilhada (CLI entrega; Desktop lê)

```lua
-- Config/GameConfig.luau, bloco Arena (dono: CLI durante a Fase 4)
Categories = {
	Standard = { createLevel = 1,  maxModifiers = 1 },
	Enhanced = { createLevel = 30, maxModifiers = 2 },
	Ascended = { createLevel = 60, maxModifiers = 3 },
},
JoinWindow = 15, -- segundos (REGRA D8), contados a partir de o encontro entrar em Active (J1)
```

**Janela (Desktop, `ArenaService`):**
- A primeira entrada de um UserId no encontro só é aceita até `JoinWindow` segundos depois de `Active` (J1).
- Quem já foi admitido (registro por UserId e por encontro) volta depois da janela, após morte ou reconexão, com as
  regras de retorno atuais (`DeathReturnCooldown`, travas) (J2).
- Recusa por janela vencida: aviso `JoinClosed` ao jogador. É rejeição esperada, então o log é de debug.

- Os orçamentos de pressão, as fases e os tetos de `avoid` ficam em `Config/BossBrain` (Desktop).
- Os multiplicadores de HP e de dano ficam no `EncounterScaling` e no `GameConfig.Arena` (CLI).

## 9. Impactos do D7 (MagmaHeart → Earth/Lava) que o CLI precisa avaliar

| Item | Efeito | Ação sugerida |
|---|---|---|
| `RewardConfig.Drops.MagmaHeart = { elements = { "Fire" } }` | Um boss com MagmaHeart e sem outro item de Fire deixa de dropar MagmaHeart para convidados | Decidir se passa a `{ "Fire", "Earth" }` |
| `RewardConfig.Drops.ShadowFang = { elements = { "Light", "Earth" } }` | Bosses com MagmaHeart passam a poder dropar ShadowFang | Aceitar ou ajustar |
| `Config/Daily`: `DefeatBoss` com `element = "Earth"` | Passa a contar bosses com MagmaHeart (`BossDefeated.elements` inclui o elemento dos itens) | Aceitar ou ajustar |
| `tools/sim/economy_params` | Usa só ids | Nenhuma |
| Mastery e ledger por elemento | Usam a skill do jogador | Nenhuma |

A mudança de dados (`Config/Items`, `Config/BossAbilities`) é do Desktop, na 4.D, só depois de o CLI responder a estes
três itens.

## 10. Peças corporais (futuro; não faz parte da Fase 4)

| Parte | Dono |
|---|---|
| Inventário de peças: `PartInventory.owns(player, partId)` e persistência | CLI |
| Catálogo público `Config/BodyParts`: `bodyType`, papel, `guardianId`, asset | Desktop |
| Perfis de autoria dos Guardiões | Desktop (`server/BossBrainConfig`) |

O `setup.parts` do `CreateBoss` só é aceito quando esse inventário existir.

## 11. Sequência e gates

| Ordem | Entrega | De → para | Necessária para |
|---|---|---|---|
| 1 | Fatos e ledger da seção 4 | Desktop → CLI | A5 (pode correr cedo, etapa 4.B) |
| 2 | `Arena.Categories`, `Arena.JoinWindow` | CLI → Desktop | 4.D |
| 3 | `compute` / `soloHealth` com categoria | CLI → Desktop | 4.D |
| 4 | Recompensa por nível + `Contribution.isEligible` | CLI | 4.D (pode usar o `share` até a A5) |
| 5 | Resposta aos impactos do D7 (seção 9) | CLI → Desktop | mudança de dados do D7 na 4.D |
| 6 | `ModifierCharges` + pacotes | CLI → Desktop | 4.E |
| 7 | `endReason` + chamadas de `consume` e `settle` | Desktop → CLI | 4.E |

## 12. Testes por lado

**Desktop (harness):**
- formato e unicidade dos fatos da seção 4;
- ordem `BossTargeted` → `PlayerDamaged`/`Dodged`;
- tells sem fato nem dano;
- `endReason` em cada saída;
- validação do `setup` (cada código de recusa);
- `CreateBoss` com `setup = nil` igual ao de hoje;
- projeção pública sem pesos;
- janela de entrada: primeira entrada até 15 s após `Active`; retorno de admitido após morte ou reconexão;
- `consume` chamado só depois do `Boss.new` com sucesso, e `settle` em toda saída com o `endReason` certo;
- RewardService chamado com o mesmo `config` independentemente da personalidade;
- dano bruto uniforme: a mesma execução contra dois alvos com DR diferentes dá o mesmo `amount + prevented`;
- dano ao escudo sem `DamageDealt`;
- `PreviewBoss`: sem escrita, mesmas recusas do `CreateBoss`, rate limit.

**CLI (harness):**
- `compute` / `soloHealth` com `nil` idênticos aos de hoje;
- `damageMult` sem atributo defensivo (seção 5.1);
- multiplicadores por categoria;
- teto pelo nível e bônus ≤ 15%;
- elegibilidade obrigatória;
- recompensa igual entre personalidades;
- idempotência de `consume` e `settle`;
- reembolso só na lista fechada;
- registro ainda `"consumed"` no carregamento fechado sem reembolso, de forma idempotente;
- `AdminEnded` sem reembolso;
- abandono sem reembolso;
- migração do perfil.

**Integração (MCP, testar2):**
- luta Enhanced e Ascended com convidado de nível baixo;
- convidado recebe recompensa limitada pelo nível;
- consumo de carga;
- desligamento simulado só em place de teste;
- nada com os DataStores do jogo publicado.

## 13. Decisões fechadas (2026-11-20)

| # | Decisão (REGRA) | Seção |
|---|---|---|
| D7-b | StormCrown e StormCall permanecem Wind puro | 9 (sem mudança de dados) |
| J1 | A janela de 15 s começa quando o encontro entra de fato em `Active` | 8 |
| J2 | Admitidos voltam após morte ou reconexão, com as regras de retorno atuais | 8 |
| R1 | `BossLost` é falha comprovada | 4.3, 7.3 |
| R2 | `AdminEnded` não reembolsa | 4.3, 7.3 |
| C1 | Dano ao escudo: contribuição e Threat; não conta para Mastery natural nem para missões normais de dano | 4.2 |
| P1 | `PreviewBoss` somente leitura, validado, com rate limit | 3.3 |
| O1 | `GameConfig.luau` é exclusivo do CLI nesta fase | 2.2, 8 |
| — | Consumo pendente não prova falha; recuperação idempotente, sem reembolso em caso ambíguo | 7.3 |
| — | Dano bruto uniforme; sem fator defensivo individual nem β = 0,3 | 5.1 |

**Pendências do CLI antes da 4.A:**
1. integrar este contrato;
2. a correção de segurança da seção 5.1.

As demais entregas seguem a ordem da seção 11.

## 14. Histórico

| Data | Mudança |
|---|---|
| 2026-11-20 | Criado a partir das decisões D1–D11 aprovadas (Desktop, `gameplay`). Estado: pronto para congelar. |
| 2026-11-20 | **Congelado.** <ul><li>Pontos D7-b, J1, J2, R1, R2, C1, P1 e O1 aprovados.</li><li>Recuperação de cargas sem reembolso automático em caso ambíguo (7.3).</li><li>Regra nova de dano bruto uniforme, com a rejeição do fator defensivo individual e do β = 0,3 (5.1).</li><li>A 4.A espera a integração do CLI.</li></ul> |
