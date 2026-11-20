# Contrato da Fase 4: contrato técnico único Desktop × CLI (bosses, categorias, contribuição, recompensas, cargas)

- **Estado:** **CONGELADO E INTEGRADO** em 2026-11-20, na `integration`.
  - Desktop: D1–D11, os oito pontos que estavam em aberto e a regra de dano bruto uniforme.
  - CLI: decisões D1–D13 da proposta técnica e N1–N9 (rodadas 2 e 3).
  - Esclarecimentos do dono depois do relatório final do Desktop (13.2).
- **Precedência:** este contrato prevalece sobre `PHASE4_ARCHITECTURE.md` (Desktop) e
  `PHASE4_TECHNICAL_PROPOSAL_2026-11-20.md` (CLI, seções 11 e 12), que ficam como fundamentação. Números em
  `SIMULATION_PHASE4_2026-11-20.md` e `SIMULATION_PHASE4_ROUND2_2026-11-20.md`.
- **Marcas:**
  - REGRA: regra definitiva do dono.
  - PROPOSTA: desenho técnico aprovado; o formato pode ser refinado na implementação, respeitando as regras.
  - PROVISÓRIO: coeficiente sujeito a calibração.
  - PENDENTE: decisão do dono ainda não tomada (13.3).
- **Mudanças neste contrato:**
  - Valores PROVISÓRIO mudam por calibração, dentro das regras, sem nova aprovação, **desde que** não alterem
    significativamente progressão, economia ou experiência de combate. Nesse caso, vão ao dono antes.
  - Formatos, APIs e REGRAS exigem decisão do dono e uma linha no histórico (seção 14).
- **Implementado:** só a correção de segurança da tolerância de cooldown (5.3) e a guarda do `damageMult` (5.1). Nada mais
  da Fase 4.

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
7. **Defesa nunca aumenta o dano do boss (REGRA).** Nenhum componente defensivo, individual ou coletivo (vida, DR,
   barreiras, autocura, escudos de aliados, poder defensivo), entra no dano bruto, no `damageMult` ou no `Kd`.
8. **Inativo não participa (REGRA N5).** Quem ainda não fez a primeira ação relevante não conta na escala, não é alvo,
   não bloqueia projéteis, não protege aliados e não gera nem recebe benefício de contribuição (seção 5.2).
9. **Recompensa pela categoria acessível (REGRA N3).** O nível só limita **criar**; quem participa acima do próprio acesso
   recebe a referência da maior categoria que pode criar, +15%, sem acumular (seção 6).

## 2. Divisão de trabalho e arquivos

### 2.1 Desktop (`gameplay`)

| Área | Arquivos |
|---|---|
| Brain e corpo | `server/BossBrain/*`, `server/BossBody/*`, `server/BossBrainConfig`, `Config/BossBrain`, `Config/BodyTypes`, `Config/BodyFamilies` |
| Modificadores (comportamento) | `server/BossModifiers/*`, `server/ArenaHazards`, `Config/BossModifiers` (catálogo, `avoid`, requisitos) |
| Boss e combate | `server/Boss`, `BossAbilityService`, `BossBuilder`, `BossAppearance`, `Config/BossAbilities`, `Config/Items` (campos de elemento e vertente) |
| Arena | `server/ArenaService` (`setup`, gate de criação, janela, chamadas às APIs do CLI, `endReason`, participação efetiva: estado contabilizado, escala antes da primeira ação relevante, alvo e colisão só de contabilizados) |
| Combate do jogador | `server/CombatService`, `server/AbilityService`, `server/Skills/*`, `server/Combat/CooldownGate` (criado pelo CLI na correção de segurança, seção 5.3; daí em diante do Desktop), especificação de execução D1 (seção 5.4) |
| Fatos | `server/Combat/CombatFacts`, `server/Combat/EncounterLedger` |
| Cliente e admin | `client/UI/*` (Boss Gate, BossBar), `client/Vfx/Effects/*`, `server/Admin/ArenaActions`, `client/OwnerPanel.client` |
| Remotes | `default.project.json` + `Main.server` + `Remotes.spec`, para o `PreviewBoss` (aprovado, seção 3.3) |

### 2.2 CLI (`content`)

| Área | Arquivos |
|---|---|
| Escala | `server/EncounterScaling` |
| Regras de arena compartilhadas | `Config/GameConfig` (**dono exclusivo nesta fase**, REGRA O1): `Arena.Categories`, `Arena.JoinWindow`, multiplicadores |
| Recompensa | `server/RewardService`, `server/RewardConfig` (por nível, bônus ≤ 15%, bônus de modificador, `Drops`) |
| Poder | `server/Power/*` (novo): quatro componentes (ofensivo, defensivo, mobilidade, suporte), snapshot na admissão; só o ofensivo entra na escala (seção 5) |
| Contribuição | `server/Contribution` (novo): A5, E3 (caminho por parte e por esforço), crédito de suporte, mitigação com necessidade esperada e orçamento, relatório pós-batalha |
| Mastery | `server/MasteryService`, `server/Mastery/*`, `Config/Mastery`: F3-a pelo snapshot, MXP normalizada com teto, teto acima do acesso |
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
| `Dodged` | `raw: number` | dano bruto da execução que o jogador evitou (necessidade esperada da mitigação, N7) |
| `EncounterEnded` | `endReason: EndReason` | ver 4.3; o `result` atual (`Victory` / `Wipe` / `Ended`) continua igual |
| | `lossCause: string?` | só com `endReason = BossLost`: `FellOutOfWorld`, `RemovedExternally` ou `Unknown` (telemetria, 4.3) |

