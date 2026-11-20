# Fase 4 — Arquitetura da inteligência dos bosses, personalidades, ameaça e modificadores

**Status:** **arquitetura final aprovada** (Desktop, branch `gameplay`, 2026-11-20).
- **Aprovado pelo dono:** as decisões D1–D11, os oito pontos que estavam em aberto e a regra de dano bruto uniforme do
  boss (seção 14).
- **Nada está implementado.** Nenhum runtime, place ou Studio foi alterado.
- **A etapa 4.A não está autorizada:** espera o CLI integrar o contrato e a correção de segurança (remoção da escala de
  dano por defesa individual).
  - **Atualização (integração, 2026-11-20):** o contrato foi integrado e a pendência do CLI está cumprida (contrato 5.1 e
    5.3). A 4.A depende só da autorização do dono.

O contrato de integração com o CLI está em `docs/design-v2/PHASE4_CONTRACT.md`, congelado e integrado em 2026-11-20. **Ele
prevalece sobre este documento** onde divergirem (por exemplo, a R1 revisada: `BossLost` não reembolsa por si só).

**Marcas:**
- **REGRA**: regra definitiva aprovada pelo dono. Só muda por nova decisão dele.
- **PROPOSTA**: desenho técnico aprovado junto com a arquitetura. O formato pode ser refinado na implementação, desde
  que respeite as regras.
- **PROVISÓRIO**: coeficiente sujeito a calibração por simulação ou no Studio. Pode mudar sem nova aprovação, dentro
  das regras.

A seção 14 separa as regras definitivas dos coeficientes provisórios.

**Fontes:**
- `docs/GAME_DESIGN_V2.md` §11, §12, §15.1, §17, §18, §23, §25.
- Pedido da Fase 4 e regra de personalidade cabeça 70% / torso 30% (2026-11-20).
- Aprovação de D1–D11 (2026-11-20).
- Código em `4c67377`:
  - `server/`: `BossAI`, `BossAbilityService`, `Boss`, `BossBuilder`, `BossAppearance`, `BossAnimator`, `ArenaService`, `EncounterScaling`, `RewardService`, `RewardConfig`, `Combat/*`, `Quests/ObjectiveTypes`;
  - `Config/`: `BossAbilities`, `Items`, `BodyFamilies`, `Accessories`, `DerivedElements`, `Elements`, `Daily`.

---

## 1. Ponto de partida: o que o código tem hoje

| Peça | Hoje | Consequência para a Fase 4 |
|---|---|---|
| `BossAI` (149 linhas) | <ul><li>Uma thread por boss, com `ThinkInterval` de 0,2 s.</li><li>Persegue o alvo vivo mais próximo.</li><li>Rodízio das habilidades que cabem na distância.</li><li>Ataque básico em 6 studs; `GlobalCooldown` de 1 s.</li><li>MoveTo em linha reta.</li></ul> | <ul><li>Não tem memória, ameaça, previsão nem personalidade.</li><li>Só `Boss.new` cria o `BossAI`, então dá para trocá-lo sem mexer no resto.</li></ul> |
| `BossAbilityService` | <ul><li>Três tipos: `Circle`, `Line`, `Barrage`.</li><li>A área fica travada no telegraph e resolve depois do `windup`.</li><li>Calcula `Dodged` só com dados do servidor.</li></ul> | <ul><li>Já cumpre a regra central de justiça.</li><li>A previsão de trajetória entra antes do telegraph, nunca depois.</li></ul> |
| `Config/BossAbilities` | <ul><li>8 habilidades, uma por item.</li><li>Windup de 0,5 a 1,3 s.</li><li>Alcance máximo de 50 studs (LightBeam).</li></ul> | Um boss de 1 item tem só 1 habilidade + o ataque básico. |
| `BossBuilder` | <ul><li>Soma itens e família.</li><li>Elemento = maioria; empate fica com o item mais antigo da lista.</li><li>`category` não existe.</li></ul> | Categoria, peças, personalidade e modificadores entram aqui, validados. |
| Corpo | <ul><li>`Config/BodyFamilies` tem 2 famílias humanoides.</li><li>Rig em `ServerStorage.Rigs.<familyId>`, validado por `getRigProblem` (Motor6D ou `AnimationConstraint`); placeholder R15.</li><li>Acessórios de itens encaixam em `Slot_<slot>` (`Config/Accessories.Slots`, partes R15).</li><li>`BossAnimator` exige `Humanoid`.</li></ul> | <ul><li>Não existe o conceito de tipo corporal.</li><li>O Brain precisa não depender de `Humanoid` (seção 3.5).</li></ul> |
| `ArenaService` | <ul><li>Um boss público por servidor; participantes com `arenaAccess`.</li><li>Escala a cada 1 s.</li><li>Recompensa exige 5% de dano.</li><li>A entrada pelo portão é aceita durante todo o estado `Active`: **não há janela de 15 s no código**.</li></ul> | <ul><li>O Brain só enxerga `boss:GetTargets()`.</li><li>A janela de 15 s é regra nova (seção 9).</li></ul> |
| `CombatFacts` / `EncounterLedger` | <ul><li>Fatos com autoria.</li><li>`Capabilities` deixa Heal, Absorb, Buff, Debuff e Interrupt em `false`.</li><li>O snapshot de entrada no ledger já traz `level` e `category`.</li></ul> | <ul><li>É a base de ameaça e contribuição.</li><li>Faltam só campos e fatos aditivos (contrato, seção 4).</li></ul> |
| Harness | <ul><li>Humanoid falso: registra `LastMoveTo`, mas não anda.</li><li>Relógio virtual.</li></ul> | <ul><li>Decisões testáveis de forma determinística.</li><li>Física, movimento real e latência só no Studio.</li></ul> |

**Kite (hipótese, NÃO TESTADO):**
- A Fireball alcança 70 studs; nenhuma habilidade de boss passa de 50.
- O boss anda a `floor((14 + Σspeed) × 1,15) ≈ 16`, a mesma velocidade de um jogador sem Speed.
- A solução aprovada (D1) está na seção 4.4.

**Achado menor (arquivo do CLI, só registro):** `server/EncounterScaling.luau` faz dois `require` iguais (linhas 7–10).

---

## 2. Questionamentos às premissas e como foram resolvidos

| # | Questionamento | Resolução (REGRA) |
|---|---|---|
| 1 | "Todos altamente inteligentes, inclusive Standard" contra "Standard ensinável" (§11) | Competência igual para todos e pressão por orçamento de categoria (4.2). |
| 2 | Peças com personalidade contra "peças cosméticas" (§23) | Só cabeça (70%) e torso (30%) carregam personalidade; as demais são cosméticas; nenhuma peça dá atributo ou habilidade. A recompensa não depende da personalidade (D2). |
| 3 | Mistura de oito perfis tende ao neutro | Dominante + secundário: os dois maiores, normalizados (D3, 5.3). |
| 4 | Peças de Guardiões ainda não existem | A Fase 4 entrega o resolvedor e a semente estável (D4). A herança por peças liga com o inventário de peças. |
| 5 | Feint, Mirage e Evasion clássicos quebram a justiça | Versões justas aprovadas com ajustes (D5, 8.5). |
| 6 | Predatory e Duelist perseguem iniciantes | Fadiga de foco obrigatória (D6, 6.3). |
| 7 | Cobertura sem efeito torna inútil perceber esconderijo | Adiada até o mapa. Direção: a cobertura bloqueia ataques de trajetória compatíveis (D9). |
| 8 | Ressonâncias com vertente sem campo de vertente | Campo `derivedElement`; MagmaHeart passa a Earth/Lava (D7, 8.4). |
| 9 | Adaptive contra a adaptação do núcleo | O Adaptive aprende mais rápido e troca de estratégia de forma visível entre fases. |
| 10 | *(novo)* O Brain amarrado a Humanoid/R15 | Camadas de corpo e adaptador `BossBody` (3.4, 3.5). |
| 11 | *(novo)* Escala do dano do boss pela defesa individual do alvo (fator defensivo com expoente β = 0,3) | **Rejeitada** pelo dono. O mesmo ataque tem o mesmo dano bruto para todos os alvos nas mesmas condições de execução. A defesa só reduz o dano **efetivo** de quem a tem (I12, 9). |

---

## 3. Arquitetura

### 3.1 Componentes

| Componente | Papel |
|---|---|
| `BossBrain` | Orquestrador. Substitui o `BossAI`. Tem uma FSM de ciclo de ação e grava o registro de decisões. |
| `Perception` | Único módulo que lê o mundo, pelo `BossBody` e pelos personagens. Produz um snapshot imutável por tick. |
| `Memory` | Buffers limitados, com decaimento, que só duram o encontro. |
| `Utility` | Biblioteca pura que pontua opções com *considerations*. Não conhece habilidades. |
| `Threat` | Tabela de ameaça e **alvo de foco**, que define para onde o boss anda. Cada opção de ataque escolhe o próprio alvo. |
| `Movement` | Intenções de movimento (aproximar, interceptar, manter distância, recuar, flanquear) executadas pelo `BossBody`. |
| `Combo` | Combo em forma de dados + executor com condições de aborto. Sem busca em tempo de execução. |
| `Repertoire` | **Única fonte de opções**: habilidades dos itens, ataque básico, repertório natural da família (D1) e opções de modificadores. Filtra pelas capacidades do corpo. |
| `Fairness` | Árbitro das invariantes I1–I12 (4.1). Vive no **encontro**, não no boss. |
| `Personality` | Resolvedor: cabeça/torso ou semente → perfil (multiplicadores por tag, temperatura, transições). Não tem comportamento próprio. |
| `DecisionLog` | Anel com as últimas decisões (o "porquê"). Lido só pelo Owner Panel. |
| `ArenaHazards` | Zonas temporárias do encontro, com limpeza obrigatória. |
| `BossBody` (novo, D1) | Adaptador do corpo: posição, velocidade, movimento, deslocamentos e capacidades. Hoje só existe a implementação `HumanoidBody` (3.5). |

