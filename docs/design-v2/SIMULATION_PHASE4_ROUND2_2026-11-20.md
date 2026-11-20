# Fase 4, rodada 2: simulação das decisões do dono (2026-11-20)

Gerado por `tools/sim/phase4_round2.luau`. **Nenhum valor do jogo foi alterado.** Mesmo runtime e mesmas hipóteses de `SIMULATION_PHASE4_2026-11-20.md` (execução E1, α 0,70, w 0,65, piso só no maior termo), mais o bloco `Round2` de `phase4_params.luau`. Skills `SYN_*` e builds são sintéticas.

Poderes ofensivos usados: referência 1,00; Early preparado 1,37; Mid preparado 2,43; End preparado 5,93; End máximo 15,37.

## 1. D3: K sobre uma vida-base de referência fixa

`H = H_itens(boss real) × K_c × G`, com `K_c = R_c × DPS_ref × uptime_c × T_meio ÷ H_ref_c`, e `H_ref_c` é a vida da composição de referência da categoria, **fixa** na config. Os itens escolhidos pelo host continuam mudando a vida (e a duração) na proporção `H_itens ÷ H_ref_c`; `K_c` não é recalculado por boss.

Composições válidas de 1 a 3 itens: 92. Mais leve: GaleFeather (210 de vida). Mais leve com 3 itens: EmberCore + GaleFeather + GlowShard (260). Mais pesada: MagmaHeart + StoneFist + StormCrown (490). Mais rica em moedas: MagmaHeart + ShadowFang + StormCrown.

| Categoria | Composição de referência | H_ref | K | Duração da referência | Com a mais leve | Com a mais pesada | Moedas: ref / leve / pesada |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Standard | TideOrb + StoneFist + GlowShard | 380 | 5,5 | 64 s | 35 s | 82 s | 19 / 11 / 31 |
| Enhanced | ShadowFang + MagmaHeart + StoneFist | 450 | 16,4 | 147 s | 69 s | 160 s | 257 / 117 / 317 |
| Ascended | StormCrown + MagmaHeart + ShadowFang | 440 | 75,1 | 294 s | 140 s | 327 s | 960 / 352 / 952 |

Por hora, jogador de referência da categoria (eficiente), mudando só a composição escolhida pelo host (XP por vitória é fixo por categoria; moedas seguem a vida e a raridade dos itens):

| Categoria | Composição | Vida dos itens | Luta (s) | p | Vitórias/h | Moedas/h | XP/h | Rare/h (se for candidato) |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Standard | mais leve | 210 | 35 | 0,89 | 32,7 | 359 | 1634 | 9,94 |
| Standard | mais leve com 3 itens | 260 | 44 | 0,86 | 29,1 | 466 | 1457 | 8,86 |
| Standard | referência | 380 | 64 | 0,80 | 23,4 | 445 | 1172 | 7,13 |
| Standard | mais pesada | 490 | 82 | 0,76 | 20,0 | 621 | 1002 | 6,10 |
| Ascended | mais leve | 210 | 140 | 0,61 | 9,0 | 3150 | 3133 | 2,72 |
| Ascended | mais leve com 3 itens | 260 | 174 | 0,58 | 7,8 | 3756 | 2739 | 2,38 |
| Ascended | referência | 440 | 294 | 0,50 | 5,5 | 5285 | 1927 | 1,67 |
| Ascended | mais pesada | 490 | 327 | 0,48 | 5,1 | 4859 | 1786 | 1,55 |

## 2. D5: dano do boss por alvo (β = 0,3) × dano-base uniforme

Mesmo modelo de exposição da rodada 1: pressão 0,65 × dano dos itens × Kd, esquiva eficiente 50%; Kd calibrado para o jogador de referência solo ter exposição 0,70. Por alvo: × (clamp(defesa, ref/2, 2·ref) ÷ ref)^0,3, com a defesa do **snapshot**. Uniforme: fator 1 para todos. Em grupo, a pressão se divide entre os N alvos e é multiplicada por g(N). X = dano recebido na luta ÷ vida disponível (sem cura de aliados).

