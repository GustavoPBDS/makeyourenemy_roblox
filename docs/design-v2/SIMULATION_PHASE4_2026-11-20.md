# Fase 4: simulação de poder, escala, contribuição, F3-a e modificadores

Gerado por `tools/sim/phase4.luau` (semente 20261120). **Nenhum valor do jogo foi alterado.**

**Runtime** (módulos reais pelo harness): Fireball e Energy Blast (`Config/Abilities`), M1 e Dash (`GameConfig.Combat`), atributos base e fórmulas (`PlayerStats`, `StatFormulas`), escala atual (`EncounterScaling.compute`), vida/dano dos itens (`BossBuilder`, `Config/Items`), moedas/XP (`RewardConfig`), Mastery (`Config/Mastery`).
**Hipótese/sintético**: skills `SYN_*` e builds (não são skills oficiais), perfis de atributos Early/Mid, uptime, pressão do boss, modelo de luta da Fase 2, todos os valores marcados PROPOSTA.

## 1. Rotação ofensiva de 60 s

E0 = servidor atual (nada trava: M1 continua durante a conjuração). E0x = E0 com cliente modificado usando a tolerância de cooldown do servidor (−0,1 s em todo cooldown). E1 = trava de conjuração (PROPOSTA). DPS esperado (crítico pela expectativa).

| Build | DPS E0 | DPS E0x | DPS E1 | E1 600 s | M1 em E1 | DoT em E1 | Ocupado E1 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| REF | 36.2 | 42.5 | 34.5 | 34.5 | 56% | 12% | 12% |
| EarlyReady | 48.9 | 56.3 | 47.0 | 47.0 | 45% | 9% | 12% |
| MidReady | 91.3 | 99.8 | 83.7 | 81.6 | 26% | 21% | 27% |
| EndReady | 234.3 | 250.0 | 204.3 | 198.7 | 12% | 10% | 45% |
| EndMax | 584.0 | 618.1 | 529.6 | 501.8 | 10% | 10% | 46% |
| Glass | 311.3 | 332.2 | 271.7 | 264.0 | 12% | 9% | 45% |
| Tank | 104.9 | 113.2 | 98.7 | 96.6 | 24% | 23% | 27% |
| Healer | 88.8 | 100.0 | 80.7 | 79.7 | 38% | 36% | 27% |
| Buffer | 162.9 | 176.0 | 152.3 | 150.1 | 24% | 22% | 25% |
| Hybrid | 183.2 | 198.8 | 170.1 | 167.1 | 16% | 17% | 38% |
| Turtle | 34.9 | 42.6 | 31.5 | 31.6 | 82% | 0% | 17% |
| Mobile | 183.2 | 198.8 | 173.3 | 170.9 | 18% | 16% | 28% |

Fontes de dano da referência (E1, 60 s):

| Fonte | Usos | Dano | Parte |
| --- | --- | --- | --- |
| Fireball | 10 | 660 | 32% |
| Dash | 12 | 252 | 12% |
| M1 | 110 | 1155 | 56% |

## 2. Poder em quatro componentes (E1, normalizado pela referência = 1)

Ofensivo = DPS de 60 s ÷ referência. Defensivo = EHP da janela (vida + autossustento e autoescudo até 1× a vida, ÷ (1−DR)) ÷ referência. Mobilidade = média de Speed e deslocamento de explosão por minuto. Suporte: ampliação média dada aos outros (ln), cura e escudo em aliados por segundo. "Hoje" = poder do `EncounterScaling` atual (só atributos ofensivos).

| Build | Ofensivo | Defensivo | Mobilidade | Ampliação (ln/s) | Cura aliados HP/s | Escudo aliados/s | Hoje |
| --- | --- | --- | --- | --- | --- | --- | --- |
| REF | 1.00 | 1.00 | 1.00 | 0.000 | 0.0 | 0.0 | 1.00 |
| EarlyReady | 1.37 | 1.18 | 1.03 | 0.000 | 0.0 | 0.0 | 1.09 |
| MidReady | 2.43 | 1.81 | 1.09 | 0.000 | 0.0 | 0.0 | 1.31 |
| EndReady | 5.93 | 3.69 | 1.20 | 0.000 | 0.0 | 0.0 | 1.87 |
| EndMax | 15.37 | 13.06 | 1.46 | 0.000 | 0.0 | 0.0 | 4.08 |
| Glass | 7.89 | 2.39 | 1.21 | 0.000 | 0.0 | 0.0 | 2.51 |
| Tank | 2.87 | 11.78 | 1.22 | 0.000 | 0.0 | 10.0 | 1.38 |
| Healer | 2.34 | 5.35 | 1.24 | 0.000 | 23.7 | 0.0 | 1.87 |
| Buffer | 4.42 | 3.69 | 1.24 | 0.129 | 0.0 | 0.0 | 1.87 |
| Hybrid | 4.94 | 3.69 | 1.16 | 0.000 | 11.7 | 0.0 | 1.87 |
| Turtle | 0.91 | 13.92 | 1.22 | 0.000 | 12.0 | 10.0 | 1.38 |
| Mobile | 5.03 | 3.69 | 1.76 | 0.000 | 0.0 | 0.0 | 1.87 |