### 4.2 Fatos novos

| Fato | Autor (`Player` do `GameEvents`) | Campos | Quando |
|---|---|---|---|
| `BossTargeted` | o jogador escolhido como alvo | `bossCastId`, `bossAbilityId`, `bossAbilityOrigin` | um por alvo, quando o telegraph definitivo é enviado. Preparações (*tells*) não geram |
| `BossShieldDamaged` | quem acertou o escudo | `amount` (absorvido pelo escudo, sem excesso), `normalized = amount / soloHealth`, `shieldId`, `modifierId`, `broke: boolean` | cada golpe que reduz um escudo de Absorption |
| `MechanicResolved` | quem resolveu | `mechanicId` (ex.: `"AbsorptionBreak"`, `"CounterPostureBreak"`), `modifierId` | quando um jogador resolve uma mecânica de modificador |
| `ParticipantCounted` | o participante | `encounterKey`, `at` | uma vez por participante, na primeira ação relevante, **antes** de o efeito dela resolver (seção 5.2) |
| Fatos de suporte (`Healed`, `Absorbed`, buff/debuff aplicado por ação) | o autor | `amount` efetivo (sem sobrecura nem excesso), `target`, origem (só dano do boss conta) | quando existirem skills de suporte; formato fechado entre Desktop e CLI antes da etapa C5. Passivas e auras permanentes não geram fato (N6) |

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
| `BossLost` | modelo do boss removido sem morte validada (queda no vazio, remoção externa) | `Ended` | **não por si só** (REGRA R1 revisada pelo dono, 13.2): registra `lossCause`; só reembolsa se a causa estiver na lista fechada de 7.3 (vazia por ora) |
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
| `admittedAt` | instante da admissão (primeira entrada aceita na janela) |
| `countedAt` | instante da primeira ação relevante (participação efetiva, seção 5.2); `nil` = nunca participou |
| `aliveTime` | segundos vivo dentro da arena desde a admissão (caminho por esforço) |
| `activeTime` | segundos vivos com ação efetiva do jogador nos 5 s anteriores (PROVISÓRIO; caminho por esforço) |

O snapshot de entrada (`join`) já traz `power`, `level`, `totalPower` e `category`.

### 4.5 Contribuição: regra de transição

- **Até a A5 do CLI existir:** o `share` do `ArenaService` (5%) soma o dano ao escudo, normalizado pela vida máxima
  daquele momento, com a mesma conta do dano à vida.
- **Quando a A5 existir:** o `ArenaService` troca o teste de `share` por `Contribution.isEligible(encounterKey, userId)`
  (API do CLI, seção 6).

## 5. Escala por categoria (CLI → Desktop)

```
EncounterScaling.compute(counted: { PowerSnapshot } | number, category: string?) -> (healthMult, damageMult)
EncounterScaling.soloHealth(baseHealth: number, who: Player | PowerSnapshot | nil, category: string?) -> number
EncounterScaling.expectedDuration(baseHealth: number, counted: { PowerSnapshot }, category: string?) -> number  -- T_ref (N7)
PowerSnapshot = { offense: number, defense: number, mobility: number, support: { amp, healAlly, shieldAlly }, level: number }
```

- Funções puras, sem yield.
- **Compatibilidade:** com um número (o `totalPower` de hoje) e `category = nil` ou `"Standard"`, o resultado é idêntico ao
  de hoje. O S2 só entra com a etapa C3, com gate do dono.
- O Desktop passa `boss.config.category` no `applyScaling` e no `CombatFacts`, na etapa 4.D.
- Os números são do CLI.

**Fórmula (REGRA D3/D4; valores PROVISÓRIOS):**
```
healthMult = K_c × G,   G = maior termo + w × Σ demais termos,   termo_i = (clamp(P_off,i, F_c, C_c) ÷ R_c)^α
             piso F só no maior termo; teto C em todos; α 0,7; w 0,65
K_c        = R_c × DPS_ref × uptime_c × T_meio,c ÷ H_ref,c       (H_ref,c fixo: Standard 380, Enhanced 450, Ascended 440)
vida       = H_itens(composição real) × healthMult                (os itens do host continuam mudando a vida)
damageMult = Kd_c × g(N),  g(N) = min(1,8; 1 + 0,15 × (N_eff − 1)^0,7),  N_eff = 1 + w(N − 1)
             N = participantes contabilizados (seção 5.2); nenhum atributo defensivo
```
- Só o poder **ofensivo** do snapshot entra na escala. O defensivo, a mobilidade e o suporte ficam no snapshot para análise,
  relatório e simulação.
