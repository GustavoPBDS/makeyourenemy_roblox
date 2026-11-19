# Simulação focada F2 / F3 (2026-11-19)

Continua `SIMULATION_PROGRESSION_2026-11-19.md`. **Nada foi aplicado ao jogo.** Os conjuntos de F2 e os fatores de F3
só existem na cópia do runtime dentro do harness. A curva de XP fica como está.

- Rodar: `.tools\lune\lune.exe run tools/sim/progression_focus`.
- Hipóteses: `tools/sim/progression_params.luau` (mesmas da simulação anterior). Todo número abaixo é hipótese, não
  medição.

## 1. As cinco alternativas (achados F2 e F3)

| | Alternativa | Prós | Contras | Impacto |
|---|---|---|---|---|
| (a) | Multiplicadores de MXP por categoria maiores (só `Config/Mastery.CategoryMult`) | Uma linha de config; não toca em combate, escala nem drops; corrige F2 diretamente | Não resolve F3 sozinho: o farm acima do teto continua acima do Enhanced (1,25–1,9×); valores dependem das hipóteses de duração | Mastery do Mid e do End fica mais rápida (seção 2) |
| (b) | MXP por luta proporcional à duração esperada da categoria | Corrige F2 pela causa (lutas longas); independe do multiplicador | Precisa de uma duração de referência por categoria, que hoje é inventada; recompensa lutas lentas se medir a duração real | Novo campo por categoria; muda `MasterySources` |
| (c) | Reduzir MXP/XP acima de um limite de força relativa | Ataca F3 pela causa; não mexe em quem está abaixo do teto | Depende de uma medida de força confiável (seção 3.3); se mal calibrado, pune o jogador forte legítimo | Fator novo em `MasterySources` e na XP de `RewardService` (dono de cada um) |
| (d) | Rever o teto `MaxHealthMult` do `EncounterScaling` | Remove a origem de F3: o boss continua escalando | Mexe na dificuldade real de todo mundo, nos drops (vida maior = luta maior) e no grupo; fora do escopo desta fase | Revisão própria do balanceamento da arena |
| (e) | Esperar dados reais (telemetria) | Nenhum risco de calibrar com hipóteses; o conteúdo Enhanced e superior ainda não existe | F2 e F3 ficam abertos até lá; o jogador de hoje só tem Standard, logo F3 já pode acontecer com quem ficar muito forte | Nenhum agora |

## 2. F2: multiplicadores de MXP por categoria

### 2.1 MXP/h com força relativa 1 (razão sobre Standard)

| Conjunto | Perfil | Standard | Enhanced | Ascended | Guardian | Enh÷Std | Asc÷Std | Gua÷Std |
|---|---|---|---|---|---|---|---|---|
| Atual (1 / 1,5 / 2,5 / 3) | casual | 734 | 682 | 699 | 503 | 0,93 | 0,95 | 0,69 |
| | efficient | 980 | 860 | 873 | 673 | 0,88 | 0,89 | 0,69 |
| | optimized | 1402 | 1150 | 1147 | 952 | 0,82 | 0,82 | 0,68 |
| Proposta A (1 / 2 / 3,5 / 5) | casual | 734 | 909 | 979 | 838 | 1,24 | 1,33 | 1,14 |
| | efficient | 980 | 1147 | 1222 | 1122 | 1,17 | 1,25 | 1,14 |
| | optimized | 1402 | 1533 | 1605 | 1586 | 1,09 | 1,14 | 1,13 |
| Proposta B (1 / 2,5 / 4 / 6) | casual | 734 | 1136 | 1119 | 1006 | 1,55 | 1,52 | 1,37 |
| | efficient | 980 | 1433 | 1396 | 1346 | 1,46 | 1,42 | 1,37 |
| | optimized | 1402 | 1917 | 1835 | 1903 | 1,37 | 1,31 | 1,36 |

### 2.2 Horas até Mastery 50 e 100 (perfil efficient; metas 45 h e 320 h)