### 3.2 Fluxo de um tick

```
Brain (estado Engage, livre)
  ├─ Perception.snapshot(body, targets, now)          -- lê posições pelo BossBody; raycasts com orçamento
  ├─ Memory:tick(now) / Threat:tick(dt)                -- decaimento
  ├─ options = Repertoire:options(snapshot, memory)    -- só o que existe, cabe no corpo e está fora de cooldown
  ├─ Utility.choose(options, ctx, personality, rng)    -- pontua, anti-repetição, sorteia entre as melhores
  ├─ Fairness:approve(action, encounterState)          -- invariantes; recusa → próxima opção
  └─ commit → Tell (opcional) ou Commit (executor: BossAbilityService / Movement / Combo / body:displace)
Commit → resolve (o boss nunca cancela) → Recover (janela de punição) → Engage
```

### 3.3 Estados do Brain (FSM)

| Estado | Entra quando | Sai quando |
|---|---|---|
| `Waiting` | durante o `startDelay`, ou quando não há alvo | aparece um alvo válido |
| `Engage` | o boss está livre para decidir | uma ação é escolhida e aprovada |
| `Tell` | começa uma preparação sem dano: Feint ou postura (8.5) | vira um telegraph (`Commit`) ou volta a `Recover`/`Engage`; nunca causa dano |
| `Commit` | o telegraph definitivo foi enviado | a ação resolve; só a morte ou o `Destroy` interrompem, e sem dano |
| `Recover` | a ação terminou e tinha `recovery > 0` | o tempo de recuperação acaba |
| `Transition` | gatilho de fase ou de personalidade (5.5), ou Last Stand | a transição anunciada termina |
| `Dead` | morte ou `Destroy` | — |

A Utility só decide em `Engage`. Na prática, são de 1 a 3 decisões por segundo.

### 3.4 Corpo: tipo, família, rig, encaixes, repertório, peças (D1, REGRA)

`HumanoidAgile` e `HumanoidTitan` são **famílias** dentro do **tipo** `Humanoid`. No futuro haverá tipos não humanoides,
mas eles não serão implementados agora. As camadas abaixo ficam separadas para que um tipo novo não exija mudar o Brain.

| Camada | O que define | Onde mora (PROPOSTA) | Hoje |
|---|---|---|---|
| **Tipo corporal** (`bodyType`) | <ul><li>Anatomia geral: quais papéis de peça existem.</li><li>Quais papéis são "cabeça" e "torso" para a personalidade.</li><li>Padrão de rig e convenção de encaixes.</li><li>Adaptador `BossBody` e capacidades de locomoção.</li></ul> | `Config/BodyTypes` (novo). Hoje só `Humanoid`. | implícito (tudo é R15) |
| **Família corporal** (`familyId`) | <ul><li>Variante dentro do tipo: proporções.</li><li>`healthMult`, `damageMult`, `speedMult`, `accessoryScale`.</li><li>Rig próprio, animações próprias ou herdadas.</li><li>Repertório natural.</li></ul> | `Config/BodyFamilies` + campos `bodyType` e `repertoire` | existe, sem `bodyType` e sem repertório |
| **Rig e animações** | <ul><li>Modelo com Humanoid + Motor6D ou `AnimationConstraint`.</li><li>Animações reutilizáveis do tipo, com sobrescrita por família.</li></ul> | `ServerStorage.Rigs.<familyId>` (Studio), `getRigProblem`, `BossAnimator` | existe; **preservar** (R15 e `AnimationConstraint`) |
| **Pontos de encaixe** | <ul><li>Attachments nomeados no rig.</li><li>`Slot_<slot>` para acessórios de itens (existe).</li><li>`Part_<papel>` para peças corporais (futuro).</li></ul> | `Config/Accessories.Slots` (existe); `BodyTypes.<tipo>.parts` (futuro) | só acessórios |
| **Repertório natural** | Golpes do corpo, como aproximação e área em volta de si. Não vêm de itens nem de peças. | `BodyFamilies.<id>.repertoire` → ids em `Config/BossAbilities` com `origin = "Body"` | não existe |
| **Peças cosméticas** | <ul><li>Todas as peças trocam só a aparência.</li><li>Nenhuma dá atributo ou habilidade (REGRA).</li></ul> | inventário de peças (CLI, futuro) + catálogo público `Config/BodyParts` (futuro) | não existe |
| **Personalidade herdada** | Só dos papéis `head` (0,70) e `torso` (0,30) do tipo (REGRA). | `BodyTypes.<tipo>.personality = { head = <papel>, torso = <papel> }`; pesos em `server/BossBrainConfig` | não existe |
| **Capacidades dos itens de poder** | Habilidades, elemento e atributos do boss. | `Config/Items`, `Config/BossAbilities` | existe |

**Regras do corpo (PROPOSTA):**
- Uma família declara um único `bodyType`. Peças (futuro) declaram `bodyType` e papel, e só encaixam no mesmo tipo.
  Encaixar peças entre tipos diferentes fica para quando houver mais de um tipo (fora desta fase).
- A família pode ter proporções, encaixes e movimentos próprios. Quando for compatível, usa o rig humanoide padronizado
  e as animações do tipo. Isso é o modelo humanoide de referência combinado antes: rig, articulações, encaixes e
  animações reutilizáveis. Nesta fase nenhum modelo ou animação novo é produzido.
- O tipo `Humanoid` declara os papéis `Head`, `Torso`, `LeftArm`, `RightArm`, `LeftLeg`, `RightLeg`, com
  `personality = { head = "Head", torso = "Torso" }`.
  - Um tipo futuro, como uma serpente, declara os próprios papéis (por exemplo, crânio e corpo) e indica qual faz cada
    papel de personalidade.
  - Um tipo sem os dois papéis não é aceito (validador do catálogo).
- **Validador do catálogo** (teste):
  - toda família tem `bodyType` existente;
  - todo item do `repertoire` existe e tem `origin = "Body"`;
  - toda capacidade exigida pelo repertório (`requiresBody`) é oferecida pelo tipo;
  - todo tipo tem os papéis `head` e `torso`.

### 3.5 O Brain não depende de Humanoid (REGRA; desenho PROPOSTA)

Brain, Perception, Movement, Repertoire e Combo **só** falam com o adaptador `BossBody`. Nenhum deles lê `Humanoid`,
`HumanoidRootPart`, braços, pernas ou nomes de partes R15.

```lua
export type BossBody = {
	kind: string,                                   -- "Humanoid" (único hoje)
	capabilities: { [string]: boolean },             -- "Walk", "Lunge", "Leap" (Humanoid); futuros: "Fly", "Burrow"...
	position: (self) -> Vector3,
	velocity: (self) -> Vector3,
	facing: (self) -> Vector3,
	radius: (self) -> number,                        -- alcance corpo a corpo e colisão
	speed: (self) -> number,                         -- velocidade de deslocamento atual
	moveTo: (self, point: Vector3) -> (),
	stop: (self) -> (),
	face: (self, direction: Vector3) -> (),
	displace: (self, spec: { kind: string, to: Vector3, duration: number }) -> boolean, -- Lunge/Leap
	playAction: (self, name: string, duration: number?) -> (),  -- nome lógico ("Windup", "Lunge"); opcional
	isAlive: (self) -> boolean,
	healthFraction: (self) -> number,
	destroy: (self) -> (),
}
```

- **`HumanoidBody`** (único agora) embrulha o que já existe: `Humanoid:MoveTo`, `HumanoidRootPart`, `WalkSpeed` e
  `BossAnimator`. Não muda a criação do rig nem a validação R15/`AnimationConstraint`.
- **Opções do repertório** declaram `requiresBody = { "Leap" }`. O `Repertoire` só oferece uma opção se o corpo tiver
  essa capacidade.
- **`BossAbilityService`:** a âncora `Self` passa a ser `body:position()`.
- **Fora desta fase (risco registrado, seção 13):** um tipo não humanoide também exige abstrair a vida do `Boss`, que
  hoje usa `humanoid.Health` em `IsAlive`, `TakeDamage` e `SetScale`. O Brain já fica pronto porque usa só
  `isAlive` e `healthFraction`.

### 3.6 Onde mora cada coisa (PROPOSTA)

```
src/server/BossBrain/      Brain, Perception, Memory, Utility, Considerations, Threat, Movement,
                           Combo, Repertoire, Fairness, Personality, DecisionLog
src/server/BossBody/       init (fábrica por bodyType), HumanoidBody
src/server/BossModifiers/  init (registro + validador), Counterattack, InfernalGround, Firestorm
src/server/ArenaHazards.luau
src/server/BossBrainConfig.luau        -- pesos exatos de personalidade, perfis de Guardiões, SeedVersion (não replica)
src/shared/Config/BossBrain.luau       -- regras públicas: tempos, orçamentos por categoria, limites
src/shared/Config/BossModifiers.luau   -- catálogo público (nomes, família, requisitos, incompatibilidades, avoid)
src/shared/Config/BodyTypes.luau       -- tipos corporais (papéis, personalidade, capacidades)
```