- O `soloHealth` usa o snapshot e o teto C (a vida que o boss teria contra o jogador sozinho).
- `K_c` e `Kd_c` são PROVISÓRIOS até as durações reais da IA nova (Desktop).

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

**Estado integrado (2026-11-20):**
- Runtime (REAL): não há fator por alvo; o `EncounterScaling` calcula `survival ^ SurvivalWeight` com `SurvivalWeight = 0`.
  Um teste de guarda (`tests/specs/DefenseScaling.spec.luau`) falha se um atributo defensivo mudar o `damageMult`.
- O β = 0,3 nunca existiu no runtime. Foi retirado das fórmulas da proposta e das duas simulações (`content` `0e6d3f3`).
- A separação ofensivo × defensivo do poder entra na etapa C3, com os testes desta seção.
- **A pendência do CLI antes da 4.A está cumprida** (contrato integrado + esta correção + a correção de cooldown, 5.3).

### 5.2 Participação efetiva (REGRA N5; Desktop aplica, CLI calcula)

- **Admitido** (entrou na janela) ≠ **contabilizado**. O participante passa a contabilizado na **primeira ação relevante**:
  dano no boss, no escudo ou numa mecânica; cura ou escudo efetivo em outro; buff/debuff aplicado por ação; interrupção.
- **Ordem obrigatória:** ao detectar a primeira ação relevante, o `ArenaService`:
  1. marca o participante como contabilizado e emite `ParticipantCounted`;
  2. recalcula a escala com `EncounterScaling.compute`, preservando a **fração** de vida do boss (`Boss:SetScale`);
  3. só então resolve o efeito da ação.
- **Enquanto não contabilizado, o participante:**
  - não entra na escala nem em g(N);
  - não é alvo do BossBrain e não atrai ataques;
  - não colide com projéteis nem os bloqueia, e não protege aliados (interceptação, provocação);
  - não gera nem recebe crédito de contribuição (buff de outro jogador nele não conta).
- Depois de contabilizado, nunca sai da escala: morte, saída e ociosidade não reduzem (escala congelada, REGRA D6). O peso
  de ociosidade e o `LeaveGrace` deixam de reduzir a escala.
- Entrada tardia: quem age pela primeira vez perto do fim entra com a fração preservada e não ganha nada com a espera.

### 5.3 Correção de segurança: tolerância de cooldown sem vantagem acumulada (REGRA D2; **implementada**)

- **Falha corrigida:** o servidor aceitava cada pedido se `agora − último ≥ cooldown − tolerância` e gravava `agora`. Um
  cliente que pedisse sempre na borda usava o M1 a cada 0,4 s em vez de 0,5 s (+25% de DPS sustentado), e as skills e o
  Dash da mesma forma.
- **Regra nova** (`server/Combat/CooldownGate`, relógio do servidor `os.clock()`; o cliente não manda tempo):
  ```
  aceita  ⇔ readyAt − agora ≤ tolerância             (readyAt = instante agendado da próxima utilização)
  aceitou → readyAt = max(agora, readyAt) + cooldown
  recusou → nada muda
  ```
  - A tolerância (`GameConfig.Combat.CooldownTolerance`, 0,1 s) só deixa um pedido chegar um pouco **antes** do instante
    agendado. O agendamento segue a partir do instante agendado, não da chegada; por isso a antecipação não se acumula.
  - Média de longo prazo: nunca abaixo do cooldown. Intervalo mínimo entre dois aceitos: cooldown − tolerância (como
    antes). Depois de uma pausa, nenhum crédito é guardado: no máximo uma antecipação de 0,1 s.
  - Aplicada ao M1 (`CombatService.basicAttack`) e às habilidades e ao Dash (`AbilityService.use`).
  - Recusas não mexem no agendamento: spam e pedidos inválidos não atrasam nem adiantam o próximo uso.
- **Fora do escopo:** a trava de conjuração (D1, seção 5.4) e qualquer outro aspecto do combate.

### 5.4 Execução das habilidades (REGRA D1 + N9; Desktop, etapa própria)

- Cada skill declara `castTime` (até o marcador Release), recuperação opcional, `compatible` (padrão vazio) e
  `dashCancel` (padrão falso).
- Enquanto a execução dura, nada incompatível começa: o servidor recusa como rejeição esperada (log de debug).
- O M1 começa em qualquer momento livre, mesmo com uma skill pronta. A prioridade da rotação simulada não obriga ninguém.
- Cancelamento pelo Dash só com `dashCancel`: antes do Release o efeito não sai; numa canalização, os golpes restantes não
  saem; **a recarga da skill é consumida** (N9); o Dash gasta a própria recarga.
- Usa o `CooldownGate` da seção 5.3.

## 6. Recompensa e contribuição (CLI)

- **Ponto de entrada (sem mudança):**
  - `RewardService.grantBossDefeat(player, boss)`, chamado pelo `ArenaService` uma vez por jogador elegível.
  - O evento `BossDefeated` continua saindo de lá.
