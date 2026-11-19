# Simulação de progressão da Fase 2 (2026-11-19)

Gerado por `.tools\lune\lune.exe run tools/sim/progression`, que usa a curva, as fontes de MXP, os multiplicadores e a
escala do boss **do runtime**. As hipóteses estão em `tools/sim/progression_params.luau`: duração das lutas, taxa de
vitória, tempo fixo, mistura de conteúdo por estágio e perfis de jogador. `Simulation.spec` confere a correspondência.

**Tudo aqui é HIPÓTESE.** Não há Enhanced, Ascended nem Guardiões no jogo, e não há telemetria. Nenhum valor do jogo foi
alterado a partir destes resultados (decisão do dono).

## Achados (para decisão do dono; nada alterado)

### F1. Curva de XP
A curva foi calibrada pelo perfil "efficient" com a mistura planejada de cada estágio (A1). Esse perfil acerta as metas
de §22 por construção.
- O "casual" leva cerca de 1,4× mais e o "optimized" cerca de 0,67×.
- Com só Standard, o conteúdo de hoje, o jogador chega ao 60 em cerca de 106 h e ao 100 em cerca de 429 h, contra as
  metas de 86 h e 266 h. Isso é esperado e documentado.
- O custo por nível cai cerca de 10% do trecho 50–60 (5.000) para o 60–70 (4.490). É consequência das metas (40 h para
  50→60 e 25 h para 60→70) com a eficiência maior do End.

### F2. Mastery XP por categoria (A4)
Com estas hipóteses, a MXP por hora **cai** com a dificuldade, mesmo com 1,5× / 2,5× / 3×:

| Categoria | MXP/h (efficient) |
|---|---|
| Standard | ≈ 980 |
| Enhanced | ≈ 860 |
| Ascended | ≈ 873 |
| Guardian | ≈ 673 |

O motivo: cada luta vale cerca de um `soloHealth`, e lutas mais difíceis duram mais e perdem mais.

### F3. Inimigos fracos
Um jogador muito acima do teto de escala do boss (`MaxHealthMult` = 6, atingido perto de poder 11) mata Standard cada vez
mais rápido:
- MXP/h chega a cerca de 2,1× a do Enhanced com poder 20 e a cerca de 2,5× com poder 50;
- XP/h chega a cerca de 2.000–2.500, acima do Enhanced (1.500).

Abaixo do teto, a escala pelo poder segura bem (1,0–1,6×). Portanto, o farm de inimigos fracos **fica desproporcional**
para jogadores muito fortes.

### Opções para o dono (nenhuma aplicada)
- (a) multiplicadores de MXP por categoria maiores;
- (b) MXP por luta proporcional à duração esperada da categoria;
- (c) reduzir a MXP/XP quando a força relativa passa de um limite (por exemplo, `soloHealth` × `min(1, limite / s)`);
- (d) rever o teto de `EncounterScaling` (`MaxHealthMult`), em revisão própria;
- (e) esperar dados reais.

### F4. Mastery × metas
O perfil "efficient" em Early fica perto das metas (MXP/h ≈ 0,98 × `RefRate`). Casual, Mid e End ficam mais lentos;
o "optimized" fica mais rápido. As constantes K (50 por `soloHealth`, golpe final 5, esquiva 3) seguem provisórias.

## 1. Categoria × perfil (força relativa 1)

| Perfil | Categoria | Vitória | s/tentativa | XP/h | MXP/h (Fire) | MXP/h ÷ RefRate |
|---|---|---|---|---|---|---|
| casual | Standard | 70% | 180 | 698 | 734 | 0.73 |
| casual | Enhanced | 50% | 254 | 1065 | 682 | 0.68 |
| casual | Ascended | 40% | 381 | 1323 | 699 | 0.70 |
| casual | Guardian | 50% | 687 | 1310 | 503 | 0.50 |
| efficient | Standard | 80% | 144 | 1000 | 980 | 0.98 |
| efficient | Enhanced | 60% | 216 | 1500 | 860 | 0.86 |
| efficient | Ascended | 50% | 330 | 1909 | 873 | 0.87 |
| efficient | Guardian | 60% | 552 | 1957 | 673 | 0.67 |
| optimized | Standard | 90% | 107 | 1517 | 1402 | 1.40 |
| optimized | Enhanced | 70% | 173 | 2188 | 1150 | 1.15 |
| optimized | Ascended | 60% | 270 | 2800 | 1147 | 1.15 |
| optimized | Guardian | 70% | 418 | 3017 | 952 | 0.95 |

