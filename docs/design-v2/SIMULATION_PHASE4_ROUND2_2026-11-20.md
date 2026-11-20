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

## 2. D5/N2: dano bruto uniforme (REGRA)

O fator por alvo e o β foram **rejeitados** (REGRA I12, contrato seção 5.1). O mesmo golpe tem o mesmo dano bruto para todos os alvos nas mesmas condições; a defesa (vida, DR, barreiras, autocura) só reduz o dano **efetivo** de quem a tem; nenhum componente defensivo, individual ou do grupo, entra no dano do boss. O poder defensivo fica só para análise de sobrevivência e balanceamento. Modelo de exposição da rodada 1: pressão 0,65 × dano dos itens × Kd × g(N), esquiva eficiente 50%; Kd calibrado para o jogador de referência solo ter exposição 0,70. Em grupo, a pressão se divide entre os N alvos. X = dano recebido na luta ÷ vida disponível (sem cura de aliados).

| Build | Categoria | Defesa ÷ ref. (análise) | Dano bruto ÷ ref. | DR | X | Morre sem cura em (s) |
| --- | --- | --- | --- | --- | --- | --- |
| EarlyReady | Standard | 1,00 | 1,00 | 0% | 0,70 | 92 |
| Tank | Standard | 9,97 | 1,00 | 10% | 0,10 | ∞ |
| EndReady | Ascended | 1,00 | 1,00 | 4% | 0,70 | 2022 |
| Glass | Ascended | 0,65 | 1,00 | 2% | 1,22 | 184 |
| Tank | Ascended | 3,20 | 1,00 | 10% | 0,34 | ∞ |
| Healer | Ascended | 1,45 | 1,00 | 4% | 0,20 | ∞ |
| Turtle | Ascended | 3,77 | 1,00 | 10% | 0,15 | ∞ |
| EndMax | Ascended | 3,54 | 1,00 | 16% | 0,12 | ∞ |

Grupos no Ascended (pressão dividida entre os alvos, sem cura):

| Grupo | Luta (s) | Jogador | Dano bruto/s do golpe (igual para todos) | X | Dano recebido do grupo | Cura do Healer cobre |
| --- | --- | --- | --- | --- | --- | --- |
| Tank + Healer + Glass + End | 238 | Tank | 4,5 | 0,09 | 512 | 1101% |
| Tank + Healer + Glass + End | 238 | Healer | 4,5 | 0,06 | 512 | 1101% |
| Tank + Healer + Glass + End | 238 | Glass | 4,5 | 0,36 | 512 | 1101% |
| Tank + Healer + Glass + End | 238 | EndReady | 4,5 | 0,20 | 512 | 1101% |
| 4 End preparados | 217 | EndReady | 4,5 | 0,19 | 470 | — |
| Tank + 3 Glass | 210 | Tank | 4,5 | 0,09 | 457 | — |
| Tank + 3 Glass | 210 | Glass | 4,5 | 0,33 | 457 | — |

- Dobrar a vida efetiva dobra a sobrevivência (×2,00): o investimento em defesa rende vantagem integral, sem compensação no dano do boss.
- Verificação: o dano bruto depende só dos itens, de Kd e de g(N) (quantidade de participantes contabilizados). Trocar o Tank por um Glass no mesmo grupo não muda o dano bruto do golpe; muda só o dano efetivo de quem recebe.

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
---

# Rodada 3: validações pedidas na aprovação de N1–N9 (2026-11-20)

## 9. N1: XP × vida intrínseca dos itens (validação contra composições leves)

Fator = clamp(H_itens ÷ H_ref_c, 0,50, 1,25) sobre o XP por vitória (aprovado; limites provisórios). Perfil eficiente, jogador de referência da categoria. As moedas já seguem a vida pelo `PerHealth` e não recebem o fator. Vitórias/h também medem drops/h (chance e pity por vitória não mudam).