Os pesos exatos de personalidade ficam só no servidor. Tudo em `ReplicatedStorage.Shared` é legível pelo cliente.

---

## 4. Inteligência justa

### 4.1 Invariantes (checadas pelo `Fairness` e cobertas por testes)

| # | Invariante | Como é garantida |
|---|---|---|
| I1 | Toda ação que causa dano tem **telegraph definitivo** enviado antes, com `windup ≥ MinWindup[categoria] + LatencyMargin` | `Fairness:approve` recusa abaixo do piso |
| I2 | A área trava no telegraph | `BossAbilityService` (já é assim) |
| I3 | O Brain não lê entrada ainda não executada; só fatos aplicados e posições replicadas | o Brain não assina remotes |
| I4 | Cooldowns respeitados; nenhum modificador reduz abaixo do piso | cooldown vive no executor; validador do catálogo |
| I5 | Um telegraph definitivo sempre resolve; só a morte ou o `Destroy` param, e sem dano | estado `Commit` |
| I6 | Brain, personalidade e peças não mudam atributos. O Brain adapta **estratégia** (alvo, opção, posição, ritmo dentro do orçamento), nunca números, e nunca compensa a defesa de alguém aumentando o próprio dano | o Brain não escreve em `config` nem em `damageMult` |
| I7 | Teto de ameaças simultâneas por jogador | livro de telegraphs do encontro |
| I8 | Área segura mínima na arena | `ArenaHazards` + `Fairness` |
| I9 | Recuperação depois de ação pesada | `recovery` por habilidade (tag `Heavy`) |
| I10 | Só há opção para habilidade, movimento natural ou modificador presente | o `Repertoire` é a única fonte |
| I11 *(nova, D5)* | **Preparação ≠ telegraph.** Um *tell* (Feint, postura) nunca causa dano e tem sinal visual distinto do telegraph definitivo. Depois de um tell pode vir um ataque **ou nada**; se vier ataque, I1 conta a partir do telegraph dele, nunca do tell | `Fairness` recusa dano sem telegraph; o contrato de VFX separa as duas linguagens visuais |
| I12 *(nova, REGRA)* | **Dano bruto uniforme.** Numa execução, o dano bruto é o mesmo para todos os alvos: `config.damage × ability.damageMult × boss.damageMult` no instante da resolução. Nenhum termo depende do alvo (defesa, DR, vida máxima, barreiras, nível, personalidade). A redução vem depois, só no alvo: `CombatService.damagePlayer` → `StatFormulas.incomingDamage` | o executor calcula o dano bruto uma vez por execução e passa o mesmo valor a cada alvo; teste: dois alvos com DR diferentes na mesma execução têm o mesmo `amount + prevented` em `PlayerDamaged` |

`LatencyMargin` em config: PROVISÓRIO 0,15 s, afinado no Studio (TESTE MANUAL).

### 4.2 Competência × pressão

| Igual para todas as categorias (competência) | Orçamento por categoria (pressão, `Config/BossBrain.Categories`, PROVISÓRIO Standard / Enhanced / Ascended) |
|---|---|
| não desperdiça habilidade | `MinWindup`: 0,7 / 0,6 / 0,5 s + margem |
| mesmas *considerations* para escolher alvo e opção | `DecisionPause`: 1,0 / 0,8 / 0,6 s |
| anti-repetição, anti-indecisão, histerese | `LeadFraction` (previsão no ataque): 0,3 / 0,6 / 0,85 |
| memória e correção de padrões | `AdaptRate`: 0,5 / 1 / 1,5 × base |
| lê vulnerabilidades observáveis | `MaxThreatsPerPlayer`: 1 / 2 / 3 |
| reposiciona e **intercepta** (4.4) | `ComboMaxSteps`: 2 / 3 / 4 |
| | `Phases`: 0 / 1 / 2; `ArenaControl`: nenhum / perigos / dinâmico |

### 4.3 O que o boss pode observar

| Pode | Não pode |
|---|---|
| posição atual e velocidade estimada (2 s de amostras por jogador) | posição futura exata; remotes não validados |
| "viu um Dash" (`movementSince`) + o cooldown público do Dash | cooldown interno do jogador |
| habilidades **usadas** neste encontro | loadout não usado |
| fração de vida, distância, agrupamento, quem está atrás | substats, DR |
| autoria de dano, cura e proteção (fatos) | input, câmera, intenção |

**Previsão no ataque:** `âncora = posição + velocidade × windup × LeadFraction`, com a velocidade limitada a `WalkSpeed`
e a âncora presa na arena. A área trava no telegraph.

### 4.4 Repertório natural e interceptação (D1, REGRA A + C)

**Repertório natural por família.** Todo boss tem pelo menos uma resposta de aproximação vinda do corpo.

- **Exemplos para a simulação (PROVISÓRIOS).** Nomes e números finais são conteúdo do dono e só entram no catálogo
  depois de definidos.

  | Família | Golpe | Tipo | Alcance | Windup | Recuperação | Cooldown | Multiplicador de dano | `requiresBody` |
  |---|---|---|---|---|---|---|---|---|
  | HumanoidAgile | Investida | linha de 6 de largura até o ponto previsto | 15–40 | 0,8 s | 0,8 s | 8 s | 0,9 | `Lunge` |
  | HumanoidTitan | Salto | círculo de raio 8 na âncora | 20–55 | 1,2 s | 1,0 s | 10 s | 1,1 | `Leap` |
  | HumanoidTitan | Pisão | círculo de raio 10 em volta de si | 0–10 | 1,0 s | 0,8 s | 9 s | 1,1 | `Walk` |

- Os golpes naturais usam o dano do boss (`config.damage × damageMult`) e passam pelo mesmo `BossAbilityService` e pelo
  `Fairness`.
- Não têm elemento (`element = nil`, telegraph na cor neutra): são do corpo, não de um item.
- Não são skills do jogador.

**Interceptação (competência, igual para todas as categorias).** O alvo está em `p`, com velocidade estimada `v`; o
boss está em `b`, com velocidade `s`. Com `d = p − b`, o tempo de encontro `t` é a menor raiz positiva de:

```
(v·v − s²)·t² + 2·(d·v)·t + d·d = 0
destino = p + v·t                      (preso na arena; replanejado a cada tick de percepção, com IntentDwell)
sem raiz positiva (alvo mais rápido) → destino = p + v·min(|d|/s, TInterceptMax)    TInterceptMax PROVISÓRIO 1,5 s
```

**Ganho da corda contra o arco** num kite em círculo de raio `R`:

| θ | arco/R | corda/R | Ganho |
|---|---|---|---|
| 60° | 1,047 | 1,000 | 4,5% |
| 90° | 1,571 | 1,414 | 10% |
| 180° | 3,142 | 2,000 | 36% |

Com a interceptação e o golpe de aproximação, a janela de 50–70 studs deixa de ser segura sem mudar atributo.
"Enfurecer" com bônus de velocidade e aumentar o alcance das habilidades foram rejeitados: violam I6 ou mexem no
balanceamento dos itens.

### 4.5 Contra repetição, indecisão, troca constante de alvo e desperdício

| Problema | Mecanismo (PROVISÓRIO, em `Config/BossBrain`) |
|---|---|
| Repetição | <ul><li>Penalidade por recência (meia-vida de 8 s) e por trigrama.</li><li>No máximo 2 iguais seguidas.</li><li>Sorteio ponderado entre as opções com pontuação ≥ 90% da melhor.</li><li>RNG semeado por encontro.</li></ul> |
| Indecisão | Só decide em `Engage`. Cada intenção dura pelo menos `IntentDwell` = 0,8 s. As inversões entram como métrica. |
| Troca de alvo | <ul><li>Permanência mínima de 3 s.</li><li>O novo alvo precisa de +25% de pontuação.</li><li>Morte, saída da arena ou perda do `arenaAccess` liberam a troca na hora.</li></ul> |
| Prisão num alvo | Fadiga de foco (6.3). |
| Desperdício | Valor esperado mínimo: alvos previstos na área × taxa de acerto da memória ≥ limiar. |

---

## 5. Personalidades

### 5.1 As oito como preferências (sem atributo)

| Perfil | Preferências | Risco a controlar |
|---|---|---|
| Aggressive | `Pressure`, `Melee`, `GapClose`; recuperação curta dentro do piso | não ignorar I1/I9 |
| Defensive | distância segura, `Counter`, `Zone` em volta de si | virar "boss que foge": orçamento de recuo |
| Tactical | mais peso ao valor esperado; combos completos; punir cooldown observado | — |
| Predatory | vulnerabilidade observável | perseguir iniciante: fadiga (D6) |
| Chaotic | temperatura maior entre as **boas** opções | nunca abaixo do valor esperado mínimo |
| Controller | `Zone`, `Area`, negar espaço | pouca expressão sem zonas |
| Duelist | um alvo de duelo por vez, `Precision`, `Counter` | fadiga e liberação valem |
| Adaptive | `AdaptRate` × 1,5; troca de estratégia visível por fase | não pode ser só "mais forte" |

### 5.2 Herança: cabeça 70%, torso 30% (REGRA)