| Build | Categoria | Defesa ÷ ref. | Fator por alvo | X uniforme | X por alvo | Morre sem cura em (s): uniforme / por alvo |
| --- | --- | --- | --- | --- | --- | --- |
| EarlyReady | Standard | 1,00 | 1,000 | 0,70 | 0,70 | 92 / 92 |
| Tank | Standard | 9,97 | 1,231 | 0,10 | 0,12 | ∞ / ∞ |
| EndReady | Ascended | 1,00 | 1,000 | 0,70 | 0,70 | 2022 / 2022 |
| Glass | Ascended | 0,65 | 0,878 | 1,22 | 1,07 | 184 / 234 |
| Tank | Ascended | 3,20 | 1,231 | 0,34 | 0,41 | ∞ / ∞ |
| Healer | Ascended | 1,45 | 1,118 | 0,20 | 0,22 | ∞ / ∞ |
| Turtle | Ascended | 3,77 | 1,231 | 0,15 | 0,19 | ∞ / ∞ |
| EndMax | Ascended | 3,54 | 1,231 | 0,12 | 0,14 | ∞ / ∞ |

Grupos no Ascended (pressão dividida entre os alvos, sem cura):

| Grupo | Luta (s) | Jogador | X uniforme | X por alvo | Dano recebido do grupo: uniforme → por alvo | Cura do Healer cobre |
| --- | --- | --- | --- | --- | --- | --- |
| Tank + Healer + Glass + End | 238 | Tank | 0,09 | 0,11 | 512 → 539 (5,3%) | 1101% → 1046% |
| Tank + Healer + Glass + End | 238 | Healer | 0,06 | 0,06 | 512 → 539 (5,3%) | 1101% → 1046% |
| Tank + Healer + Glass + End | 238 | Glass | 0,36 | 0,31 | 512 → 539 (5,3%) | 1101% → 1046% |
| Tank + Healer + Glass + End | 238 | EndReady | 0,20 | 0,20 | 512 → 539 (5,3%) | 1101% → 1046% |
| 4 End preparados | 217 | EndReady | 0,19 | 0,19 | 470 → 470 (0,0%) | — |
| Tank + 3 Glass | 210 | Tank | 0,09 | 0,11 | 457 → 439 (-3,9%) | — |
| Tank + 3 Glass | 210 | Glass | 0,33 | 0,29 | 457 → 439 (-3,9%) | — |

Valor da defesa dentro da faixa: dobrar a vida efetiva dobra a sobrevivência no uniforme e a multiplica por 2^0,7 = 1,62 por alvo.

## 3. D6: entrada tardia (escala aplicada antes da primeira ação relevante)

O participante entra na escala no primeiro fato relevante; a escala é recalculada **antes** de o efeito resolver, com a fração de vida preservada. f = fração de vida que ainda restava nesse momento. Tempo total = tempo do host sozinho até f + resto com os dois.

| Cenário | f | Vida restante × | Tempo total (s) | ÷ entrada imediata | ÷ host sozinho | Parte do entrante | θ | Ŝ | E3 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Early (host) + End entra (Standard) | 100% | 2,89 | 34 | 1,00 | 0,54 | 81,3% | 5,0% | 1,05 | sim |
| Early (host) + End entra (Standard) | 75% | 2,89 | 42 | 1,21 | 0,66 | 61,0% | 5,0% | 0,79 | sim |
| Early (host) + End entra (Standard) | 50% | 2,89 | 49 | 1,42 | 0,77 | 40,6% | 5,0% | 0,52 | sim |
| Early (host) + End entra (Standard) | 25% | 2,89 | 56 | 1,63 | 0,89 | 20,3% | 5,0% | 0,26 | sim |
| Early (host) + End entra (Standard) | 10% | 2,89 | 61 | 1,76 | 0,95 | 8,1% | 5,0% | 0,10 | sim |
| Early (host) + End entra (Standard) | 3% | 2,89 | 63 | 1,82 | 0,99 | 2,4% | 5,0% | 0,03 | não |
| End (host) + iniciante entra (Standard) | 100% | 1,23 | 35 | 1,00 | 1,05 | 14,4% | 5,0% | 0,50 | sim |
| End (host) + iniciante entra (Standard) | 75% | 1,23 | 34 | 0,99 | 1,04 | 10,8% | 5,0% | 0,37 | sim |
| End (host) + iniciante entra (Standard) | 50% | 1,23 | 34 | 0,97 | 1,03 | 7,2% | 5,0% | 0,25 | sim |
| End (host) + iniciante entra (Standard) | 25% | 1,23 | 33 | 0,96 | 1,01 | 3,6% | 5,0% | 0,12 | não |
| End (host) + iniciante entra (Standard) | 10% | 1,23 | 33 | 0,95 | 1,01 | 1,4% | 5,0% | 0,05 | não |
| End (host) + iniciante entra (Standard) | 3% | 1,23 | 33 | 0,95 | 1,00 | 0,4% | 5,0% | 0,01 | não |
| End (host) + End máximo entra (Ascended) | 100% | 2,25 | 184 | 1,00 | 0,63 | 72,2% | 5,0% | 1,01 | sim |
| End (host) + End máximo entra (Ascended) | 75% | 2,25 | 212 | 1,15 | 0,72 | 54,1% | 5,0% | 0,76 | sim |
| End (host) + End máximo entra (Ascended) | 50% | 2,25 | 239 | 1,30 | 0,81 | 36,1% | 5,0% | 0,51 | sim |
| End (host) + End máximo entra (Ascended) | 25% | 2,25 | 267 | 1,44 | 0,91 | 18,0% | 5,0% | 0,25 | sim |
| End (host) + End máximo entra (Ascended) | 10% | 2,25 | 283 | 1,53 | 0,96 | 7,2% | 5,0% | 0,10 | sim |
| End (host) + End máximo entra (Ascended) | 3% | 2,25 | 291 | 1,58 | 0,99 | 2,2% | 5,0% | 0,03 | não |
| End (host) + iniciante entra (Ascended) | 100% | 1,19 | 299 | 1,00 | 1,02 | 14,4% | 5,0% | 0,27 | sim |
| End (host) + iniciante entra (Ascended) | 75% | 1,19 | 297 | 1,00 | 1,01 | 10,8% | 5,0% | 0,21 | sim |
| End (host) + iniciante entra (Ascended) | 50% | 1,19 | 296 | 0,99 | 1,01 | 7,2% | 5,0% | 0,14 | sim |
| End (host) + iniciante entra (Ascended) | 25% | 1,19 | 295 | 0,99 | 1,00 | 3,6% | 5,0% | 0,07 | não |
| End (host) + iniciante entra (Ascended) | 10% | 1,19 | 294 | 0,99 | 1,00 | 1,4% | 5,0% | 0,03 | não |
| End (host) + iniciante entra (Ascended) | 3% | 1,19 | 294 | 0,99 | 1,00 | 0,4% | 5,0% | 0,01 | não |