| Categoria | Composição | Vida dos itens | Fator | Luta (s) | Vitórias/h | XP/h sem fator | XP/h com fator | XP/h ÷ referência (com fator) |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Standard | mais leve | 210 | 0,55 | 35 | 32,7 | 1634 | 903 | 0,77 |
| Standard | mais leve com 3 itens | 260 | 0,68 | 44 | 29,1 | 1457 | 997 | 0,85 |
| Standard | referência | 380 | 1,00 | 64 | 23,4 | 1172 | 1172 | 1,00 |
| Standard | mais pesada | 490 | 1,25 | 82 | 20,0 | 1002 | 1253 | 1,07 |
| Enhanced | mais leve | 210 | 0,50 | 69 | 17,9 | 2692 | 1346 | 0,82 |
| Enhanced | mais leve com 3 itens | 260 | 0,58 | 85 | 15,7 | 2361 | 1364 | 0,83 |
| Enhanced | referência | 450 | 1,00 | 147 | 11,0 | 1652 | 1652 | 1,00 |
| Enhanced | mais pesada | 490 | 1,09 | 160 | 10,4 | 1558 | 1697 | 1,03 |
| Ascended | mais leve | 210 | 0,50 | 140 | 9,0 | 3133 | 1566 | 0,81 |
| Ascended | mais leve com 3 itens | 260 | 0,59 | 174 | 7,8 | 2739 | 1618 | 0,84 |
| Ascended | referência | 440 | 1,00 | 294 | 5,5 | 1927 | 1927 | 1,00 |
| Ascended | mais pesada | 490 | 1,11 | 327 | 5,1 | 1786 | 1989 | 1,03 |

Todas as 92 composições válidas (XP/h ÷ composição de referência, mesmo jogador):

| Categoria | Sem fator: mín – máx | Com fator: mín – máx | Composições abaixo do limite inferior |
| --- | --- | --- | --- |
| Standard | 0,86 – 1,39 | 0,77 – 1,09 | 0 |
| Enhanced | 0,94 – 1,63 | 0,79 – 1,03 | 2 |
| Ascended | 0,93 – 1,63 | 0,79 – 1,03 | 1 |

Acima do acesso a recompensa é a referência fixa da categoria acessível (R1), e uma composição leve encurta a luta. Proposta: aplicar também `min(1, fator)` ao XP e às moedas de quem está acima do acesso (só reduz; nunca infla a referência):

| Early preparado + 4 End (Ascended) | Luta (s) | Vitórias/h | XP/h sem fator | XP/h com min(1, fator) | Moedas/h sem fator | Moedas/h com min(1, fator) |
| --- | --- | --- | --- | --- | --- | --- |
| composição de referência | 221 | 6,7 | 384 | 384 | 146 | 146 |
| composição mais leve | 106 | 10,6 | 611 | 306 | 232 | 116 |

## 10. E3: caminho por esforço para iniciantes em grupos muito fortes

O caminho por parte (S ≥ θ(N)) não muda. Três métricas para o caminho por esforço:

- **Atual:** Ŝ = S × vida do encontro ÷ vida solo do próprio jogador **na categoria do boss** (com o piso F dela) ≥ 0,25 e S ≥ θ_min (0,5%).
- **Ŝ acessível:** a mesma conta, com a vida solo na **categoria acessível** (a mesma referência da MXP e da recompensa).
- **π (proposta):** desempenho = (vida removida ÷ tempo vivo na arena desde a admissão) ÷ (DPS de referência × poder ofensivo do snapshot × uptime da categoria do boss) ≥ 0,50; mais vida removida ≥ 10% do boss solo acessível do próprio jogador, tempo vivo na arena ≥ 50% do tempo desde a admissão e **atividade** ≥ 50% do tempo vivo (um segundo é ativo se houve ação efetiva do jogador nos 5 s anteriores: golpe, skill, cura, buff/debuff aplicado; a duração de um buff não conta). Sem θ_min. Na simulação a atividade é uma hipótese por comportamento.

Desempenho mínimo para ser elegível (1 = o dano esperado de um jogador desse poder; iniciante de poder 1,00 vivo o tempo todo):