- **Proibido:** ler `boss.brain`, a personalidade ou os rótulos. Teste do CLI: duas personalidades com o mesmo `config`
  dão a mesma recompensa.

### 6.1 Categoria de recompensa (REGRA N3)

```
acesso          = maior categoria com nível ≥ createLevel (Standard 1, Enhanced 30, Ascended 60), nível do snapshot de entrada
rewardCategory  = min(boss.config.category, acesso)
bônus de acesso = 0,15 se rewardCategory < categoria do boss, senão 0      (fixo; não cresce com as categorias ultrapassadas)
```
- Qualquer nível participa de qualquer categoria dentro da janela de 15 s.
- **Recompensa por vitória elegível:**
  - mesma categoria do boss: regras de hoje (moedas pela vida e raridade dos itens, XP por categoria);
  - acima do acesso: **referência fixa** da categoria acessível (moedas 19 / 257 / 960; XP 50 / 150 / 350, PROVISÓRIO),
    × (1 + bônus de acesso + Σ poções + Σ modificadores). Os itens de poder do host não inflam a referência.
- **N1 (REGRA, limites PROVISÓRIOS):** XP × `clamp(H_itens ÷ H_ref,c, 0,5, 1,25)`. Acima do acesso, `min(1, fator)` no XP e
  nas moedas (PENDENTE N10).
- **F3-a (REGRA D10):** só em XP e MXP, pelo poder teórico do snapshot, τ 1,5 (PROVISÓRIO), aplicada uma única vez.
- **Empilhamento (REGRA D12):** aditivo entre poções, modificadores e bônus de acesso, sem teto geral. O `xpMultiplier`
  reservado vira a origem "Modifier".

### 6.2 Drops e pity

- Uma passada por vitória elegível. Candidatos: os da categoria acessível. A chance é a de hoje × (1 + bônus de acesso +
  Fortune). O pity só sobe para candidatos.
- Drops exclusivos de categorias bloqueadas ficam fora da lista e não acumulam pity. Para isso, cada regra de
  `RewardConfig.Drops` ganha um campo `categories` (sem ele, vale para todas). Nenhuma chance cai ("nunca penalizar chances
  de drop"); a raridade dos itens obtidos legitimamente na categoria acessível não muda.

### 6.3 Elegibilidade E3 (REGRA D8, obrigatória)

- API para o Desktop: `Contribution.isEligible(encounterKey: string, userId: number) -> boolean`. Lê o ledger fechado, que
  já está disponível quando `finishEncounter` roda.
```
S = d + a' + μ·m                       μ = 1
elegível ⇔ contabilizado ∧ vitória ∧ ( S ≥ θ(N)  ∨  esforço )
θ(N) = min(5%, 0,3 ÷ N contabilizados)
```
- **d (dano):** `(vida removida + escudo removido + Σ valor das mecânicas × parte) ÷ (vida máxima + Σ escudos gerados + Σ
  valores das mecânicas geradas)`. O valor de cada mecânica é fixo na config do boss e vale uma vez por instância gerada
  pelo servidor.
- **a' (suporte, REGRA N6):** dano extra real atribuído (`StatFormulas.attributeDamage`, divisão por ln, sem o próprio
  autor), só de efeitos aplicados por ação, só durante o efeito, só em beneficiados contabilizados. Sem piso de magnitude e
  sem normalização (normalização pelo poder médio fica como chave de config desligada).
- **m (mitigação, REGRA D9 + N7):**
  ```
  E_b      = Σ ataques cuja área alcançou b: dano bruto × (1 − esquiva de referência do ataque)
  crédito_b = min( min(H_b, E_b) + η·max(0, H_b − E_b),  B_b )          η = 0,25 (PROVISÓRIO)
  B_b      = 2 × e × T_ref (fixo na escala; e = dano bruto por segundo ÷ N × (1 − esquiva de referência))
  m        = Σ crédito_b ÷ max( Σ [min(R_b, E_b) + η·max(0, R_b − E_b)],  Σ E_b )
  ```
  Sobrecura, escudo que expira sem absorver, autocura, autoescudo e dano que não vem do boss valem 0. Vários autores
  dividem o crédito e o orçamento de b. A cura real nunca é limitada.
- **Esforço (PENDENTE N11; recomendado):**
  ```
  π = (vida removida + crédito de buff/debuff) ÷ aliveTime ÷ (DPS_ref × P_off,snapshot × uptime_c)
  esforço ⇔ π ≥ 0,5 ∧ (vida removida + crédito) ≥ 10% do soloHealth acessível ∧ aliveTime ≥ 50% desde a admissão
           ∧ activeTime ≥ 50% do aliveTime
  ```
  Enquanto o N11 não for decidido, vale o Ŝ aprovado na rodada 1 (S × vida do encontro ÷ vida solo própria ≥ 0,25 ∧ S ≥
  0,5%), que exclui iniciantes com esforço pleno em grupos fortes (proposta, 12.4).