**Quais peças influenciam:**
- Só as peças nos papéis `head` e `torso` do tipo corporal influenciam a personalidade, com pesos **0,70** e **0,30**.
- Todas as demais peças são exclusivamente cosméticas.
- Nenhuma peça concede atributos, habilidades ou inteligência superior.
- Raridade e acessórios não entram.

**Perfil das peças:**
- Todas as peças de um mesmo Guardião carregam o mesmo perfil de autoria, que pode ser puro ou híbrido.
- **Peça inicial** (não vem de Guardião): carrega o **perfil de semente** `S` (5.4).

**Escolha:** o jogador não escolhe a personalidade diretamente. A escolha indireta (montar cabeça e torso conhecidos)
é aceita.

**Validação de autoria dos Guardiões (PROPOSTA):**
- Um Guardião tem 1 ou 2 perfis.
- Os pesos são inteiros em porcentagem e somam 100.
- O principal é estritamente maior que o secundário.

O limite de 2 perfis garante a preservação exata da seção 5.3.

### 5.3 Resolução: dominante + secundário normalizados (D3, REGRA)

Os pesos são inteiros (porcentagem), então a conta é exata e não há empate por arredondamento:

```
s[p] = 7·H[p] + 3·T[p]                                (escala 0–1000; H, T em % inteiros)
mesmo Guardião na cabeça e no torso → perfil de autoria do Guardião, sem cálculo (preservação integral, REGRA)
dominante d = maior s
    empate → o perfil principal da cabeça; depois, a ordem fixa do catálogo
secundário c = 2º maior s com s > SecondaryMin (PROVISÓRIO 0: nada é descartado por ser pequeno)
    empate → o perfil da cabeça; depois, a ordem do catálogo
w_d = s[d] / (s[d] + s[c]),   w_c = s[c] / (s[d] + s[c])     (sem secundário: w_d = 1)
multiplicador[tag] = w_d·M_d[tag] + w_c·M_c[tag]
do 3º perfil em diante: fora (o modelo é sempre de no máximo 2 perfis)
```

- `SecondaryMin` e um eventual teto de `w_c` (`SecondaryWeightMax`, PROVISÓRIO 1 = sem teto) ficam em
  `server/BossBrainConfig`. São **calibrados depois**, na simulação da 4.C (REGRA: calibrar limites posteriormente).
- O corte de 0,25 e o teto de 0,40 da versão anterior foram removidos.

**Casos:**

| # | Cabeça | Torso | `s` (÷1000) | Resultado normalizado | Texto ao jogador |
|---|---|---|---|---|---|
| 1 | A puro | A puro | A 1,00 | A 1,00 | "Puramente A" |
| 2 | A puro | B puro | A 0,70 · B 0,30 | A 0,70 · B 0,30 | "A, com traços de B" |
| 3 | Guardião A70/C30 | mesmo Guardião | — | A 0,70 · C 0,30 (autoria preservada) | "A, com traços de C" |
| 4 | A70/C30 | B puro | A 0,49 · B 0,30 · C 0,21 | A 0,620 · B 0,380 (C é o 3º) | "A, com traços de B" |
| 5 | A60/B40 | B puro | B 0,58 · A 0,42 | **B** 0,58 · A 0,42 | "B, com traços de A" |
| 6 | A55/B45 | B55/A45 | A 0,52 · B 0,48 | A 0,52 · B 0,48 | "A, com traços de B" |
| 7 | inicial (S) | B puro | S 0,70 · B 0,30 | S 0,70 · B 0,30 | "S, com traços de B" |
| 8 | A puro | inicial (S) | A 0,70 · S 0,30 | A 0,70 · S 0,30 (ou A 1,00 se S = A) | "A, com traços de S" ou "Puramente A" |
| 9 | A90/B10 | A puro | A 0,93 · B 0,07 | A 0,93 · B 0,07 (mantido: não há corte) | "A, com traços de B" |
| 10 | A80/B20 | C puro | A 0,56 · C 0,30 · B 0,14 | A 0,651 · C 0,349 | "A, com traços de C" |
| 11 | A puro | Guardião A80/B20 | A 0,94 · B 0,06 | A 0,94 · B 0,06 | "A, com traços de B" |

**Leitura dos casos:**
- A cabeça define a identidade; o torso define o traço.
- O torso só vira o dominante quando a cabeça já é híbrida (caso 5).
- Misturas perto de meio a meio (caso 6) são aceitas agora; o teto entra se a calibração mostrar perda de legibilidade.

### 5.4 Personalidade inicial estável (D4, REGRA)

```
chave = "<UserId>:<familyId>:<SeedVersion>"
h = 2166136261
para cada byte x da chave: h = bit32 de ((h XOR x) × 16777619)     (FNV-1a 32 bits)
S = Catálogo[(h mod 8) + 1]
```

- A semente é determinística e não salva nada: ressummonar ou trocar itens não muda `S`.
- Trocar entre peças iniciais cosméticas também não muda `S`, porque a chave não inclui a peça.
- `SeedVersion` fica em `server/BossBrainConfig`. Mudar esse valor sorteia de novo a semente de todos e deve ser
  comunicado.
- Probabilidade de um perfil desejado aparecer entre `F` famílias: `1 − (7/8)^F`.
  - F = 1: 12,5%; F = 2: 23,4% (hoje); F = 4: 41,4%; F = 8: 65,6%.
- A família entra na chave, mas o tipo não: duas famílias do mesmo tipo têm sementes independentes.

### 5.5 Transições comportamentais (sem bônus secreto)

**Gatilhos (config):**
- limiar de vida;
- tempo de luta;
- mudança no número de participantes;
- sinal da memória.

**Efeitos permitidos:**
- trocar o dominante e o secundário;
- mudar a temperatura;
- liberar padrões já presentes no repertório;
- avançar de fase (só em categorias com `Phases > 0`).

**Regras:**
- Toda transição passa pelo estado `Transition`, com aviso.
- No máximo 2 por encontro.
- Nunca muda HP, dano, velocidade, DR, nem um cooldown abaixo do piso.

### 5.6 Exibição da tendência (D11, REGRA)

| Onde | Quem vê | Conteúdo |
|---|---|---|
| Prévia no Boss Gate | o invocador | texto do boss resultante (5.3), pelo remote de leitura `PreviewBoss` (REGRA P1; contrato, seção 3.3) |
| Barra do boss | todos os participantes | o mesmo texto |
| Tooltip de cabeça e torso | o dono da peça | a tendência do perfil da peça no mesmo formato ("Puramente A" / "A, com traços de B"). Fica coerente com a prévia, que mostra o mesmo quando cabeça e torso são do mesmo Guardião. |
| Owner Panel | só administrador (`AdminConfig`) | vetor completo, pesos `w_d`/`w_c`, origem (cabeça, torso, semente) |

**Transporte:**
- O servidor envia só ids de rótulo (`dominant`, `secondary?`), pelo atributo do modelo do boss e pela resposta da
  prévia.
- Pesos, vetores e porcentagens nunca chegam ao cliente comum.
- Sem palavras de intensidade ("levemente", "fortemente"), que virariam faixas numéricas deduzíveis.

### 5.7 Equilíbrio e recompensa (D2, REGRA)

- **Recompensa:** não depende da personalidade (multiplicador 1 para todas).
- **Equilíbrio:** os perfis se equilibram **pelo comportamento** (preferências, temperatura, transições), nunca por
  atributo ou bônus secreto.
- **Meta de calibração (4.C):** tempo para matar e dano recebido de cada perfil dentro de ±20% da mediana, por categoria
  e por bot.

---

## 6. Ameaça

### 6.1 Fontes

| Fonte | Entrada | Existe hoje? |
|---|---|---|
| Dano | `DamageDealt.normalized × ThreatPerDamage` | sim |
| Dano no escudo do boss | `BossShieldDamaged.normalized × ThreatPerDamage` (Absorption, D5) | não; nasce com o modificador |
| Cura / proteção | `HealDone` / `DamageAbsorbed` | não (`Capabilities` false) |
| Buff / debuff | `attributed` em `DamageDealt` | estrutura sim, mecânica não |
| Taunt | `Taunted` (reservado) | não |
| Proximidade | pequeno bônus por estar perto | sim (Perception) |

O Threat assina `GameEvents` filtrando pelo `encounterKey` do boss. Nada vem do cliente.

### 6.2 Escolha do foco

```
ameaça(t) = Σ eventos · e^(−Δt·ln2 / 10 s)                       (meia-vida PROVISÓRIO 10 s)
pontuação_foco = ameaça × M_personalidade × alcançável × (1 − F) + V
    V = bônus de vulnerabilidade observável, V ≤ 0,30 × pontuação base
troca: pontuação_nova > 1,25 × pontuação_atual  E  permanência ≥ 3 s
```

O foco define o movimento. Cada ataque ainda escolhe o próprio alvo.

### 6.3 Fadiga de foco obrigatória (D6, REGRA)

```
dispara quando: foco contínuo ≥ τ  OU  ataques seguidos no mesmo alvo ≥ N
F = FatigueMax no disparo, caindo linearmente até 0 em FatigueDecay (6 s)
```

| Categoria | τ | N | FatigueMax |
|---|---|---|---|
| Standard | 12 s | 4 | 0,60 |
| Enhanced | 9 s | 3 | 0,60 |
| Ascended | 7 s | 3 | 0,60 |