## 4. D6: recompensa acima do próprio acesso

Regra simulada (PROPOSTA R1): elegível (E3) numa categoria acima do acesso recebe, **por vitória**, a recompensa de referência da maior categoria que pode criar × (1 + 15%); o bônus é fixo, não cresce com o número de categorias ultrapassadas. Referência fixa por categoria (composição de referência), não a composição do host. MXP por fato, normalizada pela vida solo de referência da categoria acessível com o snapshot do jogador e com o multiplicador de Mastery dela. Drops: tabela da categoria acessível, chance normal × (1 + bônus), pity +1 por vitória elegível. R2 (comparação): a mesma recompensa × (duração ÷ T_meio da categoria acessível), limitada a [1, T_max da categoria do boss ÷ T_meio da acessível].

### 4.1 Matriz de categoria de recompensa

| Nível do jogador | Boss Standard | Boss Enhanced | Boss Ascended |
| --- | --- | --- | --- |
| 1 | Standard | Standard +15% | Standard +15% |
| 29 | Standard | Standard +15% | Standard +15% |
| 30 | Standard | Enhanced | Enhanced +15% |
| 59 | Standard | Enhanced | Enhanced +15% |
| 60 | Standard | Enhanced | Ascended |

### 4.2 Referências fixas e o que o host consegue inflar

| Categoria | Moedas de referência | XP de referência | Multiplicador de MXP | Moedas legítimas com a composição mais pesada / mais rica |
| --- | --- | --- | --- | --- |
| Standard | 19 | 50 | 1,0 | 31 / 32 |
| Enhanced | 257 | 150 | 2,0 | 317 / 320 |
| Ascended | 960 | 350 | 3,5 | 952 / 960 |

Boss Ascended com a composição mais rica: participante nível 60 recebe 960 moedas; nível 1–29 recebe 21,8 (Standard de referência +15%), com qualquer composição; nível 30–59 recebe 295,5.

### 4.3 Iniciante (nível < 30): bosses próprios × participar de Ascended com avançados

Perfil eficiente (modelo de luta da Fase 2: p, derrota e tempo fixo por tentativa; o participante espera o mesmo tempo fixo do host). Drop: um item Rare como candidato (chance 25%, pity 6). ÷ próprio = mesma métrica farmando Standard sozinho.