- **Relatório pós-batalha (PROPOSTA):** `score.path` = `Share` ou `Effort`; `score.reason` = `NoRelevantAction`,
  `BelowThreshold`, `BelowMinimum`, `Defeat`; campos `access`, `support`, `mitigation.byBeneficiary`, `damage.shield`,
  `damage.mechanics`, `score.parts`. Nunca revela a personalidade oculta.
- **Transição:** até a A5 existir, vale a regra 4.5 (`share` com escudo).

### 6.4 Mastery (REGRA N4)

- MXP por ação efetiva, independente da elegibilidade na vitória. O bônus de acesso só vale com E3.
- Normalização pelo `soloHealth` **com teto**, na categoria acessível, e o multiplicador de Mastery dela; F3-a uma única
  vez.
- Acima do acesso: MXP do encontro ≤ 1,15 × MXP por segundo do próprio jogador no boss solo de referência da categoria
  acessível × duração da luta (PROVISÓRIO).
- Dano ao escudo não conta para a Mastery natural (C1). Os multiplicadores de Mastery por categoria só são recalibrados
  depois das durações reais.

## 7. Cargas de modificador (CLI; regras D10)

### 7.1 API

```
ModifierCharges.count(player, modifierId, category) -> number
ModifierCharges.canConsume(player, modifierIds, category) -> (boolean, string?) -- sem yield; usado na validação do summon
ModifierCharges.consume(player, modifierIds, category, encounterKey) -> boolean -- idempotente por encounterKey
ModifierCharges.settle(player, encounterKey, endReason: EndReason, lossCause: string?) -> ()  -- idempotente
```
- **`category` (PENDENTE N12):** o preço depende da categoria (D11, N8), então a carga é por (modificador, categoria), para
  uma carga comprada no Standard não servir no Ascended. Se o dono rejeitar o N12, o parâmetro sai e o preço deixa de
  depender da categoria.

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
- `settle` devolve as cargas **só** quando `endReason ∈ { ServerShutdown, InternalError }` (lista fechada, em config).
- `BossLost` **não** reembolsa por si só (13.2): queda no vazio e remoção podem ser provocadas por jogadores (empurrão,
  física). O `lossCause` vai para log e telemetria; uma causa só entra na lista (`RefundLossCauses`, vazia) por decisão do
  dono, depois de provado que nenhum jogador consegue provocá-la.
- `Victory`, `Wipe`, `EmptyTimeout`, `AdminEnded` (encerramento normal pelo Owner Panel), abandono pelo invocador,
  curta duração e ausência de dano **nunca** reembolsam.

**Prova de falha (REGRA):**
- Só conta como prova um `settle` chamado pelo servidor que **observou** a falha, com o motivo registrado:
  - `BindToClose` com o encontro ativo;
  - erro capturado na fronteira do encontro.
- Boss removido sem morte validada **não** é prova sozinho: o motivo precisa estar validado (13.2).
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
- **Preço (variante C2, REGRA N8; valores PROVISÓRIOS), em moedas por uso, pacote entre parênteses:**

  | Categoria | Common | Advanced | Special |
  |---|---|---|---|
  | Standard | 1 (5) | 2 (6) | 3 |
  | Enhanced | 6 (30) | 9 (27) | 14 |
  | Ascended | 20 (100) | 31 (93) | 49 |

- Modificadores **não** dão moedas. Dão bônus de XP, MXP e drops a todos os elegíveis, na categoria acessível de cada um
  (PROVISÓRIO: +14–15% / +25–27% / +43–49%), somados de forma aditiva com poções e com o bônus de acesso (D12).
- Máximo de um Special por boss; vida somada dos modificadores ≤ +25% (REGRA D11).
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
- **Blocos novos do CLI no `GameConfig` (valores PROVISÓRIOS, entregues nas etapas C1–C6):**
  - `Arena.Scaling.Categories`: `R`, `F`, `C`, `K`, `Kd`, `HRef` por categoria, α 0,7, w 0,65, `GroupDamage`;
  - `Arena.Participation`: `ActiveWindow` 5 s;
  - `Rewards.OverAccess`: bônus 0,15, referências fixas por categoria, `XpHealth` 0,5–1,25;
  - `Contribution`: λ 0,3, θ_max 5%, θ_min 0,5%, π 0,5, mínimos 10% / 50% / 50%, η 0,25, orçamento 2, esquiva de
    referência;
  - `Mastery.F3a`: τ 1,5, teto acima do acesso 1,15;
  - `Combat.CooldownTolerance`: já existente, com o significado novo da seção 5.3.

## 9. Impactos do D7 (MagmaHeart → Earth/Lava) que o CLI precisa avaliar

