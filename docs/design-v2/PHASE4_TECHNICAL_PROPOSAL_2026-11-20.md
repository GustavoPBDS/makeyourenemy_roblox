# Fase 4: proposta técnica de poder, escala, contribuição, F3-a e modificadores (2026-11-20)

**Situação:** PROPOSTA para o dono decidir. **Nada foi implementado nem alterado no runtime, na economia ou no Studio.**
**Rodada 2 (2026-11-20):** decisões do dono aplicadas na **seção 11**, que prevalece onde divergir (situação de cada
decisão em 11.1, decisões novas N1–N9 em 11.9).
**Rodada 3 (2026-11-20):** N1–N9 respondidos; validações e decisões N10–N13 na **seção 12**, que prevalece sobre 0–11.
**Contrato técnico único:** `PHASE4_CONTRACT.md` (integrado com o Desktop), que prevalece sobre este documento.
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
dano bruto = D_itens × Kd_c × g(N)       igual para todos os alvos (REGRA, rodada 3; 12.2)
g(N) = min(1,8; 1 + 0,15·(N_eff − 1)^0,7),  N_eff = 1 + w(N − 1)
```
- ~~Fator por alvo `(clamp(D_i, Rd/2, 2·Rd) ÷ Rd)^β`, β = 0,3~~ **REJEITADO (N2):** nenhum componente defensivo,
  individual ou do grupo, aumenta o dano bruto. A defesa só reduz o dano efetivo de quem a tem.
- O tanque tem exposição 0,34 no Ascended solo: a defesa rende vantagem integral.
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
4. ~~Acesso por categoria para participar~~ **REJEITADO na rodada 2:** o nível só limita criar; qualquer nível participa,
   com recompensa da categoria acessível +15% (11.4).
5. **Snapshot do poder:** na primeira entrada. O `soloHealth` dos fatos e a MXP usam o snapshot, não o poder do momento.

## 4. Contribution Score

### 4.1 Medidas (todas do servidor; a infraestrutura existe em `CombatFacts`/`EncounterLedger`)
- **Dano (d):** fração do boss removida, medida golpe a golpe contra a vida máxima do momento, que é a `share` de hoje. O
  excesso de dano não conta (`TakeDamage` limita à vida restante, REAL).
- **Suporte (a'):**
  - crédito do `StatFormulas.attributeDamage`, com divisão por ln e sem o próprio atacante (REAL);
  - normalizado: crédito real × min(1, poder médio ÷ poder do beneficiado), com poderes do snapshot;
  - ~~opção: modificadores abaixo de +10% não geram crédito~~ (rejeitado na rodada 2; normalização revista em 11.5).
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
- **Novato no Ascended:** resolvido na rodada 2 pela recompensa da categoria acessível (11.4): 21,8 moedas por vitória
  em vez de 960.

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
**Atualizado na rodada 2 (11.5):** campos de acesso, suporte, mitigação por beneficiado, escudo e mecânicas; `AccessLevel`
sai.

## 5. F3-a
```
fator = min(1, (τ·C_c ÷ P)^α)        P = poder teórico do snapshot, sem o teto; τ = 1,5 (PROPOSTA)
```
- Vale só para XP (`RewardService.computeXp`) e MXP, por fato. **Correção da rodada 2 (11.6):** a MXP se normaliza pela
  vida solo **com** o teto do S2; sem teto, a penalidade seria aplicada duas vezes. Moedas, drops,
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
| Novato carregado no Ascended | 960 moedas por vitória | sim | rodada 2: recompensa da categoria acessível +15% (21,8 moedas) |

## 8. Valores recomendados (PROPOSTA)

| Parâmetro | Valor |
|---|---|
| Execução | trava de conjuração (E1); tolerância de cooldown como orçamento, não por golpe |
| Poder ofensivo | rotação de 60 s, referência Fireball + M1 + Dash, atributos base |
| Defensivo | `EHP_W`, tetos de sustento e escudo = 1× a vida |
| Mobilidade | reportada, peso 0 |
| α / w | 0,7 / 0,65 (β rejeitado: dano bruto uniforme, 12.2) |
| Piso | só no maior termo; teto em todos |
| `K` por categoria | tabela 3.1; `Kd` por categoria a calibrar com a IA nova (direção: 0,06–0,2 do dano atual por segundo) |
| Dano em grupo | forma atual (0,15 · (N_eff−1)^0,7, teto 1,8) por número de pessoas |
| Janela | 15 s; escala congelada; participação pelo primeiro fato efetivo; nível só para criar (rodada 2) |
| Elegibilidade | E3: λ 0,3, θ_min 0,5%, ν 0,25, μ 1; rodada 2: sem piso de +10%, crédito real com guardas, necessidade esperada por beneficiado (η 0,25) |
| F3-a | τ 1,5 (ou 1, se a paridade de MXP for prioridade) |
| Modificadores | variante C; margens 8/12/18%; `CoinMargin` −10%; preço por faixa; máximo 1 Special; vida total dos modificadores ≤ 1,25 |

## 9. Dependências técnicas
1. **Desktop (IA do boss, em andamento):**
   - dano por segundo e ritmo de ataque por categoria (`Kd`), fases e mecânicas dos modificadores;
   - ~~o `EncounterScaling` é do Desktop~~ o `EncounterScaling` é do CLI (contrato, 2.2); o Desktop o chama.
2. **Módulo de poder:**
   - perfil de dano por `kind` em `server/Skills`;
   - cache;
   - teste de cobertura;
   - definir o dono.
3. **`CombatFacts`:**
   - `Capabilities` de Heal, Absorb, Buff, Debuff e Interrupt ainda falsas;
   - fração do boss por fato (fonte única da `share`);
   - `soloHealth` pelo snapshot.
4. **`ArenaService`:** janela, escala congelada, participação efetiva (escala antes da primeira ação; não contabilizado
   não é alvo), fim do `LeaveGrace` e do peso de ociosidade. Sem acesso por nível para participar (rodada 2).
5. **`RewardService`:** elegibilidade E3, fator F3-a na XP, bônus de modificadores com empilhamento aditivo.
6. **`MasteryService`/`MasterySources`:** F3-a pelo snapshot, MXP normalizada pela vida solo com teto (rodada 2, 11.6);
   rever o multiplicador de categoria depois das durações reais.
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
5. ~~Dano do boss por alvo (β 0,3) em vez de pela média do grupo?~~ **REJEITADO (N2):** dano bruto uniforme.
6. Participação pelo primeiro fato efetivo (anti-AFK) e acesso por nível também para participar?
7. Curador e tanque solo mais lentos que a meta: aceitar?
8. Elegibilidade E3 (λ, θ_min, ν), normalização do suporte pelo poder médio e piso de magnitude de +10%?
9. Necessidade esperada como piso da mitigação, e como o servidor calcula a necessidade esperada?
10. F3-a com τ 1,5 ou 1? Rever o multiplicador de Mastery do Ascended (3,5 → ~4,6) ou esperar telemetria?
11. Modificadores: variante C (sem bônus de moedas) ou A? Preço por faixa? No máximo 1 Special? Teto de vida? Reembolso
    depois do `Active`?
12. Empilhamento aditivo entre modificadores e poções (e alinhar o `xpMultiplier` reservado)?
13. Ocupação da arena e bots (decisão futura 2 da Fase 3): limite por jogador na fila ou outra regra?

Respostas do dono e propostas revisadas: seção 11.

## 11. Rodada 2: decisões do dono e propostas revisadas (2026-11-20)

Números em `SIMULATION_PHASE4_ROUND2_2026-11-20.md`, gerado por `tools/sim/phase4_round2.luau`
(`.tools\lune\lune.exe run tools/sim/phase4_round2`), com o mesmo runtime e as mesmas hipóteses da rodada 1. **Esta seção
prevalece sobre as seções 0–10 onde divergir.** Nada foi implementado no runtime nem no Studio.

**Personalidade do boss (regra do dono):** só cabeça (70%) e torso (30%) definem a personalidade; as outras peças são
cosméticas. A personalidade não dá atributos, inteligência superior nem multiplicador de recompensa. Ela não entra no
poder, na escala, na contribuição, nas recompensas nem nos modificadores. O relatório pós-batalha não revela a parte
oculta.

### 11.1 Situação de cada decisão

| # | Situação | Aprovado | Ainda exige calibração ou decisão |
|---|---|---|---|
| D1 | **APROVADA com ajustes** | Execução E1: M1 e habilidades incompatíveis não se sobrepõem. M1 livre sempre que o jogador não está ocupado, mesmo com skill pronta. A prioridade da rotação simulada não obriga ninguém. Cancelamento por esquiva só quando a habilidade autorizar. | Duração de execução de cada skill (e se o M1 terá uma). Lista de compatibilidades. Recarga ao cancelar (11.2, N9). |
| D2 | **APROVADA, tarefa separada** | Tolerância de cooldown por orçamento acumulado. | Autorização para mexer em código de produção. Testes de latência, intervalos e rajadas (11.2). |
| D3 | **APROVADA, valores iniciais** | S2, α 0,7, w 0,65, metas de duração para solo. `K` sobre uma vida-base de referência fixa (11.3). | `K` e `Kd` provisórios até a IA nova. R, F e C dependem do módulo de poder. Novo achado das composições leves (11.3, N1). |
| D4 | **APROVADA** | Piso só no maior termo. | — |
| D5 | **DANO BRUTO UNIFORME** (rodada 3, N2) | A versão por alvo e o β 0,3 foram rejeitados. Nenhum componente defensivo aumenta o dano bruto do boss. | `Kd` com a IA nova. |
| D6 | **APROVADA com mudanças** | Participação efetiva na escala; escala aplicada antes de resolver a primeira ação relevante; fração de vida preservada; nível só para criar (Standard 1, Enhanced 30, Ascended 60); qualquer nível participa de qualquer categoria na janela de 15 s; E3 obrigatória. **Rejeitado:** nível para participar. | Regra de recompensa acima do acesso (11.4, N3 e N4). Não contabilizado não é alvo (11.4, N5). Tabela de drops por categoria (ainda não existe). |
| D7 | **APROVADA** | Builds de suporte mais lentas no solo. | Telemetria. |
| D8 | **ARQUITETURA APROVADA**, ajustes propostos | E3 (λ 0,3, θ_min 0,5%, ν 0,25, μ 1). Sem piso rígido de +10%. | Normalização do suporte (11.5, N6). Peso do excesso η (N7). Valores das mecânicas. Relatório. |
| D9 | **APROVADA, condicionada à D8** | Necessidade esperada como piso da mitigação. | Versão por beneficiado (11.5). Esquiva de referência por ataque (IA do Desktop). |
| D10 | **APROVADA**, τ 1,5 inicial | F3-a só em XP e MXP, pelo poder teórico do snapshot. | **Correção:** a MXP se normaliza pela vida solo **com** teto (11.6). Multiplicadores de Mastery só depois das durações reais. |
| D11 | **PREFERÊNCIA PELA C**, comparação feita | Slots 1/2/3. Cargas 5/3/1. Máximo de 1 Special. Preço por categoria. Consumo idempotente ao iniciar de fato. Reembolso só por falha comprovada do servidor; derrota, abandono e `EmptyTimeout` não reembolsam. Vida dos modificadores no máximo +25%. Progressão para todos os elegíveis, na categoria de recompensa acessível. | Preços C2 (κ). Escolha final entre C2 e H (11.7, N8). Telemetria de p e de duração por modificador. |
| D12 | **APROVADA** | Empilhamento aditivo com poções, sem teto geral. | — |
| D13 | **APROVADA** | FIFO atual, confirmada no código e no teste (11.8). | Telemetria. |

### 11.2 D1 e D2: regras de execução (PROPOSTA de especificação)

Cada skill declara a própria execução:
- `castTime`: até o marcador Release;
- recuperação opcional depois do Release;
- `compatible`: o que pode acontecer junto (padrão vazio);
- `dashCancel` (padrão falso).

Regras:
- **Ocupado:** enquanto a execução durar, nada incompatível começa. O servidor recusa o pedido como rejeição esperada (log
  de debug).
- **M1:** começa em qualquer momento livre, mesmo com uma skill pronta.
- **Cancelamento pelo Dash** (só com `dashCancel`):
  - antes do Release, o efeito não sai;
  - numa canalização, os golpes restantes não saem;
  - a recarga da skill é consumida (PROPOSTA, N9), para o cancelamento não virar um jeito de reiniciar a recarga;
  - o Dash gasta a própria recarga.

**Poder:**
- O estimador continua usando a política gulosa de E1 como teto teórico do snapshot.
- O M1 não tem tempo de execução hoje. Por isso, usar o M1 antes de uma skill pronta muda o DPS em menos de um passo de
  simulação (0,05 s), e nada precisa ser recalculado.
- Se o M1 ganhar tempo de execução, esse tempo entra no estimador como ocupado.

**D2 (tarefa de segurança separada):**
- Regra por orçamento: o pedido n vale se `t_n ≥ s_(n−1) + cooldown − tolerância`, com
  `s_n = max(t_n, s_(n−1) + cooldown)`.
- Testes no relógio virtual do harness:
  - latência constante e com jitter;
  - pedidos exatamente no cooldown e em cooldown − tolerância;
  - rajadas;
  - pedidos fora de ordem;
  - média de longo prazo nunca abaixo do cooldown.
- Precisa da sua autorização explícita, por mexer em código de produção (`CombatService.basicAttack` e
  `AbilityService.use`).

### 11.3 D3: K sobre vida fixa; D5: dano bruto uniforme

**D3, confirmado:**
```
K_c = R_c × DPS_ref × uptime_c × T_meio ÷ H_ref_c        H_ref_c fixo na config (composição de referência)
H   = H_itens(composição real do host) × K_c × G
```
- `K_c` nunca é recalculado por boss. Os itens de poder continuam mudando a vida na proporção `H_itens ÷ H_ref_c`.
- Composições de referência: Standard 380, Enhanced 450, Ascended 440. As metas de duração valem para elas.
- Faixa real (SIMULADO, jogador de referência):
  - Standard: de 35 s (1 item, 210 de vida) a 82 s (490);
  - Ascended: de 140 s a 327 s.

**Novo achado (decisão N1): composição leve rende mais XP e mais drops por hora.**
- XP e drops são por vitória e fixos por categoria, mas a duração acompanha a vida dos itens.
- As moedas já acompanham a vida, pelo `PerHealth`.

| Ascended, referência eficiente | Vida dos itens | Luta | Moedas/h | XP/h | Rare/h (se candidato) |
|---|---|---|---|---|---|
| 1 item (o mais leve) | 210 | 140 s | 3 150 | 3 133 | 2,72 |
| 3 itens mais leves | 260 | 174 s | 3 756 | 2 739 | 2,38 |
| Referência | 440 | 294 s | 5 285 | 1 927 | 1,67 |
| Mais pesada | 490 | 327 s | 4 859 | 1 786 | 1,55 |

Opções:
- **(a)** XP × `clamp(H_itens ÷ H_ref_c, 0,5, 1,25)`. O XP/h fica parecido entre composições: cerca de 1 500 na leve,
  1 927 na de referência e 1 990 na pesada.
- **(b)** Mínimo de itens por categoria (Enhanced ≥ 2, Ascended 3). Sozinho não resolve: 3 itens leves ainda dão +42% de
  XP/h.
- **(c)** Aceitar.

Drops:
- A regra "nunca penalizar chances de drop" impede reduzir a chance por rolagem.
- O controle possível é a regra de candidatos de cada item (`minItems`, elementos e, no futuro, categoria).
- Hoje só o ShadowFang cai com 1 item.

**Recomendação:** (a) para XP. Nos drops, manter a chance e usar a regra de candidatos nos itens valiosos.

**D5 (rodada 3):** o dono rejeitou o dano por alvo (N2). A comparação com o fator β 0,3 foi retirada das simulações; o
modelo uniforme está na seção 2 da simulação e em 12.2.

### 11.4 D6: participação efetiva e recompensa acima do acesso

**Participação efetiva (PROPOSTA de implementação):**
1. **Fato relevante:**
   - dano no boss, em escudo do boss ou em mecânica com valor;
   - cura ou escudo efetivo em outro participante ativo;
   - buff ou debuff aplicado por ação;
   - interrupção.

   Não contam: movimento, Dash, autocura, autoescudo, autobuff.
2. **Ordem no servidor**, no mesmo passo e antes de resolver o efeito:
   - tira o snapshot, se ainda não houver;
   - recalcula `G` com o participante;
   - chama `Boss:SetScale`, preservando a fração de vida;
   - só então aplica o efeito. O primeiro golpe já conta contra a vida nova, e a parte dele é medida contra ela.
3. **Sem tanque gratuito (PROPOSTA, N5):**
   - quem está na arena sem fato relevante **não é alvo**: a seleção de alvos e as áreas do boss o ignoram;
   - também não entra no N de g(N).
   - Alternativa rejeitada: "receber dano ativa". Ela reabre o grief do AFK forte, que entra, apanha uma vez, ativa, e a
     vida do boss sobe ×2,89 para sempre.
4. **Fração preservada:** a barra fica no mesmo percentual, mas a vida absoluta restante sobe na razão das escalas. Quando
   um End entra no Standard de um Early, ela sobe ×2,89.

**Entradas tardias (SIMULADO):**
- Entrar tarde nunca acelera a luta em relação a entrar logo: o tempo vai de ×1,0 a ×1,82 do tempo com entrada imediata.
- Ainda assim, um entrante mais forte sempre acelera em relação ao host sozinho. No Standard, um End que entra quando
  restam 50% deixa a luta do Early em 49 s, contra 63 s sozinho e 34 s com entrada imediata.
- Um entrante fraco atrasa o host forte em até 5% quando entra logo, e menos se entrar tarde.
- A parte do entrante cai com a vida que restava (f):
  - abaixo de 3–10% de vida restante, um End não é mais elegível;
  - um iniciante deixa de ser elegível abaixo de 25–50%, conforme a categoria.

  O "último golpe" não dá recompensa.
- Não há vantagem em esperar: quem espera reduz a própria parte e alonga a luta.

**Recompensa acima do acesso (PROPOSTA R1):**
```
acesso(nível)   = maior categoria com nível ≥ CreateLevel   (Standard 1, Enhanced 30, Ascended 60)
categoria_rec   = min(categoria do boss, acesso)
bônus_acesso    = 0,15 se categoria do boss > acesso, senão 0         (fixo: não cresce com as categorias puladas)

