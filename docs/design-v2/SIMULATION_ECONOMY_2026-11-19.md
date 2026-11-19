# Simulação da economia da Fase 3 (2026-11-19, revisada após as decisões B1–B6)

Gerado por `.tools\lune\lune.exe run tools/sim/economy`.
- **Runtime lido:** fórmula atual de moedas, `BossBuilder` real, XP, curva e `EncounterScaling`.
- **Hipóteses:**
  - de combate: `progression_params.luau`;
  - de economia: `economy_params.luau`.
- `Simulation.spec` confere que os parâmetros não copiam valores do runtime.

**Nada aqui altera o jogo.** Durações são hipóteses até existir telemetria.

**Revisão:** o teto de ganho por poção foi **rejeitado** pelo dono (B4). A tabela das doze poções e o balanço de uso
frequente (seções 6 e 7) já não têm teto.

## Leitura

1. **Moedas por hora (B1 aprovada):** metade da fórmula atual × categoria (Standard 1, Enhanced 10, Ascended 30, Guardian
   avançado 45).

   | Estágio | Moedas/h |
   |---|---|
   | Early | 265–576 |
   | Mid | 1.080–2.239 |
   | End | 3.250–6.978 |

   O End otimizado chega a 8–12 mil só com bônus (Wealth Superior + Blessing: 11.862), o que o dono aceitou.
2. **Poções básicas usadas por jogadores avançados (aceito pelo dono):**
   - uma dose básica rende a um End eficiente cerca de 225 moedas líquidas (Wealth) ou o equivalente em tempo
     (Experience e Mastery);
   - Wealth Básica permanente leva o End otimizado de 6.978 a 7.676 moedas/h;
   - custo: 20 moedas por hora por tipo.
3. **Uso frequente (seção 7): as poções são quase neutras em moedas.** O gasto com os quatro tipos fica perto do ganho da
   Wealth.
   - Early e Mid eficientes perdem cerca de 6–7% do líquido em troca de XP, drop e MXP extras.
   - O casual quase não sente.
   - Mid otimizado e End ganham 0–7%.

   Nenhum perfil depende de poção para progredir, e nenhuma poção é inútil.
4. **Acúmulo no End:**
   - um End otimizado gera cerca de 36 mil moedas líquidas por dia jogado;
   - poções e reroll absorvem cerca de 20%;
   - os gastos futuros (modificadores, rituais, pistas e oferendas, das Fases 4, 7 e 9) são necessários para segurar a
     economia do End. Registrado para essas fases.
5. **Reroll** (preços aprovados):
   - Early e Mid gastam cerca de 2–3% da renda, e o limite é o cristal;
   - End gasta 15–28%.
6. **Ciclo:** quem joga pouco quase não fecha o ciclo. Resultado conhecido e aceito pelo dono, sem flexibilizar a regra.
7. **Conteúdo inferior e bots:**
   - Standard rende 14–33% do End para um jogador avançado;
   - o bot de 24 h rende o equivalente a 3–7 h de End, sem circular (não há trading);
   - o risco é a ocupação da arena (decisão futura 2).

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

End otimizado com Wealth Superior + Weekly Blessing Wealth (+70%, somados): 11862 moedas/h; com Wealth Básica permanente: 7676.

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

## 6. As doze poções (preços provisórios, sem teto de ganho)

Valor de uma dose = bônus × 30 min da renda do jogador (Wealth: moedas reais; os outros: tempo de farm poupado, em moedas equivalentes). Líquido = valor − preço. A última coluna é um End eficiente usando a poção (poções inferiores usadas por jogadores avançados).