| Item | Efeito | Ação sugerida |
|---|---|---|
| `RewardConfig.Drops.MagmaHeart = { elements = { "Fire" } }` | Um boss com MagmaHeart e sem outro item de Fire deixa de dropar MagmaHeart para convidados | Decidir se passa a `{ "Fire", "Earth" }` |
| `RewardConfig.Drops.ShadowFang = { elements = { "Light", "Earth" } }` | Bosses com MagmaHeart passam a poder dropar ShadowFang | Aceitar ou ajustar |
| `Config/Daily`: `DefeatBoss` com `element = "Earth"` | Passa a contar bosses com MagmaHeart (`BossDefeated.elements` inclui o elemento dos itens) | Aceitar ou ajustar |
| `tools/sim/economy_params` | Usa só ids | Nenhuma |
| Mastery e ledger por elemento | Usam a skill do jogador | Nenhuma |

A mudança de dados (`Config/Items`, `Config/BossAbilities`) é do Desktop, na 4.D, só depois da decisão N13.

**Confirmado (REGRA D7):**
- MagmaHeart e MagmaEruption passam a `element = "Earth"`, `derivedElement = "Lava"`.
- Os ids não mudam, não há migração, e a identidade visual é preservada: a cor da Lava começa igual à cor atual de Fire
  (255, 96, 64), por `colorOf(element, derivedElement)`.

**Resposta do CLI aos três itens (PENDENTE N13; contagem sobre as 92 composições válidas, simulação seção 15):**

| Regra | ShadowFang | MagmaHeart | Diária de Earth |
|---|---|---|---|
| Hoje | 51 | 49 | 29 |
| Earth/Lava com as regras atuais | 67 | 28 | 51 |
| MagmaHeart cai de Fire ou Earth | 67 | 64 | 51 |
| **Recomendado:** os drops leem a Lava como Fire | 51 | 49 | 51 |

- **Drops:** `RewardService.getCandidates` trata `derivedElement = "Lava"` como Fire. Nenhuma mudança na economia de drops.
- **Diária de Earth:** aceitar. Passa a contar bosses com MagmaHeart, coerente com a identidade nova.
- **`tools/sim/economy_params`, Mastery e ledger por elemento:** nenhuma ação.

## 10. Peças corporais (futuro; não faz parte da Fase 4)

| Parte | Dono |
|---|---|
| Inventário de peças: `PartInventory.owns(player, partId)` e persistência | CLI |
| Catálogo público `Config/BodyParts`: `bodyType`, papel, `guardianId`, asset | Desktop |
| Perfis de autoria dos Guardiões | Desktop (`server/BossBrainConfig`) |

O `setup.parts` do `CreateBoss` só é aceito quando esse inventário existir.

## 11. Etapas paralelas, dependências e gates

Cada etapa: gate do dono, `check` verde, relatório no formato do projeto e integração pela `integration`. Nenhuma etapa
salva ou publica o place. O Studio é usado por uma sessão de cada vez.

### 11.1 Etapas

| Etapa | Lado | Entrega | Depende de |
|---|---|---|---|
| C0 | CLI | **Feita:** contrato integrado; correção de cooldown (5.3); guarda do `damageMult` (5.1) | — |
| C1 | CLI | `GameConfig.Arena.Categories` e `Arena.JoinWindow` (seção 8) e blocos novos vazios/PROVISÓRIOS; testes de config | — |
| C2 | CLI | `server/Power`: poder em quatro componentes, estimador de rotação, snapshot na admissão (no ledger); testes | — |
| C3 | CLI | `EncounterScaling` S2 por categoria, vida pelo ofensivo, `damageMult` sem defesa, `soloHealth` com snapshot, `expectedDuration`; chave `Scaling.Model` (`V1` padrão até o gate da 4.F) | C2 |
| C4 | CLI | Recompensa: R1, referências fixas, N1, `Drops.categories`, D12, F3-a, MXP com teto e teto acima do acesso | C2; N10 para o `min(1, fator)` |
| C5 | CLI | `server/Contribution`: A5, E3 (parte e esforço), suporte, mitigação com orçamento, relatório, `isEligible` | 4.B (fatos reais); antes disso, fatos falsos no harness; N11 para o esforço |
| C6 | CLI | `ModifierCharges`, perfil (`ProfileSchema` + migração), preços C2, `settle` com lista fechada | N12 |
| C7 | CLI | D7: drops com Lava, diária de Earth | N13 |
| 4.A | Desktop | Núcleo do Brain com paridade do V1, `BossBody`/`HumanoidBody`, Fairness (com I12), DecisionLog | autorização do dono (C0 cumpre a pendência do CLI) |
| 4.B | Desktop | Perception, Memory, Threat com fadiga, interceptação; fatos e ledger da seção 4 (inclusive `ParticipantCounted`, `Dodged.raw`, `lossCause`, `admittedAt`, `countedAt`, `aliveTime`, `activeTime`) | 4.A |
| 4.C | Desktop | Personalidades, `PreviewBoss`, snapshot no Owner Panel | 4.A |
| 4.D | Desktop | Categorias, `setup` do `CreateBoss`, gate de criação, janela de 15 s, participação efetiva (5.2), dados do D7 | C1, C3, C4, C7 |
| 4.E | Desktop | Framework de modificadores, `ArenaHazards`, 3 modificadores de teste, chamadas de `consume`/`settle` | C6 |
| 4.X | Desktop | Execução das habilidades (5.4): `castTime`, `compatible`, `dashCancel` | 4.A; valores de execução das skills (conteúdo do dono) |
| 4.F | ambos | Validação pelo MCP no place de teste + TESTE MANUAL; gate da ativação do S2 e da calibração de `K`/`Kd` | 4.D, 4.E, C5 |