## 3. Hoje: duração de um Standard solo com o código atual

Vida = itens × `EncounterScaling.compute(poder de atributos)`, sem fator de categoria; DPS em E0 (servidor atual) × uptime Standard (hipótese 0,7).

| Build | Itens Early (s) | Itens End (s) | Meta Standard |
| --- | --- | --- | --- |
| REF | 15.0 | 17.4 | 45–90 |
| EarlyReady | 12.1 | 14.0 | 45–90 |
| MidReady | 7.5 | 8.7 | 45–90 |
| EndReady | 3.8 | 4.3 | 45–90 |
| EndMax | 2.6 | 3.0 | 45–90 |
| Glass | 3.5 | 4.0 | 45–90 |
| Tank | 6.8 | 7.9 | 45–90 |
| Healer | 9.9 | 11.5 | 45–90 |
| Buffer | 5.4 | 6.2 | 45–90 |
| Hybrid | 4.8 | 5.6 | 45–90 |
| Turtle | 20.4 | 23.6 | 45–90 |
| Mobile | 4.8 | 5.6 | 45–90 |

## 4. Calibração por categoria (S2, α = 0.7, w = 0.65)

R = poder ofensivo da build de referência da categoria; [F, C] = faixa em que um jogador solo fica dentro da meta; K = fator de vida sobre os itens; Vida ref. = vida do boss para o jogador de referência solo.

| Categoria | Meta (s) | Ref. | R | F | C | Itens (vida) | K | Vida ref. |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Standard | 45–90 | EarlyReady | 1.37 | 0.43 | 4.33 | 380 | 5.5 | 2095 |
| Enhanced | 120–180 | MidReady | 2.43 | 1.24 | 4.78 | 450 | 16.4 | 7384 |
| Ascended | 240–360 | EndReady | 5.93 | 3.02 | 11.66 | 440 | 75.1 | 33028 |
| LesserGuardian | 120–180 | EarlyReady | 1.37 | 0.69 | 2.68 | 380 | 11.8 | 4493 |
| Guardian | 240–360 | MidReady | 2.43 | 1.24 | 4.78 | 450 | 32.8 | 14768 |
| GreaterGuardian | 420–600 | EndReady | 5.93 | 3.27 | 10.75 | 440 | 128.2 | 56406 |
| AncientGuardian | 600–900 | EndMax | 15.37 | 7.82 | 30.22 | 440 | 442.3 | 194600 |

Largura da faixa (C ÷ R = R ÷ F) por expoente:

| α | Standard (meta 2×) | Enhanced/Ascended (1,5×) | Greater Guardian (1,43×) |
| --- | --- | --- | --- |
| 0.5 | 2.00 | 1.50 | 1.43 |
| 0.6 | 2.38 | 1.66 | 1.56 |
| 0.7 | 3.17 | 1.97 | 1.81 |
| 0.8 | 5.66 | 2.76 | 2.44 |

## 5. Duração solo por build e categoria (S2, segundos de luta)

| Build (poder) | Standard | Enhanced | Ascended | LesserGuardian | Guardian | GreaterGuardian | AncientGuardian |
| --- | --- | --- | --- | --- | --- | --- | --- |
| REF (1.00) | 70 | 223↑ | 1086↑ | 161 | 445↑ | 1964↑ | 7040↑ |
| EarlyReady (1.37) | 64 | 175 | 796↑ | 147 | 349 | 1438↑ | 5156↑ |
| MidReady (2.43) | 54 | 147 | 447↑ | 124 | 294 | 808↑ | 2896↑ |
| EndReady (5.93) | 33↓ | 97↓ | 294 | 54↓ | 193↓ | 502 | 1187↑ |
| EndMax (15.37) | 13↓ | 37↓ | 182↓ | 21↓ | 75↓ | 294↓ | 735 |
| Glass (7.89) | 25↓ | 73↓ | 270 | 41↓ | 145↓ | 461 | 898 |
| Tank (2.87) | 51 | 140 | 379↑ | 112↓ | 280 | 685↑ | 2456↑ |
| Healer (2.34) | 54 | 149 | 464↑ | 125 | 297 | 839↑ | 3006↑ |
| Buffer (4.42) | 44↓ | 123 | 321 | 73↓ | 246 | 548 | 1592↑ |
| Hybrid (4.94) | 40↓ | 116↓ | 311 | 65↓ | 232↓ | 530 | 1426↑ |
| Turtle (0.91) | 72 | 244↑ | 1189↑ | 166 | 487↑ | 2150↑ | 7708↑ |
| Mobile (5.03) | 39↓ | 114↓ | 309 | 64↓ | 228↓ | 527 | 1399↑ |

↓ abaixo da meta (domina), ↑ acima (desafio maior ou despreparado).

## 6. Multiplayer: grupo de jogadores iguais (Ascended, poder = referência)

Tempo do grupo ÷ tempo solo. S2 = expoente por jogador (PROPOSTA); S1 = expoente sobre o total do grupo. Peso w para cada participante além do mais forte.