| Situação | Luta (s) | θ(N) | S com desempenho 1 | Atual | Ŝ acessível | π |
| --- | --- | --- | --- | --- | --- | --- |
| 1 End preparado + iniciante | 299 | 5,00% | 14,43% | ×0,31 | ×0,06 | ×0,31 |
| 4 End preparados + iniciante | 221 | 5,00% | 4,05% | ×1,24 | ×0,12 | ×0,49 |
| 2 End máximos + iniciante | 156 | 5,00% | 3,15% | ×1,62 | ×0,15 | ×0,49 |
| 4 End máximos + iniciante | 137 | 5,00% | 1,60% | ×2,01 | ×0,31 | ×0,50 |
| 19 End máximos + iniciante (extremo) | 122 | 1,50% | 0,34% | ×2,23 | ×1,47 | ×0,50 |
| 1 Mid preparado + iniciante (Enhanced) | 140 | 5,00% | 29,15% | ×0,13 | ×0,11 | ×0,13 |

Carry passivo e casos de borda (4 End máximos + iniciante 1,00):

| Comportamento do iniciante | Atividade (hipótese) | S | Ŝ acessível | π | Atual | Ŝ acessível | π |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 1 golpe e parado (desempenho 0,02) | 4% | 0,03% | 0,03 | 0,02 | não | não | não |
| golpes ocasionais (0,1) | 20% | 0,16% | 0,16 | 0,10 | não | não | não |
| metade do tempo parado (0,25) | 50% | 0,40% | 0,39 | 0,25 | não | não | não |
| esforço parcial (0,4) | 80% | 0,65% | 0,62 | 0,40 | não | sim | não |
| esforço real (0,6) | 100% | 0,97% | 0,93 | 0,60 | não | sim | sim |
| esforço pleno (1,0) | 100% | 1,60% | 1,54 | 1,00 | não | sim | sim |
| morreu aos 30% e não voltou (pleno enquanto vivo) | 100% | 0,49% | 0,47 | 1,01 | não | não | não |
| morreu e voltou (vivo 70%, pleno enquanto vivo) | 100% | 1,13% | 1,09 | 1,00 | não | sim | sim |

## 11. N7: orçamento de crédito de mitigação por aliado e encontro

Crédito por aliado b (seção 5.2, η 0,25), limitado a um orçamento **fixo** B_b = 2,0 × e × T_ref, definido na escala do encontro: e = necessidade esperada por participante por segundo (dano bruto do boss ÷ N × (1 − esquiva de referência)) e T_ref = duração esperada do encontro (vida do encontro ÷ DPS de referência do grupo pelo snapshot). O orçamento não cresce com a duração real. A cura real nunca é limitada: só o crédito (E3, relatório e MXP de suporte). Unidade: necessidade esperada de um aliado em T_ref = 1; 3 aliados + curador puro.

| Cenário | T ÷ T_ref | Cura efetiva total | Crédito sem orçamento | Crédito com orçamento | m sem orçamento | m com orçamento | MXP de cura ÷ luta normal: sem / com |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Luta normal, curador legítimo | 1,0 | 2,70 | 2,70 | 2,70 | 90,0% | 90,0% | 1,00 / 1,00 |
| Luta normal, um aliado desajeitado (R 2) | 1,0 | 3,60 | 3,00 | 3,00 | 92,3% | 92,3% | 1,00 / 1,00 |
| Luta longa por mortes | 1,5 | 4,05 | 4,05 | 4,05 | 90,0% | 90,0% | 1,50 / 1,50 |
| No limite do orçamento | 2,0 | 5,40 | 5,40 | 5,40 | 90,0% | 90,0% | 2,00 / 2,00 |
| Prolongamento artificial | 3,0 | 8,10 | 8,10 | 6,00 | 90,0% | 66,7% | 3,00 / 2,22 |
| Prolongamento extremo | 5,0 | 13,50 | 13,50 | 6,00 | 90,0% | 40,0% | 5,00 / 2,22 |
| Ciclo, luta normal | 1,0 | 2,00 | 1,33 | 1,33 | 44,2% | 44,2% | 1,00 / 1,00 |
| Ciclo + prolongamento | 3,0 | 6,00 | 3,97 | 2,30 | 44,2% | 25,6% | 3,00 / 1,74 |
| Ciclo + prolongamento extremo | 5,0 | 10,00 | 6,62 | 2,50 | 44,2% | 16,7% | 5,00 / 1,89 |

