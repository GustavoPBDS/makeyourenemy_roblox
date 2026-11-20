# Fase 4 — Arquitetura da inteligência dos bosses, personalidades, ameaça e modificadores

**Status:** proposta arquitetural (Desktop, branch `gameplay`, base `ab985e0`, 2026-11-20). Nada aqui está implementado
nem aprovado. Nenhum runtime, place ou Studio foi alterado. A implementação só começa por etapa autorizada pelo dono.

**Marcas:** **REGRA** = decisão do dono já registrada (GDV2 ou pedido da Fase 4). **PROPOSTA** = recomendação desta
análise. **PROVISÓRIO** = número de partida para simular. **DECISÃO** = escolha que cabe ao dono (seção 14).

Fontes: `docs/GAME_DESIGN_V2.md` §11, §12, §15.1, §17, §18, §23, §25; pedido da Fase 4 (2026-11-20); código atual
(`server/BossAI`, `BossAbilityService`, `Boss`, `BossBuilder`, `ArenaService`, `EncounterScaling`,
`Combat/CombatFacts`, `Combat/EncounterLedger`; `Config/BossAbilities`, `Items`, `BodyFamilies`, `DerivedElements`).

---

## 1. Ponto de partida: o que o código tem hoje

| Peça | Hoje | Consequência para a Fase 4 |
|---|---|---|
| `BossAI` (149 linhas) | Uma thread por boss, `ThinkInterval` 0,2 s. Persegue o alvo vivo **mais próximo**. Usa a habilidade pronta que cabe na distância e foi usada há mais tempo (rodízio). Ataque básico em 6 studs. `GlobalCooldown` 1 s. MoveTo em linha reta. | Sem memória, ameaça, previsão, combos nem personalidade. É substituível sem tocar no resto: só `Boss.new` cria o `BossAI`. |
| `BossAbilityService` | Três tipos (`Circle`, `Line`, `Barrage`). A área **fica travada no telegraph** e resolve depois do `windup`. Calcula esquivas (`Dodged`) com dados do servidor. | Já garante a regra central de justiça (aviso + área travada). A previsão de trajetória entra **antes** do telegraph, nunca depois. |
| `Config/BossAbilities` | 8 habilidades, uma por item. Windups de 0,5 a 1,3 s. Alcance máximo de 50 studs (LightBeam). | Um boss Standard de 1 item tem **1 habilidade + ataque básico**. Inteligência sem opções não gera interesse (seção 4.4). |
| `BossBuilder` | Soma itens e família. Elemento = maioria. `config.category` **não existe** (o resto usa `or "Standard"`). | Categoria, personalidade e modificadores entram aqui, validados. |
| `ArenaService` | Um boss público por servidor. `participants` com `arenaAccess`. Escala a cada 1 s. Recompensa com 5% de dano (`RewardMinShare`). | O Brain só enxerga `boss:GetTargets()`. A posição não prova participação (regra mantida). |
| `CombatFacts` / `EncounterLedger` | Fatos com autoria: `DamageDealt`, `PlayerDamaged`, `StatusApplied`, `Dodged`, `EncounterEnded`. `Capabilities` deixa Heal, Absorb, Buff, Debuff e Interrupt em `false`. | É a base certa para ameaça e contribuição. Faltam só campos aditivos (seção 7). |
| Harness | Humanoid falso com `LastMoveTo` (não anda), relógio virtual, `Raycast` falso. | Decisões e regras são testáveis de forma determinística. Movimento real, física e latência só no Studio. |

**Achado, a confirmar por simulação (NÃO TESTADO):** a Fireball do jogador tem alcance 70, e nenhuma habilidade de boss
passa de 50. A velocidade base do boss é `14 × 1,15 ≈ 16`, igual à de um jogador sem Speed. Um jogador que recua em
círculo a 55–70 studs pode causar dano sem nunca ser alvo. É o "kite" que o Brain precisa resolver (seção 4.4). Hoje
ele só se resolve com uma resposta de longo alcance ou de aproximação, e isso é conteúdo.

**Achado menor (arquivo do CLI, só registro):** `server/EncounterScaling.luau` faz `require` duas vezes de
`PlayerStatsService` e `StatFormulas` (linhas 7–10). É inofensivo. Fica com o CLI, que está mexendo na escala.

---

## 2. Questionamentos às premissas (antes da arquitetura)

O dono pediu para não aprovar as ideias automaticamente. Estes são os pontos em que a proposta original precisa de
ajuste ou de decisão:

1. **"Todos altamente inteligentes, inclusive Standard"** contra o §11 ("Standard ensinável", "agressividade
   moderada").
   - Concordo que a competência de decisão seja igual: o Standard não deve desperdiçar habilidade nem ficar parado
     sem motivo.
   - Mas parte do que se chama "inteligência" é **pressão**: força da previsão, quanto a memória pune um hábito, tempo
     entre ações, ameaças simultâneas.
   - Se a pressão ficar no núcleo comum, o Early fica difícil demais e o Standard deixa de ser ensinável.
   - **PROPOSTA:** separar **competência** (igual para todos) de **pressão** (orçamento por categoria em config,
     coerente com a linha "Agressividade" da tabela do §11). Seção 4.2.
2. **Personalidade herdada de peças corporais** contra o §23 ("peças corporais são cosméticas").
   - A peça continua sem dar atributos, mas passa a mudar o comportamento, e o comportamento muda a dificuldade real.
   - Isso cria uma **meta de farm**: todos montam a personalidade mais fácil de matar.
   - **PROPOSTA:** a recompensa nunca depende da personalidade, e as oito são balanceadas por simulação (seção 11.3)
     para ficarem numa faixa estreita de tempo para matar e de dano recebido. O §23 precisa de uma frase nova:
     "peças não dão atributos, mas carregam personalidade". **DECISÃO D2.**
3. **Mistura das oito personalidades por pesos.**
   - Somar oito vetores de preferência tende ao neutro: um boss "um pouco de tudo" não tem identidade e é ilegível.
   - **PROPOSTA:** modelo **dominante + secundário** (seção 5.3).
4. **Peças de Guardiões ainda não existem** (nem inventário de peças, nem Guardiões; roadmap item 7).
   - A Fase 4 não pode depender delas.
   - **PROPOSTA:** a Fase 4 entrega o resolvedor e a personalidade inicial estável. A herança por peças liga quando o
     inventário de peças existir. Até lá, um override só pelo Owner Panel serve para testar.
5. **Feint, Mirage e Evasion**, na forma usual, quebram regras pedidas:
   - **Feint** como telegraph falso que não acontece viola "aviso sempre" e "não cancelar arbitrariamente".
   - **Mirage** com cópias indistinguíveis vira sorte.
   - **Evasion** que reage no mesmo instante a um projétil é leitura instantânea.
   - **PROPOSTA:** redefinições justas na seção 8.5. **DECISÃO D5.**
6. **Predatory e Duelist numa arena pública.**
   - Focar o mais fraco ou isolado, na prática, persegue o iniciante que entrou na luta de alguém forte. Ele morre e
     sai. É ruim para a retenção.
   - **PROPOSTA:** tetos de foco por alvo (fadiga, seção 6.3) valem para todas as personalidades. Nenhuma personalidade
     ignora a fadiga. **DECISÃO D6.**
7. **Controle de terreno, cobertura e "esconderijo".**
   - A arena atual é um círculo aberto (raio 100), sem estruturas, e as áreas de boss **não checam linha de visão**.
   - Se o Brain perceber cobertura, o jogo precisa decidir se a cobertura bloqueia ataques. Sem isso, perceber
     esconderijo é inútil.
   - Isso depende da produção do mapa. **DECISÃO D9.**
8. **Ressonâncias com famílias derivadas.**
   - "Thunderstorm (Water+Lightning)" e "Obsidian Formation (Lava+Water)" usam vertentes: Lightning pertence a Fire, e
     Lava pertence a Earth (`Config/DerivedElements`).
   - Os itens de boss **não têm** campo de vertente, e o `MagmaHeart` é `element = "Fire"`, embora "magma/lava"
     pertença a Earth no V2.
   - Requisito de ressonância por vertente exige primeiro decidir a vertente dos itens de boss. **DECISÃO D7.**
9. **Personalidade "Adaptive" contra a adaptação do núcleo.**
   - Todo boss adapta (memória). O Adaptive precisa de uma diferença clara para não ser só "o mesmo, mais forte".
   - **PROPOSTA:** o Adaptive aprende mais rápido e troca de estratégia de forma visível entre fases. Os demais só
     corrigem o que não funciona.

---

## 3. Arquitetura proposta

### 3.1 Avaliação da divisão sugerida (8 componentes)

| Componente sugerido | Veredito | Motivo |
|---|---|---|
| BossBrain | **Manter** (substitui `BossAI`) | Orquestrador, máquina de estados do ciclo de ação e registro de decisões. |
| BossPerception | **Manter** | Único módulo que lê Instances (posições, vida, raycasts). Produz um *snapshot* imutável por tick, e o resto vira função pura e testável. |
| BossMemory | **Manter** | Buffers limitados com decaimento, só do encontro. |
| BossUtility | **Manter, como biblioteca pura** | Pontua opções com *considerations*. Não conhece habilidades: as opções vêm dos provedores (abaixo). |
| BossThreat | **Manter, mas sem decidir o alvo de cada ataque** | Produz a tabela de ameaça e o **alvo de foco** (para onde o boss anda). Cada opção escolhe o próprio alvo: uma área mira o grupo, uma aproximação mira o kiter. Um "alvo atual" único para tudo empobrece as decisões. |
| BossMovement | **Manter, pequeno** | Intenções (aproximar, manter distância, recuar, flanquear) via MoveTo. Pathfinding só quando houver obstáculo (seção 10.2). |
| BossCombo | **Rebaixar a dados + executor** | Um combo é **uma opção** pontuada pela Utility. O executor segue os passos com condições de aborto. Nada de planejador com busca em tempo de execução. |
| BossPersonality | **Mudar: resolvedor + dados, sem comportamento próprio** | Converte peças/semente em um perfil (multiplicadores por tag, temperatura, regras de transição). Quem age são Utility, Threat e Movement. |
| *(faltava)* BossRepertoire | **Adicionar** | Provedores de opções: habilidades dos itens, ataque básico, movimentos do corpo (se aprovados, seção 4.4) e opções dos modificadores. É o único lugar que diz "o que o boss sabe fazer", e é isso que garante "não inventar poderes". |
| *(faltava)* BossFairness | **Adicionar** | Árbitro das invariantes de justiça (seção 4.1), checado antes de todo commit. É um ponto único, barato e testável. Fica no **encontro** (não no boss), para valer também com 2 bosses (contratos). |
| *(faltava)* ArenaHazards | **Adicionar** | Zonas e estruturas temporárias do encontro (terreno), com limpeza obrigatória. É usado por modificadores e por habilidades futuras. |

### 3.2 Fluxo de um tick

```
Brain (estado Engage, livre)
  ├─ Perception.snapshot(boss, targets, now)          -- lê Instances, raycasts com orçamento
  ├─ Memory:tick(now) / Threat:tick(dt)                -- decaimento
  ├─ options = Repertoire:options(snapshot, memory)    -- só o que existe e está fora de cooldown
  ├─ Utility.choose(options, ctx, personality, rng)    -- pontua, aplica anti-repetição, sorteia entre os melhores
  ├─ Fairness:approve(action, encounterState)          -- invariantes; recusa = próxima opção
  └─ commit -> estado Commit (executor: BossAbilityService / Movement / Combo)
Commit -> resolve (nunca cancelado pelo boss) -> Recover (janela de punição) -> Engage
```

Estados do Brain (FSM pequena, PROPOSTA):

| Estado | Entra quando | Sai quando |
|---|---|---|
| `Waiting` | `startDelay` (como hoje) ou ninguém para lutar | há alvo válido |
| `Engage` | livre para decidir | escolhe e aprova uma ação |
| `Commit` | ação aprovada (telegraph enviado) | a ação resolve; só morte ou Destroy interrompem, sem dano |
| `Recover` | fim de ação com `recovery > 0` | o tempo acaba (janela de punição legível) |
| `Transition` | gatilho de fase/personalidade (seção 5.5) | animação/aviso da transição concluído |
| `Dead` | morte ou Destroy | — |

Decisão (Utility) só roda em `Engage`. Durante `Commit` e `Recover` só a percepção e a memória atualizam. Por isso o
custo real fica em 1–3 decisões por segundo, não 5 (seção 10).

### 3.3 Onde mora cada coisa (PROPOSTA)

```
src/server/BossBrain/      Brain, Perception, Memory, Utility, Considerations, Threat, Movement,
                           Combo, Repertoire, Fairness, Personality, DecisionLog
src/server/BossModifiers/  init (registro + validador), Counterattack, InfernalGround, Firestorm
src/server/ArenaHazards.luau
src/server/BossBrainConfig.luau        -- pesos exatos de personalidade e peças (SERVIDOR: não replica)
src/shared/Config/BossBrain.luau       -- regras públicas: tempos, orçamentos por categoria, limites
src/shared/Config/BossModifiers.luau   -- catálogo público (nomes, família, requisitos, incompatibilidades)
```

Pesos exatos de personalidade ficam **no servidor**, no mesmo padrão de `server/RewardConfig` para drops. Tudo em
`ReplicatedStorage.Shared` é legível por qualquer cliente, e a ocultação parcial pedida seria falsa se os pesos
estivessem lá.

---

## 4. Inteligência justa

### 4.1 Invariantes (checadas pelo `BossFairness` e cobertas por testes)

| # | Invariante | Como é garantida |
|---|---|---|
| I1 | Toda ação que causa dano tem telegraph enviado **antes** e `windup ≥ MinWindup[categoria] + LatencyMargin` | `Fairness:approve` recusa abaixo do piso; teste com relógio virtual |
| I2 | A área fica travada no telegraph (regra atual) | Mantida no `BossAbilityService`; a previsão só escolhe a âncora antes |
| I3 | Nada de entrada não executada: o Brain só lê fatos já aplicados (`CombatFacts`) e posições replicadas | O Brain não assina remotes; Perception lê só Instances e fatos |
| I4 | Cooldowns respeitados; modificador não reduz abaixo do piso da categoria | Cooldown vive no executor, não na Utility; validador do catálogo |
| I5 | Ação comprometida resolve; só morte ou Destroy param (e então sem dano) | Estado `Commit` não aceita nova decisão; `isActive` já existe |
| I6 | Brain e personalidade não alteram atributos | O Brain não tem acesso de escrita a `config`/`damageMult`; só `BossBuilder` e `EncounterScaling` definem números, e modificadores declaram efeitos no config (visíveis) |
| I7 | Máximo de ameaças simultâneas por jogador (telegraphs ativos que o atingem) | Livro de telegraphs do **encontro** no `Fairness` |
| I8 | Área segura mínima da arena (fração livre de zonas) | `ArenaHazards` informa a área coberta; o `Fairness` recusa zonas novas acima do teto |
| I9 | Janela de recuperação depois de ações pesadas | `recovery` por habilidade (tag `Heavy`) |
| I10 | Só existe opção para habilidade, movimento ou modificador presente | `BossRepertoire` é a única fonte de opções |

**Latência:** o telegraph chega ao cliente depois de meia viagem de rede. A janela real é `windup − latência`. Hoje o
`WindSlash` tem 0,5 s, apertado para celular com ping alto. **PROPOSTA:** `LatencyMargin` em config (PROVISÓRIO 0,15 s),
somado ao piso de cada categoria. Afinar só no Studio (TESTE MANUAL).

### 4.2 Competência × pressão

| Igual para todas as categorias (competência) | Orçamento por categoria (pressão, `Config/BossBrain.Categories`) |
|---|---|
| não desperdiça habilidade (valor esperado mínimo) | `MinWindup` (PROVISÓRIO 0,7 / 0,6 / 0,5 s + margem) |
| escolhe o alvo e a opção pelas mesmas *considerations* | `DecisionPause` entre ações (PROVISÓRIO 1,0 / 0,8 / 0,6 s; hoje `GlobalCooldown` 1) |
| anti-repetição, anti-indecisão, histerese de alvo | `LeadFraction`: fração da previsão de trajetória usada (PROVISÓRIO 0,3 / 0,6 / 0,85) |
| memória de acertos/esquivas e correção de padrões | `AdaptRate`: velocidade de aprendizado (PROVISÓRIO 0,5 / 1 / 1,5 × base) |
| lê vulnerabilidades observáveis | `MaxThreatsPerPlayer` (I7; PROVISÓRIO 1 / 2 / 3) |
| reposiciona para não ser explorado (kite, ficar atrás) | `ComboMaxSteps` (PROVISÓRIO 2 / 3 / 4) e tipos de opção liberados |
| | `Phases` (PROVISÓRIO 0 / 1 / 2) e `ArenaControl` (nenhum / perigos / dinâmico) |

### 4.3 O que o boss pode observar (e o que não pode)

| Pode (observável no jogo) | Não pode |
|---|---|
| posição atual e velocidade estimada de amostras passadas (Perception guarda 2 s por jogador) | posição futura exata; ler remote de ação ainda não validada |
| "viu um Dash em t" (`CombatFacts.movementSince`) + regra pública do cooldown do Dash | ler o cooldown interno de um jogador |
| habilidades que o jogador **usou** neste encontro (fatos) | o loadout que ele não usou |
| vida em fração (barra visível), distância, agrupamento, quem está atrás | atributos ocultos (substats, DR) do jogador |
| quem causou dano, curou, protegeu (fatos com autoria) | intenção, input de teclado, câmera |

**Previsão de trajetória (PROPOSTA):**
- **Fórmula:** `âncora = posição + velocidade × windup × LeadFraction`, com a velocidade limitada a `WalkSpeed` e a
  âncora presa dentro da arena.
- **Momento da decisão:** acontece no telegraph, e a área trava ali.
- **Por que é justo:** quem muda de direção escapa. Não há leitura de input, só extrapolação do que todos veem.

### 4.4 Interesse sem modificadores e o problema do kite

Um boss de 1 item tem duas opções (habilidade + ataque básico). Nenhuma inteligência torna isso variado. **PROPOSTA:**
um repertório base por **família de corpo** (`BodyFamilies`), dado pelo corpo e não por item. Exemplos:
- Agile: investida curta telegrafada;
- Titan: pisão em volta de si.

Isso dá a todo boss Standard pelo menos uma resposta de aproximação, e ataca o kite da seção 1. É conteúdo novo de boss
(animação + telegraph), separado das skills do jogador, que continuam sem invenção. **DECISÃO D1** (sem aprovação, o
Standard da Fase 4 só melhora escolha de alvo, previsão e posicionamento).

### 4.5 Contra repetição, indecisão, troca constante de alvo e desperdício

| Problema | Mecanismo (PROPOSTA; números PROVISÓRIOS em `Config/BossBrain`) |
|---|---|
| Repetição | Penalidade por recência da mesma opção (meia-vida 8 s) e do mesmo trigrama das últimas 3 ações. Sequência máxima de 2 iguais, salvo se for a única opção. Escolha por sorteio ponderado entre as opções com pontuação ≥ 90% da melhor (*dual utility*), com RNG semeado por encontro. |
| Indecisão | Só decide em `Engage`. Uma intenção de movimento dura pelo menos `IntentDwell` (0,8 s) salvo invalidação. O DecisionLog conta inversões de intenção sem ação (métrica de teste). |
| Troca constante de alvo | Alvo de foco com permanência mínima (3 s), margem de troca (o novo precisa de +25% de ameaça) e custo de troca. A morte, a saída da arena ou a perda do `arenaAccess` liberam a troca na hora. |
| Ficar preso num alvo | **Fadiga de foco:** após N segundos ou N ataques no mesmo alvo, a pontuação dele cai por um tempo (seção 6.3). Taunt tem retorno decrescente e imunidade. |
| Desperdício | Valor esperado mínimo: nº previsto de alvos na área no momento da resolução (posição + velocidade) × taxa de acerto da memória para aquela habilidade ≥ limiar. Sem ninguém previsto, não lança. Habilidade reservada para um combo ganha bônus de espera em vez de ser gasta solta. |

---

## 5. Personalidades

### 5.1 As oito como preferências (sem atributo)

Cada perfil é um conjunto de **multiplicadores por tag** de opção/consideration, mais alguns parâmetros de estilo. As
tags são compartilhadas por habilidades, movimentos e modificadores, então o mesmo mecanismo é usado de jeito diferente
por perfil sem script por personalidade.

| Perfil | Preferências (PROPOSTA) | Risco a controlar |
|---|---|---|
| Aggressive | `Pressure`, `Melee`, `GapClose` altos; `Recover` curto dentro do piso; persegue | não ignora I1/I9 |
| Defensive | distância segura, `Counter`, `Zone` em volta de si; recua se cercado | virar "boss que foge": orçamento de recuo por janela |
| Tactical | maior peso de valor esperado, combos completos, punir cooldown observado | — |
| Predatory | vulnerabilidade observável (vida baixa, isolado, Dash recém-usado) | perseguir iniciante: fadiga obrigatória (D6) |
| Chaotic | temperatura maior no sorteio (mais variedade entre as **boas** opções), troca de padrão frequente | nunca escolhe opção abaixo do valor esperado mínimo |
| Controller | `Zone`, `Area`, negar espaço, empurrar para perigos | quase sem expressão sem zonas: depende de modificadores/conteúdo |
| Duelist | um "alvo de duelo" por vez, `Precision`, `Counter` | histerese maior, mas fadiga e liberação por morte/saída valem |
| Adaptive | `AdaptRate` ×1,5; troca de estratégia visível por fase | não pode ser só "mais forte": a diferença é velocidade e transição |

### 5.2 Herança por peças (quando existirem)

- Cada Guardião tem um perfil de autoria: puro (100% em um) ou híbrido (por exemplo 70/30). Todas as peças do mesmo
  Guardião carregam esse mesmo perfil (REGRA).
- O peso da peça vem do **slot na anatomia** da família de corpo. Exemplo humanoide (PROVISÓRIO, do pedido): cabeça
  30, torso 25, braços 10 + 10, pernas 10 + 10, cauda 5.
- **Anatomias diferentes:** cada família declara os slots e pesos dela, por exemplo quadrúpede com 4 pernas ou
  serpente sem membros. O resolvedor normaliza sobre os slots **presentes** no corpo.
- **Slot opcional vazio** (cauda num corpo sem cauda): o peso dele não existe para aquele corpo, e a normalização
  redistribui.
- **Peça inicial** (não vinda de Guardião): conta com o peso do slot, mas carrega o **perfil de semente** (5.4).
  - Um boss só de peças iniciais = perfil de semente puro.
  - Uma cabeça de Guardião (30) + torso do mesmo (25) + o resto inicial (45) = 55% desse Guardião, contra 45% da
    semente.
  - Isso dá valor a cada peça coletada e torna "puro" uma meta legível. (A alternativa de ignorar peças iniciais faria
    uma única cabeça definir 100% do boss.)
- Acessórios cosméticos e raridade não entram (REGRA).

### 5.3 Dominante + secundário (PROPOSTA)

```
soma[p] = Σ peso_slot × perfil_peça[p]        (normalizado para 1)
dominante = maior soma (empate: ordem fixa do catálogo + semente)
secundário = 2ª maior se soma ≥ SecondaryMin (PROVISÓRIO 0,25), senão nenhum
multiplicador_tag = dom[tag] × (1 − b) + sec[tag] × b,   b = min(soma_sec, SecondaryBlendMax 0,4)
```

O resto é descartado. Isso mantém a identidade legível e combina com a ocultação parcial:
- **o jogador vê:** "Predominantemente Agressivo, com traços Táticos", sem porcentagens;
- **o desenvolvedor vê:** o vetor completo (seção 10.4).

### 5.4 Personalidade inicial estável (sem reroll grátis)

- **PROPOSTA:** `semente = FNV-1a("<UserId>:<familyId>:<SeedVersion>")` → um dos oito perfis.
  - Determinística, sem persistência e sem campo novo no perfil.
  - Ressummonar com a mesma família dá a mesma personalidade.
  - Trocar itens não muda nada (os itens não entram na semente).
- O máximo de "rerolls" é o número de famílias desbloqueadas (hoje 2), que fazem parte do design de corpo.
- `SeedVersion` (servidor) permite rebalancear de forma consciente.
- **Alternativa:** um "temperamento" sorteado uma vez e salvo no perfil. Exige `ProfileSchema` (CLI) e não traz ganho
  real agora.

### 5.5 Transições comportamentais (sem bônus secreto)

- **Gatilhos em config:**
  - limiar de vida;
  - tempo de luta;
  - mudança no nº de participantes;
  - sinal da memória ("meus ataques de área erram > 70%").
- **Efeitos permitidos:**
  - trocar dominante e secundário;
  - mudar a temperatura;
  - liberar um subconjunto de padrões já presentes no repertório;
  - avançar de fase (só categorias com `Phases > 0`).
- **Regras:**
  - toda transição passa pelo estado `Transition`, com aviso visual;
  - máximo de 2 por encontro (legibilidade);
  - nunca muda HP, dano, velocidade, cooldown abaixo do piso nem DR;
  - mudança de ritmo só dentro do orçamento da categoria, e anunciada.

---

## 6. Ameaça

### 6.1 Fontes (sem classes fixas)

| Fonte | Entrada | Existe hoje? |
|---|---|---|
| Dano | `DamageDealt.amount / boss MaxHealth` × `ThreatPerDamage` | Sim |
| Cura | `HealDone` (cura efetiva) × `ThreatPerHeal` | Não (`Capabilities.Heal = false`): só quando existir |
| Proteção | `DamageAbsorbed` (escudo em outro) × `ThreatPerProtect` | Não (`Absorb = false`) |
| Buff/Debuff | `attributed` em `DamageDealt` (já existe o campo; hoje vazio) | Estrutura sim, mecânica não |
| Taunt | fato `Taunted` (futuro) → viés forte e temporário | Não: contrato reservado, sem evento inventado |
| Proximidade | pequeno bônus por estar perto (corpo a corpo atrai atenção) | Sim (Perception) |
| Atenção recebida | quanto tempo já é o foco: alimenta a **fadiga** | Sim (Brain) |

Decaimento exponencial (meia-vida PROVISÓRIO 10 s). O Threat assina `GameEvents` e filtra pelo `encounterKey` do
próprio boss. Nada vem do cliente.

### 6.2 Escolha do foco

`pontuação = ameaça × multiplicadores de personalidade × alcançabilidade × (1 − fadiga) + bônus de vulnerabilidade
observável`, com a histerese da seção 4.5. O foco define o movimento. Cada opção de ataque ainda escolhe o próprio
alvo (área no grupo, aproximação no kiter, punição em quem acabou de usar o Dash).

### 6.3 Tanque sem prisão permanente

- Um tanque (quem causa dano perto e sobrevive) atrai atenção naturalmente.
- **Fadiga de foco:** após `FocusFatigueAfter` (PROVISÓRIO 12 s Standard / 9 s Enhanced / 7 s Ascended) ou N ataques
  seguidos, o foco perde até `FatigueMax` (PROVISÓRIO 60%) por alguns segundos.
  - Em bosses avançados ela é mais forte, para que pressionem o grupo (REGRA do pedido).
  - Também evita o "farm de foco" em iniciantes.
- **Taunt futuro:** força o foco por `TauntDuration`, com retorno decrescente (cada taunt seguido dura menos) e
  imunidade curta depois. Advanced/Ascended podem "resistir" com um aviso visível, nunca em segredo.

---

## 7. Contrato de fatos para o Contribution Score do CLI

O CLI é dono da fórmula de contribuição (A5) e da elegibilidade de recompensa. O Desktop entrega fatos confiáveis.
Tudo é **aditivo**: nenhum campo existente muda.

| Fato | Hoje | Mudança proposta (Desktop) | Uso esperado pelo CLI |
|---|---|---|---|
| `DamageDealt` | existe | nenhuma | contribuição ofensiva (já normalizada por `soloHealth`) |
| `PlayerDamaged` | existe | **+ `intended: boolean`** (o jogador era o alvo escolhido daquele ataque), **+ `bossCastId`** | "segurou pressão": dano recebido sendo o alvo |
| `Dodged` | existe | **+ `intended`, + `bossCastId`** | evitar ataques dirigidos a si |
| `BossTargeted` | **novo** (comportamento que existe) | um por alvo escolhido no telegraph: `{bossAbilityId, bossCastId, category}` | ataques atraídos (`attacksDrawn` no ledger) |
| `MechanicResolved` | **novo, só com modificador** | emitido pelo modificador quando um jogador resolve a mecânica (ex.: quebrar o escudo do Counterattack, seção 8.6) | contribuição de mecânica |
| `HealDone`, `DamageAbsorbed`, `BuffApplied`, `DebuffApplied`, `Interrupted`, `Taunted` | reservados (`Capabilities` false) | **nenhuma agora**: só nascem com a habilidade real | cura/proteção/controle |
| `EncounterEnded` | existe | `summary` ganha `attacksDrawn`, `attention` (s como foco) | resumo por pessoa |

- **Ledger:** novos campos `attacksDrawn` e `attention`.
- **Anti-exploit (sugestão ao CLI, não regra):** `attention` só conta enquanto o jogador está não-ocioso
  (`presence.lastActive`, como na escala), para que ficar parado perto do boss não vire contribuição.
- **Dependência:** o CLI decide pesos, teto e o destino do `RewardMinShare` 5%.

---

## 8. Modificadores

### 8.1 Modelo de dados (`Config/BossModifiers`, público)

```lua
export type ModifierDef = {
	name: string,
	family: "Universal" | "Elemental" | "Resonance",
	tier: "Common" | "Advanced" | "Special",        -- tier de modificador (não é raridade de skill/item, §15.1)
	cost: number,                                    -- pontos do orçamento de dificuldade
	requires: {
		elements: { string }?,                       -- elementos OFICIAIS presentes nos itens do boss
		derived: { string }?,                        -- vertentes (exige D7)
		minCategory: string?,
	},
	incompatible: { string },                        -- ids ou tags
	tags: { string },                                -- "Zone", "Counter", "DamageAvoidance", ...
	options: { string },                             -- opções que libera no Repertoire
	params: { [string]: any },
}
```

### 8.2 Contrato do módulo (`server/BossModifiers/<Id>`)

```lua
attach(ctx: { boss, brain, hazards, fairness, encounter, params, rng }) -> Handle
Handle = {
	options: (snapshot, memory) -> { Option },      -- entram na mesma Utility (personalidade usa as tags)
	onFact: ((name: string, fact: any) -> ())?,      -- ex.: Counterattack conta golpes corpo a corpo
	onTransition: ((phase: number) -> ())?,
	describe: () -> { [string]: any },               -- diagnóstico
	destroy: () -> (),                               -- obrigatório; chamado por Brain:Destroy
}
```

Nada do modificador sobrevive ao encontro. O `ArenaHazards` cria tudo sob `Workspace.Runtime.Encounter_<id>` e destrói a
pasta em vitória, wipe, cancelamento, `forceEnd`, queda do boss e `Destroy`.

### 8.3 Composição segura (contra combinação imbatível)

1. **Orçamento:** soma de `cost` ≤ teto da categoria. O §15.1 propõe um limite de 1 / 2 / 3 modificadores; contratos
   têm composição de autoria.
2. **Incompatibilidade** por id e por tag. Exemplos: duas tags `ArenaDenial` grandes; `DamageAvoidance` acima de 1 (a
   soma de Evasion, Absorption e Mirage derruba o DPS efetivo).
3. **Invariantes globais** (I7, I8, I9) checadas em tempo de execução pelo `Fairness`, não só no catálogo.
4. **Validador estático** (teste do catálogo): requisitos satisfazíveis, sem ciclos, sem combinação permitida que viole
   os tetos declarados.
5. **Simulação** (seção 11.3): toda combinação permitida no teto da categoria roda contra os bots. Tempo para matar
   e dano recebido ficam dentro da faixa.
6. **Ressonância é curada, não combinatória:** cada ressonância é uma entrada explícita do catálogo (§11: "evitar gerar
   combinações impossíveis/infinitas"), nunca gerada a partir de pares.

### 8.4 Elementos reais × vertentes

- Requisitos usam **elementos oficiais** (`Config/Elements`).
- Vertentes (Lightning → Fire, Ice/Healing → Water, Lava → Earth, BlueFire → Fire) só valem como requisito quando o
  item de boss declarar a vertente (D7).
- Até lá, as ressonâncias com vertente ficam fora do primeiro lote:
  - **Thunderstorm** precisaria de Water + Fire[Lightning];
  - **Obsidian Formation** precisaria de Earth[Lava] + Water, e o `MagmaHeart` atual é Fire.

### 8.5 Redefinições justas propostas (D5)

| Nome | Forma problemática | Forma justa proposta |
|---|---|---|
| Feint | telegraph falso que não acontece | **duplo telegraph legível**: o padrão A é real e pequeno e, com um sinal distinto e aprendível, emenda no padrão B. Os dois são avisados e resolvem. |
| Mirage | cópias indistinguíveis | cópias com um sinal observável (sem sombra, reflexo, som) que não causam dano. Atacar a real quebra a ilusão. |
| Evasion | desvio instantâneo ao projétil | passo lateral com cargas limitadas, atraso de reação mínimo (≥ 0,25 s) e animação visível. Teto de tag `DamageAvoidance`. |
| Absorption | anula o único elemento do jogador | escudo visível, temporário e quebrável por dano de qualquer elemento. Absorve por tempo, não "imunidade". |
| Last Stand | buff escondido em vida baixa | fase anunciada (estado `Transition`) que libera padrões. Bônus numérico só se declarado no catálogo e visível na UI do modificador. |

**Legion** (adds) fica fora: os ataques do jogador só miram `boss` (`CombatService.damageBoss`, `pathHitsBoss`). Adds
exigem um novo tipo de alvo no combate, uma mudança grande que pede fase própria.

### 8.6 Três modificadores de teste (primeiro lote)

Escolhidos para exercitar partes diferentes da arquitetura com o mínimo de arte nova:

| Modificador | Família | Exercita | Comportamento | Depende de |
|---|---|---|---|---|
| **Counterattack** | Universal | opções reativas (`onFact`), Fairness I1/I9, `MechanicResolved`, uso diferente por personalidade | Depois de N golpes corpo a corpo em pouco tempo, o boss entra numa **postura** telegrafada (≥ `MinWindup`). Quem continuar batendo durante a postura recebe o contragolpe. Dano suficiente de longe quebra a postura (`MechanicResolved`). Aggressive usa para punir; Defensive, como bloqueio em vida baixa; Duelist, contra o alvo de duelo. | animação/telegraph de postura (provisório) |
| **Infernal Ground** | Elemental (Fire) | `ArenaHazards`, limpeza, I8 (área segura), dano periódico em jogador | Habilidades de Fire deixam uma zona curta e telegrafada que causa dano periódico via `CombatService.damagePlayer` (com `bossAbilityId`). Teto de área coberta. Controller empurra para as zonas; Aggressive as usa como armadilha atrás do alvo. | item de Fire; VFX de zona provisório. Não precisa de status em jogador (não existe hoje). |
| **Firestorm** | Resonance (Fire + Wind) | requisito de 2 elementos, sinergia entre habilidades **existentes**, combo planejado | Com itens de Fire e de Wind, uma `WindSlash`/`StormCall` que cruza brasas de uma `FireBurst` espalha fogo ao longo da linha (nova zona telegrafada). Libera o combo `FireBurst → WindSlash` no Repertoire. | itens de Fire e Wind; reaproveita o runtime de zona do Infernal Ground |

Nenhum dos três exige mapa novo nem adds. Os três dependem de VFX/animação provisórios para o teste de sensação.

### 8.7 Consumo de cargas (CLI/economia)

- O §15.1 manda consumir 1 carga ao iniciar o encontro de fato. Esse ponto é `ArenaService.summon`, depois do
  `Boss.new` com sucesso.
- O inventário de cargas é recurso empilhável (`PlayerDataService`, CLI). Precisa de um `consumeModifierCharge`
  idempotente.
- O reembolso em falha do servidor e o abuso "host paga, convidados ganham" ficam com o CLI e o dono (D10).
- Contratos não usam cargas: a composição vem da autoria.

---

## 9. Categorias

| | Standard | Enhanced | Ascended |
|---|---|---|---|
| Competência | núcleo completo | núcleo completo | núcleo completo |
| Repertório | itens + básico + corpo (D1) | + combos planejados, armadilhas (zonas), transição de personalidade | + combinações elementais (ressonância), controle de arena, mecânicas simultâneas compatíveis |
| Pressão (4.2) | baixa, ensinável | alta, reativa | muito alta, adaptável |
| Fases | 0 | 1 | 2 |
| Modificadores | ≤ 1 | ≤ 2 | ≤ 3 |
| HP/dano | **não é do Brain**: multiplicadores de categoria no `EncounterScaling`/`GameConfig.Arena` (CLI) | | |

- **Acesso:** níveis 30 e 60 (§2). A escolha de categoria no Boss Gate exige um argumento novo no `CreateBoss` e UI
  (D8).
- **Guardiões:** usam o mesmo Brain, com repertório e personalidade de autoria em config, mais `Movement` com *leash*
  territorial. O Brain é a fundação; o conteúdo de cada Guardião é produção.

---

## 10. Desempenho, ciclo de vida e diagnóstico

### 10.1 Orçamento (PROVISÓRIO; servidor Roblox)

| Item | Proposta | Motivo |
|---|---|---|
| Percepção | 5 Hz (como hoje), O(jogadores) | ≤ 20 participantes: trivial |
| Decisão | só em `Engage`, efetivamente 1–3/s | o resto do tempo está em `Commit`/`Recover` |
| Opções × alvos | ≤ 16 opções × ≤ 20 alvos por decisão | ~320 avaliações de funções puras |
| Raycasts (LOS) | ≤ 8 por tick, cache de 0,5 s por jogador | só quando houver cobertura no mapa (D9) |
| Pathfinding | desligado na arena aberta; assíncrono, ≤ 1 cálculo a cada 2 s, só com LOS bloqueada | arena atual não tem obstáculos |
| Memória | anéis fixos: 16 ataques, 8 esquivas por jogador, 10 amostras de posição por jogador (2 s), 20 decisões no log | tamanho máximo conhecido |
| Combos | ≤ `ComboMaxSteps`, sem busca, só validação de passos | custo constante |
| Remotes | sem tráfego novo por tick; telegraphs como hoje; diagnóstico só sob pedido do admin (≤ 1 Hz) | replicação estável |

### 10.2 Ciclo de vida

- Todo estado do Brain, dos modificadores e das zonas pertence ao objeto do encontro.
- `Boss:Destroy` → `Brain:Destroy` → `handle.destroy()` de cada modificador → `ArenaHazards:clear()`. O Threat
  desconecta os `GameEvents`, e a thread é cancelada (padrão atual do `BossAI:Destroy`).
- Nada global além de config. Memória **só do encontro** (REGRA): não há memória entre lutas.

### 10.3 Concorrência

- Hoje há um boss por servidor. Contratos simultâneos (2 bosses) virão depois.
- Por isso o `Fairness` (telegraphs ativos por jogador) e o `ArenaHazards` são **do encontro**: dois bosses no mesmo
  encontro dividem o mesmo teto I7/I8.
- Um "diretor de encontro" para coordenar dois bosses fica para a fase de contratos. A fundação já admite.

### 10.4 Diagnóstico (só desenvolvedor)

O `DecisionLog` faz parte do estado do Brain (anel de 20) e é necessário de qualquer forma para registrar o "porquê".
Cada registro guarda:
- `{at, state, chosen, reasonTags, alternatives = top 5 {id, score, breakdown}}`;
- `focus = {userId, threat, fatigue}`, `threatTop5`, `memory = {abilityStats, playerTendencies}`;
- `personality = {dominant, secondary, fullVector}`, `combo = {id, step}`, `modifiers = {id: describe()}`.

Exposição, respeitando "nada de diagnóstico em `src/`" e "administração só pelo Owner Panel":
- **Owner Panel:** ação de leitura `BossBrainSnapshot` em `server/Admin/ArenaActions`, que devolve o último registro,
  autorizada por `AdminConfig`. A aba Arena mostra o registro, com atualização manual ou ≤ 1 Hz. Sem remote novo.
- **`tools/diagnostics/MYEDiagnostics.lua`** (Command Bar, Play) ganha uma seção que lê o mesmo snapshot.
- O jogador comum nunca recebe pesos nem pontuações. Recebe só as tendências da seção 5.3.

---

## 11. Estratégia de testes

### 11.1 Unitários (puros, harness; TESTADO quando implementados)

- `Utility`: pontuação, compensação de *considerations*, anti-repetição, sorteio semeado.
- `Personality`: normalização por anatomia, slot ausente, peça inicial, dominante/secundário, empate, estabilidade da
  semente (mesma entrada → mesmo perfil; itens não mudam).
- `Threat`: decaimento, histerese, fadiga, liberação por morte/saída, taunt com retorno decrescente.
- `Memory`: limites dos anéis, decaimento, nada após `Destroy`.
- `Combo`: aborto quando o passo fica inválido (alvo morto, cooldown, Fairness recusa).
- `BossModifiers`: validador do catálogo (requisitos, incompatibilidades, orçamento, ciclos).
- `Perception`: velocidade estimada a partir de amostras e grupos.

### 11.2 Integração (harness com relógio virtual)

- **Paridade:** os testes atuais de `Boss.spec`/`Arena.spec` passam sem mudança de expectativa (ou com mudança
  aprovada e registrada).
- **Invariantes I1–I10:**
  - telegraph antes de dano com `windup ≥ piso`;
  - nenhum dano após morte/Destroy;
  - cooldown nunca furado;
  - nenhuma ação cancelada pelo boss;
  - nenhum atributo alterado.
- **Ciclo de vida:** sem conexões, threads, instâncias nem zonas depois de vitória, wipe, `forceEnd`, cancelamento por
  arena vazia e queda do boss.
- **Fatos:** `intended`, `bossCastId`, `BossTargeted` e `MechanicResolved` corretos e únicos.

### 11.3 Simulação determinística (comparar personalidades e achar abuso)

- **Ajudante de harness (só em `tests/`):** um movedor cinemático que leva o root do boss em direção a `LastMoveTo` a
  `WalkSpeed`. Assim o harness não precisa de física.
- **Bots roteirizados:**

  | Bot | Comportamento |
  |---|---|
  | Rusher | corpo a corpo constante |
  | Kiter | 55–70 studs, em círculo |
  | Camper | fica atrás do boss |
  | Dash-spam | Dash em todo telegraph |
  | Duo | tanque + DPS |
  | Iniciante | entra numa luta forte |
  | AFK | parado |

- **Matriz:** 8 personalidades × 3 categorias × bots × sementes fixas.
- **Métricas:**
  - tempo para matar e dano recebido por bot;
  - % de ataques com janela de reação cumprida;
  - trocas de foco por minuto;
  - opções desperdiçadas;
  - índice de repetição (maior sequência e entropia);
  - inversões de intenção;
  - concentração de foco por jogador (Gini, para pegar perseguição a iniciante);
  - fração de área segura.
- **Guarda-corpos:** as métricas viram asserções com faixas (PROVISÓRIO) para pegar regressões e estratégias
  abusivas. Exemplos:
  - o Kiter não pode zerar o dano recebido se D1 for aprovado;
  - nenhuma personalidade sai da faixa ±20% de tempo para matar da mediana;
  - o Iniciante nunca recebe > 50% dos ataques num duo.
- **Onde rodar:** `tests/specs/BossSim.spec.luau` (rápido, poucas sementes). Uma varredura grande pode ir para
  `tools/sim` combinada com o CLI, que já mantém o simulador.

### 11.4 Studio (TESTE MANUAL / MCP só no testar2)

- **Sensação:** legibilidade dos telegraphs e janela real com latência (Network Simulator do Studio).
- **Movimento real:** Humanoid, obstáculos, pathfinding.
- **Arte:** VFX das posturas e zonas.
- **Desempenho:** MicroProfiler com 1 boss e N jogadores.
- Nada disso é coberto pelo harness.

---

## 12. Arquivos, dependências e etapas

### 12.1 Arquivos (PROPOSTA)

| Arquivo | Ação | Dono |
|---|---|---|
| `server/BossBrain/*` (12 módulos da seção 3.3) | novo | Desktop |
| `server/BossModifiers/*`, `server/ArenaHazards.luau`, `server/BossBrainConfig.luau` | novo | Desktop |
| `shared/Config/BossBrain.luau`, `shared/Config/BossModifiers.luau` | novo | Desktop |
| `server/BossAI.luau` | removido (substituído pelo Brain) após a paridade | Desktop |
| `server/Boss.luau` | cria o Brain no lugar do `BossAI`, repassa contexto do encontro | Desktop |
| `server/BossAbilityService.luau` | aceita âncora resolvida pelo Brain, devolve resultado (acerto/esquiva/erro) à memória, marca `intended`/`bossCastId`, `recovery` | Desktop |
| `shared/Config/BossAbilities.luau` | + `tags`, `recovery`; (D7) vertente | Desktop |
| `shared/Config/BodyFamilies.luau` | + anatomia (slots e pesos), repertório base (D1) | Desktop |
| `server/BossBuilder.luau` | `category`, peças, personalidade, modificadores validados | Desktop |
| `server/ArenaService.luau` | argumentos novos do `CreateBoss`, gate por nível, consumo de cargas no ponto certo | Desktop, **coordenar com o CLI** |
| `server/Combat/CombatFacts.luau`, `EncounterLedger.luau` | campos aditivos da seção 7, `BossTargeted`, `MechanicResolved` | Desktop (avisar o CLI) |
| `server/Admin/ArenaActions.luau`, `client/OwnerPanel.client.luau` | snapshot do Brain (leitura) | Desktop |
| `client/Combat.client.luau`, `client/Vfx/Effects/*` | telegraph de postura e zona (provisórios) | Desktop |
| `client/UI/*` (Boss Gate, BossBar) | categoria, modificadores, tendência de personalidade | Desktop |
| `server/EncounterScaling.luau`, `GameConfig.Arena` | multiplicadores de categoria | **CLI** |
| `server/RewardService.luau`, contribuição A5 | elegibilidade e pesos | **CLI** |
| `server/Data/ProfileSchema`, `PlayerDataService` | cargas de modificador; peças (futuro) | **CLI** |
| `tests/specs/BossBrain.spec`, `BossModifiers.spec`, `BossSim.spec`; ajudante cinemático em `tests/harness` | novo | Desktop |
| `docs/ARCHITECTURE.md`, `docs/design-v2/PHASE4_CONTRACT.md` | atualizar / criar ao congelar | Desktop + integração |

`Remotes.spec`: `CreateBoss` continua o mesmo remote, com argumentos novos validados no servidor. Nenhum remote novo
é necessário (o diagnóstico usa o remote do Owner Panel).

### 12.2 Dependências do CLI (trabalho paralelo atual: fórmulas, escala, contribuição, economia)

1. Multiplicadores de HP/dano por categoria e o poder de jogador revisado (F3-a) no `EncounterScaling`. O Brain não
   depende dos números, só de `boss.config.category`.
2. Fórmula A5 de contribuição. Consome os campos da seção 7, que o Desktop pode entregar cedo (etapa 4.B).
3. Cargas de modificador (recurso empilhável, consumo idempotente, reembolso).
4. Recompensas por categoria (já em B1 para moedas; XP/MXP em §23).
5. Futuro: inventário de peças corporais (com os Guardiões).

### 12.3 Fundação × conteúdo

| Fundação reutilizável (pode ser feita agora) | Depende de produção futura |
|---|---|
| Brain, FSM, Perception, Memory, Utility, Threat, Movement básico, Combo executor, Repertoire, Fairness, DecisionLog | habilidades de boss novas (aproximação, armadilhas, posturas), repertório por corpo (D1) |
| resolvedor de personalidade, semente estável, transições | inventário de peças, Guardiões e seus perfis de autoria |
| framework de modificadores, validador, `ArenaHazards`, 3 modificadores de teste | catálogo completo de modificadores, ressonâncias com vertente (D7), Legion (adds) |
| fatos de contribuição, diagnóstico, simulação | animações e VFX definitivos de telegraph, zonas e posturas |
| percepção de LOS com orçamento | mapa com cobertura, estruturas destrutíveis, plataformas (D9) |

### 12.4 Etapas (cada uma com gate do dono, check verde e relatório)

| Etapa | Entrega | Gate |
|---|---|---|
| 4.0 | Decisões D1–D11 (seção 14); congelar `PHASE4_CONTRACT.md` | dono |
| 4.A | Núcleo do Brain com **paridade** do V1 (mesmo comportamento, nova estrutura) + Fairness + DecisionLog | testes atuais passam sem mudança |
| 4.B | Perception (velocidade, grupos), Memory, Threat (histerese, fadiga), previsão, anti-repetição/desperdício; fatos da seção 7 para o CLI | simulação: métricas dentro das faixas |
| 4.C | Personalidades (8 perfis, dominante/secundário, semente, transições) + snapshot no Owner Panel | matriz de personalidades equilibrada |
| 4.D | Categorias (orçamentos de pressão, combos, fases, gate por nível, `CreateBoss` com categoria) | CLI com multiplicadores de categoria |
| 4.E | Framework de modificadores + `ArenaHazards` + Counterattack, Infernal Ground, Firestorm | CLI com cargas; VFX provisórios |
| 4.F | Validação MCP no testar2 + TESTE MANUAL de sensação | dono |

4.B (fatos) pode correr em paralelo com o CLI desde cedo. 4.D e 4.E dependem das entregas 1 e 3 do CLI.

---

## 13. Riscos técnicos

| Risco | Mitigação |
|---|---|
| Standard difícil demais para o Early | Separação competência × pressão (4.2); simulação com bot Iniciante |
| Sensação só validável no Studio (harness sem física) | Decisões puras testadas; movedor cinemático só para métricas; TESTE MANUAL obrigatório |
| Latência encurta a janela de reação | `LatencyMargin` no piso; Network Simulator |
| Adaptação frustrante ("lê minha esquiva") | Só tendências agregadas com decaimento; `AdaptRate` baixo no Standard; nunca reação instantânea |
| Perseguição a iniciantes (Predatory/Duelist) | Fadiga obrigatória; métrica de Gini |
| Meta de personalidade mais fácil | Recompensa independente; faixa de equilíbrio na simulação |
| Explosão combinatória de modificadores | Orçamento, tags, ressonâncias curadas, validador, simulação |
| Pesos expostos por config replicada | Pesos exatos só em `server/BossBrainConfig` |
| Conflito de arquivos com o CLI | Tabela 12.1; `ArenaService`, `RewardService`, `EncounterScaling`, perfil só coordenados |
| Vazamento de estado entre encontros | Tudo no objeto do encontro; testes de ciclo de vida para cada saída |
| Desempenho com 2 bosses e muitos jogadores | Orçamentos fixos (10.1); MicroProfiler (TESTE MANUAL) |
| Taxonomia de elementos (`MagmaHeart`) | D7 antes de qualquer ressonância com vertente |

---

## 14. Decisões pedidas ao dono

| # | Decisão | Recomendação |
|---|---|---|
| D1 | Repertório base por família de corpo (ex.: investida/pisão) para Standard sem modificador e contra o kite | Aprovar (conteúdo de boss, não skill de jogador) |
| D2 | Peças passam a carregar personalidade (ajuste de texto do §23) e a recompensa não depende da personalidade | Aprovar as duas partes |
| D3 | Modelo dominante + secundário (em vez de mistura de 8) | Aprovar |
| D4 | Semente `UserId + família` (sem persistência) para a personalidade inicial; peça inicial = perfil de semente | Aprovar |
| D5 | Redefinições justas de Feint, Mirage, Evasion, Absorption e Last Stand (8.5) | Aprovar |
| D6 | Fadiga de foco obrigatória para todas as personalidades | Aprovar |
| D7 | Vertente dos itens de boss (`MagmaHeart` Fire ou Earth/Lava?) e campo de vertente | Decidir antes de Thunderstorm/Obsidian |
| D8 | Como escolher a categoria no Boss Gate (UI e argumento do `CreateBoss`) | Seleção explícita com gate de nível |
| D9 | Cobertura bloqueia ataques de boss? | Adiar até existir mapa com estruturas |
| D10 | Consumo/reembolso de cargas e benefício de convidados | CLI propõe com a economia |
| D11 | Quem vê a tendência de personalidade (invocador na criação; todos na barra do boss?) | Invocador na prévia + todos na barra, só tendência |

**Próximo passo sugerido:** o dono decide D1–D11 e autoriza a etapa 4.A (paridade). A 4.A não muda o comportamento
dos bosses: só troca a estrutura e liga Fairness e DecisionLog.