### 11.2 Ondas em paralelo

| Onda | Desktop | CLI | Integração ao fim da onda |
|---|---|---|---|
| 1 | 4.A | C1, C2 | sim |
| 2 | 4.B | C3, C4 | sim (o C5 passa a ler os fatos reais) |
| 3 | 4.C | C5, C6 (com N12) | sim |
| 4 | 4.D | C7 (com N13); ajustes pedidos pela 4.D | sim |
| 5 | 4.E, 4.X | suporte à 4.E; calibração por simulação | sim |
| 6 | 4.F | 4.F (economia, recompensas, persistência) | merge na `main` com autorização |

### 11.3 Entregas entre os lados

| Entrega | De → para | Necessária para |
|---|---|---|
| Fatos e ledger da seção 4 | Desktop → CLI | C5 (a A5 pode começar com fatos falsos) |
| `Arena.Categories`, `Arena.JoinWindow` | CLI → Desktop | 4.D |
| `compute` / `soloHealth` / `expectedDuration` com categoria | CLI → Desktop | 4.D |
| Recompensa por nível + `Contribution.isEligible` | CLI | 4.D (pode usar o `share` até a A5) |
| Decisão N13 e regra de drops da Lava | dono → CLI → Desktop | dados do D7 na 4.D |
| `ModifierCharges` + pacotes | CLI → Desktop | 4.E |
| `endReason`, `lossCause`, chamadas de `consume` e `settle` | Desktop → CLI | 4.E |

**Arquivos compartilhados:** `GameConfig.luau` só do CLI (O1); `docs/WORK_IN_PROGRESS.md` com uma linha por sessão (no
merge, manter as duas); `default.project.json` + `Remotes.spec` só para o `PreviewBoss` (Desktop). Nenhum lado edita
arquivo do outro: quem precisa pede ao dono do arquivo.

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
- correção de cooldown (feito, 5.3): intervalo exato, exploit de 0,4 s, jitter, rajadas, latência, pedidos inválidos;
- guarda do `damageMult` sem atributo defensivo (feito, 5.1);
- `compute` / `soloHealth` com `nil` idênticos aos de hoje;
- S2: vida pelo poder ofensivo dos contabilizados, piso só no maior termo, fração de vida preservada ao recalcular;
- participação efetiva: escala antes da primeira ação; inativo fora de g(N);
- E3: caminho por parte e por esforço, cada código de motivo do relatório;
- crédito de suporte só de efeitos ativos, sem o autor; orçamento de mitigação;
- R1: categoria acessível, bônus não cumulativo, referência fixa, fator N1, drops exclusivos excluídos sem pity;
- MXP: F3-a uma única vez; teto acima do acesso;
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

## 13. Decisões (2026-11-20)

### 13.1 Fechadas (REGRA)

| # | Decisão | Seção |
|---|---|---|
| D7-b | StormCrown e StormCall permanecem Wind puro | 9 (sem mudança de dados) |
| D7 | MagmaHeart e MagmaEruption → Earth/Lava, mesmos ids e mesmo visual | 9 |
| J1 | A janela de 15 s começa quando o encontro entra de fato em `Active` | 8 |
| J2 | Admitidos voltam após morte ou reconexão, com as regras de retorno atuais | 8 |
| R1 (revisada) | `BossLost` **não** é falha comprovada por si só; o motivo precisa estar validado | 4.3, 7.3, 13.2 |
| R2 | `AdminEnded` não reembolsa | 4.3, 7.3 |
| C1 | Dano ao escudo: contribuição e Threat; não conta para Mastery natural nem para missões normais de dano | 4.2 |
| P1 | `PreviewBoss` somente leitura, validado, com rate limit | 3.3 |
| O1 | `GameConfig.luau` é exclusivo do CLI nesta fase | 2.2, 8 |
| — | Consumo pendente não prova falha; recuperação idempotente, sem reembolso em caso ambíguo | 7.3 |
| — | Dano bruto uniforme; sem fator defensivo individual nem β = 0,3; nenhum componente defensivo aumenta o dano bruto | 5, 5.1 |
| D1 + N9 | Execução sem sobreposição incompatível; M1 livre; cancelamento pelo Dash só se autorizado, consumindo a recarga | 5.4 |
| D2 | Tolerância de cooldown sem vantagem sustentada (implementada) | 5.3 |
| D3 / D4 | S2, α 0,7, w 0,65 iniciais; metas para solo; `K` sobre vida-base fixa; piso só no maior termo | 5 |
| D6 + N5 | Participação efetiva, escala antes da primeira ação, fração preservada; inativo sem benefício; nível só para criar | 5.2, 6.1 |
| N3 | R1: referência da categoria acessível +15%, não cumulativa | 6.1 |
| N1 | XP × vida intrínseca dos itens, limites 0,5–1,25 provisórios | 6.1 |
| D8 + N6 | E3 obrigatória; crédito de suporte pelo impacto efetivo de efeitos ativos, sem piso de +10% nem normalização | 6.3 |
| D9 + N7 | Necessidade esperada por beneficiado, η 0,25 provisório, orçamento por aliado e encontro; cura real nunca limitada | 6.3 |
| D10 + N4 | F3-a τ 1,5 uma única vez; MXP por ação efetiva com teto; sem ganho excessivo acima do acesso | 6.4 |
| D11 + N8 | Variante C2: sem moedas; preços inteiros por categoria e dificuldade; slots 1/2/3; cargas 5/3/1; um Special; vida ≤ +25% | 7 |
| D12 | Empilhamento aditivo com poções, sem teto geral | 6.1 |
| D13 | FIFO atual (confirmada no código e no teste) | — |

