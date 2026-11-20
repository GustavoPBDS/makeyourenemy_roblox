# Fase 4: proposta técnica de poder, escala, contribuição, F3-a e modificadores (2026-11-20)

**Situação:** PROPOSTA para o dono decidir. **Nada foi implementado nem alterado no runtime, na economia ou no Studio.**
Base `ab985e0` (Fases 1–3 concluídas, 535 testes). Números em `SIMULATION_PHASE4_2026-11-20.md`, gerado por
`tools/sim/phase4.luau` (`.tools\lune\lune.exe run tools/sim/phase4`). A simulação lê do runtime, pelo harness: Fireball,
Energy Blast, M1, Dash, atributos base, `StatFormulas`, escala atual, itens/`BossBuilder`, `RewardConfig` e `Config/Mastery`.

Marcas usadas neste documento:
- **REAL**: dado ou comportamento do código atual.
- **HIPÓTESE**: número inventado para algo que ainda não existe (`tools/sim/phase4_params.luau`).
- **SINTÉTICO**: skill ou build `SYN_*`, que não é skill oficial nem proposta de conteúdo.
- **SIMULADO**: resultado da ferramenta.
- **PROPOSTA**: valor ou regra sugerida, ainda dependente de aprovação.

O objetivo foi achar problemas. A seção 0 traz os principais, a seção 10 as decisões pendentes.

## 0. Principais achados

1. **As durações de hoje estão muito abaixo das metas** (REAL + SIMULADO).
   - Um Standard solo dura de 2,6 a 24 s para qualquer build, contra a meta de 45–90 s. A referência (Fireball + M1 + Dash,
     atributos base) leva 15 s.
   - Para atingir as metas, a vida do boss precisa de um fator por categoria sobre a vida dos itens: cerca de ×5,5 no
     Standard, ×75 no Ascended e ×440 no Ancient Guardian.
   - Com lutas várias vezes mais longas (Standard: de ~15 s para ~64 s), o dano do boss por segundo precisa cair para cerca de 0,06–0,2× do atual.
     Senão a luta vira letal (sensível às hipóteses de pressão e esquiva).
   - Isso depende da arquitetura de IA do boss, que o Desktop está fazendo agora.
2. **O poder atual ignora as skills** (REAL).
   - O `EncounterScaling` mede só atributos ofensivos (`SurvivalWeight` 0).
   - O End preparado tem poder 1,87 hoje, contra ofensiva real de 5,93 com o loadout (SIMULADO).
   - Escala e F3-a construídas sobre esse poder errariam por cerca de 3×.
3. **O servidor aceita M1 a cada 0,4 s** (REAL).
   - A tolerância de rede (`CooldownTolerance` 0,1) vale por golpe, não como orçamento.
   - Um cliente modificado ganha +17% de DPS na referência (+25% no M1) e +7% no End. Infla também a contribuição.
   - Achado de segurança, **não corrigido** (fora do escopo).
4. **Não existe trava de conjuração** (REAL).
   - O M1 continua durante a conjuração da Fireball, e nem o cliente nem o servidor impedem.
   - É preciso decidir a regra de execução; o modelo de poder tem de espelhá-la.
5. **A regra atual de 5% de dano exclui o curador puro e quebra grupos grandes** (SIMULADO).
   - O curador puro tem 1% de dano e fica inelegível mesmo cobrindo 30% da necessidade.
   - Com 20 jogadores iguais, só 45% são elegíveis.
6. **Um jogador forte AFK dentro da janela de 15 s triplica a luta de um iniciante** (SIMULADO).
   - No Standard, a luta vai de 64 para 184 s (vida ×2,89).
   - Proposta: o participante entra na escala só no primeiro fato efetivo (seção 3.4).
7. **Farmar Standard rende mais MXP/h que o Ascended para um End preparado, mesmo com a F3-a** (SIMULADO).
   - Rende 1,33× com τ = 1,5 e 1,09 com τ = 1.
   - Causa: os multiplicadores de Mastery da Proposta A foram calibrados nas durações da Fase 2.
   - Para empatar, o multiplicador do Ascended iria de 3,5 para cerca de 4,6.
8. **Modificadores com pacotes pesados em vida sempre dão prejuízo** (SIMULADO).
   - O bônus precisa sair do tempo e do risco medidos, não ser escolhido.
   - Com bônus também em moedas (variante A), grupos organizados que revezam o criador lucram moedas e progressão:
     ×1,01–1,12 em moedas. Isso fere "não universalmente mais lucrativos".
   - Sem bônus de moedas (variante C), o modificador vira troca de moedas por progressão.
9. **Modificador universal com preço fixo gera arbitragem** (SIMULADO).
   - Um Common com preço calibrado no Standard lucra 65 moedas por uso no Ascended.
   - Preço e bônus precisam ser por faixa de categoria.