**Limites por personalidade (PROVISÓRIO):**
- Duelist: τ × 1,5 (máximo 18 s).
- Predatory: `V` até o teto de 0,30.
- Nenhum perfil baixa `FatigueMax` abaixo de 0,40 nem ignora a liberação por morte ou saída.

**Taunt futuro:**
- Duração do k-ésimo taunt seguido numa janela de 20 s: `4 s × 0,5^(k−1)`.
- Imunidade de 3 s depois.
- Resistir a um taunt só com aviso visível.

**Metas de teste, não restrições (REGRA):**
- Tanque: cerca de 60–75% da atenção.
- Iniciante num duo: ≤ 50% dos ataques recebidos.
- Essas porcentagens são **metas de calibração** medidas pela simulação. O runtime **não** tem nenhum limitador que
  force essas porcentagens: só a fadiga e a ameaça decidem.

---

## 7. Contribuição (resumo; formato exato no contrato)

- **Divisão de papéis:** o CLI é dono da fórmula A5 e da elegibilidade. O Desktop entrega fatos confiáveis e aditivos.
- **Campos e fatos novos:**
  - `intended` e `bossCastId` em `PlayerDamaged` e `Dodged`;
  - `BossTargeted`, `BossShieldDamaged` e `MechanicResolved`;
  - `endReason` no fim do encontro;
  - `attacksDrawn`, `attention` e `shieldDamage` no ledger.
- **Dano no escudo (D5 + C1, REGRA):**
  - Conta para **contribuição** (pelo dano efetivo ao escudo) e para **Threat**.
  - **Não** conta para a Mastery natural nem para missões normais de dano: não gera `DamageDealt`.
  - Enquanto a A5 não substitui a regra atual, o `share` do `ArenaService` (5%) soma o dano ao escudo, normalizado
    pela vida máxima.
- **Detalhes:** `PHASE4_CONTRACT.md`, seção 4.

---

## 8. Modificadores

### 8.1 Modelo de dados (`Config/BossModifiers`, público)

```lua
export type ModifierDef = {
	name: string,
	family: "Universal" | "Elemental" | "Resonance",
	tier: "Common" | "Advanced" | "Special",        -- 5 / 3 / 1 usos por pacote (D10)
	cost: number,
	avoid: number,                                   -- fração esperada de dano evitado (teto por categoria, 8.3)
	requires: {
		elements: { string }?,                       -- elementos oficiais nos itens do boss
		derived: { string }?,                        -- vertentes (campo derivedElement dos itens, D7)
		minCategory: string?,
	},
	incompatible: { string },
	tags: { string },
	options: { string },
	params: { [string]: any },
}
```

### 8.2 Contrato do módulo (`server/BossModifiers/<Id>`)

```lua
attach(ctx: { boss, body, brain, hazards, fairness, encounter, params, rng }) -> Handle
Handle = {
	options: (snapshot, memory) -> { Option },
	onFact: ((name: string, fact: any) -> ())?,
	onTransition: ((phase: number) -> ())?,
	describe: () -> { [string]: any },
	destroy: () -> (),                               -- obrigatório
}
```

Nada do modificador sobrevive ao encontro. As zonas ficam em `Workspace.Runtime.Encounter_<id>` e são destruídas em
qualquer saída.

### 8.3 Composição segura

1. **Teto de quantidade por categoria:** 1 / 2 / 3 modificadores. Nos contratos, a composição é de autoria.
2. **Teto de evasão de dano:** `Σ avoid ≤ AvoidCap[categoria]`, PROVISÓRIO 0,10 / 0,15 / 0,20.
3. **Incompatibilidades** por id e por tag.
4. **Invariantes I7, I8, I9 e I11** checadas também em execução.
5. **Validador estático:** requisitos satisfazíveis, sem ciclos, nenhuma combinação permitida acima dos tetos.
6. **Simulação** de toda combinação permitida no teto de cada categoria.
7. **Ressonâncias curadas:** cada uma é uma entrada explícita do catálogo.

### 8.4 Elementos e vertentes (D7, REGRA)

**Campo novo:** `derivedElement` em `Config/Items` e em `Config/BossAbilities`. O nome é o mesmo que as skills do
jogador já usam, e o `CombatFacts` já o lê.

```
exige {Water, Fire[Lightning]} ⇔ ∃ item.element = Water  ∧  ∃ item.element = Fire com item.derivedElement = Lightning
elemento do boss = maioria entre os itens; empate → item mais antigo da lista (regra atual, sem mudança)
```

**MagmaHeart e MagmaEruption → `element = "Earth"`, `derivedElement = "Lava"` (REGRA):**
- Os ids não mudam, então os dados salvos não mudam e não há migração.
- A identidade visual é preservada (PROPOSTA): a cor sai de `colorOf(element, derivedElement)`. A tabela de cores
  das vertentes começa com `Lava` igual à cor atual de Fire (255, 96, 64), de modo que nada muda na tela.

**StormCrown / StormCall: permanecem Wind puro (REGRA D7-b, `derivedElement = nil`). Nada muda.** Evidências da
verificação:

| Evidência | Aponta para |
|---|---|
| `Items.StormCrown`: `element = "Wind"`, `speed = +5` (mobilidade, típica de Wind) | Wind |
| `BossAbilities.StormCall`: `Wind`, `Barrage` de 5 golpes de raio 4 caindo de 30 studs (`burstHeight`) | neutro: a forma lembra raios, mas o dado é Wind |
| VFX: efeito genérico `BossAbility` na cor de Wind; não há look nem asset de raio para o StormCall | Wind |
| `RewardConfig.Drops.StormCrown`: cai de bosses Wind ou Darkness | Wind |
| GDV2: "raio" pertence a Fogo, mas o exemplo de Guardião Zephyros usa "tempestade" como vento | ambos |
| Modificador de teste Firestorm (Fire + Wind) usa o StormCall como Wind | Wind |

Como Fire/Lightning, mudariam o elemento, a regra de drop, os requisitos do Firestorm e a cor. Por isso ficam em Wind.

**Impactos de MagmaHeart → Earth/Lava (verificados no código):**

| Área | Impacto | Dono |
|---|---|---|
| `BossBuilder` (maioria) | Composições com MagmaHeart contam Earth. Ex.: `{TideOrb, EmberCore, MagmaHeart}` hoje é Fire (2 de Fire); passa a Water (empate 1-1-1 → item mais antigo da lista). O teste `Formulas.spec:30` muda de expectativa (mudança aprovada). | Desktop |
| `Boss` | `DisplayName` "`<elemento>` Boss" e a cor do `ElementGlow` seguem o elemento do boss (pode virar Earth). | Desktop (usar `colorOf`) |
| `BossAppearance` | O placeholder do acessório usa `Elements[item.element]`; passa a `colorOf`, que mantém o vermelho da Lava. | Desktop |
| `client/Vfx/Effects/BossAbility` | A cor do telegraph usa `Elements[def.element]`; passa a `colorOf` (mantém o visual). | Desktop |
| `RewardService.getCandidates` (drops) | <ul><li>Um boss com MagmaHeart passa a satisfazer regras com Earth: o drop de **ShadowFang** (`Light, Earth`).</li><li>Sem outro item de Fire, deixa de satisfazer regras com Fire, como o drop de **MagmaHeart** para convidados.</li></ul> | **CLI** (revisar `RewardConfig.Drops`) |
| `BossDefeated.elements` → `DefeatBoss` com `element` | <ul><li>A diária "derrotar boss de Earth" (`Config/Daily`) passa a contar bosses com MagmaHeart.</li><li>Um objetivo "derrotar boss de Fire" deixa de contar MagmaHeart sozinho.</li><li>Missões em `Config/Quests` não filtram elemento hoje.</li></ul> | **CLI** (aceitar ou ajustar) |
| Mastery, `EncounterLedger.damageByElement`, `Dodged` | Sem impacto: usam o elemento da skill do **jogador**, não o do boss. | — |
| UI (toast de invocação, Owner Panel, Inventário) | O texto do elemento mostra Earth. O cartão do item no Inventário passa a Earth, com cor e ícone de Earth, a menos que use `colorOf`. | Desktop |
| Dados salvos | Nenhum: `itemIds` e `dropMisses` usam ids. | — |

### 8.5 Mecânicas justas (D5, REGRA com ajustes)

**Feint:**
- Uma **preparação** (`Tell`, I11) pode enganar.
- Ela tem sinal visual próprio, distinto do telegraph definitivo (sem área no chão, forma e cor de "preparação").
- Depois dela pode vir um ataque diferente, o ataque preparado ou nada. **Não é obrigatório que os dois ataques
  aconteçam.**
- Uma vez anunciado um telegraph definitivo, valem I1, I2 e I5: ele resolve e respeita o piso de windup contado a
  partir dele.
- Valores PROVISÓRIOS:
  - sinal de preparação ≥ 0,3 s;
  - no máximo 1 Feint a cada 20 s;
  - `avoid` ≈ 0.

**Mirage:**
- As cópias são identificáveis por um sinal observável (sem sombra ou reflexo, com outro som).
- São **não alvejáveis**: os golpes atravessam.
- Não causam dano e **nunca emitem telegraph definitivo**.
- Acertar o boss real dissolve as cópias.
- Valores PROVISÓRIOS: 2 cópias (Enhanced) ou 3 (Ascended); duração de 8 s; cooldown de 30 s.