| N | S2 w=0.5 | S2 w=0.65 | S2 w=0.8 | S2 w=1 | S1 w=0.5 | S1 w=0.65 | S1 w=0.8 | S1 w=1 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | 1.00 | 1.00 | 1.00 | 1.00 | 1.00 | 1.00 | 1.00 | 1.00 |
| 2 | 0.75 | 0.82 | 0.90 | 1.00 | 0.66 | 0.71 | 0.75 | 0.81 |
| 3 | 0.67 | 0.77 | 0.87 | 1.00 | 0.54 | 0.60 | 0.65 | 0.72 |
| 4 | 0.63 | 0.74 | 0.85 | 1.00 | 0.47 | 0.53 | 0.59 | 0.66 |
| 5 | 0.60 | 0.72 | 0.84 | 1.00 | 0.43 | 0.49 | 0.55 | 0.62 |
| 8 | 0.56 | 0.69 | 0.82 | 1.00 | 0.36 | 0.41 | 0.47 | 0.54 |
| 12 | 0.54 | 0.68 | 0.82 | 1.00 | 0.31 | 0.36 | 0.41 | 0.47 |
| 20 | 0.52 | 0.67 | 0.81 | 1.00 | 0.26 | 0.31 | 0.35 | 0.41 |

### 6.1 Disparidade de poder (S2, w = 0,65)

Piso F só no maior termo (PROPOSTA: extras contam pela capacidade real) × piso para todos (comparação).

| Cenário | Categoria | Tempo (s), piso no 1º | Tempo (s), piso em todos | Solo do mais forte (s) | Solo do mais fraco (s) |
| --- | --- | --- | --- | --- | --- |
| End + 1 iniciante | Standard | 35 | 35 | 33 | 70 |
| End + 3 iniciantes | Standard | 37 | 37 | 33 | 70 |
| End + 10 iniciantes | Standard | 41 | 41 | 33 | 70 |
| Iniciante + End (Ascended) | Ascended | 299 | 353 | 294 | 1086 |
| 4 End + 1 Mid (Ascended) | Ascended | 220 | 224 | 294 | 447 |
| Mid + End (Enhanced) | Enhanced | 96 | 96 | 97 | 147 |
| 2 End máximo (Ascended) | Ascended | 150 | 150 | 182 | 182 |

### 6.2 Sinergia: suporte contado pelo impacto (S2, Ascended)

| Grupo | Poderes equivalentes | Tempo (s) | ÷ 4 DPS |
| --- | --- | --- | --- |
| 4 DPS | 5.93, 5.93, 5.93, 5.93 | 217 | 1.00 |
| 3 DPS + Buffer | 5.93, 5.93, 5.93, 6.87 | 216 | 1.00 |
| 3 DPS + Healer | 5.93, 5.93, 5.93, 2.34 | 229 | 1.05 |
| 3 DPS + Tank | 5.93, 5.93, 5.93, 2.87 | 227 | 1.05 |
| 2 DPS + Buffer + Healer | 5.93, 5.93, 6.37, 2.34 | 228 | 1.05 |
| Buffer solo | 4.42 | 321 | 1.48 |
| Healer solo | 2.34 | 464 | 2.14 |

## 7. Dano do boss, sobrevivência e builds dependentes de cura

Exposição X = dano recebido na luta ÷ vida disponível (vida + regeneração/autocura/autoescudo ao longo da luta) com DR. X < 1 sobrevive em média. Pressão = 0.65 × dano do boss/s em alcance corpo a corpo (hipótese), esquiva do perfil eficiente (50%). Kd calibrado para o jogador de referência ter X = 0.7. Fator por alvo = (defesa ÷ ref.)^0.3, faixa ×2.

| Categoria | Dano dos itens | Kd (× dano dos itens) | Dano/s no jogador de referência (sem esquiva) | Hoje (dano dos itens, solo) |
| --- | --- | --- | --- | --- |
| Standard | 20 | 0.20 | 2.6 | 13.0 |
| Enhanced | 32 | 0.10 | 2.0 | 20.8 |
| Ascended | 40 | 0.14 | 3.7 | 26.0 |
| LesserGuardian | 20 | 0.09 | 1.2 | 13.0 |
| Guardian | 32 | 0.06 | 1.2 | 20.8 |
| GreaterGuardian | 40 | 0.12 | 3.1 | 26.0 |
| AncientGuardian | 40 | 0.69 | 17.9 | 26.0 |

| Build | Standard | Enhanced | Ascended | Ascended casual | Ascended sem fator de defesa |
| --- | --- | --- | --- | --- | --- |
| REF | 0.86 | 1.82 | 14.54 | 20.36 | 17.90 |
| EarlyReady | 0.70 | 1.23 | 7.32 | 10.24 | 9.01 |
| MidReady | 0.44 | 0.70 | 2.16 | 3.02 | 2.65 |
| EndReady | 0.16 | 0.28 | 0.70 | 0.98 | 0.70 |
| EndMax | 0.03 | 0.04 | 0.14 | 0.20 | 0.12 |
| Glass | 0.19 | 0.32 | 1.07 | 1.50 | 1.22 |
| Tank | 0.12 | 0.16 | 0.41 | 0.58 | 0.34 |
| Healer | 0.12 | 0.12 | 0.22 | 0.31 | 0.20 |
| Buffer | 0.21 | 0.32 | 0.72 | 1.01 | 0.72 |
| Hybrid | 0.19 | 0.31 | 0.71 | 1.00 | 0.71 |
| Turtle | 0.09 | 0.09 | 0.19 | 0.26 | 0.15 |
| Mobile | 0.19 | 0.30 | 0.71 | 1.00 | 0.71 |