| Conjunto | Early | Mid | End |
|---|---|---|---|
| Atual | 45,9 h / 326,5 h | 48,9 h / 347,8 h | 54,3 h / 386,0 h |
| Proposta A | 45,9 h / 326,5 h | 42,3 h / 300,9 h | 38,2 h / 271,4 h |
| Proposta B | 45,9 h / 326,5 h | 37,3 h / 265,2 h | 32,2 h / 229,0 h |

### 2.3 Farm de Standard acima do teto contra Enhanced com força 1 (efficient)

| Conjunto | Poder 20 | Poder 50 |
|---|---|---|
| Atual | 2,08× | 2,54× |
| Proposta A | 1,56× | 1,90× |
| Proposta B | 1,25× | 1,52× |

### Leitura de F2
- **Atual:** lutar acima da sua categoria rende **menos** MXP/h que Standard em todos os perfis. Isso contraria A4 ("evitar
  farm fraco").
- **A:** toda categoria superior passa a render mais que Standard (1,09–1,33×). O End fica cerca de 15% mais rápido que a
  meta para o efficient.
- **B:** o incentivo é forte (1,31–1,55×), mas o End fica cerca de 28% mais rápido que a meta (229 h contra 320 h). O
  Guardian empata com o Enhanced.
- **Nenhum dos três resolve F3 sozinho:** o farm acima do teto continua acima do Enhanced (1,25–2,5×).
- **Sugestão, para o dono decidir:** a Proposta A, junto com F3-a (seção 3), se as metas da Mastery forem mantidas. A B
  só se o dono aceitar encurtar o End ou reajustar a curva da Mastery.

## 3. F3: fator por dificuldade relativa (não usa só o nível)

Força relativa `s` = poder do jogador ÷ multiplicador de vida do boss (`EncounterScaling.compute`). O nível do personagem
não entra (`getPlayerPower` não usa nível). Foram avaliados dois candidatos, aplicados só a XP e MXP, nunca a drops:

- **F3-a, vida sem teto:** normaliza com a vida que o boss teria **sem** o `MaxHealthMult`. O fator é
  `compute(poder) ÷ (1 + 0,7·(poder−1)^0,85)`. Vale 1 até o teto (poder ≈ 11) e cai depois.
- **F3-b, velocidade observada:** `s_obs` = tempo de referência da categoria ÷ tempo real da vitória. O fator é
  `min(1, 2 ÷ s_obs)`.

### 3.1 Farm de Standard por poder solo (MXP/h ÷ Enhanced do mesmo perfil: sem fator / a / b)

| Perfil | Poder 1 | 5 | 11 | 20 | 50 |
|---|---|---|---|---|---|
| casual | 1,08 / 1,08 / 1,08 | 1,30 / = / = | 1,40 / = / = | 1,74 / 1,10 / 1,20 | 2,22 / 0,66 / 0,61 |
| efficient | 1,14 / = / = | 1,43 / = / = | 1,58 / = / = | 2,08 / 1,31 / 1,25 | 2,54 / 0,76 / 0,61 |
| optimized | 1,22 / = / = | 1,61 / = / = | 1,81 / 1,81 / **1,57** | 2,33 / 1,47 / 1,12 | 2,98 / 0,89 / 0,57 |

XP/h segue o mesmo padrão. Por exemplo, efficient com poder 50: 2457 sem fator, 732 com F3-a e 590 com F3-b. A tabela
completa sai do script.

### 3.2 Iniciante em conteúdo avançado
Com força relativa 0,5 ou 0,75 contra Enhanced, os dois fatores valem **1,00** em todos os perfis. Nenhum dos dois pune quem
luta acima do próprio poder. A MXP vem da contribuição normalizada real: o iniciante que causa dano legítimo recebe por ele.

### 3.3 Manipulação do valor de poder
- **O poder mede só atributos.** `getPlayerPower` usa Damage, CritChance e CritDamage, com `SurvivalWeight` = 0. Não
  inclui o DPS da skill equipada, regeneração nem velocidade.
  - Um jogador com loadout forte e atributos baixos teria poder baixo, fator 1 em F3-a, e mataria rápido.
  - É a principal brecha de F3-a, e cresce com cada skill nova.
  - F3-b não depende do poder declarado: mede o resultado.
- **Baixar atributos antes de invocar e subir na luta** não funciona hoje:
  - o loadout fica travado em combate;
  - o `soloHealth` é recalculado a cada fato com o poder do momento.

  Um buff que entre no meio da luta (marco de Mastery, por exemplo) só altera a normalização a partir dali.
- **Grupo (carregar um iniciante):**
  - em F3-a, cada jogador usa o próprio poder: o iniciante não é punido, e o forte também não, se o poder dele estiver
    abaixo do teto;
  - em F3-b, a luta rápida pune todos, inclusive o iniciante carregado. Isso exige aplicar o fator pela contribuição de
    cada um, o que é mais complexo;
  - o forte não ganha MXP pelo iniciante, porque a MXP é por contribuição própria.
- **Enrolar a luta para fugir de F3-b:** o máximo que se consegue é a taxa do limite, então não compensa. Mas F3-b pune
  quem joga bem: o optimized já perde 13% com poder 11, abaixo do teto.
- **Momento do cálculo:** F3-b só existe no fim da luta (duração real). Para a MXP, isso obrigaria a adiar o crédito por
  fato até o `EncounterEnded`, mudando a arquitetura do M-B. F3-a funciona por fato.

### Leitura de F3
- **F3-a:**
  - corrige exatamente a parte acima do teto;
  - é neutro para iniciantes, para quem joga bem e para grupos;
  - tem uma linha de fórmula, sem mudar drop nem escala;
  - depende de o poder medir bem a força. Precisa entrar o DPS do loadout quando houver modelo de dano (pendência já
    anotada no `EncounterScaling`, que é do Desktop).
- **F3-b:**
  - é robusto contra a medida de poder;
  - pune skill expression e grupos;
  - exige crédito adiado.
- **Sugestão, para o dono decidir:** F3-a quando houver conteúdo acima de Standard, e reavaliar com o DPS do loadout no
  poder. Nada foi implementado. A mudança tocaria `MasterySources`/`EncounterScaling.soloHealth` (normalização) e a XP do
  `RewardService`, com coordenação.

## 4. A queda de ~10% no custo por nível entre 50–60 e 60–70
- Custo por nível nas âncoras atuais:
  - 50–60: (106.000 − 56.000) ÷ 10 = **5.000**;
  - 60–70: (150.900 − 106.000) ÷ 10 = **4.490**.
- **Origem:** as metas de §22 dão 40 h para 50→60 e 25 h para 60→70, e no 60 o estágio passa de Mid para End, com XP/h
  maior. Em **horas** por nível a queda é maior ainda (4 h para 2,5 h, −37%). Ela já está nas próprias metas.
- **Dá para suavizar mantendo as metas?**
  - Custo sempre crescente, não: se cada nível de 60–70 custasse pelo menos o mesmo que cada nível de 50–60, o trecho
    60–70 somaria pelo menos 50.000, acima dos 44.900 exigidos pela meta de 70.
  - Distribuir a queda, sim, sem mudar nenhuma âncora. Por exemplo: 50–60 fixo em 5.000 e 60–70 descendo de cerca de 4.900
    a 4.080 (−1,9% por nível em vez de −10% de uma vez). As horas até 60 e 70 ficam iguais; só os níveis intermediários
    mudam um pouco. Isso pede que a `StepCurve` aceite uma rampa dentro de um trecho, o que hoje não existe.
  - Eliminar a queda pede mudar uma meta: subir as horas até 70 ou baixar as até 60. É decisão do dono.
- **Recomendação:** manter a curva agora (pedido do dono) e decidir junto com F2/F3. Se a MXP/XP do End subir (Proposta A
  e o farm contido), a eficiência do End muda e a queda precisa ser recalculada de qualquer forma.

## 5. Decisões pendentes do dono
1. F2: Atual, A ou B. A sugestão é A.
2. F3: F3-a, F3-b ou esperar dados. A sugestão é F3-a quando houver conteúdo acima de Standard, depois de o poder incluir
   o DPS do loadout.
3. A queda 50–70: manter, suavizar com rampa (mudança na `StepCurve`) ou mudar uma meta.