### 13.2 Esclarecimentos do dono depois do relatório final do Desktop

- Um boss desaparecer sem morte validada não é, sozinho, prova de falha do servidor. O motivo do encerramento precisa estar
  validado para impedir reembolsos exploráveis → lista fechada `{ ServerShutdown, InternalError }`; `BossLost` só com causa
  aprovada pelo dono (7.3).
- Consumos pendentes ambíguos não geram reembolso automático (7.3).
- MagmaHeart e MagmaEruption como Earth/Lava, preservando ids e identidade visual (9).
- O β = 0,3 pode existir só em propostas e simulações, nunca no runtime; foi retirado das fórmulas e das simulações.
- Nenhum componente defensivo, individual ou coletivo, pode aumentar o dano bruto do boss. O Defensive Power fica para
  análise de sobrevivência, balanceamento e simulação.
- Coeficientes provisórios podem ser calibrados dentro das regras; mudanças significativas de progressão, economia ou
  combate vão ao dono.

### 13.3 Pendentes (decisão do dono)

| # | Pergunta | Recomendação | Bloqueia |
|---|---|---|---|
| N10 | Aplicar `min(1, fator N1)` à recompensa de quem está acima do acesso? | sim: só reduz; composição leve deixa de render mais | parte da C4 |
| N11 | Caminho por esforço pela métrica π (com atividade, tempo vivo e mínimo de contribuição) no lugar do Ŝ? | sim: o Ŝ exclui iniciantes com esforço pleno em grupos fortes | parte da C5 |
| N12 | Cargas de modificador por (modificador, categoria)? | sim: impede usar no Ascended uma carga comprada pelo preço do Standard | C6 |
| N13 | D7: drops leem a Lava como Fire; diária de Earth conta MagmaHeart? | sim: nenhuma mudança na economia de drops | C7, dados do D7 na 4.D |

### 13.4 Regras × coeficientes provisórios (lado do CLI)

As regras do lado do Desktop estão em `PHASE4_ARCHITECTURE.md` 14.4. Do lado do CLI:
- **Regras:** as linhas de 13.1 e os princípios da seção 1.
- **Coeficientes provisórios** (calibração sem nova aprovação, dentro das regras e sem mudança significativa de progressão,
  economia ou combate):
  - escala: `R`, `F`, `C`, `K`, `Kd`, `H_ref`, α, w, `GroupDamage`;
  - recompensa: referências fixas, limites do N1, τ, teto de MXP acima do acesso 1,15;
  - contribuição: λ, θ_max, θ_min, μ, π e os mínimos do esforço, janela de atividade, η, orçamento 2 × T_ref, esquiva de
    referência, valores de escudos e mecânicas;
  - modificadores: margens, κ, bônus e preços inteiros.

## 14. Histórico

| Data | Mudança |
|---|---|
| 2026-11-20 | Criado a partir das decisões D1–D11 aprovadas (Desktop, `gameplay`). Estado: pronto para congelar. |
| 2026-11-20 | **Congelado.** <ul><li>Pontos D7-b, J1, J2, R1, R2, C1, P1 e O1 aprovados.</li><li>Recuperação de cargas sem reembolso automático em caso ambíguo (7.3).</li><li>Regra nova de dano bruto uniforme, com a rejeição do fator defensivo individual e do β = 0,3 (5.1).</li><li>A 4.A espera a integração do CLI.</li></ul> |
| 2026-11-20 | **Integrado na `integration` (contrato único).** <ul><li>Regras do CLI (proposta técnica, rodadas 1–3, N1–N9) incorporadas: poder, S2, participação efetiva, E3, suporte, mitigação, R1, F3-a, MXP, C2, D1, D2, D12, D13.</li><li>R1 revisada pelo dono: `BossLost` não reembolsa por si só.</li><li>D7 confirmado (Earth/Lava, mesmos ids e visual); resposta do CLI aos impactos (N13 pendente).</li><li>Correção de segurança da tolerância de cooldown implementada (5.3) e guarda do `damageMult` (5.1).</li><li>Etapas paralelas e dependências (seção 11). Pendentes do dono: N10–N13.</li></ul> |