**Evasion:**
- Passo lateral visível, com cargas e atraso de reação.
- Valores PROVISÓRIOS:
  - 2 cargas, cada uma recarregando em 10 s;
  - atraso ≥ 0,25 s;
  - 6 studs de deslocamento;
  - `avoid` ≈ 0,13, o que exige `minCategory = Enhanced` pelo teto.

**Absorption:**
- Escudo temporário e anunciado, quebrável por dano de **qualquer** elemento.
- Não cura o boss.
- O dano efetivo ao escudo conta como contribuição (`BossShieldDamaged`); a quebra gera `MechanicResolved`.
- **Recalibração, porque a proposta de 10% passava do teto:**

  ```
  avoid ≈ f·n / (1 + f·n),   n = T / c   (escudos por luta; T = duração, c = cooldown)
  T = 90 s, c = 25 s → n = 3,6
  f = 0,10 → avoid ≈ 0,26 (acima de qualquer teto)
  f = 0,03 → avoid ≈ 0,10
  f = 0,04 → avoid ≈ 0,13
  ```

  - **PROVISÓRIO:** `f = 0,03` da vida máxima atual, duração de 6 s, cooldown de 25 s, `minCategory = Enhanced`.
  - O escudo expira em 6 s, então o `avoid` real fica abaixo da estimativa.

**Last Stand:**
- Usa o estado `Transition` com aviso, uma vez por encontro, com vida ≤ 25% (PROVISÓRIO).
- Tem 1,5 s sem agir (janela de punição) e libera padrões.
- **Sem bônus oculto:** qualquer efeito numérico precisa estar declarado no catálogo e aparecer na UI do modificador.

**Legion (adds)** fica fora. Exige um novo tipo de alvo no combate, que pede fase própria.

### 8.6 Três modificadores de teste (primeiro lote)

| Modificador | Família | Exercita | Depende de |
|---|---|---|---|
| **Counterattack** | Universal | `Tell` de postura (I11), `onFact`, I9, `MechanicResolved` | animação e telegraph provisórios |
| **Infernal Ground** | Elemental (Fire) | `ArenaHazards`, limpeza, I8, dano periódico em jogador | item de Fire; VFX de zona provisório |
| **Firestorm** | Resonance (Fire + Wind) | requisito de 2 elementos, combo `FireBurst → WindSlash/StormCall` | itens de Fire e de Wind |

Nenhum dos três depende de D5. Com StormCall em Wind (D7-b), o Firestorm fica como está. Com o D7, um boss só com
MagmaHeart deixa de satisfazer Fire.

### 8.7 Cargas de modificador (D10, REGRA)

| Regra | Valor |
|---|---|
| Usos por pacote | Common **5**, Advanced **3**, Special **1** |
| Consumo | quando o encontro inicia de fato: depois do `Boss.new` com sucesso e antes de o Brain agir |
| Reembolso | **somente por falha comprovada do servidor**: `ServerShutdown`, `InternalError`, `BossLost`. Ausência de dano, curta duração, abandono, wipe, derrota e encerramento normal pelo Owner Panel **não** dão reembolso |
| Situação ambígua | um consumo **pendente** não prova falha. A recuperação é persistente e idempotente e **não reembolsa** o que não tiver prova (contrato, 7.3) |
| Bônus | para todos os participantes **elegíveis** (contribuição obrigatória), pelas regras de recompensa por nível (CLI) |
| Idempotência | uma carga por `encounterKey` e por modificador |

O mecanismo (registro por encontro, fechamento com motivo e recuperação sem reembolso automático) está no contrato,
seção 7.

---

## 9. Categorias (D8, REGRA)

| | Standard | Enhanced | Ascended |
|---|---|---|---|
| Nível para **criar** (invocador) | 1 | 30 | 60 |
| Nível para **participar** | qualquer | qualquer | qualquer |
| Modificadores | ≤ 1 | ≤ 2 | ≤ 3 |
| Fases | 0 | 1 | 2 |
| Repertório | itens + básico + natural | + combos planejados, armadilhas, transição de personalidade | + ressonâncias, controle de arena, mecânicas simultâneas compatíveis |
| Pressão (4.2) | baixa, ensinável | alta, reativa | muito alta, adaptável |
| HP / dano | multiplicadores de categoria no `EncounterScaling` (**CLI**), sem atributo defensivo no dano (abaixo) | | |

**Criação:**
- A categoria é escolhida explicitamente no Boss Gate.
- O remote continua o `CreateBoss`, com um terceiro argumento opcional `setup` (contrato, seção 3.2), validado no
  servidor: tipo, posse, nível do invocador, teto de modificadores.

**Participação (REGRA):**
- A restrição de nível para participar foi **rejeitada**.
- Qualquer jogador pode participar de qualquer categoria **dentro da janela de entrada de 15 s**.
- **Início da janela (J1):** quando o encontro entra de fato em `Active`, isto é, quando o boss já existe. Os 3 s de
  `StartDelay` contam dentro da janela.
- **Retorno (J2):** quem já foi admitido no encontro pode voltar depois da janela, após morte ou reconexão, com as regras
  de retorno atuais (`DeathReturnCooldown`, travas de retorno).
  - A admissão é registrada **por UserId e por encontro**, porque reconectar cria outro objeto `Player`.
  - A janela limita só a **primeira** entrada.
- **Hoje:** o código permite entrar durante todo o estado `Active`. A janela é mudança da 4.D no `ArenaService`.

**Escala do dano (REGRA, correção de segurança):**
- Rejeitada a escala do dano do boss pela defesa individual do alvo (fator defensivo com expoente β = 0,3).
- O mesmo ataque tem o mesmo dano bruto para todos os alvos nas mesmas condições de execução (I12).
- O tanque recebe menos dano **efetivo** por DR, barreiras e proteções. O investimento dele em defesa **nunca** aumenta o
  dano bruto do boss, nem no alvo nem no grupo.
- O multiplicador de dano do encontro (`damageMult`) não usa atributo defensivo: nem fator por alvo, nem o termo de
  sobrevivência do poder (`survival ^ SurvivalWeight`). Esse termo, se um dia for usado, só pode entrar na vida.
- A fórmula é do CLI (contrato, seção 5).

**Recompensa (CLI):**
- A categoria de recompensa de cada jogador é limitada à **maior categoria que ele consegue criar**.
- O bônus é de até **15%**.
- A elegibilidade por contribuição continua obrigatória.
- O Desktop não calcula nada disso: entrega `category`, a lista de participantes e os fatos (o ledger já registra
  `level` e `category` na entrada).

**Guardiões:**
- Usam o mesmo Brain, com repertório e personalidade de autoria e um *leash* territorial no `Movement`.
- Usam o mesmo `BossBody` do tipo deles.

---

## 10. Desempenho, ciclo de vida e diagnóstico

### 10.1 Orçamento (PROVISÓRIO)

| Item | Proposta |
|---|---|
| Percepção | 5 Hz, O(jogadores), pelo `BossBody` |
| Decisão | só em `Engage`; 1–3 por segundo |
| Opções × alvos | ≤ 16 × ≤ 20 por decisão |
| Interceptação | uma equação de 2º grau por tick de movimento |
| Raycasts (visão) | ≤ 8 por tick, com cache de 0,5 s; só quando houver cobertura (D9) |
| Pathfinding | desligado na arena aberta; ≤ 1 cálculo a cada 2 s, só com a visão bloqueada |
| Memória | anéis fixos: 16 ataques; 8 esquivas e 10 posições por jogador; 20 decisões |
| Remotes | nenhum tráfego novo por tick; o diagnóstico vai ao admin só quando pedido (≤ 1 Hz) |

### 10.2 Ciclo de vida

- **Ordem de destruição:** `Boss:Destroy` → `Brain:Destroy` → `handle.destroy()` de cada modificador →
  `ArenaHazards:clear()` → `body:destroy()`.
- O Threat desconecta os `GameEvents`, e a thread é cancelada.
- A memória dura só o encontro (REGRA).

### 10.3 Concorrência

- O `Fairness` e o `ArenaHazards` pertencem ao **encontro**. Com 2 bosses (contratos futuros), os tetos I7 e I8 são
  compartilhados.

### 10.4 Diagnóstico (só desenvolvedor)

- **Registro de decisão:** `{at, state, chosen, reasonTags, alternatives (top 5 com breakdown)}`.
- **Estado da IA:** `focus`, `threatTop5`, `memory`, `combo` e `modifiers`.
- **Personalidade:** `{dominant, secondary, w_d, w_c, fullVector, origin (head, torso, seed)}`.
- **Corpo:** `body = {kind, capabilities}`.
- **Exposição:**
  - `BossBrainSnapshot`, ação de leitura em `server/Admin/ArenaActions`, autorizada por `AdminConfig`; sem remote
    novo;
  - seção de leitura em `tools/diagnostics/MYEDiagnostics.lua`;
  - o jogador comum recebe só os rótulos da seção 5.6.

---

## 11. Estratégia de testes

### 11.1 Unitários (harness)

- **Utility:** pontuação, anti-repetição, sorteio semeado.
- **Personality:**
  - conta 7/3 em inteiros;
  - mesmo Guardião preservado;
  - normalização dos 2 maiores;
  - desempates;
  - sem corte automático;
  - estabilidade da semente;
  - os 11 casos da seção 5.3 como tabela de teste.