## 12. N6: abuso de crédito de suporte em grupos extremamente fortes

Crédito recomendado (seção 5.1: só efeitos aplicados por ação, sem o próprio autor, sem piso e sem normalização). Caminho por parte (S ≥ θ) e caminho por esforço π da seção 10 contando a vida removida **mais** o crédito de buff/debuff (as duas em vida do boss). Duração da luta pelo S2, com o autor contado na escala. Valor por hora, se elegível: recompensa da categoria acessível (+15% acima do acesso), perfil eficiente, comparado com o próprio farm (Standard para nível < 30, Ascended para nível 60).

| Cenário | Luta (s) | Uptime do buff | Atividade (hipótese) | Crédito | S | θ | E3 por parte | π com crédito | E3 com π (dano + crédito) | Moedas/h do autor se elegível (÷ próprio) | XP/h (÷ próprio) |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Iniciante: um uso de +5% (8 s) em 4 End máximos, sem dano | 137 | 6% | 4% | 0,29% | 0,29% | 5,00% | não | 0,18 | não | 0 (0,00) | 0 (0,00) |
| Iniciante: três usos de +10% (8 s) em 4 End máximos, sem dano | 137 | 17% | 11% | 1,72% | 1,72% | 5,00% | não | 1,07 | não | 0 (0,00) | 0 (0,00) |
| Iniciante: +5% sustentado (90%, reaplicado a cada 8 s), sem dano, 4 End máximos | 137 | 90% | 60% | 4,31% | 4,31% | 5,00% | não | 2,69 | sim | 198 (0,47) | 522 (0,47) |
| Iniciante: +5% sustentado, sem dano, 19 End máximos | 122 | 90% | 60% | 4,31% | 4,31% | 1,50% | sim | 12,62 | sim | 213 (0,51) | 560 (0,51) |
| Iniciante: +2% sustentado, sem dano, 19 End máximos | 122 | 90% | 60% | 1,77% | 1,77% | 1,50% | sim | 5,18 | sim | 213 (0,51) | 560 (0,51) |
| Iniciante: +5% sustentado e atacando 30%, 4 End máximos | 137 | 90% | 100% | 4,29% | 4,75% | 5,00% | não | 2,97 | sim | 198 (0,47) | 522 (0,47) |
| End máximo só buffando +5% (90%) em 3 End máximos (nível 60) | 134 | 90% | 60% | 4,31% | 4,31% | 5,00% | não | 0,17 | não | 0 (0,00) | 0 (0,00) |

## 13. N4: MXP por ação efetiva acima do acesso (sem F3-a duplicada, sem ganho excessivo)

MXP por fato, normalizada pela vida solo **com teto** da categoria acessível (seção 6), F3-a aplicada uma vez, independente da elegibilidade (o bônus de +15% só com E3). Teto proposto por encontro, só acima do acesso: MXP do encontro ≤ (1 + 15%) × MXP por segundo de luta do próprio jogador contra o boss solo de referência da categoria acessível × duração da luta.

| Iniciante | Situação | E3 | MXP/h sem teto | ÷ próprio | MXP/h com teto | ÷ próprio |
| --- | --- | --- | --- | --- | --- | --- |
| referência (1,00) | 1 End preparado + iniciante | sim | 1269 | 1,16 | 1223 | 1,12 |
| referência (1,00) | 4 End preparados + iniciante | não | 946 | 0,86 | 946 | 0,86 |
| referência (1,00) | 2 End máximos + iniciante | não | 788 | 0,72 | 788 | 0,72 |
| referência (1,00) | 1 Mid preparado + iniciante (Enhanced) | sim | 1205 | 1,10 | 1205 | 1,10 |
| referência (1,00) | 4 End máximos + iniciante | não | 737 | 0,67 | 737 | 0,67 |
| Early preparado (1,37) | 1 End preparado + iniciante | sim | 1384 | 1,21 | 1303 | 1,14 |
| Early preparado (1,37) | 4 End preparados + iniciante | sim | 1194 | 1,04 | 1194 | 1,04 |
| Early preparado (1,37) | 2 End máximos + iniciante | não | 867 | 0,76 | 867 | 0,76 |
| Early preparado (1,37) | 1 Mid preparado + iniciante (Enhanced) | sim | 1300 | 1,13 | 1300 | 1,13 |
| Early preparado (1,37) | 4 End máximos + iniciante | não | 810 | 0,71 | 810 | 0,71 |