## 2. Horas até cada âncora de XP (conteúdo planejado, A1) × meta

| Perfil | 10 | 20 | 30 | 40 | 50 | 60 | 70 | 80 | 90 | 100 |
|---|---|---|---|---|---|---|---|---|---|---|
| meta §22 | 1 | 3 | 6 | 21 | 46 | 86 | 111 | 146 | 196 | 266 |
| casual | 1.4 | 4.3 | 8.6 | 29.9 | 65.3 | 122.0 | 158.1 | 208.7 | 280.9 | 382.1 |
| efficient | 1.0 | 3.0 | 6.0 | 21.0 | 46.0 | 86.0 | 111.0 | 146.0 | 196.0 | 266.0 |
| optimized | 0.7 | 2.0 | 4.0 | 14.1 | 31.0 | 57.9 | 74.8 | 98.5 | 132.2 | 179.5 |
| efficient, só Standard (hoje) | 1.0 | 3.0 | 6.0 | 24.8 | 56.0 | 106.0 | 150.9 | 213.8 | 303.5 | 429.3 |

## 3. Horas de uso frequente até cada nível de Mastery × meta

| Cenário | MXP/h | 5 | 10 | 20 | 30 | 40 | 50 | 60 | 70 | 80 | 90 | 100 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| meta §22 | 1000 | 0.5 | 2 | 5 | 12 | 25 | 45 | 75 | 110 | 160 | 230 | 320 |
| casual, mistura Early | 734 | 0.7 | 2.7 | 6.8 | 16.3 | 34.1 | 61.3 | 102.2 | 149.8 | 217.9 | 313.3 | 435.9 |
| casual, mistura Mid | 708 | 0.7 | 2.8 | 7.1 | 17.0 | 35.3 | 63.6 | 105.9 | 155.4 | 226.0 | 324.9 | 452.0 |
| casual, mistura End | 655 | 0.8 | 3.1 | 7.6 | 18.3 | 38.2 | 68.7 | 114.6 | 168.0 | 244.4 | 351.3 | 488.8 |
| efficient, mistura Early | 980 | 0.5 | 2.0 | 5.1 | 12.2 | 25.5 | 45.9 | 76.5 | 112.2 | 163.3 | 234.7 | 326.5 |
| efficient, mistura Mid | 920 | 0.5 | 2.2 | 5.4 | 13.0 | 27.2 | 48.9 | 81.5 | 119.6 | 173.9 | 250.0 | 347.8 |
| efficient, mistura End | 829 | 0.6 | 2.4 | 6.0 | 14.5 | 30.2 | 54.3 | 90.5 | 132.7 | 193.0 | 277.5 | 386.0 |
| optimized, mistura Early | 1402 | 0.4 | 1.4 | 3.6 | 8.6 | 17.8 | 32.1 | 53.5 | 78.4 | 114.1 | 164.0 | 228.2 |
| optimized, mistura Mid | 1276 | 0.4 | 1.6 | 3.9 | 9.4 | 19.6 | 35.3 | 58.8 | 86.2 | 125.4 | 180.2 | 250.8 |
| optimized, mistura End | 1109 | 0.5 | 1.8 | 4.5 | 10.8 | 22.5 | 40.6 | 67.6 | 99.2 | 144.3 | 207.5 | 288.6 |

## 4. Inimigos fracos: jogador forte contra Standard (perfil efficient)

Referência: Enhanced com força 1 = 1500 XP/h e 860 MXP/h.

| Poder solo | Mult. de vida do boss | Força relativa | Vitória | s/tentativa | XP/h | MXP/h | MXP/h ÷ Enhanced |
|---|---|---|---|---|---|---|---|
| 1 | 1.00 | 1.00 | 80% | 144 | 1000 | 980 | 1.14 |
| 2 | 1.70 | 1.18 | 82% | 134 | 1111 | 1072 | 1.25 |
| 5 | 3.27 | 1.53 | 86% | 119 | 1305 | 1231 | 1.43 |
| 11 | 5.96 | 1.85 | 89% | 110 | 1460 | 1356 | 1.58 |
| 20 | 6.00 | 3.33 | 98% | 88 | 2012 | 1787 | 2.08 |
| 50 | 6.00 | 8.33 | 98% | 72 | 2457 | 2183 | 2.54 |