10. **Carregar iniciante no Ascended** (SIMULADO + REGRA).
    - Se entrar numa luta não exigir o nível de acesso da categoria, um iniciante carregado ganha 960 moedas por vitória.
      Isso equivale a cerca de 2,5 h de farm Early.
    - O acesso por nível precisa valer também para participar.
11. **Bot farmando Standard 24 h com poder alto** rende cerca de 37 mil moedas por dia, o mesmo que o End otimizado
    (36 mil) (SIMULADO).
    - A F3-a não toca moedas, por regra.
    - O risco é ocupar a arena (decisão futura 2 da Fase 3).
12. **Tanque e curador solo ficam mais lentos que a meta** no Ascended: 379 s e 464 s, contra a meta de 240–360 s.
    - É consequência direta de "vida do boss pela ofensiva" (aprovado).
    - Aceitar ou compensar é decisão do dono.

Correção de uma suspeita anterior: as `share` de dano **não** passam de 100% depois de mudanças de escala.
- `Boss:SetScale` preserva a fração de vida, e cada golpe é medido contra a vida máxima do momento. Assim as frações
  continuam somando 1, salvo arredondamento.
- A entrada tardia já não apaga o progresso em fração (REAL).

## 1. Divergências entre o código atual e as decisões aprovadas

| Decisão aprovada | Código hoje (REAL) | Efeito |
|---|---|---|
| Janela de entrada de 15 s; só os originais reconectam | Entrar numa luta `Active` é livre a qualquer momento (só a trava de 20 s após morte) | entrada tardia possível |
| Morte ou saída não reduzem a escala | Quem sai deixa de contar após 20 s (`LeaveGrace`); ocioso há 60 s pesa 0,3 | a escala cai |
| Poder pelos itens e pelo jogador, com mínimo e teto por categoria | Um teto só (vida ×6, dano ×1,8), sem fator de categoria | metas inalcançáveis |
| Vida pela ofensiva; dano moderado pela defesa | Vida e dano pelo mesmo poder (só atributos ofensivos) | defesa ignorada |
| Participantes adicionais pela capacidade real (hipótese de 65%) | Soma simples dos poderes | sem vantagem cooperativa calibrada |
| Contribuição combinada (dano, cura, proteção, buffs/debuffs, controle) | `share` só de dano, ≥ 5% | curador/tanque fora |
| Normalização estável da contribuição | `CombatFacts` usa o poder **atual** no `soloHealth` de cada fato | deriva se o poder mudar na luta |
| — | `require` duplicados em `EncounterScaling` | cosmético |
| Empilhamento de bônus (B6: aditivo entre origens) | `bossConfig.xpMultiplier` reservado é **multiplicativo** com as poções | decidir antes dos modificadores |
| Cooldown validado no servidor | Tolerância de 0,1 s por golpe (M1 a 0,4 s) | +17% DPS (achado 3) |

## 2. Poder do jogador em quatro componentes

### 2.1 Princípios (PROPOSTA)
- **Fonte de verdade:**
  - o poder estima a capacidade a partir de dados autoritativos: atributos finais, loadout equipado já resolvido (variante
    de relíquia/Awakening) e regras de combate;
  - nunca a partir do resultado observado, que é papel da contribuição.
- **O que não entra:**
  - nível;
  - raridade;
  - slots, que contam só pelo que está equipado neles.
- **Sem contagem dupla:**
  - substats, passivas, marcos e Mastery entram **só** pelos atributos finais (todos passam por `PlayerStatsService`);
  - relíquia e Awakening entram **só** pela definição resolvida da skill, nunca como multiplicador extra;
  - poções não são atributo de combate;
  - autobuff entra na própria rotação, e buff em aliado só como suporte.
- **Momento:**
  - o snapshot vale na primeira entrada (o `EncounterLedger` já guarda o primeiro);
  - o loadout travado em combate (regra atual) mantém o snapshot válido.
- **Implementação:**
  - cada `kind` de `server/Skills` precisa declarar o próprio perfil de dano (golpes, conjuração, DoT, deslocamento) para
    um módulo de poder com cache por loadout e atributos;
  - um teste deve garantir que todo `kind` tem perfil. Mecânica sem modelo vira brecha na escala e na F3-a.

### 2.2 Ofensivo: rotação de 60 s
`O = DPS₆₀(build) ÷ DPS₆₀(referência)`. A referência é Fireball + M1 + Dash com atributos base (34,5 DPS em E1).

O simulador de rotação considera:
- prioridade: skills por dano por uso, depois Dash, depois M1;
- cooldown contado a partir do uso (REAL, `AbilityService`);
- crítico pela expectativa, respeitando `canCrit`/`ignoreDamageBonus`;
- DoT com a regra do `StatusEffects`: reaplicar zera os ticks restantes e não empilha (REAL);
- tempo de voo;
- golpes de canalização;
- buffs em si e debuffs no alvo;
- o pico de abertura dentro dos 60 s.