| Iniciante | Situação | Luta (s) | p | Vitórias/h | Parte | Ŝ | E3 | Desempenho mínimo p/ E3 | Moedas/h | XP/h | MXP/h | Rare/h | ÷ próprio: moedas / XP / MXP / drops | R2: moedas/h (÷ próprio) |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| referência (1,00) | Standard próprio, sozinho | 70 | 0,79 | 22,1 | 100% | — | sim | — | 421 | 1107 | 1095 | 6,74 | 1 / 1 / 1 / 1 | 421 |
| referência (1,00) | 1 End preparado + iniciante | 299 | 0,50 | 5,4 | 14,4% | 0,27 | sim | ×0,31 | 119 | 313 | 1269 | 1,80 | 0,28 / 0,28 / 1,16 / 0,27 | 558 (1,33) |
| referência (1,00) | 4 End preparados + iniciante | 221 | 0,54 | 6,7 | 4,0% | 0,20 | não | ×1,24 | 0 | 0 | 946 | 0,00 | 0,00 / 0,00 / 0,86 / 0,00 | 0 (0,00) |
| referência (1,00) | 2 End máximos + iniciante | 156 | 0,60 | 8,4 | 3,1% | 0,14 | não | ×1,62 | 0 | 0 | 788 | 0,00 | 0,00 / 0,00 / 0,72 / 0,00 | 0 (0,00) |
| referência (1,00) | 1 Mid preparado + iniciante (Enhanced) | 140 | 0,61 | 11,4 | 29,1% | 0,63 | sim | ×0,13 | 248 | 653 | 1205 | 3,75 | 0,59 / 0,59 / 1,10 / 0,56 | 548 (1,30) |
| Early preparado (1,37) | Standard próprio, sozinho | 64 | 0,80 | 23,4 | 100% | — | sim | — | 445 | 1172 | 1148 | 7,13 | 1 / 1 / 1 / 1 | 445 |
| Early preparado (1,37) | 1 End preparado + iniciante | 294 | 0,50 | 5,5 | 18,7% | 0,37 | sim | ×0,23 | 120 | 316 | 1384 | 1,82 | 0,27 / 0,27 / 1,21 / 0,26 | 556 (1,25) |
| Early preparado (1,37) | 4 End preparados + iniciante | 221 | 0,54 | 6,7 | 5,4% | 0,28 | sim | ×0,89 | 146 | 384 | 1194 | 2,21 | 0,33 / 0,33 / 1,04 / 0,31 | 507 (1,14) |
| Early preparado (1,37) | 2 End máximos + iniciante | 156 | 0,59 | 8,4 | 4,3% | 0,20 | não | ×1,19 | 0 | 0 | 867 | 0,00 | 0,00 / 0,00 / 0,76 / 0,00 | 0 (0,00) |
| Early preparado (1,37) | 1 Mid preparado + iniciante (Enhanced) | 135 | 0,61 | 11,7 | 36,0% | 0,77 | sim | ×0,09 | 255 | 671 | 1300 | 3,86 | 0,57 / 0,57 / 1,13 / 0,54 | 540 (1,21) |

### 4.4 Servidor ocupado: a arena é uma só (FIFO)

Um End preparado encadeia Ascended; o iniciante enfileira o próprio Standard a cada vez. A FIFO alterna: uma tentativa de Ascended, uma de Standard. Por hora, para o iniciante (referência 1,00, eficiente):

| Caso | Ciclo (s) | Moedas/h | XP/h | MXP/h | Rare/h | ÷ servidor vazio (moedas) |
| --- | --- | --- | --- | --- | --- | --- |
| Servidor vazio: só Standard próprio | 128 | 421 | 1107 | 1095 | 6,74 | 1,00 |
| Ocupado, sem participar (espera o Ascended) | 455 | 118 | 311 | 308 | 1,89 | 0,28 |
| Ocupado, participando do Ascended (R1) | 457 | 203 | 535 | 1220 | 3,18 | 0,48 |

### 4.5 Nível 30–59 (Mid preparado) no Ascended: referência Enhanced +15%

| Situação | Luta (s) | Parte | E3 | Moedas/h | XP/h | MXP/h | ÷ Enhanced próprio: moedas / XP / MXP |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Enhanced próprio, sozinho | 147 | 100% | sim | 2830 | 1652 | 1218 | 1 / 1 / 1 |
| 1 End + Mid (Ascended) | 281 | 29,1% | sim | 1678 | 980 | 1368 | 0,59 / 0,59 / 1,12 |
| 3 End + Mid (Ascended) | 228 | 12,0% | sim | 1934 | 1129 | 1228 | 0,68 / 0,68 / 1,01 |

### 4.6 Sensibilidade ao bônus (Early preparado com 4 End, moedas por hora ÷ próprio)

| Bônus | Moedas/h | ÷ próprio | Uma vitória Enhanced e uma Ascended pagam |
| --- | --- | --- | --- |
| 0% | 127 | 0,29 | 19,0 e 19,0 moedas (não acumula) |
| 10% | 140 | 0,31 | 20,9 e 20,9 moedas (não acumula) |
| 15% | 146 | 0,33 | 21,8 e 21,8 moedas (não acumula) |

