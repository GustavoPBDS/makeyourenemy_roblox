# Simulação da economia da Fase 3 (2026-11-19)

Gerado por `.tools\lune\lune.exe run tools/sim/economy`.
- **Runtime lido:** fórmula atual de moedas, `BossBuilder` real, XP, curva e `EncounterScaling`.
- **Hipóteses:**
  - de combate: `progression_params.luau`;
  - de economia: `economy_params.luau`, onde os valores marcados PROPOSTA são o que o contrato sugere.
- `Simulation.spec` confere que os parâmetros não copiam valores do runtime.

**Nada aqui altera o jogo.** Os números de duração são hipóteses até existir telemetria.

## Leitura

1. **Hoje, as moedas não dependem da categoria.** A fórmula só olha a vida e a raridade dos itens do boss.
   - Early já passa da meta (531–1.153 moedas/h).
   - Mid e End ficariam abaixo (Enhanced e Ascended rendem o mesmo por vitória, mas demoram mais).
2. **Proposta:**
   - metade da fórmula atual × multiplicador por categoria: Standard 1, Enhanced 10, Ascended 30, Guardian 45;
   - resultado: Early 265–576, Mid 1.080–2.239, End 3.250–6.978 moedas/h;
   - o End otimizado só chega a 8–12 mil com Wealth Superior + Blessing (11.862);
   - a meta "otimizado" foi lida como "com bônus". Se o dono quiser essa meta sem consumíveis, os multiplicadores de
     Ascended e Guardian sobem cerca de 15–20%.
3. **Conteúdo inferior não compensa em moedas:** o jogador avançado farmando Standard rende 14–33% do End eficiente. A
   liberdade de farmar itens e skills antigos fica intacta, porque drops não mudam.
4. **Bot de Standard 24 h:** 14–31 mil moedas/dia, o equivalente a 3–7 h de End eficiente.
   - Sem trading, o ganho fica preso à conta do bot.
   - O dano real é ocupar a arena pública única e a fila. Não é inflação.
5. **Reroll:**
   - Early e Mid gastam cerca de 2–3% da renda: o limite é o cristal, não a moeda;
   - End gasta 15–28% com Legendary e Mythic.
   - Os preços propostos são sustentáveis.
6. **Ciclo diário:**
   - quem joga todo dia ganha um cristal a cada 7 dias;
   - 85% dos dias: um a cada 8,7 dias;
   - 70%: um a cada 16 dias;
   - 55%: um a cada 37 dias;
   - 2 dias por semana: praticamente nunca.

   É a consequência direta da regra de duas faltas. Registrado como achado; não é proposta de mudança.
7. **Consumíveis** (preço = 60% do bônus de um jogador eficiente do estágio da categoria):
   - o casual empata, ou quase;
   - o otimizado ganha mais.

   Sem teto, uma poção básica barata vira bônus permanente e quase grátis para o End, porque o estoque é ilimitado. A
   proposta é um teto de ganho por ativação (Experience, Wealth e Mastery).

## 1. Moedas por vitória (fórmula atual × proposta)

| Estágio (itens do boss) | Atual (qualquer categoria) | Standard | Enhanced | Ascended | Guardian |
|---|---|---|---|---|---|
| Early (TideOrb, StoneFist, GlowShard) | 38 | 19 | 190 | 570 | 855 |
| Mid (ShadowFang, MagmaHeart, StoneFist) | 51 | 25 | 255 | 765 | 1147 |
| End (StormCrown, MagmaHeart, ShadowFang) | 64 | 32 | 320 | 960 | 1440 |

## 2. Moedas por hora de combate (mistura de categorias do estágio, A1) × meta

| Estágio | Perfil | Hoje | Proposta | Meta |
|---|---|---|---|---|
| Early | casual | 531 | 265 | 200–500 |
| Early | efficient | 760 | 380 | 200–500 |
| Early | optimized | 1153 | 576 | 200–500 |
| Mid | casual | 537 | 1080 | 800–2000 |
| Mid | efficient | 765 | 1525 | 800–2000 |
| Mid | optimized | 1145 | 2239 | 800–2000 |
| End | casual | 291 | 3250 | 3000–6000 |
| End | efficient | 417 | 4705 | 3000–6000 |
| End | optimized | 613 | 6978 | 8000–12000 |

End otimizado com Wealth Superior + Weekly Blessing Wealth (+70%, somados): 11862 moedas/h.

## 3. Diárias (proposta: minutos de rendimento eficiente do estágio)

Cada missão = 4 min; bônus do dia (dias 1–6) = 6 min; dia 7 = 1 Reforge Crystal.

| Estágio | Moedas/missão | XP/missão | Bônus do dia (moedas) | Bônus do dia (XP) | Dia com 3 / com 4 missões (moedas) |
|---|---|---|---|---|---|
| Early | 25 | 65 | 40 | 100 | 115 / 140 |
| Mid | 100 | 85 | 150 | 130 | 450 / 550 |
| End | 310 | 120 | 470 | 180 | 1400 / 1710 |

## 4. Ciclo de 7 dias (regra aprovada; Monte Carlo de dias jogados)

