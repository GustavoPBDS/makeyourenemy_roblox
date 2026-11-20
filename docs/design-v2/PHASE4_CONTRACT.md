# Contrato da Fase 4: integração Desktop × CLI (bosses, categorias, contribuição, cargas)

- **Estado:** **PRONTO PARA CONGELAR** (2026-11-20). Ainda não está congelado: isso é decisão do dono.
- **Base:** `gameplay` `4c67377`. Arquitetura em `PHASE4_ARCHITECTURE.md`, com as decisões D1–D11 aprovadas em 2026-11-20.
- **Marcas:**
  - REGRA: decisão do dono.
  - PROPOSTA: desenho técnico.
  - PROVISÓRIO: valor que ainda pode mudar.
  - ABERTO: depende do dono.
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
| Remotes | `default.project.json` + `Main.server` + `Remotes.spec`, só se o `PreviewBoss` for aprovado (seção 3.3) |

### 2.2 CLI (`content`)

| Área | Arquivos |
|---|---|
| Escala | `server/EncounterScaling` |
| Regras de arena compartilhadas | `Config/GameConfig` (blocos `Arena.Categories`, `Arena.JoinWindow`, multiplicadores) |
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

### 3.3 Prévia da personalidade (D11): `PreviewBoss`

- **Por que um remote novo:** a prévia precisa do resultado da seção 5.3 da arquitetura (os rótulos), e os pesos só
  existem no servidor. Ela não dá para calcular no cliente.
- **Proposta:** um `RemoteFunction` **somente de leitura** `PreviewBoss(familyId, setup)`:
  - valida como o `CreateBoss`, sem reserva, consumo nem commit;
  - devolve só `{ dominant, secondary? }`;
  - rate limit de 1 pedido a cada 0,5 s por jogador.
- **Classificação:** `Remotes.spec`, categoria de leitura. Exige reiniciar o `rojo serve`.
- **Quando entra:** etapa 4.C.
- **Alternativa sem remote novo:** um `dryRun` no `CreateBoss`. Mistura leitura com ação, e por isso não é a recomendação.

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
- `DamageDealt` continua significando **vida removida do boss**: o dano ao escudo **não** gera `DamageDealt` (ABERTO C1).

`CombatFacts.Capabilities` ganha `Targeting`, `BossShield` e `Mechanic`. Cada um vira `true` só quando a função real
existir.

### 4.3 `EndReason`

| `endReason` | Quando | `result` atual | Falha do servidor? (D10) |
|---|---|---|---|
| `Victory` | boss derrotado | `Victory` | não |
| `Wipe` | todos morreram | `Wipe` | não |
| `EmptyTimeout` | arena vazia por `EmptyTimeout` | `Ended` | não |
| `AdminEnded` | `forceEnd` pelo Owner Panel | `Ended` | não (ABERTO R2) |
| `BossLost` | modelo do boss removido sem morte validada (queda no vazio, remoção externa) | `Ended` | **sim** (ABERTO R1, confirmar) |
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

- `settle` devolve as cargas **só** quando `endReason ∈ { ServerShutdown, InternalError, BossLost }`. A lista é fechada
  e está em config. `BossLost` ainda precisa da confirmação R1.
- `Victory`, `Wipe`, `EmptyTimeout`, abandono pelo invocador, curta duração e ausência de dano **nunca** reembolsam.

**Recuperação depois de queda do servidor (PROPOSTA; o mecanismo é do CLI):**
- `consume` grava as cargas como **pendentes** sob `encounterKey`, na mesma escrita do perfil, e pede `requestSave`.
- `settle` encerra a pendência: consumo definitivo ou reembolso.
- Uma pendência encontrada **no carregamento do perfil** significa que o servidor dono do encontro morreu antes do
  `settle`. O session lock garante um único servidor. Nesse caso há reembolso e log.
- Se o invocador sair durante a luta, a pendência é fechada como consumida antes do salvamento final, porque abandono
  não reembolsa.
- No `BindToClose`, as pendências de encontro ativo viram reembolso.
- A ordem entre `ArenaService` e `PlayerDataService` no desligamento é responsabilidade do CLI.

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
JoinWindow = 15, -- segundos (REGRA D8); início e retorno: ABERTO J1/J2
```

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
- janela de entrada;
- `consume` chamado só depois do `Boss.new` com sucesso, e `settle` em toda saída;
- RewardService chamado com o mesmo `config` independentemente da personalidade.

**CLI (harness):**
- `compute` / `soloHealth` com `nil` idênticos aos de hoje;
- multiplicadores por categoria;
- teto pelo nível e bônus ≤ 15%;
- elegibilidade obrigatória;
- recompensa igual entre personalidades;
- idempotência de `consume` e `settle`;
- reembolso só na lista fechada;
- recuperação de pendência no carregamento;
- abandono sem reembolso;
- migração do perfil.

**Integração (MCP, testar2):**
- luta Enhanced e Ascended com convidado de nível baixo;
- convidado recebe recompensa limitada pelo nível;
- consumo de carga;
- desligamento simulado só em place de teste;
- nada com os DataStores do jogo publicado.

## 13. Questões abertas

| # | Questão | Recomendação |
|---|---|---|
| D7-b | StormCrown/StormCall: Wind ou Fire/Lightning | Wind puro |
| J1 | Início da janela de 15 s | quando o encontro fica `Active` |
| J2 | Retorno de quem já participava | permitido, com `DeathReturnCooldown`; a janela só limita a primeira entrada |
| R1 | `BossLost` como falha do servidor | sim, com log `Log.warn` |
| R2 | `AdminEnded` reembolsa? | não por padrão |
| C1 | Dano ao escudo conta para Mastery e missões (`DealDamage`)? | não; continua só contribuição e ameaça |
| P1 | `PreviewBoss` (remote novo de leitura) ou `dryRun` no `CreateBoss` | `PreviewBoss` |
| O1 | Dono do `GameConfig.luau` na Fase 4 | CLI (seção 8) |

## 14. Histórico

| Data | Mudança |
|---|---|
| 2026-11-20 | Criado a partir das decisões D1–D11 aprovadas (Desktop, `gameplay`). Estado: pronto para congelar. |