### 4.7 Drops e pity: vitórias elegíveis por item (um candidato, pity da raridade)

| Raridade | Chance | Pity | Vitórias por item | Com +15% de chance | Diferença |
| --- | --- | --- | --- | --- | --- |
| Common | 60% | 2 | 1,40 | 1,31 | -6,4% |
| Uncommon | 50% | 3 | 1,75 | 1,61 | -8,2% |
| Rare | 25% | 6 | 3,29 | 3,02 | -8,1% |
| Epic | 10% | 10 | 6,51 | 6,13 | -5,8% |
| Legendary | 4% | 20 | 13,95 | 13,26 | -4,9% |
| Mythic | 1% | 40 | 33,10 | 32,21 | -2,7% |

## 5. D8/D9: crédito de suporte sem piso de +10% e ciclos de dano e cura

### 5.1 Normalizações do crédito de buff/debuff

Crédito real = dano extra que o efeito causou (atribuição do `StatFormulas.attributeDamage`, sem o próprio autor) ÷ dano total do encontro. N0 sem normalização; N1 × min(1, poder médio ÷ poder do beneficiado); N2 × min(1, 2 × poder do autor ÷ poder do beneficiado); N3 × min(1, uptime ÷ 0,3); N4 k-ésimo maior crédito × k^-0,5. **Recomendado** = N0 só de efeitos ativos (passivas = 0). Pontuação S = dano próprio + crédito; E3 com θ(N), Ŝ (vida do encontro ÷ boss solo do autor) e θ_min.

| Cenário | N | θ | Dano próprio | N0 | N1 | N2 | N3 | N4 | Recomendado | E3: N0 N1 N2 N3 N4 Rec |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Buffer real: +20% e debuff +15%, 40% de uptime | 4 | 5,00% | 17,9% | 10,1% | 9,4% | 10,1% | 10,1% | 7,7% | 10,1% | ✓ ✓ ✓ ✓ ✓ ✓ |
| Buff pequeno sustentado +5% (90%), autor sem dano | 4 | 5,00% | 0,0% | 4,3% | 3,4% | 1,3% | 4,3% | 3,3% | 4,3% | ✗ ✗ ✗ ✗ ✗ ✗ |
| Buff pequeno sustentado +8% (90%), autor sem dano | 4 | 5,00% | 0,0% | 6,7% | 5,3% | 2,1% | 6,7% | 5,1% | 6,7% | ✓ ✓ ✗ ✓ ✓ ✓ |
| Buff +5% sustentado (90%) e autor atacando 50% | 4 | 5,00% | 10,6% | 3,8% | 3,6% | 3,8% | 3,8% | 2,9% | 3,8% | ✓ ✓ ✓ ✓ ✓ ✓ |
| Buff simbólico +5%: um uso de 8 s em 300 s | 4 | 5,00% | 0,0% | 0,1% | 0,1% | 0,0% | 0,0% | 0,1% | 0,1% | ✗ ✗ ✗ ✗ ✗ ✗ |
| Iniciante sustentando +5% (90%) em 7 gigantes | 8 | 3,75% | 0,9% | 4,3% | 3,8% | 0,6% | 4,3% | 2,4% | 4,3% | ✓ ✓ ✗ ✓ ✓ ✓ |
| Aura passiva +5% em 7 gigantes (sem ação) | 8 | 3,75% | 0,0% | 4,8% | 4,2% | 0,6% | 4,8% | 2,7% | 0,0% | ✓ ✓ ✗ ✓ ✓ ✗ |
| Iniciante +20% (40%) num gigante, dupla | 2 | 5,00% | 5,7% | 7,0% | 3,7% | 0,9% | 7,0% | 7,0% | 7,0% | ✓ ✓ ✓ ✓ ✓ ✓ |
| AoE +5% (90%) em 19 aliados (20 misturados) | 20 | 1,50% | 1,3% | 4,3% | 3,2% | 3,9% | 4,3% | 2,1% | 4,3% | ✓ ✓ ✓ ✓ ✓ ✓ |
| AoE +2% (100%) em 19 aliados, autor sem dano | 20 | 1,50% | 0,0% | 2,0% | 1,5% | 1,8% | 2,0% | 1,0% | 2,0% | ✓ ✗ ✓ ✓ ✗ ✓ |
| Debuffer: boss recebe +15% (40%), grupo de 4 | 4 | 5,00% | 19,0% | 4,6% | 4,3% | 4,6% | 4,6% | 3,5% | 4,6% | ✓ ✓ ✓ ✓ ✓ ✓ |