Moedas   = Ref_moedas(categoria_rec) × (1 + bônus_acesso + Σ fontes de moedas do GainModifiers)
XP       = Ref_XP(categoria_rec) × (1 + bônus_acesso + Σ poções + Σ modificadores) × F3-a(categoria do boss)
MXP/fato = base × quantidade ÷ H_solo_ref(categoria_rec, snapshot) × Mult_Mastery(categoria_rec)
           × (1 + bônus_acesso se elegível + Σ ...) × F3-a(categoria do boss)
Drops    = uma passagem por vitória elegível; candidatos = itens permitidos em categoria_rec (e pela composição);
           chance da raridade × (1 + bônus_acesso + Fortune), limitada a 1; pity +1 só para os candidatos
```
- **Referências fixas, que o host não infla:**
  - moedas: Standard 19, Enhanced 257, Ascended 960, pela composição de referência;
  - XP: 50 / 150 / 350;
  - multiplicador de MXP: 1 / 2 / 3,5;
  - `H_solo_ref` vem de `H_ref_c`.

  Ficam numa tabela da config. Exemplo: num Ascended com a composição mais rica, o nível 60 recebe 960 moedas, o nível
  1–29 recebe 21,8 com qualquer composição, e o nível 30–59 recebe 295,5.
- **Drops exclusivos:**
  - pede um campo de categoria em cada regra de drop do `RewardConfig.Drops` (hoje as três regras dependem só da
    composição, então nada é exclusivo ainda);
  - itens de categorias bloqueadas ficam fora da lista de candidatos e não acumulam pity. Ao chegar ao nível, o jogador
    não tem pity pré-carregado.
- **Raridade preservada:** o item permitido na categoria acessível rola com a mesma chance e o mesmo pity de lá, mais
  15%.
- **F3-a** usa a categoria do boss. Quem luta acima do próprio acesso normalmente fica com fator 1.

Iniciante com nível abaixo de 30, perfil eficiente (SIMULADO; "÷ próprio" = farmando o próprio Standard sozinho):

| Iniciante | Situação | Luta | E3 | Desempenho mínimo para a E3 | Moedas/h | XP/h | MXP/h | ÷ próprio: moedas / XP / MXP / drops |
|---|---|---|---|---|---|---|---|---|
| 1,00 | Standard próprio | 70 s | — | — | 421 | 1 107 | 1 095 | 1 / 1 / 1 / 1 |
| 1,00 | 1 End + iniciante | 299 s | sim (14,4%) | ×0,31 | 119 | 313 | 1 269 | 0,28 / 0,28 / 1,16 / 0,27 |
| 1,00 | 4 End + iniciante | 221 s | **não** (4,0%, Ŝ 0,20) | ×1,24 | 0 | 0 | 946 | 0 / 0 / 0,86 / 0 |
| 1,00 | 2 End máximos + iniciante | 156 s | **não** (3,1%) | ×1,62 | 0 | 0 | 788 | 0 / 0 / 0,72 / 0 |
| 1,00 | 1 Mid + iniciante (Enhanced) | 140 s | sim | ×0,13 | 248 | 653 | 1 205 | 0,59 / 0,59 / 1,10 / 0,56 |
| 1,37 | Standard próprio | 64 s | — | — | 445 | 1 172 | 1 148 | 1 / 1 / 1 / 1 |
| 1,37 | 4 End + iniciante | 221 s | sim (5,4%) | ×0,89 | 146 | 384 | 1 194 | 0,33 / 0,33 / 1,04 / 0,31 |

Servidor ocupado (a arena é uma só; a FIFO alterna o Ascended de um End e o Standard do iniciante):

| Caso | Moedas/h | XP/h | MXP/h | ÷ servidor vazio |
|---|---|---|---|---|
| Servidor vazio, só o Standard próprio | 421 | 1 107 | 1 095 | 1,00 |
| Ocupado, esperando o Ascended | 118 | 311 | 308 | 0,28 |
| Ocupado, participando do Ascended (R1) | 203 | 535 | 1 220 | 0,48 |

Nível 30–59 (Mid preparado) no Ascended, com referência Enhanced +15%: 0,59–0,68× do Enhanced próprio em moedas e XP,
1,0–1,1× em MXP.

O que os números mostram:
- **Por vitória:** Standard +15% (21,8 moedas, 57 XP) tanto num Enhanced quanto num Ascended. O bônus não acumula.
- **Por hora:**
  - em moedas, XP e drops, participar do Ascended rende 0,27–0,35× do farm próprio, porque as lutas duram 220–300 s
    contra 64–70 s;
  - em MXP rende 0,86–1,21×, porque ela é por fato e normalizada pelo boss do próprio tamanho;
  - variar o bônus entre 0, 10% e 15% muda pouco: 0,29 / 0,31 / 0,33× em moedas.
- **O carry deixa de ser exploração:** a vitória do iniciante num Ascended cai de 960 moedas (rodada 1) para 21,8.
- **Arena única:** quando um avançado ocupa a arena com Ascended, participar leva o iniciante de 0,28 para 0,48 do
  rendimento de um servidor vazio. A participação vale pela experiência, não como farm.
- **A E3 filtra de verdade:**
  - o iniciante 1,00 com quatro End precisa render 1,24× o desempenho de referência; com dois End máximos, 1,62×;
  - o Early preparado com quatro End passa (5,4%).
- **R2, recompensa proporcional à duração (comparação):**
  - rende 1,14–1,33× do farm próprio por hora;
  - participar viraria o melhor farm do iniciante, e a recompensa dependeria do tempo de luta, que pode ser esticado de
    propósito.

  Não recomendada.

**Recomendação:** R1, com bônus de 15% (N3). A MXP de quem não é elegível continua por fato, como hoje; o +15% só vale
para elegíveis (N4).

### 11.5 D8/D9: suporte, ciclos, escudos e mecânicas, relatório

**Normalização do crédito de buff/debuff (SIMULADO, crédito = dano extra causado ÷ dano do encontro):**

| Cenário | θ | Dano próprio | Crédito real (N0) | Beneficiado (N1) | Autor (N2) | Impacto (N3) | Quantidade (N4) | E3: N0 / N1 / N2 / N3 / N4 / recomendado |
|---|---|---|---|---|---|---|---|---|
| Buffer real (+20% e debuff +15%, 40%) | 5% | 17,9% | 10,1% | 9,4% | 10,1% | 10,1% | 7,7% | ✓ ✓ ✓ ✓ ✓ ✓ |
| +5% sustentado (90%) em 3, autor sem dano | 5% | 0 | 4,3% | 3,4% | 1,3% | 4,3% | 3,3% | ✗ ✗ ✗ ✗ ✗ ✗ |
| +8% sustentado (90%) em 3, autor sem dano | 5% | 0 | 6,7% | 5,3% | 2,1% | 6,7% | 5,1% | ✓ ✓ ✗ ✓ ✓ ✓ |
| +5% sustentado e autor atacando 50% | 5% | 10,6% | 3,8% | 3,6% | 3,8% | 3,8% | 2,9% | ✓ em todas |
| +5% simbólico (um uso de 8 s em 300 s) | 5% | 0 | 0,1% | 0,1% | 0 | 0 | 0,1% | ✗ em todas |
| Iniciante sustentando +5% em 7 gigantes | 3,75% | 0,9% | 4,3% | 3,8% | 0,6% | 4,3% | 2,4% | ✓ ✓ ✗ ✓ ✓ ✓ |
| Aura passiva +5% em 7 gigantes | 3,75% | 0 | 4,8% | 4,2% | 0,6% | 4,8% | 2,7% | ✓ ✓ ✗ ✓ ✓ **✗** |
| AoE +5% (90%) em 19 aliados | 1,5% | 1,3% | 4,3% | 3,2% | 3,9% | 4,3% | 2,1% | ✓ em todas |
| AoE +2% (100%) em 19, autor sem dano | 1,5% | 0 | 2,0% | 1,5% | 1,8% | 2,0% | 1,0% | ✓ ✗ ✓ ✓ ✗ ✓ |
| Debuffer (+15% no boss, 40%) | 5% | 19,0% | 4,6% | 4,3% | 4,6% | 4,6% | 3,5% | ✓ em todas |

Leitura de cada normalização:
- **Beneficiado (N1):** pune a jogada legítima de buffar o DPS mais forte.
- **Autor (N2):** nega o crédito ao suporte fraco que se esforça. O iniciante sustentando +5% em gigantes cai para 0,6%,
  o que contraria "preservar o suporte legítimo".
- **Impacto (N3):** igual ao N0, menos nos buffs simbólicos, que já são quase zero. Conta o uptime duas vezes.
- **Quantidade (N4):** corta pela metade o AoE legítimo em grupo grande.
- **Aura passiva:** nenhuma normalização a zera. Só a regra "efeito aplicado por ação" resolve.
- **Alavancar um gigante:** depois da recompensa por acesso (11.4), isso não rende mais que Standard +15% por vitória a um
  iniciante.

**Recomendação (N6): crédito real (N0) com guardas:**
1. Só efeitos aplicados por ação durante o encontro. Passivas e auras permanentes valem 0.
2. Só o dano que o beneficiado causa no boss, em escudo ou em mecânica durante o efeito. O beneficiado precisa estar
   ativo.
3. O próprio autor fica de fora. Entre várias fontes, divide-se por ln, como o `attributeDamage` já faz.
4. Sem piso de magnitude. θ(N), θ_min e Ŝ fazem o filtro:
   - +5% sustentado em 3 aliados dá 4,3%: elegível com qualquer dano próprio;
   - +8% sustentado dá 6,7%: elegível;
   - o simbólico dá 0,1%.
5. O N1 fica como chave de config desligada, para reativar se a telemetria mostrar farm de elegibilidade com gigantes.

**Cura e absorção por beneficiado (PROPOSTA, revisão da D9):**
```
E_b       = Σ ataques executados cuja área alcançou b:  dano_b × (1 − esquiva_ref do ataque)
crédito_b = min(H_b, E_b) + η · max(0, H_b − E_b)                         η = 0,25
m         = Σ_b crédito_b ÷ max( Σ_b [min(R_b, E_b) + η·max(0, R_b − E_b)],  Σ_b E_b )
```
- **H_b** = cura efetiva mais absorção de dano do boss em b. Sobrecura, escudo que expira sem absorver, autocura e
  autoescudo valem 0. Só dano do boss conta (nada próprio, ambiental ou amigo).
- **Vários curadores no mesmo b** dividem `crédito_b` pela parte de cada um. A soma nunca passa do dano real.
- **Interrupção:** o dano evitado é o E dos alvos que estavam na área do ataque interrompido.
- **Interceptação ou redirecionamento** (se existir): o dano que o tanque assume no lugar de b conta até `E_b`.

| Cenário (3 aliados + curador puro) | Antiga | Nova η=0 | Nova η=0,25 | Nova η=0,5 |
|---|---|---|---|---|
| Legítimo, aliados esquivam bem | 50,0% | 50,0% | 50,0% | 50,0% |
| Legítimo, aliados na referência | 80,0% | 80,0% | 80,0% | 80,0% |
| Legítimo, um aliado desajeitado (R = 2E) | 70,6% | 60,0% | 65,0% | 70,0% |
| **Ciclo:** luta fácil, um aliado se expõe | 66,7% | 36,7% | 44,2% | 51,7% |
| **Ciclo extremo:** o exposto entra em todos os ataques | 95,2% | 52,5% | 64,4% | 76,2% |
| Luta fácil sem ciclo | 8,0% | 8,0% | 8,0% | 8,0% |
| Só sobrecura | 2,0% | 2,0% | 2,0% | 2,0% |
| Tanque: escudos absorvem 0,15 de cada aliado | 15,0% | 15,0% | 15,0% | 15,0% |

Resultados:
- O curador legítimo não perde nada, porque cura até E.
- O aliado desajeitado custa −8% ao curador.
- Os ciclos perdem de 30% a 50% do crédito.
- **Resíduo aceito:** um aliado que recebe o dano de referência gera crédito legítimo. O servidor não distingue isso de
  um aliado mais fraco, e curar esse dano é jogo legítimo.
- η = 0 (N7) é a opção estrita.

**Tanques:** o crédito vem de escudo em aliados, interceptação, interrupção e dano próprio. O tanque escudando aliados
chega a 30% de pontuação no exemplo. Um tanque que só apanha, sem mecânica de proteção, não ganha crédito de suporte,
porque o dano recebido é individual. Se o jogo tiver provocação, o dano que ela tira dos aliados entra como mitigação, até
o E deles.

**Escudos do boss e mecânicas:**
```
d_i = (vida removida_i + escudo removido_i + Σ_m valor_m × parte_i,m) ÷ (H_max + Σ escudos gerados + Σ valores das mecânicas geradas)
```
- O valor de cada mecânica é fixo na config do boss e vale uma vez por instância gerada pelo servidor. Nenhuma ação de
  jogador gera instâncias.
- Exemplo (escudo de 15% e dois cristais de 5%):

  | Jogador | O que fez | d só com a vida | d com escudo e mecânicas |
  |---|---|---|---|
  | A | 60% da vida | 60% | 48% |
  | B | 40% da vida e o escudo inteiro | 40% | 44% |
  | C | destruiu os dois cristais | 0% | 8% |

**Relatório pós-batalha (atualiza 4.3):**
- Campos novos:
  - `access = { level, accessCategory, rewardCategory, overAccessBonus }`;
  - `support = { buff, debuff, applications, uptime, beneficiaries, passiveIgnored }`;
  - `mitigation.byBeneficiary = { { expected, real, credited } }` e `mitigation.excessWeight`;
  - `damage.shield` e `damage.mechanics`;
  - `score.parts = { damage, support, mitigation }`.
- O `ignoredBelowFloor` sai.
- `score.path` explica a elegibilidade:
  - `Share`: S ≥ θ(N);
  - `Effort`: Ŝ ≥ ν e S ≥ θ_min.
- `score.reason` explica a inelegibilidade:
  - `NoRelevantAction`;
  - `BelowThreshold`;
  - `BelowMinimum` (S < θ_min);
  - `Defeat`.
- O `AccessLevel` sai, porque a regra foi rejeitada.
- O cliente monta o texto a partir do código e dos números. Nada vem do cliente.

| Exemplo | S | θ | Ŝ | Resultado | Categoria de recompensa |
|---|---|---|---|---|---|
| End DPS num grupo de 4 | ~25% | 5% | — | `Share` | a do boss |
| Early preparado com 4 End (Ascended) | 5,4% | 5% | 0,28 | `Share` | Standard +15% |
| Iniciante 1,00 com 4 End (Ascended) | 4,0% | 5% | 0,20 | `BelowThreshold` (com o π da rodada 3, 12.4: `Effort`) | Standard +15% |
| Novato em 20 misturados (rodada 1) | 1,7% | 1,5% | — | `Share` | Standard +15% |
| Curador puro, aliados na referência | 81% | 5% | — | `Share` (mitigação) | a do boss |
| Presente sem fato relevante | 0 | — | — | `NoRelevantAction` | — |

### 11.6 D10: a normalização da MXP não pode duplicar a F3-a

- **Correção da rodada 1:**
  - a seção 5 dizia "normalizando pela vida solo **sem** teto";
  - acima de C, isso já reduz a MXP por `(C/P)^α`, e somado à F3-a a redução seria aplicada duas vezes.
- A simulação da rodada 1 não tinha o erro: ela usava a vida com teto, então os números de lá valem.

| Poder (Standard, eficiente) | F3-a | MXP/h sem F3-a | Proposto (com teto × F3-a) | Duplicado (sem teto × F3-a) |
|---|---|---|---|---|
| 5 | 1,00 | 1 450 | 1 450 | 1 324 |
| 8 | 0,86 | 1 778 | 1 559 | 1 070 |
| 12 | 0,65 | 2 031 | 1 387 | 773 |
| 20 | 0,46 | 2 214 | 1 117 | 514 |
| 30 | 0,34 | 2 319 | 932 | 396 |

**Regra:**
- `H_solo = H_itens × K_c × (clamp(P_snapshot, F_c, C_c) ÷ R_c)^α` é a vida que o boss teria contra o jogador sozinho,
  com teto.
- A F3-a é aplicada uma única vez.
- Para quem está acima do acesso, normaliza-se por `H_solo_ref` da categoria acessível (11.4).
- Os multiplicadores de Mastery são recalibrados depois das durações reais (dono).

### 11.7 D11: variante C com preços por faixa (C2) e variante H (moedas só para o host)

- **C2:** sem bônus de moedas.
  - preço/uso = κ × margem × (tentativa₁ ÷ tentativa₀) × moedas de uma vitória de referência da categoria;
  - κ = 0,25 (PROPOSTA);
  - mínimo de 2% da vitória.
- **H:** bônus de progressão para todos os elegíveis; bônus de moedas só para o host, com o preço da variante A.

| Categoria (vitória de referência) | Common: bônus, preço/uso (pacote de 5) | Advanced (pacote de 3) | Special (1) | Com κ 0,5 |
|---|---|---|---|---|
| Standard (19) | +14%, 0,4 (2) | +25%, 0,6 (2) | +43%, 1,0 (1) | 0,8 / 1,2 / 1,9 |
| Enhanced (257) | +15%, 5,3 (27) | +27%, 8,2 (25) | +47%, 13,0 (13) | 10,6 / 16,5 / 26,1 |
| Ascended (960) | +15%, 19,8 (99) | +27%, 30,5 (92) | +49%, 48,0 (48) | 39,5 / 61,0 / 96,1 |

- No Standard, os preços ficam abaixo de 1 moeda. Proposta: preços inteiros, com mínimos de 1 / 2 / 3 moedas por uso no
  Standard, e as outras categorias pela fórmula, arredondadas para cima.

Moedas por hora com modificador ÷ sem modificador (eficiente):

| Pacote | Duração | Progressão (elegíveis) | C2 criador | C2 grupo 4 | C2 participante | H criador | H grupo 4 | H participante | A grupo 4 |
|---|---|---|---|---|---|---|---|---|---|
| Standard: Special | ×1,33 | ×1,18 | ×0,77 | ×0,81 | ×0,82 | ×0,90 | ×0,84 | ×0,82 | ×1,11 |
| Enhanced: Special + Advanced | ×1,56 | ×1,23 | ×0,59 | ×0,68 | ×0,70 | ×0,77 | ×0,72 | ×0,70 | ×1,11 |
| Ascended: Advanced×3 | ×1,60 | ×1,23 | ×0,51 | ×0,63 | ×0,67 | ×0,63 | ×0,66 | ×0,67 | ×1,08 |
| Ascended: Special + Advanced×2 | ×1,83 | ×1,23 | ×0,42 | ×0,56 | ×0,60 | ×0,60 | ×0,60 | ×0,60 | ×1,07 |

Dia do End otimizado (5 h, todas as lutas de Enhanced e Ascended modificadas, poções médias). Líquido da Fase 3: 35 915
moedas.

| Variante | Solo | Grupo de 4 revezando |
|---|---|---|
| C2 κ 0,25 | 20 903 | 23 438 |
| C2 κ 0,5 | 17 523 | 22 593 |
| H | 27 600 | 25 113 |
| A (rodada 1) | 27 600 | 36 527 |

O que os números mostram:
- Nem C2 nem H dão lucro em revezamento: todas as linhas ficam em ×0,93 ou menos. A variante A dá: ×1,07–1,11.
- O H suaviza a perda do host (+0,1 a +0,3) e é um sumidouro menor. Mas volta a ter bônus de moedas e um cálculo por host
  no relatório.
- O C2 combina com a intenção "gastar moedas para obter progressão e drops", e agora os preços distinguem as faixas na
  proporção de cerca de 1 : 1,5 : 2,4.
- **Acima do acesso:** o iniciante elegível num Ascended com Special + Advanced + Advanced recebe por vitória 57 → 109 XP
  (Standard × (1 + 0,15 + 1,03)), numa luta ×1,83 mais longa. O bônus soma com o de acesso e com as poções.

**Recomendação (N8):** C2 com κ 0,25 e preços inteiros. O H fica como alternativa se a telemetria mostrar que o host
desiste de usar modificadores.

### 11.8 D12 e D13

**D12:** multiplicador = 1 + Σ poções + Σ modificadores + bônus de acesso, sem teto. O `xpMultiplier` reservado vira mais
uma origem, "Modifier", com escopo do encontro.

**D13, confirmação da FIFO (REAL):**
- No `ArenaService`, a reserva direta só acontece com a arena livre (`Idle`) **e** a fila vazia. Em qualquer outro caso o
  pedido entra no fim da fila.
- No fim do encontro, a arena passa por `Cleanup` e depois `Idle`, e a fila avança no mesmo passo. Ninguém pega a arena
  livre por fora da fila.
- O teste `tests/specs/Arena.spec.luau` "after a victory the body despawns, the arena frees up and the queue advances"
  cobre o caso (TESTADO, teste já existente): o host que pede vez depois da vitória fica atrás de quem pediu durante a
  luta.
- Observação: o host pode pedir vez durante a própria luta. Ele entra no fim da fila naquele momento, atrás de quem já
  esperava e à frente de quem pedir depois. É a FIFO por ordem de pedido. Assim, quem pede no início de cada luta encadeia
  bosses enquanto ninguém pedir antes dele.

**D13, moedas/h × 24 e a tabela de bots:**
- As duas colunas usavam **perfis diferentes**:
  - **Moedas/h:** jogador eficiente, com 60 s fixos por tentativa no Standard.
  - **Bot:** perfil otimizado com piora de execução:
    - tempo fixo ×0,6 (36 s: reinvoca na hora, sem pausa nem deslocamento perdido);
    - luta ×0,96 do eficiente;
    - p −0,05.
- Nenhuma fonte extra entra no bot: a diferença é só o ritmo.

| Poder | Eficiente × 24 | Bot × 24 | Bot ÷ eficiente |
|---|---|---|---|
| 1 | 10 099 | 11 938 | 1,18 |
| 12 | 20 858 | 29 232 | 1,40 |
| 30 | 23 808 | 37 139 | 1,56 |

Com poder alto a luta fica curta e o tempo fixo domina a tentativa. Por isso a vantagem do bot cresce com o poder.

### 11.9 Decisões novas ou abertas para o dono

1. **N1, composições leves:**
   - (a) XP × `clamp(H_itens ÷ H_ref_c, 0,5, 1,25)` (recomendado);
   - (b) mínimo de itens por categoria;
   - (c) aceitar.
2. **N2, D5:** ~~dano por alvo com β 0,3~~ **respondida na rodada 3: dano bruto uniforme** (12.2).
3. **N3, acima do acesso:** R1 por vitória com 15% (recomendado) ou R2 proporcional à duração.
4. **N4, MXP de quem não é elegível:** continua por fato (recomendado) ou passa a exigir a E3.
5. **N5, não contabilizado:** não é alvo do boss (recomendado) ou "receber dano ativa".
6. **N6, suporte:** N0 com guardas (recomendado) ou manter a normalização pelo poder médio (N1).
7. **N7, excesso de cura:** η = 0,25 (recomendado) ou 0 (estrito).
8. **N8, modificadores:** C2 com κ 0,25 e preços inteiros (recomendado) ou H.
9. **N9, cancelamento pelo Dash:** consome a recarga da skill (recomendado)?

Depois das respostas, o próximo passo é o plano de implementação em fases:
- a D2 vai como tarefa de segurança separada;
- `EncounterScaling` e `BossAI` precisam de coordenação com o Desktop: seleção de alvos, `Kd`, esquiva de referência por
  ataque e mecânicas.

## 12. Rodada 3: respostas a N1–N9 e validações (2026-11-20)

Números nas seções 2 e 9–15 de `SIMULATION_PHASE4_ROUND2_2026-11-20.md`. **Esta seção prevalece sobre as anteriores.** O
contrato técnico único é `PHASE4_CONTRACT.md` (integrado), que prevalece sobre este documento. Nada foi implementado no
runtime nem no Studio.

### 12.1 Situação

| # | Decisão do dono | Consequência |
|---|---|---|
| N1 | **APROVADA:** XP × `clamp(H_itens ÷ H_ref_c, 0,5, 1,25)`, limites provisórios | validada contra composições leves (12.3) |
| N2 | **REJEITADA** a versão por alvo: dano bruto uniforme (REGRA) | β e fator defensivo saem das fórmulas e das simulações (12.2) |
| N3 | **APROVADA:** R1, referência da categoria acessível +15%, não cumulativa; níveis 1/30/60 só para criar | — |
| N4 | **APROVADA:** MXP por ação efetiva, independente da elegibilidade | teto por encontro acima do acesso (12.5) |
| N5 | **APROVADA:** participação efetiva; escala antes da primeira ação relevante; inativo não atrai ataques, não bloqueia projéteis, não protege aliados, não gera benefício | contrato, seção 5.2 |
| N6 | **APROVADA:** crédito pelo impacto efetivo de buffs ativos, sem piso e sem normalização | abusos em grupos fortes (12.6) |
| N7 | **APROVADA:** η 0,25 provisório + orçamento por aliado e encontro | orçamento fixo (12.7) |
| N8 | **APROVADA:** C2, sem bônus de moedas, preços inteiros por categoria e dificuldade | tabela provisória (12.8) |
| N9 | **APROVADA:** cancelamento autorizado pelo Dash consome a recarga | — |

### 12.2 Dano bruto uniforme (REGRA)

```
dano bruto da execução = D_itens × Kd_c × g(N contabilizados) × multiplicador da habilidade   (igual para todos os alvos)
dano efetivo no alvo   = StatFormulas.incomingDamage(dano bruto, DR do alvo), menos barreiras do alvo
```
- O β = 0,3 e o fator por alvo saíram das fórmulas (3.2) e das simulações (`phase4.luau`, `phase4_round2.luau`).
- O poder defensivo continua calculado, só para análise de sobrevivência, balanceamento e simulação.
- Nenhum componente defensivo, individual ou do grupo (vida, DR, barreiras, autocura, escudos de aliados), entra em
  `damageMult`, em `Kd` ou no dano de execução. Se a sobrevivência um dia entrar no poder, só pode mexer na vida do boss.
- **Runtime de hoje (REAL):**
  - não há fator por alvo;
  - o `EncounterScaling` calcula `survival ^ SurvivalWeight` com `SurvivalWeight = 0` (`GameConfig.Arena.Scaling.Power`).
  - A etapa da escala por categoria separa o poder ofensivo (vida e dano) do defensivo (nunca no dano) e traz o teste do
    contrato.
- **Simulação (seção 2):**
  - a defesa rende vantagem integral: dobrar a vida efetiva dobra a sobrevivência;
  - no Ascended solo, o Tank tem exposição 0,34 e o Glass 1,22, ou seja, o Glass morre em média sem cura.

### 12.3 N1: validação contra composições leves

| Categoria | XP/h ÷ referência nas 92 composições: sem fator | Com fator |
|---|---|---|
| Standard | 0,86–1,39 | 0,77–1,09 |
| Enhanced | 0,94–1,63 | 0,79–1,03 |
| Ascended | 0,93–1,63 | 0,79–1,03 |

- **A composição leve deixa de ser a melhor:**
  - com o fator, a mais leve rende 0,77–0,82 do XP/h da referência, porque o tempo fixo por tentativa pesa mais em lutas
    curtas;
  - o limite inferior 0,5 só atua em 3 composições (1 item no Enhanced e no Ascended).
- **Drops por hora continuam maiores com composições leves** (Standard: 32,7 vitórias/h contra 23,4):
  - a chance por vitória não pode ser reduzida ("nunca penalizar chances de drop");
  - o controle continua sendo a regra de candidatos: `minItems`, elementos e, depois, categoria.
- **Proposta (N10):**
  - acima do acesso, a recompensa é a referência fixa da categoria acessível, que não segue a composição;
  - aplicar `min(1, fator)` ao XP e às moedas de quem está acima do acesso: só reduz, nunca infla a referência;
  - Early preparado + 4 End no Ascended com a composição mais leve: 611 → 306 XP/h (referência 384) e 232 → 116 moedas/h
    (referência 146).

### 12.4 E3: caminho por esforço para iniciantes em grupos muito fortes

**Achado:**
- o Ŝ atual mede a vida removida contra o boss solo do jogador **na categoria do boss**, com o piso F dela (3,02 no
  Ascended);
- para um iniciante de poder 1, isso infla a referência cerca de 2,2× e o exclui mesmo com esforço pleno.

| Iniciante 1,00 com | Luta | S com esforço pleno | Desempenho mínimo: atual | Ŝ acessível | π (proposta) |
|---|---|---|---|---|---|
| 1 End preparado | 299 s | 14,4% | ×0,31 | ×0,06 | ×0,31 |
| 4 End preparados | 221 s | 4,05% | ×1,24 | ×0,12 | ×0,49 |
| 2 End máximos | 156 s | 3,15% | ×1,62 | ×0,15 | ×0,49 |
| 4 End máximos | 137 s | 1,60% | ×2,01 | ×0,31 | ×0,50 |
| 19 End máximos | 122 s | 0,34% | ×2,23 | ×1,47 | ×0,50 |

- **Atual:** exclui quem se esforçou, porque precisaria render 1,24× a 2,23× o normal.
- **Ŝ acessível:**
  - leniente demais em grupos médios: 6% de esforço basta com 1 End, e esforço parcial de 0,4 passa com 4 End máximos;
  - no extremo, o θ_min de 0,5% volta a excluir o esforço pleno.

**Proposta π (N11):**
```
π = (vida removida + crédito de buff/debuff em vida do boss) ÷ tempo vivo na arena desde a admissão
    ÷ (DPS de referência × poder ofensivo do snapshot × uptime da categoria do boss)