- **Threat:** decaimento, histerese, fadiga, liberação, taunt.
- **Memory:** anéis e nada depois de `Destroy`.
- **Combo:** aborto.
- **Validadores do catálogo:**
  - corpo (3.4);
  - modificadores (requisitos, incompatibilidades, tetos de quantidade e de `avoid`);
  - autoria de Guardião (5.2).
- **Movement:** interceptação (raiz, sem raiz, presa na arena).
- **`HumanoidBody` contra um `BossBody` falso:** o Brain roda com um corpo falso **sem Humanoid**. Esse teste garante
  a independência da seção 3.5.

### 11.2 Integração (relógio virtual)

- **Paridade:** `Boss.spec` e `Arena.spec` passam. Mudanças aprovadas, como o `Formulas.spec` do D7, ficam registradas.
- **Invariantes I1–I11:**
  - tell sem dano;
  - telegraph antes de dano, respeitando o piso;
  - nada depois da morte;
  - cooldown;
  - nada cancelado pelo boss;
  - nenhum atributo alterado.
- **Ciclo de vida:** em toda saída do encontro, sem conexões, threads, instâncias ou zonas.
- **Fatos do contrato:** formato, unicidade e `endReason` corretos.
- **Janela de 15 s:**
  - a primeira entrada é aceita até 15 s depois de `Active` e recusada depois;
  - quem já foi admitido volta após morte (com a trava) ou reconexão (mesmo UserId).
- **Dano bruto uniforme (I12):** uma execução que atinge dois alvos com DR diferentes gera o mesmo `amount + prevented`
  nos dois.

### 11.3 Simulação determinística

- **Movedor cinemático** (só em `tests/harness`): move o `BossBody` falso em direção ao destino, na velocidade do boss.
- **Bots:** Rusher, Kiter, Camper, Dash-spam, Duo, Iniciante, AFK.
- **Matriz:** 8 personalidades × 3 categorias × bots × sementes fixas.
- **Métricas:**
  - tempo para matar e dano recebido;
  - janela cumprida;
  - trocas de foco;
  - desperdício;
  - repetição;
  - inversões de intenção;
  - Gini de foco;
  - área segura.
- **Dois tipos de verificação (REGRA D6):**
  - **Asserções** (falham o teste): só invariantes de justiça e de ciclo de vida.
  - **Metas** (relatório de calibração, não falham o build e não viram limitador no runtime):
    - faixa de ±20% por personalidade;
    - tanque com 60–75% da atenção;
    - iniciante com ≤ 50% dos ataques num duo;
    - Kiter recebendo dano.
- **Onde roda:** `tests/specs/BossSim.spec.luau` (rápido); varredura grande em `tools/sim`.

### 11.4 Studio (TESTE MANUAL; MCP só no testar2)

- legibilidade de telegraph × tell;
- janela real com latência;
- movimento e interceptação com o Humanoid de verdade;
- VFX;
- MicroProfiler.

---

## 12. Arquivos, dependências e etapas

### 12.1 Arquivos

| Arquivo | Ação | Dono |
|---|---|---|
| `server/BossBrain/*`, `server/BossBody/*`, `server/BossModifiers/*`, `server/ArenaHazards`, `server/BossBrainConfig` | novo | Desktop |
| `shared/Config/BossBrain`, `BossModifiers`, `BodyTypes` | novo | Desktop |
| `server/BossAI` | removido depois da paridade | Desktop |
| `server/Boss` | cria o `BossBody` e o Brain; contexto do encontro | Desktop |
| `server/BossAbilityService` | <ul><li>âncora pelo Brain e pelo `BossBody`;</li><li>resultado para a memória;</li><li>`intended`/`bossCastId`;</li><li>`recovery`;</li><li>golpes naturais com deslocamento.</li></ul> | Desktop |
| `shared/Config/BossAbilities`, `Items` | `tags`, `recovery`, `origin`, `requiresBody`, `derivedElement`; MagmaHeart/MagmaEruption → Earth/Lava | Desktop |
| `shared/Config/BodyFamilies` | `bodyType`, `repertoire` | Desktop |
| `shared/Config/Elements` (ou helper novo) | `colorOf(element, derived)` + cores de vertente | Desktop |
| `server/BossBuilder` | `setup` (categoria, modificadores, peças), personalidade | Desktop |
| `server/BossAppearance`, `client/Vfx/Effects/BossAbility`, `server/Boss` (cor) | `colorOf` | Desktop |
| `server/ArenaService` | `setup` do `CreateBoss`, gate de criação, janela de 15 s, consumo e fechamento de cargas, `endReason`, `share` com escudo | Desktop (chama as APIs do CLI) |
| `server/Combat/CombatFacts`, `EncounterLedger` | fatos e campos do contrato, seção 4 | Desktop |
| `server/Admin/ArenaActions`, `client/OwnerPanel.client` | snapshot do Brain | Desktop |
| `client/UI/*` (Boss Gate, BossBar), `client/Vfx/Effects/*` | categoria, modificadores, tendência; linguagem visual de tell × telegraph (provisória) | Desktop |
| `server/EncounterScaling`, `GameConfig.luau` (`Arena.Categories`, `Arena.JoinWindow`, multiplicadores) | escala e regras de categoria | **CLI** |
| `server/RewardService`, `RewardConfig`, contribuição A5 | recompensa por nível, bônus ≤ 15%, elegibilidade, bônus de modificador, `Drops` (D7) | **CLI** |
| `server/Data/ProfileSchema`, `PlayerDataService`, serviço de cargas | cargas e consumo pendente; peças (futuro) | **CLI** |
| `Config/Daily` | revisão da diária de Earth (D7) | **CLI** |
| testes `BossBrain`, `BossBody`, `BossModifiers`, `BossSim`; movedor em `tests/harness`; `Formulas.spec` (D7) | novo / ajuste | Desktop |
| `docs/ARCHITECTURE.md`, `PHASE4_CONTRACT.md` | atualizar ao congelar / implementar | Desktop + integração |

`Remotes.spec`:
- O `CreateBoss` ganha um argumento opcional.
- Único remote novo: o `PreviewBoss` (aprovado, P1), de leitura, validado e com rate limit, para a prévia da
  personalidade, na etapa 4.C. Exige reiniciar o `rojo serve`.

`GameConfig.luau` pertence **exclusivamente ao CLI** nesta fase (O1): o Desktop só lê.

### 12.2 Fundação × conteúdo

| Fundação (pode ser feita depois da autorização) | Depende de produção futura |
|---|---|
| Brain, FSM, Perception, Memory, Utility, Threat, Movement com interceptação, Combo, Repertoire, Fairness, DecisionLog, `BossBody`/`HumanoidBody` | golpes naturais definitivos (conteúdo do dono), rig humanoide de referência, animações |
| resolvedor 70/30, semente, transições, exibição | inventário de peças, Guardiões e perfis de autoria, tipos não humanoides |
| framework de modificadores, validadores, `ArenaHazards`, 3 modificadores de teste | catálogo completo; Legion |
| fatos de contribuição, diagnóstico, simulação | VFX e animações definitivos de tell, telegraph, zonas e posturas |
| percepção de visão com orçamento | mapa com cobertura (D9) |

### 12.3 Etapas (cada uma com gate do dono, check verde e relatório)

| Etapa | Entrega | Gate |
|---|---|---|
| 4.0 | Decisões D1–D11 e pontos abertos **aprovados**; `PHASE4_CONTRACT.md` **congelado** (2026-11-20) | concluída |
| 4.A | Núcleo do Brain com **paridade** do V1 + `BossBody`/`HumanoidBody` + Fairness (com I12) + DecisionLog | autorização do dono **depois de** o CLI integrar o contrato e a correção de segurança; os testes atuais passam |
| 4.B | Perception, Memory, Threat com fadiga, previsão, **interceptação**, anti-repetição; fatos do contrato, seção 4 | simulação dentro das metas |
| 4.C | Personalidades (70/30, normalização, semente, transições, exibição) + snapshot no Owner Panel | calibração dos perfis |
| 4.D | Categorias, `setup` do `CreateBoss`, gate de criação, janela de 15 s, repertório natural (placeholders), D7 | CLI: escala por categoria, `Arena.Categories`, recompensa por nível |
| 4.E | Framework de modificadores + `ArenaHazards` + 3 modificadores de teste + cargas | CLI: serviço de cargas |
| 4.F | Validação pelo MCP no testar2 + TESTE MANUAL de sensação | dono |

A 4.B (fatos) pode correr em paralelo com o CLI. A 4.D e a 4.E dependem das entregas do CLI (contrato, seção 11).

---

## 13. Riscos técnicos