### 5.2 Cura, escudo e ciclos: necessidade esperada por beneficiado

Unidade: necessidade esperada de cada aliado E_b = 1 (dano dos ataques do boss que o alcançaram × (1 − esquiva de referência 50%)). R_b = dano real recebido do boss, H_b = cura/absorção efetiva do autor nele (sem sobrecura, sem autocura). Antiga = ΣH ÷ max(ΣR, ΣE). Nova(η) = Σ[min(H_b, E_b) + η·max(0, H_b − E_b)] ÷ max(Σ[min(R_b, E_b) + η·max(0, R_b − E_b)], ΣE). Como um aliado só recebe no máximo E_b ÷ (1 − esquiva de referência) dos ataques que o alcançaram, o excesso por beneficiado é limitado.

| Cenário (3 aliados + curador puro, 1% de dano) | Antiga | Nova η=0,00 | Nova η=0,25 | Nova η=0,50 | S (η 0,25) | θ: E3 |
| --- | --- | --- | --- | --- | --- | --- |
| Legítimo, aliados esquivam bem (R 0,7), cura 0,5 em cada | 50,0% | 50,0% | 50,0% | 50,0% | 51,0% | 5,00%: sim |
| Legítimo, aliados na referência (R 1), cura 0,8 em cada | 80,0% | 80,0% | 80,0% | 80,0% | 81,0% | 5,00%: sim |
| Legítimo, um aliado desajeitado (R 2) curado 1,6 | 70,6% | 60,0% | 65,0% | 70,0% | 66,0% | 5,00%: sim |
| Ciclo: luta fácil (R 0,1), um aliado se expõe (R 2), curado 1,9 | 66,7% | 36,7% | 44,2% | 51,7% | 45,2% | 5,00%: sim |
| Ciclo extremo: o exposto entra em todos os ataques (E 2, R 4), curado 3,9 | 95,2% | 52,5% | 64,4% | 76,2% | 65,4% | 5,00%: sim |
| Luta fácil sem ciclo (R 0,1), cura 0,08 em cada | 8,0% | 8,0% | 8,0% | 8,0% | 9,0% | 5,00%: sim |
| Só sobrecura (cura efetiva 0,02 em cada) | 2,0% | 2,0% | 2,0% | 2,0% | 3,0% | 5,00%: não |
| Dupla: curador + 1 DPS na referência, cura 0,8 | 80,0% | 80,0% | 80,0% | 80,0% | 81,0% | 5,00%: sim |
| Tanque: escudos em aliados absorvem 0,15 de cada | 15,0% | 15,0% | 15,0% | 15,0% | 30,0% | 5,00%: sim |

### 5.3 Dano em escudos do boss e mecânicas

| Jogador | O que fez | d só com vida do boss | d com escudo e mecânicas |
| --- | --- | --- | --- |
| A | 60% da vida | 60,0% | 48,0% |
| B | 40% da vida + todo o escudo (15% da vida) | 40,0% | 44,0% |
| C | destruiu os 2 cristais (5% da vida cada) | 0,0% | 8,0% |

## 6. D10: a normalização da MXP não duplica a F3-a

Standard, perfil eficiente, τ 1,5. **Proposto:** MXP por fato normalizada pela vida solo **com** o clamp do S2 (a vida que o boss realmente teria contra o jogador sozinho) × F3-a. **Duplicado:** normalizada pela vida solo **sem** o teto (cresce com P acima de C) × F3-a, como o texto da rodada 1 sugeria.

| Poder | F3-a | Vida solo com teto ÷ sem teto | MXP/h sem F3-a | MXP/h proposto | MXP/h duplicado | Duplicado ÷ proposto |
| --- | --- | --- | --- | --- | --- | --- |
| 0,5 | 1,00 | 1,00 | 983 | 983 | 983 | 1,00 |
| 1,0 | 1,00 | 1,00 | 1095 | 1095 | 1095 | 1,00 |
| 1,5 | 1,00 | 1,00 | 1164 | 1164 | 1164 | 1,00 |
| 2,0 | 1,00 | 1,00 | 1215 | 1215 | 1215 | 1,00 |
| 3,0 | 1,00 | 1,00 | 1289 | 1289 | 1289 | 1,00 |
| 5,0 | 1,00 | 0,90 | 1450 | 1450 | 1324 | 0,91 |
| 8,0 | 0,86 | 0,65 | 1778 | 1559 | 1070 | 0,69 |
| 12,0 | 0,65 | 0,49 | 2031 | 1387 | 773 | 0,56 |
| 20,0 | 0,46 | 0,34 | 2214 | 1117 | 514 | 0,46 |
| 30,0 | 0,34 | 0,26 | 2319 | 932 | 396 | 0,42 |