Três modelos de execução:

| Modelo | Regra | DPS da referência |
|---|---|---|
| E0 | servidor de hoje, nada trava | 36,2 |
| E0x | E0 com o cliente usando a tolerância | 42,5 |
| E1 | trava de conjuração (PROPOSTA) | 34,5 |

Resultados (SIMULADO, E1):

| Build | Ofensivo | Defensivo | Mobilidade | Poder hoje (só atributos) |
|---|---|---|---|---|
| Early preparado | 1,37 | 1,18 | 1,03 | 1,09 |
| Mid preparado | 2,43 | 1,81 | 1,09 | 1,31 |
| End preparado | 5,93 | 3,69 | 1,20 | 1,87 |
| End máximo (relíquia + Awakening) | 15,37 | 13,06 | 1,46 | 4,08 |
| Glass / Tank / Healer / Buffer | 7,89 / 2,87 / 2,34 / 4,42 | 2,39 / 11,78 / 5,35 / 3,69 | ≈1,2 | 2,51 / 1,38 / 1,87 / 1,87 |

Leitura:
- **O M1 pesa muito no começo.**
  - É 56% do DPS da referência, 45% do Early e 12% do End.
  - Exige estar a 6 studs, o mesmo alcance do ataque corpo a corpo do boss. O uptime real do início depende muito disso.
- **Pico de abertura:** a janela de 60 s mede até +6% acima do regime de 600 s (End máximo: 529,6 contra 501,8).
- **Área:** com um único boss, dano em área conta como alvo único. Encontros com adds futuros pedirão um fator de
  cobertura.

### 2.3 Defensivo
`EHP_W = (MaxHealth + min(regen·vida·60 + autocura₆₀, 1×vida) + min(autoescudo₆₀, 1×vida)) ÷ (1 − DR)`, e
`D = EHP_W ÷ EHP_W(referência)`.
- A cura e o escudo **dados a outros** nunca entram aqui.
- O limite atual de `HealthRegen` (5% por segundo, vida cheia em 20 s) torna o teto de sustento obrigatório.

### 2.4 Mobilidade
`M = 0,5·Speed/16 + 0,5·deslocamento de explosão por minuto ÷ referência`.
- **Peso zero na escala e na F3-a**, pela regra aprovada de que a mobilidade não é anulada.
- A build móvel troca um dano por Blink: mobilidade 1,76 contra 1,20, ofensiva 5,03 contra 5,93. Paga a mobilidade com
  ofensiva, e a escala não a pune.

### 2.5 Suporte, separado em três
| Parte | Onde entra |
|---|---|
| Autocura e autoescudo | defensivo (individual) |
| Proteção individual (vida, DR) | defensivo (individual) |
| Suporte coletivo | ampliação dada aos outros (ln do buff/debuff × uptime × cobertura), cura e escudo em aliados (HP/s), controle (interrupções, futuro) |

Na escala, buff e debuff contam pelo dano que acrescentam aos outros: `O_equiv = O + ΣO_outros·(e^amp − 1)`, que é o
impacto coletivo. Sozinho, o autobuff já está no próprio O, que é o impacto individual.
- Cura e escudo em aliados **não** aumentam a vida do boss, porque não são ofensiva.
- Resultado (SIMULADO, Ascended):
  - 3 DPS + Buffer levam 216 s, contra 217 s de 4 DPS: o suporte fica neutro, contado pelo impacto;
  - 3 DPS + Healer levam 229 s (+5%), em troca de sobrevivência.

## 3. EncounterScaling: proposta S2

### 3.1 Vida do boss
```
H = H_itens × K_c × [ t₁ + w·Σ_{k≥2} t_k ]       (t em ordem decrescente)
t_k = (clamp(P_k, piso_k, C_c) ÷ R_c)^α         piso₁ = F_c; piso_k = 0 para k ≥ 2
```
Os termos:
- **`H_itens`:** vida dos itens de poder pelo `BossBuilder` (aprovado: o poder intrínseco vem dos itens). Guardiões são de
  autoria nossa e terão uma vida-base própria.
- **`P_k`:** poder ofensivo equivalente do participante k (seção 2.5).
- **`R_c`:** poder da build de referência da categoria.
- **`K_c`:** calibrado para o jogador de referência solo ficar no meio geométrico da meta.
- **`[F_c, C_c]`:** faixa em que a duração solo fica dentro da meta. `f = (T_max/T_meio)^(1/(1−α))`, `F = R/f`, `C = R·f`.
- **`α = 0,7`** (PROPOSTA): o boss cresce mais devagar que o jogador. Dentro da faixa `T ∝ P^(α−1)`; acima do teto
  `T ∝ 1/P`, e o jogador avançado domina (aprovado).