Glass (Ascended, eficiente) recebendo a cura de um Healer (HP/s = 23.7): X = 0.06 (sem cura 1.07).

## 8. Contribuição e elegibilidade

Regras: V1 = atual (dano ≥ 5%). E1 = pontuação combinada ≥ 5%. E2 = combinada ≥ θ(N) = min(5%, 0.3/N). E3 (PROPOSTA) = E2 ou (pontuação no tamanho do próprio boss ≥ 0.25 e combinada ≥ 0.5%). Pontuação = parte do dano + suporte normalizado (crédito real × min(1, poder médio ÷ poder do beneficiado)) + 1 × mitigação (cura efetiva e absorção em outros ÷ max(necessidade, 1 × vida somada)).

| Cenário | Jogador | Dano | Suporte real | Suporte norm. | Mitigação | Pontuação | No próprio boss | θ(N) | V1 | E1 | E2 | E3 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Healer + 3 DPS (necessidade 1,5× vida) | DPS1 | 29.5% | 0.0% | 0.0% | 0.0% | 29.5% | 0.78 | 5.0% | sim | sim | sim | sim |
| Healer + 3 DPS (necessidade 1,5× vida) | Healer | 11.6% | 0.0% | 0.0% | 35.0% | 46.6% | 1.98 | 5.0% | sim | sim | sim | sim |
| Healer + 3 DPS (luta fácil, necessidade 0,1×) | Healer | 11.6% | 0.0% | 0.0% | 5.3% | 17.0% | 0.72 | 5.0% | sim | sim | sim | sim |
| Curador puro (quase sem dano) + 3 DPS | Curador puro | 1.0% | 0.0% | 0.0% | 30.0% | 31.0% | 1.23 | 5.0% | não | sim | sim | sim |
| Curador puro só com sobrecura | Curador puro | 1.0% | 0.0% | 0.0% | 2.0% | 3.0% | 0.12 | 5.0% | não | não | não | não |
| Tank + 3 DPS (absorve 15%) | Tank | 13.9% | 0.0% | 0.0% | 15.0% | 28.9% | 1.25 | 5.0% | sim | sim | sim | sim |
| Buffer real + 3 DPS | DPS1 | 27.4% | 0.0% | 0.0% | 0.0% | 27.4% | 0.77 | 5.0% | sim | sim | sim | sim |
| Buffer real + 3 DPS | Buffer | 17.9% | 9.9% | 9.3% | 0.0% | 27.2% | 0.95 | 5.0% | sim | sim | sim | sim |
| Buff mínimo (+5%) num gigante | Gigante | 99.7% | 0.0% | 0.0% | 0.0% | 99.7% | 1.23 | 5.0% | sim | sim | sim | sim |
| Buff mínimo (+5%) num gigante | Buffer fraco | 0.3% | 4.7% | 2.5% | 0.0% | 2.8% | 0.10 | 5.0% | não | não | não | não |
| Aura +5% em 7 gigantes | Gigante1 | 14.3% | 0.0% | 0.0% | 0.0% | 14.3% | 0.72 | 3.8% | sim | sim | sim | sim |
| Aura +5% em 7 gigantes | Aura +5% | 0.0% | 4.8% | 4.2% | 0.0% | 4.2% | 0.55 | 3.8% | não | não | sim | sim |
| Aura +5% em 7 gigantes, piso +10% | Aura +5% | 0.0% | 0.0% | 0.0% | 0.0% | 0.0% | 0.01 | 3.8% | não | não | não | não |
| Parasita em grupo forte (ataca 10%) | E1 | 14.3% | 0.0% | 0.0% | 0.0% | 14.3% | 0.72 | 3.8% | sim | sim | sim | sim |
| Parasita em grupo forte (ataca 10%) | Parasita | 0.2% | 0.0% | 0.0% | 0.0% | 0.2% | 0.02 | 3.8% | não | não | não | não |
| AFK forte | AFK | 0.0% | 0.0% | 0.0% | 0.0% | 0.0% | 0.00 | 5.0% | não | não | não | não |
| Ciclo de cura (aliado se expõe: necessidade 3×) | Healer | 16.5% | 0.0% | 0.0% | 50.0% | 66.5% | 2.12 | 5.0% | sim | sim | sim | sim |
| Sobrecura (cura em vida cheia) | Healer | 16.5% | 0.0% | 0.0% | 2.0% | 18.5% | 0.59 | 5.0% | sim | sim | sim | sim |
| 20 misturados (5 End, 10 Mid, 5 novatos) | End1 | 10.1% | 0.0% | 0.0% | 0.0% | 10.1% | 0.81 | 1.5% | sim | sim | sim | sim |
| 20 misturados (5 End, 10 Mid, 5 novatos) | Mid1 | 4.1% | 0.0% | 0.0% | 0.0% | 4.1% | 0.53 | 1.5% | não | não | sim | sim |
| 20 misturados (5 End, 10 Mid, 5 novatos) | Novo1 | 1.7% | 0.0% | 0.0% | 0.0% | 1.7% | 0.22 | 1.5% | não | não | sim | sim |
| End + 10 novatos (Standard) | End | 37.2% | 0.0% | 0.0% | 0.0% | 37.2% | 1.24 | 2.7% | sim | sim | sim | sim |
| End + 10 novatos (Standard) | Novo1 | 6.3% | 0.0% | 0.0% | 0.0% | 6.3% | 0.58 | 2.7% | sim | sim | sim | sim |
| 5 End máximo + 15 novatos (Ascended) | Max1 | 16.7% | 0.0% | 0.0% | 0.0% | 16.7% | 0.89 | 1.5% | sim | sim | sim | sim |
| 5 End máximo + 15 novatos (Ascended) | Novo1 | 1.1% | 0.0% | 0.0% | 0.0% | 1.1% | 0.15 | 1.5% | não | não | não | não |