## 7. D11: preços da variante C por faixa e variante H (bônus de moedas só para o host)

Bônus de progressão derivado como na rodada 1 (margens 8/12/18%). **C2:** sem bônus de moedas; preço/uso = κ × margem × (tentativa₁ ÷ tentativa₀) × moedas de uma vitória de referência da categoria, κ = 0,25 (comparação κ = 0,50), mínimo 2%. **H:** o bônus de progressão vale para todos os elegíveis; o bônus de moedas só para o host, com o preço da variante A. Grupo 4 = quatro revezando quem cria.

| Categoria | Moedas/vitória | Common: bônus, preço/uso (pacote de 5) | Advanced: bônus, preço (pacote de 3) | Special: bônus, preço (1) | Preços com κ 0,5 |
| --- | --- | --- | --- | --- | --- |
| Standard | 19 | +14%, 0,4 (2) | +25%, 0,6 (2) | +43%, 1,0 (1) | 0,8 / 1,2 / 1,9 |
| Enhanced | 257 | +15%, 5,3 (27) | +27%, 8,2 (25) | +47%, 13,0 (13) | 10,6 / 16,5 / 26,1 |
| Ascended | 960 | +15%, 19,8 (99) | +27%, 30,5 (92) | +49%, 48,0 (48) | 39,5 / 61,0 / 96,1 |

| Categoria | Modificadores | Perfil | Duração | Progressão (todos os elegíveis) | C2 criador | C2 grupo 4 | C2 participante | H criador | H grupo 4 | H participante | A grupo 4 (rodada 1) |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Standard | Common | casual | ×1,08 | ×1,09 | ×0,92 | ×0,94 | ×0,95 | ×0,88 | ×0,93 | ×0,95 | ×1,03 |
| Standard | Common | efficient | ×1,08 | ×1,08 | ×0,92 | ×0,94 | ×0,95 | ×0,90 | ×0,93 | ×0,95 | ×1,04 |
| Standard | Common | optimized | ×1,08 | ×1,07 | ×0,92 | ×0,93 | ×0,94 | ×0,91 | ×0,93 | ×0,94 | ×1,03 |
| Standard | Special | casual | ×1,33 | ×1,20 | ×0,77 | ×0,82 | ×0,84 | ×0,87 | ×0,85 | ×0,84 | ×1,12 |
| Standard | Special | efficient | ×1,33 | ×1,18 | ×0,77 | ×0,81 | ×0,82 | ×0,90 | ×0,84 | ×0,82 | ×1,11 |
| Standard | Special | optimized | ×1,33 | ×1,15 | ×0,75 | ×0,79 | ×0,80 | ×0,91 | ×0,83 | ×0,80 | ×1,09 |
| Enhanced | Advanced+Advanced | casual | ×1,37 | ×1,20 | ×0,67 | ×0,75 | ×0,78 | ×0,69 | ×0,76 | ×0,78 | ×1,08 |
| Enhanced | Advanced+Advanced | efficient | ×1,37 | ×1,20 | ×0,68 | ×0,75 | ×0,78 | ×0,78 | ×0,78 | ×0,78 | ×1,09 |
| Enhanced | Advanced+Advanced | optimized | ×1,37 | ×1,18 | ×0,69 | ×0,75 | ×0,76 | ×0,83 | ×0,78 | ×0,76 | ×1,09 |
| Enhanced | Special+Advanced | casual | ×1,56 | ×1,24 | ×0,57 | ×0,67 | ×0,71 | ×0,66 | ×0,70 | ×0,71 | ×1,09 |
| Enhanced | Special+Advanced | efficient | ×1,56 | ×1,23 | ×0,59 | ×0,68 | ×0,70 | ×0,77 | ×0,72 | ×0,70 | ×1,11 |
| Enhanced | Special+Advanced | optimized | ×1,56 | ×1,20 | ×0,59 | ×0,66 | ×0,69 | ×0,82 | ×0,72 | ×0,69 | ×1,10 |
| Ascended | Common+Common+Common | casual | ×1,27 | ×1,19 | ×0,67 | ×0,78 | ×0,82 | ×0,54 | ×0,75 | ×0,82 | ×1,03 |
| Ascended | Common+Common+Common | efficient | ×1,27 | ×1,20 | ×0,71 | ×0,79 | ×0,82 | ×0,69 | ×0,79 | ×0,82 | ×1,07 |
| Ascended | Common+Common+Common | optimized | ×1,27 | ×1,19 | ×0,72 | ×0,79 | ×0,81 | ×0,77 | ×0,80 | ×0,81 | ×1,08 |
| Ascended | Advanced+Advanced+Advanced | casual | ×1,60 | ×1,21 | ×0,45 | ×0,61 | ×0,66 | ×0,43 | ×0,60 | ×0,66 | ×1,01 |
| Ascended | Advanced+Advanced+Advanced | efficient | ×1,60 | ×1,23 | ×0,51 | ×0,63 | ×0,67 | ×0,63 | ×0,66 | ×0,67 | ×1,08 |
| Ascended | Advanced+Advanced+Advanced | optimized | ×1,60 | ×1,21 | ×0,54 | ×0,63 | ×0,67 | ×0,75 | ×0,69 | ×0,67 | ×1,10 |
| Ascended | Special+Advanced+Advanced | casual | ×1,83 | ×1,21 | ×0,35 | ×0,53 | ×0,59 | ×0,36 | ×0,54 | ×0,59 | ×1,00 |
| Ascended | Special+Advanced+Advanced | efficient | ×1,83 | ×1,23 | ×0,42 | ×0,56 | ×0,60 | ×0,60 | ×0,60 | ×0,60 | ×1,07 |
| Ascended | Special+Advanced+Advanced | optimized | ×1,83 | ×1,22 | ×0,45 | ×0,56 | ×0,60 | ×0,72 | ×0,63 | ×0,60 | ×1,09 |