elegível por esforço ⇔ π ≥ 0,5
                     ∧ vida removida + crédito ≥ 10% do boss solo acessível do próprio jogador
                     ∧ vivo na arena ≥ 50% do tempo desde a admissão
                     ∧ ativo ≥ 50% do tempo vivo
ativo: houve ação efetiva do jogador (golpe, skill, cura, buff/debuff aplicado) nos 5 s anteriores;
       a duração de um buff não conta
```
- **Esforço:** o mínimo fica em cerca de 0,5 do desempenho esperado em qualquer grupo, porque π compara o jogador com ele
  mesmo.
- **Carry passivo continua fora:**
  - não passam: 1 golpe, golpes ocasionais (0,1), metade do tempo parado (0,25), esforço parcial (0,4);
  - passam: esforço real (0,6) e pleno;
  - quem morre e volta passa; quem morre cedo e não volta não passa.
- **Suporte:**
  - o crédito de buff conta no π;
  - a guarda de atividade barra os "três apertos de botão": três usos de +10% em 137 s dão π 1,07, mas atividade 11%, então
    não é elegível;
  - um buff sustentado e reaplicado (atividade de cerca de 60%) passa.
- **Sem θ_min no caminho por esforço:** era ele que excluía o esforço pleno no grupo de 20.
- **Ledger novo (Desktop):** `admittedAt`, `aliveTime`, `activeTime` (contrato, 4.4).
- **PROVISÓRIOS:** 0,5 / 10% / 50% / 50% / 5 s.

### 12.5 N4: MXP acima do acesso

- MXP por fato, normalizada pela vida solo com teto da categoria acessível, com a F3-a aplicada uma única vez e
  independente da elegibilidade. O bônus de +15% só vale com E3.
- **Teto por encontro, só acima do acesso:** MXP ≤ 1,15 × MXP por segundo do próprio jogador no boss solo de referência da
  categoria acessível × duração da luta.
- **Efeito:**
  - só atua onde havia ganho acima de 1,15×: 1 End + iniciante de 1,16 para 1,12; Early de 1,21 para 1,14;
  - nada muda nos outros casos (0,67–1,13).

### 12.6 N6: grupos extremamente fortes

| Cenário | Crédito | E3 | Valor/h se elegível (÷ próprio farm) |
|---|---|---|---|
| Um uso de +5% (8 s) em 4 End máximos | 0,29% | não | — |
| Três usos de +10% em 4 End máximos | 1,72% | não (atividade 11%) | — |
| +5% sustentado, sem dano, 4 End máximos | 4,31% | sim (π 2,69) | 0,47 |
| +5% sustentado, sem dano, 19 End máximos | 4,31% | sim (parte ≥ θ 1,5%) | 0,51 |
| End máximo só buffando +5% em 3 End máximos | 4,31% | não | — |

- Alavancar gigantes não rende ao iniciante mais que metade do próprio farm, porque a recompensa é a da categoria acessível
  +15%.
- A normalização segue desligada (N6) e fica como chave de config para a telemetria.

### 12.7 N7: orçamento de crédito por aliado e encontro

```
B_b   = 2 × e × T_ref     (fixo, definido na escala do encontro)
e     = dano bruto do boss por segundo ÷ N contabilizados × (1 − esquiva de referência)
T_ref = vida do encontro ÷ DPS de referência do grupo (snapshot)
crédito_b (11.5, η 0,25) ≤ B_b; vários autores dividem B_b pela parte de cada um
```
- A cura real nunca é limitada. O orçamento limita só o crédito: E3, relatório e MXP de suporte.
- **Sem efeito:** lutas normais, lutas longas por mortes (1,5× T_ref) e o aliado desajeitado.
- **Prolongamento artificial:**
  - crédito de 8,10 para 6,00 em 3× T_ref e de 13,50 para 6,00 em 5×;
  - m cai de 90% para 66,7% e 40%;
  - ciclo + prolongamento 5×: de 6,62 para 2,50.
- A MXP de cura para de crescer depois de 2 × T_ref.

### 12.8 N8: preços inteiros C2 (PROVISÓRIO)

| Categoria | Common (pacote de 5) | Advanced (pacote de 3) | Special (1) |
|---|---|---|---|
| Standard | 1 (5) | 2 (6) | 3 |
| Enhanced | 6 (30) | 9 (27) | 14 |
| Ascended | 20 (100) | 31 (93) | 49 |

- **Bônus aos elegíveis:**
  - XP, MXP e drops: +14–15% / +25–27% / +43–49%, respeitando a categoria acessível;
  - nenhum bônus de moedas.
- **No Standard, os mínimos inteiros pesam:**
  - o Special custa 15,8% de uma vitória (pela fórmula seria 5%);
  - o criador fica com ×0,65 das moedas/h (×0,77 pela fórmula).
  - Nas outras categorias, o arredondamento muda menos de 0,01.
- **Cargas por categoria (N12):**
  - como o preço depende da categoria, uma carga comprada barata no Standard não pode servir no Ascended;
  - proposta: a carga é por (modificador, categoria), e `ModifierCharges.count`, `canConsume` e `consume` recebem a
    categoria (contrato, 7.1).

### 12.9 Reembolso: `BossLost` não é prova sozinho (esclarecimento do dono)

- **Lista fechada de reembolso:**
  - `ServerShutdown`: o servidor observou o `BindToClose` com o encontro ativo;
  - `InternalError`: erro capturado na fronteira do encontro, com log.
- **`BossLost` não reembolsa por si só** (modelo removido sem morte validada):
  - queda no vazio e remoção podem ser provocadas por jogadores (empurrão, física);
  - o servidor registra a causa para telemetria: `lossCause` = `FellOutOfWorld`, `RemovedExternally` ou `Unknown`;
  - uma causa só entra na lista de reembolso por decisão do dono, depois de provado que jogadores não a provocam.
- **Consumo pendente ambíguo:** fechado sem reembolso, de forma idempotente (já no contrato).

### 12.10 D7: MagmaHeart e MagmaEruption como Earth/Lava

- **Confirmado no contrato integrado:**
  - `element = "Earth"`, `derivedElement = "Lava"`;
  - mesmos ids, sem migração;
  - cor da Lava igual à cor atual de Fire (255, 96, 64).
- **Efeito sobre as 92 composições** (seção 15 da simulação):

| Regra | ShadowFang | MagmaHeart | Diária de Earth |
|---|---|---|---|
| Hoje | 51 | 49 | 29 |
| Earth/Lava com as regras atuais | 67 | 28 | 51 |
| MagmaHeart cai de Fire ou Earth | 67 | 64 | 51 |
| Drops leem a Lava como Fire (recomendado) | 51 | 49 | 51 |

- **Recomendação (N13):**
  - os drops leem a vertente Lava como Fire, o que não muda nada na economia de drops;
  - a diária de Earth passa a contar bosses com MagmaHeart: é coerente com a identidade nova e só fica um pouco mais fácil.

### 12.11 Decisões novas para o dono

1. **N10:** `min(1, fator N1)` na recompensa de quem está acima do acesso.
2. **N11:** caminho por esforço por π, com as guardas de 12.4.
3. **N12:** cargas de modificador por (modificador, categoria).
4. **N13:** D7: drops leem a Lava como Fire; a diária de Earth conta MagmaHeart.

**Coeficientes provisórios** (calibráveis dentro das regras, sem nova aprovação, desde que não mudem significativamente
progressão, economia ou combate):
- `K_c`, `Kd_c`, R, F, C, α 0,7, w 0,65;
- limites do N1 (0,5 e 1,25);
- θ(N), λ 0,3, θ_min 0,5%, μ 1;
- π 0,5, 10%, 50%, 50%, 5 s;
- η 0,25 e orçamento 2 × T_ref;
- esquiva de referência;
- valores de escudos e mecânicas;
- teto de MXP 1,15;
- τ 1,5;
- margens e κ dos modificadores;
- preços inteiros.