## 14. N8: C2 com preços inteiros por categoria e dificuldade

Preço inteiro por uso = max(mínimo da categoria, arredondamento para cima do preço C2, κ 0,25). Mínimos do Standard: 1 / 2 / 3. Pacotes: Common 5 usos, Advanced 3, Special 1. Os modificadores não dão moedas (C2 aprovada).

| Categoria | Dificuldade | Bônus de XP/MXP/drops (elegíveis) | Preço pela fórmula | Preço inteiro por uso | Pacote | Preço ÷ moedas de uma vitória de referência |
| --- | --- | --- | --- | --- | --- | --- |
| Standard | Common | +14% | 0,4 | 1 | 5 × 1 = 5 | 5,3% |
| Standard | Advanced | +25% | 0,6 | 2 | 3 × 2 = 6 | 10,5% |
| Standard | Special | +43% | 1,0 | 3 | 1 × 3 = 3 | 15,8% |
| Enhanced | Common | +15% | 5,3 | 6 | 5 × 6 = 30 | 2,3% |
| Enhanced | Advanced | +27% | 8,2 | 9 | 3 × 9 = 27 | 3,5% |
| Enhanced | Special | +47% | 13,0 | 14 | 1 × 14 = 14 | 5,4% |
| Ascended | Common | +15% | 19,8 | 20 | 5 × 20 = 100 | 2,1% |
| Ascended | Advanced | +27% | 30,5 | 31 | 3 × 31 = 93 | 3,2% |
| Ascended | Special | +49% | 48,0 | 49 | 1 × 49 = 49 | 5,1% |

| Categoria | Modificadores | Duração | Progressão | Criador: fórmula → inteiro | Grupo 4: fórmula → inteiro |
| --- | --- | --- | --- | --- | --- |
| Standard | Common | ×1,08 | ×1,08 | ×0,92 → ×0,88 | ×0,94 → ×0,93 |
| Standard | Special | ×1,33 | ×1,18 | ×0,77 → ×0,65 | ×0,81 → ×0,78 |
| Enhanced | Advanced+Advanced | ×1,37 | ×1,20 | ×0,68 → ×0,68 | ×0,75 → ×0,75 |
| Enhanced | Special+Advanced | ×1,56 | ×1,23 | ×0,59 → ×0,58 | ×0,68 → ×0,67 |
| Ascended | Common+Common+Common | ×1,27 | ×1,20 | ×0,71 → ×0,70 | ×0,79 → ×0,79 |
| Ascended | Advanced+Advanced+Advanced | ×1,60 | ×1,23 | ×0,51 → ×0,51 | ×0,63 → ×0,63 |
| Ascended | Special+Advanced+Advanced | ×1,83 | ×1,23 | ×0,42 → ×0,42 | ×0,56 → ×0,56 |

## 15. D7: MagmaHeart e MagmaEruption como Earth/Lava (drops e diária de Earth)

Contagem sobre as 92 composições válidas: em quantas cada drop é candidato (sem considerar posse) e quantas contam para a diária "derrotar boss de Earth". Os ids, o visual e os dados salvos não mudam (contrato, seção 9).

| Regra | ShadowFang | MagmaHeart | StormCrown | Diária de Earth |
| --- | --- | --- | --- | --- |
| Hoje (MagmaHeart = Fire) | 51 | 49 | 46 | 29 |
| Earth/Lava, regras atuais | 67 | 28 | 46 | 51 |
| Earth/Lava, MagmaHeart cai de Fire ou Earth | 67 | 64 | 46 | 51 |
| Earth/Lava, Lava conta como Fire e como Earth nos drops | 67 | 49 | 46 | 51 |
| Earth/Lava, drops leem a Lava como Fire (sem mudança nos drops) | 51 | 49 | 46 | 51 |