### 8.1 Grupos de jogadores iguais com variação de desempenho (Monte Carlo)

Desempenho individual lognormal (σ = 0.3), 4000 lutas por tamanho. Parte dos jogadores elegíveis.

| N | V1 (5%) | E2 λ=0,25 | E2 λ=0,35 | E3 (λ=0,3) |
| --- | --- | --- | --- | --- |
| 1 | 100.0% | 100.0% | 100.0% | 100.0% |
| 2 | 100.0% | 100.0% | 100.0% | 100.0% |
| 3 | 100.0% | 100.0% | 100.0% | 100.0% |
| 4 | 100.0% | 100.0% | 100.0% | 100.0% |
| 5 | 100.0% | 100.0% | 100.0% | 100.0% |
| 8 | 99.9% | 100.0% | 100.0% | 100.0% |
| 12 | 94.7% | 100.0% | 100.0% | 100.0% |
| 20 | 44.6% | 100.0% | 100.0% | 100.0% |

## 9. F3-a: XP e Mastery XP de quem farma conteúdo muito abaixo do próprio poder

Fator = min(1, (τ × C ÷ P)^α), P = poder teórico sem o teto (S2), τ = 1.5 (PROPOSTA). Só XP e MXP; moedas, drops, pity e elegibilidade não mudam. Modelo de luta da Fase 2 (p, derrota, tempo fixo, perfis), duração da luta pelo S2.

| Perfil | Poder | Standard: fator | XP/h sem → com | MXP/h sem → com | ÷ Ascended (XP) sem → com | ÷ Ascended (MXP) sem → com |
| --- | --- | --- | --- | --- | --- | --- |
| efficient | 0.5 | 1.00 | 973 → 973 | 983 → 983 | 0.58 → 0.58 | 0.92 → 0.92 |
| efficient | 1.0 | 1.00 | 1107 → 1107 | 1095 → 1095 | 0.66 → 0.66 | 1.03 → 1.03 |
| efficient | 1.5 | 1.00 | 1191 → 1191 | 1164 → 1164 | 0.71 → 0.71 | 1.09 → 1.09 |
| efficient | 2.0 | 1.00 | 1253 → 1253 | 1215 → 1215 | 0.75 → 0.75 | 1.14 → 1.14 |
| efficient | 3.0 | 1.00 | 1344 → 1344 | 1289 → 1289 | 0.81 → 0.81 | 1.21 → 1.21 |
| efficient | 5.0 | 1.00 | 1546 → 1546 | 1450 → 1450 | 0.83 → 0.83 | 1.26 → 1.26 |
| efficient | 8.0 | 0.86 | 1967 → 1701 | 1778 → 1559 | 0.96 → 0.83 | 1.44 → 1.27 |
| efficient | 12.0 | 0.65 | 2287 → 1489 | 2031 → 1387 | 1.01 → 0.66 | 1.54 → 1.05 |
| efficient | 20.0 | 0.46 | 2493 → 1135 | 2214 → 1117 | 0.79 → 0.40 | 1.31 → 0.72 |
| efficient | 30.0 | 0.34 | 2611 → 895 | 2319 → 932 | 0.65 → 0.33 | 1.14 → 0.66 |
| optimized | 0.5 | 1.00 | 1486 → 1486 | 1409 → 1409 | 0.61 → 0.61 | 1.03 → 1.03 |
| optimized | 1.0 | 1.00 | 1727 → 1727 | 1608 → 1608 | 0.71 → 0.71 | 1.18 → 1.18 |
| optimized | 1.5 | 1.00 | 1882 → 1882 | 1736 → 1736 | 0.77 → 0.77 | 1.27 → 1.27 |
| optimized | 2.0 | 1.00 | 1998 → 1998 | 1831 → 1831 | 0.82 → 0.82 | 1.34 → 1.34 |
| optimized | 3.0 | 1.00 | 2173 → 2173 | 1972 → 1972 | 0.89 → 0.89 | 1.44 → 1.44 |
| optimized | 5.0 | 1.00 | 2578 → 2578 | 2296 → 2296 | 0.95 → 0.95 | 1.54 → 1.54 |
| optimized | 8.0 | 0.86 | 3132 → 2709 | 2782 → 2440 | 1.04 → 0.90 | 1.71 → 1.50 |
| optimized | 12.0 | 0.65 | 3532 → 2300 | 3137 → 2141 | 1.05 → 0.68 | 1.77 → 1.21 |
| optimized | 20.0 | 0.46 | 3933 → 1791 | 3494 → 1762 | 0.81 → 0.41 | 1.47 → 0.81 |
| optimized | 30.0 | 0.34 | 4170 → 1430 | 3704 → 1489 | 0.65 → 0.33 | 1.23 → 0.72 |