- **Piso só no primeiro termo:**
  - extras contam pela capacidade real (aprovado), até o teto;
  - sem isso, um iniciante carregado no Ascended custa +20% de tempo ao forte, e um AFK fraco ainda engorda o boss;
  - números: com piso em todos, 353 s; com piso só no primeiro, 299 s; o forte sozinho faz 294 s.
- **`w = 0,65`** (hipótese do dono, mantida):
  - N iguais → tempo × (1 + w(N−1))/N: ×0,82 com 2, ×0,74 com 4, ×0,67 com 20;
  - a vantagem cooperativa fica limitada a cerca de w.
  - Alternativa S1, com o expoente sobre o total do grupo: ×0,31 com 20. Grupos grandes derretem o boss → rejeitada.

Calibração (SIMULADO, α 0,7):

| Categoria | Meta (s) | R | F | C | K | Vida de referência |
|---|---|---|---|---|---|---|
| Standard | 45–90 | 1,37 | 0,43 | 4,33 | 5,5 | 2 095 |
| Enhanced | 120–180 | 2,43 | 1,24 | 4,78 | 16,4 | 7 384 |
| Ascended | 240–360 | 5,93 | 3,02 | 11,66 | 75,1 | 33 028 |
| Lesser Guardian | 120–180 | 1,37 | 0,69 | 2,68 | 11,8 | 4 493 |
| Guardian | 240–360 | 2,43 | 1,24 | 4,78 | 32,8 | 14 768 |
| Greater Guardian | 420–600 | 5,93 | 3,27 | 10,75 | 128,2 | 56 406 |
| Ancient Guardian | 600–900 | 15,37 | 7,82 | 30,22 | 442,3 | 194 600 |

Escolha de α:
- α maior alarga a faixa: a meta de 2× do Standard permite C/R de 2,0 com α 0,5 e de 5,66 com α 0,8.
- 0,7 cobre as faixas de poder hipotéticas dos estágios: Early de 1 a 2, Mid de 2 a 5, End de 5 a 20.
- Durações solo (SIMULADO): o Early preparado faz Standard em 64 s, o Mid faz Enhanced em 147 s, o End faz Ascended em
  294 s. O End domina o Standard (33 s), e o End máximo faz o Ascended em 182 s.

### 3.2 Dano do boss
```
dano_i = D_itens × Kd_c × (clamp(D_i, Rd/2, 2·Rd) ÷ Rd)^β × g(N)       β = 0,3
g(N) = min(1,8; 1 + 0,15·(N_eff − 1)^0,7),  N_eff = 1 + w(N − 1)
```
- O fator é **por alvo**: o tanque recebe golpes um pouco mais fortes, mas não faz o boss bater mais nos DPS. Com a média
  do grupo, faria.
- O tanque com fator por alvo tem exposição 0,41, contra 0,34 sem fator: a defesa é moderadamente absorvida, não anulada.
- `Kd` calibrado para o jogador de referência receber 70% da vida disponível na luta, com esquiva de 50% (HIPÓTESE): 0,20
  no Standard, 0,10 no Enhanced e 0,14 no Ascended, sempre × o dano dos itens. A direção (o dano por segundo precisa cair
  com lutas mais longas) é robusta; os valores não.
- **Build dependente de cura:**
  - o Glass no Ascended tem exposição 1,07, ou seja, morre em média sozinho;
  - com um Healer, cai para 0,06, porque a cura sintética é forte. Precisa de dados reais.

### 3.3 Ciclo de vida do encontro (regras aprovadas → proposta de implementação)
1. **Janela de 15 s:**
   - começa quando o encontro fica `Active`;
   - depois dela, só entram os participantes originais (ledger) para reconectar;
   - a trava de 20 s após morte continua.
2. **Escala congelada:**
   - no fim da janela, sem redução por morte ou saída;
   - a ociosidade (peso 0,3) e o `LeaveGrace` deixam de reduzir.
3. **Participação efetiva (PROPOSTA, achado 6):**
   - o participante só entra na escala no **primeiro fato efetivo** (dano, cura ou escudo em outro, buff/debuff aplicado,
     interrupção), com a fração de vida preservada;
   - dali em diante, nunca sai;
   - quem nunca agiu não morreu nem saiu: nunca participou.
   - O AFK forte deixa de engordar o boss. Quem espera para agir só entra na escala quando age e não ganha nada com isso:
     as frações finais ficariam abaixo do limite.
4. **Acesso por categoria:** participar de Enhanced ou Ascended exige o nível de acesso da categoria (30/60), como criar
   (achado 10).
5. **Snapshot do poder:** na primeira entrada. O `soloHealth` dos fatos e a MXP usam o snapshot, não o poder do momento.