| Poção | Categoria (estágio) | Bônus | Preço | Líquido casual | Líquido eficiente | Líquido otimizado | Líquido End eficiente |
|---|---|---|---|---|---|---|---|
| Experience | Básica (Early) | +10% | 10 | 3 | 9 | 19 | 225 |
| Experience | Avançada (Mid) | +25% | 110 | 25 | 81 | 170 | 478 |
| Experience | Superior (End) | +50% | 710 | 103 | 466 | 1034 | 466 |
| Fortune | Básica (Early) | +5% | 5 | 2 | 4 | 9 | 113 |
| Fortune | Avançada (Mid) | +15% | 70 | 11 | 44 | 98 | 283 |
| Fortune | Superior (End) | +25% | 350 | 56 | 238 | 522 | 238 |
| Wealth | Básica (Early) | +10% | 10 | 3 | 9 | 19 | 225 |
| Wealth | Avançada (Mid) | +25% | 110 | 25 | 81 | 170 | 478 |
| Wealth | Superior (End) | +50% | 710 | 103 | 466 | 1034 | 466 |
| Mastery | Básica (Early) | +10% | 10 | 3 | 9 | 19 | 225 |
| Mastery | Avançada (Mid) | +20% | 90 | 18 | 62 | 134 | 381 |
| Mastery | Superior (End) | +35% | 490 | 79 | 333 | 731 | 333 |

## 7. Uso frequente de poções: balanço diário de moedas por dia jogado

Política (hipótese): casual mantém Wealth e Experience básicas; eficiente e otimizado mantêm os 4 tipos, compram as 2 avançadas diárias de cada tipo (a partir do Mid) e as superiores do viajante nas janelas que pegam (no End) (casual 0,3, eficiente 1, otimizado 2 por dia; 3 de 4 tipos ofertados). Diárias: 4 missões + bônus médio; poções grátis das diárias (3 básicas por ciclo) descontadas. Reroll: cristais/semana × custo típico ÷ dias jogados.

| Estágio | Perfil | Combate sem bônus | + Wealth médio | Diárias | Gasto em poções | Gasto em reroll | Líquido | Líquido sem poções |
|---|---|---|---|---|---|---|---|---|
| Early | casual | 265 | 27 (10.0%) | 134 | 36 | 9 | 382 | 391 |
| Early | efficient | 950 | 95 (10.0%) | 134 | 171 | 24 | 985 | 1061 |
| Early | optimized | 2882 | 288 (10.0%) | 134 | 346 | 25 | 2934 | 2991 |
| Mid | casual | 1080 | 108 (10.0%) | 529 | 36 | 43 | 1638 | 1565 |
| Mid | efficient | 3812 | 610 (16.0%) | 529 | 861 | 119 | 3972 | 4222 |
| Mid | optimized | 11193 | 1455 (13.0%) | 529 | 1036 | 125 | 12016 | 11597 |
| End | casual | 3250 | 471 (14.5%) | 1643 | 355 | 1272 | 3737 | 3621 |
| End | efficient | 11763 | 2588 (22.0%) | 1643 | 2556 | 2702 | 10736 | 10704 |
| End | optimized | 34890 | 6629 (19.0%) | 1643 | 4391 | 2856 | 35915 | 33677 |
## 8. Jogador avançado farmando Standard (proposta; perfil eficiente)

Referência: End eficiente = 4705 moedas/h; Early eficiente = 380.

| Poder solo | Força relativa | Vitórias/h | Moedas/h (itens End) | ÷ End eficiente |
|---|---|---|---|---|
| 1 | 1.00 | 20.0 | 640 | 0.14 |
| 2 | 1.18 | 22.2 | 711 | 0.15 |
| 5 | 1.53 | 26.1 | 835 | 0.18 |
| 11 | 1.85 | 29.2 | 935 | 0.20 |
| 20 | 3.33 | 40.2 | 1288 | 0.27 |
| 50 | 8.33 | 49.1 | 1573 | 0.33 |

## 9. Farm automatizado (medido, nunca alvo de balanceamento)

| Poder do bot | Moedas/h | Moedas/dia (24 h) | Equivale a horas de End eficiente |
|---|---|---|---|
| 1 | 589 | 14128 | 3.0 |
| 5 | 793 | 19032 | 4.0 |
| 20 | 1309 | 31425 | 6.7 |