Sensibilidade a τ (eficiente, Standard, fator de XP/MXP):

| Poder | τ = 1 | τ = 1.5 | τ = 2 |
| --- | --- | --- | --- |
| 0.5 | 1.00 | 1.00 | 1.00 |
| 1.0 | 1.00 | 1.00 | 1.00 |
| 1.5 | 1.00 | 1.00 | 1.00 |
| 2.0 | 1.00 | 1.00 | 1.00 |
| 3.0 | 1.00 | 1.00 | 1.00 |
| 5.0 | 0.90 | 1.00 | 1.00 |
| 8.0 | 0.65 | 0.86 | 1.00 |
| 12.0 | 0.49 | 0.65 | 0.80 |
| 20.0 | 0.34 | 0.46 | 0.56 |
| 30.0 | 0.26 | 0.34 | 0.42 |

Iniciante em conteúdo acima (fator): 
- Enhanced: poder 1.37 → fator 1.00; poder 2.43 → 1.00.
- Ascended: poder 1.37 → fator 1.00; poder 2.43 → 1.00.

Conteúdo da própria fase contra Standard, End preparado (eficiente):

- τ = 1: Standard ÷ Ascended em XP/h 0.71, em MXP/h 1.09.
- τ = 1.5: Standard ÷ Ascended em XP/h 0.88, em MXP/h 1.33.
- τ = 2: Standard ÷ Ascended em XP/h 0.88, em MXP/h 1.33.
- Para a MXP/h do Ascended empatar com a do Standard (τ = 1.5), o multiplicador de Mastery do Ascended iria de 3.5 para cerca de 4.6.

## 10. Moedas com a nova escala (fórmula de moedas inalterada)

Referência: End eficiente na mistura End (4991 moedas/h com a duração do S2; a Fase 3 estimou 4705 com as durações da Fase 2).

| Poder | Standard moedas/h (eficiente) | ÷ End eficiente | Vitórias/h | Bot 24 h (otimizado, ×1,2 tempo, p −0,15) |
| --- | --- | --- | --- | --- |
| 0.5 | 370 | 0.07 | 19.5 | 10338 |
| 1.0 | 421 | 0.08 | 22.1 | 11938 |
| 1.5 | 453 | 0.09 | 23.8 | 12959 |
| 2.0 | 476 | 0.10 | 25.1 | 13724 |
| 3.0 | 511 | 0.10 | 26.9 | 14860 |
| 5.0 | 588 | 0.12 | 30.9 | 17456 |
| 8.0 | 747 | 0.15 | 39.3 | 23186 |
| 12.0 | 869 | 0.17 | 45.7 | 29232 |
| 20.0 | 947 | 0.19 | 49.9 | 34690 |
| 30.0 | 992 | 0.20 | 52.2 | 37139 |

## 11. Economia de modificadores

Cada nível é um pacote de dificuldade de UM modificador (PROPOSTA). O bônus não é escolhido: sai da conta para o jogador eficiente na referência da categoria ganhar a margem de progressão por hora (XP, MXP, drops) depois do tempo e do risco extras. O preço por uso deixa as moedas/h do criador em 90% do normal (sumidouro). Variante A: o bônus vale também para moedas. Variante C: só XP, MXP e drops. Bônus de vários modificadores somam; no máximo 1 Special por boss.

| Categoria | Nível | Usos | Vida / dano / uptime | Margem | Tentativa | p eficiente | Bônus derivado | Preço/uso A | Pacote A | Preço/uso C | Pacote C |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Standard | Common | 5 | 1.05 / 1.10 / 0.97 | 8% | ×1.03 | 0.78 | 14% | 2.8 | 14 | 0.7 | 4 |
| Standard | Advanced | 3 | 1.10 / 1.20 / 0.94 | 12% | ×1.07 | 0.77 | 25% | 3.6 | 11 | 0.4* | 1 |
| Standard | Special | 1 | 1.20 / 1.35 / 0.90 | 18% | ×1.13 | 0.74 | 43% | 4.8 | 5 | 0.4* | 0 |
| Enhanced | Common | 5 | 1.05 / 1.10 / 0.97 | 8% | ×1.03 | 0.58 | 15% | 28.7 | 143 | 6.2 | 31 |
| Enhanced | Advanced | 3 | 1.10 / 1.20 / 0.94 | 12% | ×1.07 | 0.57 | 27% | 36.2 | 109 | 5.1* | 15 |
| Enhanced | Special | 1 | 1.20 / 1.35 / 0.90 | 18% | ×1.13 | 0.54 | 47% | 48.7 | 49 | 5.1* | 5 |
| Ascended | Common | 5 | 1.05 / 1.10 / 0.97 | 8% | ×1.03 | 0.48 | 15% | 88.9 | 445 | 19.2* | 96 |
| Ascended | Advanced | 3 | 1.10 / 1.20 / 0.94 | 12% | ×1.06 | 0.47 | 27% | 111.9 | 336 | 19.2* | 58 |
| Ascended | Special | 1 | 1.20 / 1.35 / 0.90 | 18% | ×1.11 | 0.44 | 49% | 149.4 | 149 | 19.2* | 19 |