## 4. Contribution Score

### 4.1 Medidas (todas do servidor; a infraestrutura existe em `CombatFacts`/`EncounterLedger`)
- **Dano (d):** fração do boss removida, medida golpe a golpe contra a vida máxima do momento, que é a `share` de hoje. O
  excesso de dano não conta (`TakeDamage` limita à vida restante, REAL).
- **Suporte (a'):**
  - crédito do `StatFormulas.attributeDamage`, com divisão por ln e sem o próprio atacante (REAL);
  - normalizado: crédito real × min(1, poder médio ÷ poder do beneficiado), com poderes do snapshot;
  - opção: modificadores abaixo de +10% não geram crédito.
- **Mitigação (m):**
  - cura efetiva em **outros** de dano do encontro, mais absorção em outros, mais dano evitado por interrupção (valor
    esperado calculado pelo servidor);
  - tudo dividido por `max(necessidade, necessidade esperada)`;
  - sobrecura vale 0;
  - autocura e autoescudo não contam (são individuais);
  - dano que não vem do boss não conta.
- **Pontuação:** `S = d + a' + μ·m` com μ = 1.
  - O dano atribuído aos outros **não** é tirado do atacante, para quem foi buffado não perder a elegibilidade.
  - A contagem dupla dentro de um mesmo jogador é evitada: autobuff não gera crédito, e cura e escudo são disjuntos.
- **Necessidade esperada:**
  - dano que o boss causaria ao grupo no tempo da luta, calculado pelo servidor com os dados do boss;
  - na simulação, HIPÓTESE de 1,5× a vida somada.
  - Impede que uma cura minúscula numa luta fácil valha muito.

### 4.2 Elegibilidade E3 (PROPOSTA)
```
elegível ⇔ ativo ∧ ( S ≥ θ(N)  ∨  ( Ŝ ≥ ν  ∧  S ≥ θ_min ) )
θ(N) = min(5%, λ/N), λ = 0,3      θ_min = 0,5%      ν = 0,25
Ŝ = S × vida do encontro ÷ vida do boss solo do próprio jogador (snapshot)
```
- **N:** só participantes com fato efetivo. Contas alternativas paradas não baixam θ.
- **Caminho do esforço (Ŝ):** quem fez pelo menos um quarto de um boss do próprio tamanho é elegível mesmo ofuscado por
  gigantes, com um mínimo absoluto de 0,5% do encontro.
- **Recompensa:** base igual para todo elegível e sorteio individual de drop e pity. Já é o que o `RewardService` faz, sem
  competição.

Resultados (SIMULADO; V1 = regra atual):

| Cenário | V1 | E3 |
|---|---|---|
| Curador puro (1% de dano) cobrindo 30% da necessidade | não | sim (31%) |
| Curador puro só com sobrecura | não | não (3%) |
| Tanque absorvendo 15% para aliados | sim (pelo dano) | sim |
| Buffer real (+20% / +15% com 40% de uptime) | sim | sim (suporte de 9,3%) |
| Buff mínimo (+5%) num gigante | não | não (2,8%; seria 5,0% sem normalizar) |
| Aura +5% em 7 gigantes | não | **sim** (4,2% ≥ 3,8%); **não** com o piso de +10% |
| Parasita atacando 10% do tempo em grupo forte | não | não (0,2%) |
| AFK | não | não |
| 20 iguais com variação de desempenho | 45% elegíveis | 100% |
| 20 misturados: novato com 1,7% | não | sim |
| End + 10 novatos no Standard: novato com 6,3% | sim | sim |
| 5 End máximo + 15 novatos no Ascended: novato com 1,1% e Ŝ 0,15 | não | não |

Problemas e limites:
- **Ciclo de cura:**
  - um aliado que se expõe de propósito infla a necessidade, e o curador chega a 66,5% de pontuação;
  - para a elegibilidade binária não importa, porque o curador já seria elegível;
  - **importa** para qualquer recompensa futura por quantidade, como MXP de cura, que precisará de teto pela necessidade
    esperada.
- **Aura fraca em grupo de gigantes:** é elegível pela conta proporcional. O piso de magnitude é uma decisão do dono.
- **Novato no Ascended:** com o acesso por nível (3.3.4) o caso não existe; sem ele, vira exploração econômica.

### 4.3 Relatório individual pós-batalha (modelo de dados, PROPOSTA)
Entregue no `EncounterEnded` existente, só leitura e montado no servidor:
```
EncounterReport = {
  encounterKey, category, result = "Victory" | "Defeat" | "Cancelled", duration,
  boss = { familyId, itemIds, element, modifiers = { { id, tier } } },
  scaling = { windowClosedAt, counted = N, groupFactor, maxHealth, damageMult, floorApplied, capApplied },
  participants = N, eligible = n,
  player = {
    snapshot = { offense, defense, mobility, support = { amp, healAlly, shieldAlly }, level },
    presence = { joinedAt, firstEffectiveAt, leftAt?, reconnects, deaths, secondsAlive },
    damage = { removed, share, byElement, byDelivery = { Direct, Status, Area }, killingBlow },
    support = { buff, debuff, normalized, ignoredBelowFloor },
    mitigation = { healOthers, overheal, absorbOthers, prevented, needUsed, share },
    self = { healSelf, absorbSelf },                       -- informativo, não conta
    score = { S, soloS, threshold, path = "Share" | "Effort" | nil, reason? },
    rewards = { coins, xp, xpFactor, mastery = { [element] = mxp }, masteryFactor,
                drop = { itemId?, pity = { rarity, attempts } }, modifierBonus, potionBonus },
  },
}
```
`reason` explica a inelegibilidade: `NoEffectiveFacts`, `BelowThreshold` ou `AccessLevel`. Nada vem do cliente.

## 5. F3-a
```
fator = min(1, (τ·C_c ÷ P)^α)        P = poder teórico do snapshot, sem o teto; τ = 1,5 (PROPOSTA)
```
- Vale só para XP (`RewardService.computeXp`) e MXP, por fato, normalizando pela vida solo **sem** teto. Moedas, drops,
  pity e elegibilidade não mudam (regra).
- Não pune habilidade nem velocidade legítima, porque usa o poder teórico, não o tempo observado.
- Não pune cooperação: cada um usa o próprio poder, e o iniciante carregado fica com fator 1.
- Iniciante acima do próprio nível: fator 1,00 em Enhanced e Ascended.

Resultados (SIMULADO, eficiente, Standard):

| Poder | 5 | 8 | 12 | 20 | 30 |
|---|---|---|---|---|---|
| Fator | 1,00 | 0,86 | 0,65 | 0,46 | 0,34 |
| XP/h sem → com | 1546 | 1967 → 1701 | 2287 → 1489 | 2493 → 1135 | 2611 → 895 |
| ÷ Ascended (XP) | 0,83 | 0,96 → 0,83 | 1,01 → 0,66 | 0,79 → 0,40 | 0,65 → 0,33 |
| ÷ Ascended (MXP) | 1,26 | 1,44 → 1,27 | 1,54 → 1,05 | 1,31 → 0,72 | 1,14 → 0,66 |

Comparação com as fases anteriores:
- **Fase 2:**
  - a F3-a de lá usava poder só de atributos e o teto 6, então começava em poder ≈ 11;
  - no poder novo, o teto do Standard é 4,33 (outra unidade) e o End preparado está 1,37× acima dele.
  - A XP fica resolvida: o Standard nunca passa de 0,88 do Ascended para o End preparado.
  - **A MXP não fica (achado 7).** Mesmo com τ = 1, o Standard rende 1,09 do Ascended. A causa são os multiplicadores de
    categoria da Mastery (1 / 2 / 3,5 / 5), calibrados nas durações da Fase 2, mais p = 0,5 no Ascended (hipótese da
    Fase 2).
  - Opções: τ = 1, multiplicador do Ascended ≈ 4,6, ou revisar p e o tempo fixo do Ascended com dados reais.
- **Fase 3 (moedas, inalteradas):**
  - o Standard farmado por poder alto rende no máximo 0,20× do End eficiente (992 moedas/h com poder 30), dentro da faixa
    de 0,14–0,33 da Fase 3;
  - o bot de 24 h vai de cerca de 12 mil (poder 1) a 37 mil moedas por dia (poder 30).

## 6. Economia de modificadores

### 6.1 Regras aprovadas → implementação
- **Usos e consumo:**
  - usos por compra: Common 5, Advanced 3, Special 1;
  - um uso por encontro **efetivamente iniciado**: o consumo acontece na passagem para `Active`, com chave do encontro
    (idempotente), e vale vitória ou derrota;
  - configurar sem iniciar não consome;
  - falha do servidor antes do `Active` não consome. Depois do `Active`, o reembolso é decisão do dono.
- **Quem paga e quem ganha:** o criador paga; todos os elegíveis recebem os bônus.
- **Combinações:** as incompatíveis são recusadas por config, com grupo exclusivo, elemento exigido (elemental e
  ressonância) e no máximo 1 Special por boss (PROPOSTA).
- **Estoque:** os modificadores ficam no mapa `resources` do perfil (empilhável), sem campo novo de esquema.

### 6.2 Como calibrar (PROPOSTA)
O modificador desbloqueia mecânica (regra), então o custo dele é **tempo e risco**, não um número escolhido. Para cada
nível, mede-se a duração extra da tentativa e a queda de p, e o resto **sai da conta**:
```
bônus  = (1 + margem) × (p₀/p₁) × (tentativa₁/tentativa₀) − 1
preço  = p₀ × (tentativa₁/tentativa₀) × (margem − CoinMargin) × moedas da vitória     (variante A)
```
A margem é o ganho de progressão por hora de quem aceita o risco: 8%, 12% e 18%. `CoinMargin` = −10% é o sumidouro do
criador.

Bônus derivados (SIMULADO, pacotes HIPÓTESE com vida 1,05/1,10/1,20, dano 1,10/1,20/1,35, uptime 0,97/0,94/0,90):

| Faixa | Common (5 usos) | Advanced (3) | Special (1) |
|---|---|---|---|
| Bônus | +14–15% | +25–27% | +43–49% |
| Preço/uso A, Standard | 2,8 | 3,6 | 4,8 |
| Preço/uso A, Enhanced | 28,7 | 36,2 | 48,7 |
| Preço/uso A, Ascended | 88,9 | 111,9 | 149,4 |

- **Preço por faixa de categoria:** cada entrada lista as categorias que aceita. Um universal com preço fixo gera
  arbitragem de +65 moedas por uso no Ascended.
- **Preços pequenos:**
  - os preços derivados são pequenos diante da renda End (cerca de 5 mil por hora);
  - o sumidouro principal é o tempo, porque com modificadores a renda por hora cai.

### 6.3 Resultados (SIMULADO, Ascended, 3 modificadores)
| Pacote | Perfil | Moedas criador A | Grupo 4 A | Participante A | Criador C | Grupo 4 C | Progressão |
|---|---|---|---|---|---|---|---|
| Advanced×3 | casual | ×0,43 | ×1,01 | ×1,21 | ×0,53 | ×0,63 | ×1,21 |
| Advanced×3 | eficiente | ×0,63 | ×1,08 | ×1,23 | ×0,57 | ×0,65 | ×1,23 |
| Special+Advanced×2 | otimizado | ×0,72 | ×1,09 | ×1,22 | ×0,52 | ×0,58 | ×1,22 |

O que os números mostram:
- **Empilhar rende menos:**
  - a duração cresce ×1,6–1,8 com três modificadores, e os bônus só somam;
  - o criador solo perde 25–40% das moedas na variante A (40–50% na C) por +20–23% de progressão. Isso freia o abuso.
- **Variante A em grupo:**
  - quem não paga ganha moedas e progressão, e o grupo que reveza o criador lucra nas duas;
  - fica universalmente mais lucrativo para grupos organizados (achado 8).
- **Variante C (sem bônus de moedas):**
  - é sempre custo em moedas e ganho em progressão, inclusive em grupo;
  - **Recomendada.**
- **Risco desconhecido:**
  - com SlopeP 0,3 em vez de 0,15, o casual passa a perder progressão (×0,86 e ×0,74) e o eficiente fica perto do neutro
    ou abaixo (×0,98 e ×0,91);
  - a fórmula derivada permite recalibrar assim que existir telemetria de p e de duração por modificador.
- **Poções:**
  - recomendado empilhamento **aditivo**, como mais uma fonte do `GainModifiers`;
  - o XP final fica ×2,22 em vez de ×2,42 (multiplicativo), e a progressão marginal cai de ×1,22 para ×1,12;
  - alinhar o `xpMultiplier` reservado ao aditivo.
- **Economia End** (5 h, todas as lutas modificadas, poções médias):
  - o líquido de 35 915 moedas por dia da Fase 3 vai para 22 524 na variante C, 27 600 na A solo e 36 527 na A em grupo;
  - a XP do dia sobe 8,4%;
  - sumidouro real só nas variantes C e A solo.

## 7. Cenários extremos (resumo)

| Cenário | Resultado | Problema? | Mitigação proposta |
|---|---|---|---|
| Forte farmando Standard | XP/h igual ao Ascended no poder 12 sem F3-a; 0,66 com F3-a | sim (XP), resolvido; MXP não | F3-a + rever multiplicador da Mastery |
| Bot 24 h | 37 mil moedas por dia | econômico + ocupação da arena | ocupação da arena (decisão futura 2); sem penalidade de moedas (regra) |
| Disparidade alta | End + 10 novatos: 41 s contra 33 s solo; novatos elegíveis (6,3%) | não | — |
| AFK forte | vida ×2,89 no Standard de um iniciante | sim | participação efetiva (3.3.3) |
| Cliente modificado | +17% de DPS (M1 a 0,4 s) | sim | tolerância como orçamento (achado 3) |
| Loadout fraco para encolher o boss | 366 s contra 294 s | não | loadout travado em combate (REAL) |
| Suporte inflando a escala | conta pelo impacto, até o teto | não | — |
| Builds extremas | Turtle leva 1189 s no Ascended; Glass morre sem cura (exposição 1,07) | esperado | — |
| Curador ou tanque solo | 30–60% acima da meta | decisão | aceitar ou dar a eles um piso menor |
| Modificador + poções | aditivo segura o empilhamento | — | aditivo |
| Arbitragem de modificador | +65 moedas por uso | sim | preço por faixa |
| Novato carregado no Ascended | 960 moedas por vitória | sim | acesso por nível para participar |

## 8. Valores recomendados (PROPOSTA)

| Parâmetro | Valor |
|---|---|
| Execução | trava de conjuração (E1); tolerância de cooldown como orçamento, não por golpe |
| Poder ofensivo | rotação de 60 s, referência Fireball + M1 + Dash, atributos base |
| Defensivo | `EHP_W`, tetos de sustento e escudo = 1× a vida |
| Mobilidade | reportada, peso 0 |
| α / w / β | 0,7 / 0,65 / 0,3 |
| Piso | só no maior termo; teto em todos |
| `K` por categoria | tabela 3.1; `Kd` por categoria a calibrar com a IA nova (direção: 0,06–0,2 do dano atual por segundo) |
| Dano em grupo | forma atual (0,15 · (N_eff−1)^0,7, teto 1,8) por número de pessoas |
| Janela | 15 s; escala congelada; participação pelo primeiro fato efetivo; acesso por nível |
| Elegibilidade | E3: λ 0,3, θ_min 0,5%, ν 0,25, μ 1, piso de necessidade = necessidade esperada; piso de suporte +10% (opcional) |
| F3-a | τ 1,5 (ou 1, se a paridade de MXP for prioridade) |
| Modificadores | variante C; margens 8/12/18%; `CoinMargin` −10%; preço por faixa; máximo 1 Special; vida total dos modificadores ≤ 1,25 |

## 9. Dependências técnicas
1. **Desktop (IA do boss, em andamento):**
   - dano por segundo e ritmo de ataque por categoria (`Kd`), fases e mecânicas dos modificadores;
   - o `EncounterScaling` é do Desktop: a revisão precisa de coordenação.
2. **Módulo de poder:**
   - perfil de dano por `kind` em `server/Skills`;
   - cache;
   - teste de cobertura;
   - definir o dono.
3. **`CombatFacts`:**
   - `Capabilities` de Heal, Absorb, Buff, Debuff e Interrupt ainda falsas;
   - fração do boss por fato (fonte única da `share`);
   - `soloHealth` pelo snapshot.
4. **`ArenaService`:** janela, escala congelada, participação efetiva, acesso por nível, fim do `LeaveGrace` e do peso de
   ociosidade.
5. **`RewardService`:** elegibilidade E3, fator F3-a na XP, bônus de modificadores com empilhamento aditivo.
6. **`MasteryService`/`MasterySources`:** F3-a pela vida solo sem teto e pelo snapshot; rever o multiplicador de categoria.
7. **`PlayerDataService`:** consumo idempotente de modificadores (recurso empilhável, sem esquema novo).
8. **Conteúdo:**
   - Enhanced, Ascended e Guardiões ainda não existem;
   - o `RewardConfig` tem só `Guardian` (os outros Guardiões usam esse multiplicador até a divisão, regra da §23).
9. **Telemetria (antes de fixar números):** duração real, p, uptime, esquiva, dano recebido e cura efetiva por categoria e
   por modificador.

## 10. Decisões que exigem aprovação
1. Regra de execução: trava de conjuração (E1) ou manter o servidor atual (E0)?
2. Corrigir a tolerância de cooldown por golpe (achado 3): é segurança, separada desta fase?
3. Fórmula S2 (expoente por jogador) com α 0,7 e w 0,65? As metas de duração valem para solo ou para um tamanho de grupo
   esperado?
4. Piso só no maior termo (extras pela capacidade real)?
5. Dano do boss por alvo (β 0,3) em vez de pela média do grupo?
6. Participação pelo primeiro fato efetivo (anti-AFK) e acesso por nível também para participar?
7. Curador e tanque solo mais lentos que a meta: aceitar?
8. Elegibilidade E3 (λ, θ_min, ν), normalização do suporte pelo poder médio e piso de magnitude de +10%?
9. Necessidade esperada como piso da mitigação, e como o servidor calcula a necessidade esperada?
10. F3-a com τ 1,5 ou 1? Rever o multiplicador de Mastery do Ascended (3,5 → ~4,6) ou esperar telemetria?
11. Modificadores: variante C (sem bônus de moedas) ou A? Preço por faixa? No máximo 1 Special? Teto de vida? Reembolso
    depois do `Active`?
12. Empilhamento aditivo entre modificadores e poções (e alinhar o `xpMultiplier` reservado)?
13. Ocupação da arena e bots (decisão futura 2 da Fase 3): limite por jogador na fila ou outra regra?