| Risco | Mitigação |
|---|---|
| Standard difícil demais | competência × pressão; bot Iniciante |
| Sensação só validável no Studio | decisões puras testadas; TESTE MANUAL obrigatório |
| Latência encurta a janela | `LatencyMargin`; Network Simulator |
| Adaptação frustrante | só tendências agregadas; `AdaptRate` baixo no Standard |
| Perseguição a iniciantes | fadiga obrigatória; meta de Gini |
| Meta de personalidade mais fácil | recompensa independente; calibração por comportamento |
| Misturas perto de meio a meio pouco legíveis (sem teto no D3) | `SecondaryWeightMax` calibrável na 4.C |
| Feint ensinando que "todo sinal mente" | I11: linguagem visual separada; Feint raro (≥ 20 s); TESTE MANUAL de leitura |
| Explosão combinatória de modificadores | tetos de quantidade e de `avoid`, tags, curadoria, validador, simulação |
| Pesos expostos | só em `server/BossBrainConfig` |
| Acoplamento a Humanoid | `BossBody` + teste com corpo falso sem Humanoid; a vida do `Boss` ainda depende do Humanoid (abstrair junto com o primeiro tipo não humanoide) |
| D7 muda drops e diárias | revisão do CLI antes da 4.D (contrato, seção 9) |
| Janela de 15 s reduz entradas tardias e muda a escala | medir na 4.F; parâmetro em config |
| Monopolização da arena por lutas Ascended longas | §25 (decisão futura); a janela de 15 s não resolve isso |
| Reembolso abusado | só falha comprovada (lista fechada); idempotência por `encounterKey`; situação ambígua não reembolsa |
| Dano do boss escalado pela defesa (pune quem investe em defesa) | REGRA I12 + teste `amount + prevented`; `damageMult` sem atributo defensivo; correção de segurança do CLI antes da 4.A |
| Conflito de arquivos com o CLI | divisão de donos no contrato, seção 2 |

---

## 14. Decisões (aprovadas pelo dono em 2026-11-20)

### 14.1 Decisões D1–D11

| # | Decisão | Onde |
|---|---|---|
| D1 | A + C: repertório natural por família + movimento com interceptação. Camadas de tipo, família, rig, encaixes, repertório, peças, personalidade e itens. R15 e `AnimationConstraint` preservados. Brain independente de Humanoid. Nenhum modelo ou animação nesta fase. | 3.4, 3.5, 4.4 |
| D2 | Recompensa independente da personalidade; equilíbrio por comportamento, sem bônus secretos | 5.7 |
| D3 | Dominante + secundário; cabeça 70% e torso 30%; os dois maiores, normalizados; sem corte automático abaixo de 25%; o mesmo Guardião preserva o perfil | 5.2, 5.3 |
| D4 | Semente estável por jogador e família | 5.4 |
| D5 | Feint com sinais distintos e sem obrigação de executar os dois ataques; justiça a partir do telegraph definitivo; Mirage identificável e não alvejável; Evasion visível, com atraso e cargas; Absorption anunciada, quebrável, recalibrada e com contribuição pelo dano ao escudo; Last Stand anunciado e sem bônus oculto | 4.1 (I11), 8.5 |
| D6 | Fadiga de foco obrigatória; as porcentagens de tanque e iniciante são metas de teste | 6.3, 11.3 |
| D7 | Campo `derivedElement`; MagmaHeart e MagmaEruption → Earth/Lava, mesmos ids e mesmo visual | 8.4 |
| D8 | Categoria explícita no Boss Gate; níveis 1/30/60 para **criar**; participação livre na janela de 15 s; recompensa por nível (CLI) | 9 |
| D9 | Cobertura adiada até o mapa; direção: bloqueia ataques de trajetória compatíveis, não necessariamente os de área | 10.1 |
| D10 | Consumo quando o encontro inicia de fato; bônus aos elegíveis; reembolso só por falha comprovada; 5/3/1 usos | 8.7; contrato, seção 7 |
| D11 | Prévia, barra do boss e tooltips com tendências; pesos só no servidor | 5.6 |

### 14.2 Pontos que estavam em aberto (aprovados conforme as recomendações)

| # | Decisão | Onde |
|---|---|---|
| D7-b | StormCrown e StormCall permanecem **Wind puro** | 8.4 |
| J1 | A janela de 15 s começa quando o encontro entra de fato em `Active` | 9 |
| J2 | Participantes já admitidos voltam após morte ou reconexão, com as regras de retorno atuais | 9 |
| R1 | ~~`BossLost` (boss removido sem morte validada) é falha comprovada do servidor~~ **Revisada pelo dono:** `BossLost` não é prova por si só; o motivo precisa estar validado | contrato, 4.3, 7.3 e 13.2 |
| R2 | Encerramento normal pelo Owner Panel (`AdminEnded`) **não** reembolsa | contrato, 4.3 |
| C1 | Dano ao escudo conta para contribuição e Threat, **não** para Mastery natural nem para missões normais de dano | 7; contrato, 4.2 |
| P1 | `PreviewBoss` aprovado: somente leitura, validado, com rate limit | 5.6; contrato, 3.3 |
| O1 | `GameConfig.luau` pertence exclusivamente ao CLI nesta fase | 12.1; contrato, 8 |
| — | Consumo pendente não prova falha: a recuperação é persistente, idempotente e não reembolsa situação ambígua | 8.7; contrato, 7.3 |

### 14.3 Alteração importante: dano bruto uniforme (REGRA, correção de segurança)

- A escala do dano do boss pela defesa individual dos jogadores foi **rejeitada por completo**. Saem o fator defensivo
  individual e o expoente β = 0,3.
- O mesmo ataque tem o mesmo dano bruto para todos os alvos nas mesmas condições de execução (I12).
- O tanque recebe menos dano efetivo por DR, barreiras e proteções. O investimento em defesa nunca aumenta o dano bruto
  do boss.
- O BossBrain adapta estratégia, nunca compensa atributos defensivos aumentando o próprio dano (I6).
- O CLI implementa a correção na escala (contrato, seção 5) antes da etapa 4.A.

### 14.4 Regras definitivas × coeficientes provisórios

**Regras definitivas (só mudam por nova decisão do dono):**

| Regra | Onde |
|---|---|
| Só cabeça (70%) e torso (30%) influenciam a personalidade; as demais peças são cosméticas; nenhuma peça dá atributo, habilidade ou inteligência | 5.2 |
| Dois perfis predominantes, normalizados; o mesmo Guardião preserva o perfil; o jogador não escolhe a personalidade diretamente | 5.3 |
| Semente `UserId + família + SeedVersion`, sem persistência | 5.4 |
| Tendências visíveis, pesos e porcentagens só no servidor | 5.6 |
| Recompensa independente da personalidade | 5.7 |
| Invariantes I1–I12 (aviso, área travada, sem leitura de input, cooldown, telegraph resolve, sem mudança de atributo, tell sem dano, dano bruto uniforme) | 4.1 |
| Fadiga de foco obrigatória para todas as personalidades | 6.3 |
| Brain independente de Humanoid; infraestrutura R15/`AnimationConstraint` preservada | 3.4, 3.5 |
| Tipos elementais: MagmaHeart/MagmaEruption Earth/Lava; StormCrown/StormCall Wind | 8.4 |
| Níveis 1/30/60 para criar; participação livre; janela de 15 s a partir de `Active`; retorno de admitidos | 9 |
| Cargas: 5/3/1 usos; consumo no início efetivo; reembolso só por falha comprovada; sem reembolso em caso ambíguo nem em `AdminEnded` | 8.7 |
| Dano ao escudo: contribuição + Threat, sem Mastery natural nem missões normais | 7 |
| Dano do boss sem atributo defensivo | 9, 14.3 |
| `PreviewBoss` somente leitura; `GameConfig.luau` só do CLI | 5.6, 12.1 |

**Coeficientes provisórios (calibração por simulação ou Studio, sem nova aprovação):**

| Coeficiente | Valor de partida | Onde |
|---|---|---|
| `SecondaryMin`, `SecondaryWeightMax` | 0 / 1 (sem corte, sem teto) | 5.3 |
| Orçamentos de pressão: `MinWindup`, `DecisionPause`, `LeadFraction`, `AdaptRate`, `MaxThreatsPerPlayer`, `ComboMaxSteps` | tabela 4.2 | 4.2 |
| `LatencyMargin`, `IntentDwell`, `TInterceptMax` | 0,15 s; 0,8 s; 1,5 s | 4.1, 4.4, 4.5 |
| Anti-repetição (meia-vida 8 s, faixa de 90%) e histerese (3 s, +25%) | — | 4.5 |
| Ameaça: meia-vida 10 s; `V ≤ 0,30` | — | 6.2 |
| Fadiga: τ 12/9/7 s; N 4/3/3; `FatigueMax` 0,60 (piso 0,40); decaimento 6 s; Duelist τ × 1,5 (máximo 18 s) | — | 6.3 |
| Taunt `4 s × 0,5^(k−1)`, imunidade 3 s | — | 6.3 |
| Tetos de `avoid` 0,10 / 0,15 / 0,20 e `avoid` de cada mecânica | — | 8.3, 8.5 |
| Feint, Mirage, Evasion, Absorption (`f` = 0,03, 6 s, 25 s), Last Stand (≤ 25%, 1,5 s) | — | 8.5 |
| Golpes naturais de exemplo (nomes e números finais são conteúdo do dono) | tabela 4.4 | 4.4 |
| Metas de simulação: ±20% por perfil, tanque 60–75%, iniciante ≤ 50% | — | 5.7, 6.3, 11.3 |
| Orçamento de desempenho | tabela 10.1 | 10.1 |
| Cor da vertente Lava (começa igual à cor atual de Fire) | (255, 96, 64) | 8.4 |
| Multiplicadores de categoria, recompensa por nível (bônus ≤ 15% é REGRA; a curva é do CLI), bônus de modificador | CLI | contrato, 5–6 |

**Próximo passo:** o CLI integra o contrato e a correção de segurança da seção 14.3. Depois disso, o dono autoriza a
etapa 4.A, que troca a estrutura sem mudar o comportamento dos bosses: cria o `BossBody`/`HumanoidBody` e liga o
Fairness (com I12) e o DecisionLog.