\* preço mínimo: na variante C o tempo e o risco extras já deixam as moedas do criador abaixo da meta.

Resultado por hora (× sem modificador). Criador = paga todos os usos; grupo 4 = quatro jogadores revezando quem cria (cada um paga 1/4); participante = nunca paga. Progressão = XP, MXP e drops (mesmo fator).

| Categoria | Modificadores | Perfil | p sem → com | Duração da luta | A criador | A grupo 4 | A participante | C criador | C grupo 4 | C participante | Progressão |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Standard | Common | casual | 0.70 → 0.68 | ×1.08 | ×0.88 | ×1.03 | ×1.09 | ×0.90 | ×0.94 | ×0.95 | ×1.09 |
| Standard | Common | efficient | 0.80 → 0.78 | ×1.08 | ×0.90 | ×1.04 | ×1.08 | ×0.90 | ×0.93 | ×0.95 | ×1.08 |
| Standard | Common | optimized | 0.90 → 0.88 | ×1.08 | ×0.91 | ×1.03 | ×1.07 | ×0.90 | ×0.93 | ×0.94 | ×1.07 |
| Standard | Special | casual | 0.70 → 0.64 | ×1.33 | ×0.87 | ×1.12 | ×1.20 | ×0.81 | ×0.83 | ×0.84 | ×1.20 |
| Standard | Special | efficient | 0.80 → 0.74 | ×1.33 | ×0.90 | ×1.11 | ×1.18 | ×0.80 | ×0.82 | ×0.82 | ×1.18 |
| Standard | Special | optimized | 0.90 → 0.84 | ×1.33 | ×0.91 | ×1.09 | ×1.15 | ×0.78 | ×0.80 | ×0.80 | ×1.15 |
| Enhanced | Advanced+Advanced | casual | 0.50 → 0.43 | ×1.37 | ×0.69 | ×1.08 | ×1.20 | ×0.71 | ×0.77 | ×0.78 | ×1.20 |
| Enhanced | Advanced+Advanced | efficient | 0.60 → 0.53 | ×1.37 | ×0.78 | ×1.09 | ×1.20 | ×0.72 | ×0.76 | ×0.78 | ×1.20 |
| Enhanced | Advanced+Advanced | optimized | 0.70 → 0.63 | ×1.37 | ×0.83 | ×1.09 | ×1.18 | ×0.72 | ×0.75 | ×0.76 | ×1.18 |
| Enhanced | Special+Advanced | casual | 0.50 → 0.41 | ×1.56 | ×0.66 | ×1.09 | ×1.24 | ×0.64 | ×0.69 | ×0.71 | ×1.24 |
| Enhanced | Special+Advanced | efficient | 0.60 → 0.51 | ×1.56 | ×0.77 | ×1.11 | ×1.23 | ×0.65 | ×0.69 | ×0.70 | ×1.23 |
| Enhanced | Special+Advanced | optimized | 0.70 → 0.61 | ×1.56 | ×0.82 | ×1.10 | ×1.20 | ×0.64 | ×0.68 | ×0.69 | ×1.20 |
| Ascended | Common+Common+Common | casual | 0.40 → 0.35 | ×1.27 | ×0.54 | ×1.03 | ×1.19 | ×0.67 | ×0.78 | ×0.82 | ×1.19 |
| Ascended | Common+Common+Common | efficient | 0.50 → 0.45 | ×1.27 | ×0.69 | ×1.07 | ×1.20 | ×0.71 | ×0.79 | ×0.82 | ×1.20 |
| Ascended | Common+Common+Common | optimized | 0.60 → 0.55 | ×1.27 | ×0.77 | ×1.08 | ×1.19 | ×0.72 | ×0.79 | ×0.81 | ×1.19 |
| Ascended | Advanced+Advanced+Advanced | casual | 0.40 → 0.30 | ×1.60 | ×0.43 | ×1.01 | ×1.21 | ×0.53 | ×0.63 | ×0.66 | ×1.21 |
| Ascended | Advanced+Advanced+Advanced | efficient | 0.50 → 0.40 | ×1.60 | ×0.63 | ×1.08 | ×1.23 | ×0.57 | ×0.65 | ×0.67 | ×1.23 |
| Ascended | Advanced+Advanced+Advanced | optimized | 0.60 → 0.50 | ×1.60 | ×0.75 | ×1.10 | ×1.21 | ×0.59 | ×0.65 | ×0.67 | ×1.21 |
| Ascended | Special+Advanced+Advanced | casual | 0.40 → 0.27 | ×1.83 | ×0.36 | ×1.00 | ×1.21 | ×0.46 | ×0.56 | ×0.59 | ×1.21 |
| Ascended | Special+Advanced+Advanced | efficient | 0.50 → 0.37 | ×1.83 | ×0.60 | ×1.07 | ×1.23 | ×0.51 | ×0.58 | ×0.60 | ×1.23 |
| Ascended | Special+Advanced+Advanced | optimized | 0.60 → 0.47 | ×1.83 | ×0.72 | ×1.09 | ×1.22 | ×0.52 | ×0.58 | ×0.60 | ×1.22 |
| Ascended | Special+Special+Special (recusado) | casual | 0.40 → 0.22 | ×2.37 | ×0.17 | ×0.90 | ×1.15 | ×0.34 | ×0.44 | ×0.47 | ×1.15 |
| Ascended | Special+Special+Special (recusado) | efficient | 0.50 → 0.32 | ×2.37 | ×0.49 | ×1.02 | ×1.19 | ×0.39 | ×0.46 | ×0.48 | ×1.19 |
| Ascended | Special+Special+Special (recusado) | optimized | 0.60 → 0.42 | ×2.37 | ×0.65 | ×1.05 | ×1.18 | ×0.41 | ×0.46 | ×0.48 | ×1.18 |