- C2 (κ 0,25), dia do End otimizado (5 h, todas as lutas de Enhanced/Ascended modificadas, poções médias): combate 42455 → 27443 solo (-35,4%), 29978 em grupo de 4 (-29,4%). Líquido da Fase 3 (35915) → 20903 solo, 23438 em grupo.
- C2 (κ 0,50), dia do End otimizado (5 h, todas as lutas de Enhanced/Ascended modificadas, poções médias): combate 42455 → 24063 solo (-43,3%), 29133 em grupo de 4 (-31,4%). Líquido da Fase 3 (35915) → 17523 solo, 22593 em grupo.
- H, dia do End otimizado (5 h, todas as lutas de Enhanced/Ascended modificadas, poções médias): combate 42455 → 34141 solo (-19,6%), 31653 em grupo de 4 (-25,4%). Líquido da Fase 3 (35915) → 27600 solo, 25113 em grupo.
- Iniciante elegível num Ascended com Special+Advanced+Advanced: XP por vitória = XP de referência do Standard × (1 + 0,15 + 1,03) = 109 (sem modificadores: 57); a luta dura ×1,83. O bônus soma com o de acesso e com as poções (aditivo).

## 8. D13: moedas/h × 24 e a tabela de bots

A tabela da rodada 1 usou **perfis diferentes** nas duas colunas. Moedas/h = jogador eficiente (tempo fixo de 60 s por tentativa no Standard, velocidade e taxa de vitória de referência). Bot = perfil otimizado com piora de execução: tempo fixo ×0,6 (36 s: reinvoca na hora, sem pausa nem deslocamento perdido), luta ×0,96 do eficiente (otimizado 0,8 × 1,2) e p −0,05 em relação ao eficiente (otimizado +0,10, −0,15). Nada de fonte extra: a diferença é só o ritmo.

| Poder | Eficiente: moedas/h | × 24 | Eficiente: tentativas/h | Bot: moedas/h | Bot × 24 (tabela da rodada 1) | Bot: tentativas/h | Bot ÷ eficiente |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 0,5 | 370 | 8873 | 25,8 | 431 | 10338 | 32,2 | 1,17 |
| 1,0 | 421 | 10099 | 28,2 | 497 | 11938 | 35,6 | 1,18 |
| 1,5 | 453 | 10866 | 29,6 | 540 | 12959 | 37,7 | 1,19 |
| 2,0 | 476 | 11432 | 30,7 | 572 | 13724 | 39,2 | 1,20 |
| 3,0 | 511 | 12261 | 32,2 | 619 | 14860 | 41,5 | 1,21 |
| 5,0 | 588 | 14103 | 35,4 | 727 | 17456 | 46,5 | 1,24 |
| 8,0 | 747 | 17938 | 41,7 | 966 | 23186 | 56,9 | 1,29 |
| 12,0 | 869 | 20858 | 46,7 | 1218 | 29232 | 67,1 | 1,40 |
| 20,0 | 947 | 22736 | 50,9 | 1445 | 34690 | 77,6 | 1,53 |
| 30,0 | 992 | 23808 | 53,3 | 1547 | 37139 | 83,1 | 1,56 |

Com poder alto a luta fica curta e o tempo fixo domina a tentativa; por isso a vantagem do bot cresce com o poder.