| Chance de jogar por dia | Ciclos | Reinícios | Cristais / 30 dias | Dias por cristal |
|---|---|---|---|---|
| 100% | 521 | 0 | 4.28 | 7.0 |
| 85% | 421 | 41 | 3.46 | 8.7 |
| 70% | 229 | 218 | 1.88 | 15.9 |
| 55% | 99 | 375 | 0.81 | 36.9 |
| 29% | 2 | 466 | 0.02 | 1825.0 |

## 5. Cristais e moedas por semana; peso do reroll

Renda semanal = combate (horas × dias jogados) + diárias (4 missões) + contrato (End). Cristais = ciclo + contrato (End) + drops (hipótese aberta).

| Estágio | Perfil | Moedas/semana | Cristais/semana | Reroll típico | Custo atual / proposto | % da renda (proposto, todos os cristais) |
|---|---|---|---|---|---|---|
| Early | casual | 1539 | 0.19 | Common/Uncommon | 150 / 175 | 2.2% |
| Early | efficient | 6452 | 0.81 | Common/Uncommon | 150 / 175 | 2.2% |
| Early | optimized | 21114 | 1.00 | Common/Uncommon | 150 / 175 | 0.8% |
| Mid | casual | 6193 | 0.19 | Rare/Epic | 475 / 875 | 2.7% |
| Mid | efficient | 25829 | 0.81 | Rare/Epic | 475 / 875 | 2.7% |
| Mid | optimized | 82051 | 1.00 | Rare/Epic | 475 / 875 | 1.1% |
| End | casual | 20639 | 0.58 | Legendary/Mythic | 1250 / 10000 | 28.2% |
| End | efficient | 84564 | 2.13 | Legendary/Mythic | 1250 / 10000 | 25.2% |
| End | optimized | 261728 | 3.85 | Legendary/Mythic | 1250 / 10000 | 14.7% |

## 6. Consumíveis: preço proposto e retorno líquido (30 min)

Preço = 0.6 × bônus × 30 min de renda eficiente do estágio da categoria. Valor para o jogador = bônus × 30 min da renda dele (Wealth: moedas reais; os outros: tempo de farm poupado, em moedas equivalentes).

Teto por ativação (Experience, Wealth, Mastery) = 1.5 × bônus × 30 min da renda OTIMIZADA do estágio da categoria; a última coluna mostra o ganho de um End eficiente com o teto.

| Poção | Categoria (estágio) | Bônus | Preço | Líquido casual | Líquido eficiente | Líquido otimizado | Teto (moedas equiv.) | Líquido End eficiente |
|---|---|---|---|---|---|---|---|---|
| Experience | Básica (Early) | +10% | 10 | 3 | 9 | 19 | 45 | 35 |
| Experience | Avançada (Mid) | +25% | 110 | 25 | 81 | 170 | 420 | 310 |
| Experience | Superior (End) | +50% | 710 | 103 | 466 | 1034 | 2600 | 466 |
| Fortune | Básica (Early) | +5% | 5 | 2 | 4 | 9 | — (relativa, sem teto) | — |
| Fortune | Avançada (Mid) | +15% | 70 | 11 | 44 | 98 | — (relativa, sem teto) | — |
| Fortune | Superior (End) | +25% | 350 | 56 | 238 | 522 | — (relativa, sem teto) | — |
| Wealth | Básica (Early) | +10% | 10 | 3 | 9 | 19 | 45 | 35 |
| Wealth | Avançada (Mid) | +25% | 110 | 25 | 81 | 170 | 420 | 310 |
| Wealth | Superior (End) | +50% | 710 | 103 | 466 | 1034 | 2600 | 466 |
| Mastery | Básica (Early) | +10% | 10 | 3 | 9 | 19 | 45 | 35 |
| Mastery | Avançada (Mid) | +20% | 90 | 18 | 62 | 134 | 340 | 250 |
| Mastery | Superior (End) | +35% | 490 | 79 | 333 | 731 | 1850 | 333 |

## 7. Jogador avançado farmando Standard (proposta; perfil eficiente)

Referência: End eficiente = 4705 moedas/h; Early eficiente = 380.

| Poder solo | Força relativa | Vitórias/h | Moedas/h (itens End) | ÷ End eficiente |
|---|---|---|---|---|
| 1 | 1.00 | 20.0 | 640 | 0.14 |
| 2 | 1.18 | 22.2 | 711 | 0.15 |
| 5 | 1.53 | 26.1 | 835 | 0.18 |
| 11 | 1.85 | 29.2 | 935 | 0.20 |
| 20 | 3.33 | 40.2 | 1288 | 0.27 |
| 50 | 8.33 | 49.1 | 1573 | 0.33 |

## 8. Farm automatizado (medido, nunca alvo de balanceamento)

| Poder do bot | Moedas/h | Moedas/dia (24 h) | Equivale a horas de End eficiente |
|---|---|---|---|
| 1 | 589 | 14128 | 3.0 |
| 5 | 793 | 19032 | 4.0 |
| 20 | 1309 | 31425 | 6.7 |