Sensibilidade do risco (SlopeP 0,3 em vez de 0,15), Ascended solo, variante A:

| Modificadores | Perfil | Moedas/h 0,15 | Moedas/h 0,3 | Progressão 0,15 | Progressão 0,3 |
| --- | --- | --- | --- | --- | --- |
| Advanced+Advanced+Advanced | casual | ×0.43 | ×0.01 | ×1.21 | ×0.86 |
| Advanced+Advanced+Advanced | efficient | ×0.63 | ×0.34 | ×1.23 | ×0.98 |
| Advanced+Advanced+Advanced | optimized | ×0.75 | ×0.52 | ×1.21 | ×1.02 |
| Special+Advanced+Advanced | casual | ×0.36 | ×-0.24 | ×1.21 | ×0.74 |
| Special+Advanced+Advanced | efficient | ×0.60 | ×0.20 | ×1.23 | ×0.91 |
| Special+Advanced+Advanced | optimized | ×0.72 | ×0.43 | ×1.22 | ×0.98 |

Empilhamento com poções (bônus médio 19% do End otimizado, Fase 3), Ascended otimizado solo com Special+Advanced+Advanced, variante A:

| Empilhamento | Moedas/h | Progressão/h | Multiplicador final de XP |
| --- | --- | --- | --- |
| aditivo (mais uma fonte do GainModifiers) | ×0.70 | ×1.12 | ×2.22 |
| multiplicativo (como o xpMultiplier reservado) | ×0.80 | ×1.22 | ×2.42 |

- Variante A, dia do End otimizado (5 h, mistura da Fase 3, poções médias, Special+Advanced no Enhanced e Special+Advanced+Advanced no Ascended): combate 42455 → 34141 moedas solo (-19.6%), 43068 em grupo de 4 revezando (1.4%); XP do dia 8.4%. No líquido da Fase 3 (35915): 27600 solo, 36527 em grupo.
- Variante C, dia do End otimizado (5 h, mistura da Fase 3, poções médias, Special+Advanced no Enhanced e Special+Advanced+Advanced no Ascended): combate 42455 → 29064 moedas solo (-31.5%), 30384 em grupo de 4 revezando (-28.4%); XP do dia 8.4%. No líquido da Fase 3 (35915): 22524 solo, 23843 em grupo.

Arbitragem se o preço fosse fixo (calibrado no Standard) e o modificador universal: lucro por uso de um Common, eficiente, variante A.

| Categoria | Moedas por vitória | Bônus em moedas esperado/uso | Preço fixo do Standard | Lucro/uso |
| --- | --- | --- | --- | --- |
| Standard | 19 | 2.1 | 2.8 | -0.7 |
| Enhanced | 257 | 21.8 | 2.8 | 18.9 |
| Ascended | 960 | 67.7 | 2.8 | 64.9 |

## 12. Tentativas de manipulação (quantificadas)

- **Tolerância de cooldown** (cliente modificado, −0,1 s em todo cooldown, aceito pelo servidor): +17.4% de DPS na referência, +6.7% no End. M1 vai de 0,5 s para 0,4 s (+25% no M1).
- **AFK forte entrando na janela** (poder máximo sem atacar): a vida do Standard de um Early preparado sobe ×2.89 (o teto C limita), no Ascended de um End preparado ×2.25. Luta do Early sozinho 64 s; com o AFK, 184 s. Um AFK de poder ~0 não muda nada com o piso só no 1º termo (64 s); com piso em todos, 82 s.
- **Regra de ausência (PROPOSTA)**: participante sem nenhum fato efetivo até o fim da janela + 30 s sai da escala, com a fração de vida preservada; a luta do Early volta a 64 s. Não conflita com "morte ou saída não reduzem": quem nunca contribuiu não morreu nem saiu, nunca entrou de fato.
- **Entrar com loadout fraco** (metade do poder End): luta Ascended 366 s contra 294 s com o loadout completo. Não compensa enquanto o loadout ficar travado em combate.
- **Suporte declarando ampliação alta** (ln 0,3 = +35% para 3 aliados): poder equivalente do suporte 6.52 (conta pelo impacto, então a escala absorve a ampliação dentro do teto).

