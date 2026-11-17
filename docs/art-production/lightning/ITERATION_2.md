# Lightning — iteração 2: formas de luz angulosas em vez de cabo

**Status (2026-11-16)**: **direção artística preliminar aprovada pelo dono** para validação no Roblox (seção 10). A iteração 1 não foi aprovada: parecia um cabo elétrico luminoso ou uma mangueira ligando o conjurador ao alvo.
- A iteração 1 está preservada: `assets/Lightning/prototype/lightning.py`, `demo.py`, `out/`, `assets/Lightning/study/`.
- Esta iteração fica **congelada como está** (gerador, prévias, texturas de estudo): sem terceira rodada de renders externos.
- A continuação é a implementação experimental no VFX Lab: `LAB_TEST.md`. **Nada visto no Roblox ainda.**

Marcas de evidência como em `knowledge/README.md`.

Arquivos:
- gerador v2: `assets/Lightning/prototype/v2/bolt2.py`;
- demonstrador: `v2/demo2.py`;
- texturas: `v2/study2.py` → `assets/Lightning/study/v2/`;
- prévias: `v2/out/`.

## 1. Referências abertas nesta rodada

| Fonte | O que mostrou |
|---|---|
| Yoshida, magia de luz, p. 249–255 (A-1, B-1..B-3, B-6..B-9, B-12) | **"Interromper as linhas aumenta a sensação elétrica (*biri-biri*); pode-se pensar em fiapos de linha"** `[LIVRO p.250]`. **"Diferenças extremas de espessura dão profundidade e força"** `[LIVRO p.252]`. A carga é um punhado de formas amassadas e quebradas `[LIVRO p.249–250]`; o fim são lascas angulosas espalhadas `[LIVRO p.255]` |
| LT-04 (clip_02) @8,45, 24 quadros a cada 2 | raios brancos grossos de **borda franjada**, cheios de farpas; **pulsos separados por quadros escuros** (aceso, apagado, aceso) |
| LT-05 (clip_02) @18,85 | linhas finas com **viradas em V** e **estrelas de 4 pontas nos nós**; quadros escuros entre os pulsos |
| LT-05 (clip_02) @21,0 | **cunhas brancas angulosas**, pontudas, de bordas em serra (raio como tiras de papel rasgado) |
| LT-01 (clip_01) @5,0 | massas de energia onduladas e macias em volta do corpo |
| LT-08 (clip_04) @14,4 | arcos finos ondulados percorrendo a mão (preparação aderida) |

Prancha "referências × iteração 1 × iteração 2" (fora do Git): `C:\Users\ovats\Desktop\MakeYourEnemy-ArtReview\lightning-study\reference_vs_iteration2.png`.

## 2. A silhueta: referências × iteração 1

| Referências | Iteração 1 |
|---|---|
| formas de luz chapadas com **borda em serra e farpas** | bordas paralelas lisas, pontas redondas: um tubo |
| espessura com **diferenças extremas**: cunhas, nós, fios | inchaço suave |
| **nós de energia** nas viradas, às vezes com estrela de 4 pontas; o branco se rompe nos fios | núcleo branco contínuo: um neon |
| viradas que **estalam** (V) | percurso suave, deslocamentos correlacionados |
| **pulsos separados por quadros apagados** | presença contínua de 9 quadros, e o fade completava a sensação de cabo |
| ramos com presença própria, que se bifurcam em "pernas" no alvo `[LIVRO p.191–192]` | ramos finos, todos iguais |

`[CLIPE LT-04 @8.45, LT-05 @18.85, @21.0]`, `[RENDER]`

## 3. O que mudou (gerador v2, `bolt2.py`)
1. **Percurso que estala**: cada trecho tem a sua inclinação, sem correlação, e 1–2 viradas em V por desenho. O percurso fecha no alvo e o alcance lateral fica limitado (vista de quem lança). O número de trechos muda a cada desenho: a silhueta muda e a direção se mantém.
2. **Espessura com nós**:
   - fino na mão (30% da base);
   - **nós em losango curto** nas viradas mais fortes, a partir de 35% do caminho (`localize`);
   - fios entre eles (~50%);
   - forte na chegada (130%).

   Fino perto e forte longe é o que dá profundidade vista de quem lança. `[LIVRO p.252]`
3. **Contorno anguloso** (`outline`):
   - juntas em mitra (cantos vivos), sem pontas redondas;
   - serra independente em cada borda e algumas farpas;
   - contorno escuro fino de largura constante (a forma da borda dilatada), para o piso claro.
4. **Núcleo branco dominante, interrompido nos fios** (`core_pieces`): nós brilhantes ao longo da faixa, com as pontas afinando. Não é uma linha de neon contínua.
5. **Hierarquia em três níveis**:
   - **canal**;
   - **descargas secundárias** com nó próprio, que saem dos nós; na intensidade B, uma se bifurca em "pernas" no alvo; na C, duas;
   - **arcos pequenos**, redesenhados a cada quadro. Metade deles **se solta do canal** (começa a 0,25–0,6 stud dele, sem tocá-lo): aparecem e somem.
6. **Pulsos separados**: 3 pulsos de desenhos diferentes com **um quadro vazio entre eles**. Nada liga a mão ao alvo nesse quadro: não é um cabo. Depois, o último desenho **se parte** (afina e perde pedaços) em 3 quadros.
7. **Preparação** (`crackle`): fragmentos de linha **interrompidos e amassados** que se juntam e se apertam na frente da mão, redesenhados a cada 2 quadros e depois a cada quadro (agitação). Um nó anguloso pequeno nos últimos quadros. Sem esfera. `[LIVRO p.249–250]`
8. **Impacto** (`impact_shards`):
   - **cunhas de luz angulosas** de comprimentos desiguais, mais ao longo da superfície;
   - expansão rápida em 3 desenhos no 1, depois quebra em lascas que se espalham `[LIVRO p.255]`;
   - descargas **correndo pela face do alvo** (os arcos de superfície da iteração 1, mantidos e redesenhados com a borda nova) e, em B e C, **pelo chão** ao pé do alvo.

   Não é uma explosão de fogo.
9. **Brilho local e controlado**: um halo somado com opacidade baixa nos nós e no impacto. Ele ilumina em volta, mas não define a forma. **Nenhum flash de tela.**

## 4. As três intensidades (parâmetros do mesmo gerador, `INTENSITY`)

| | A — fina e precisa | B — média, expressiva | C — intensa |
|---|---|---|---|
| meia largura do canal | 0,12 stud | 0,20 | 0,28 |
| nós por desenho / ganho | 1 / ×1,8 | 2 / ×2,1 | 3 / ×2,5 |
| núcleo branco | 62% | 64% | 66% |
| secundárias / bifurcadas | 0–1 / 0 | 1–2 / 1 | 2–3 / 2 |
| arcos pequenos (soltos) | 2–3 (40%) | 3–5 (50%) | 5–7 (55%) |
| brilho | 0,10 | 0,22 | 0,34 |
| impacto | ×0,75 | ×1,0 | ×1,3 |
| arcos na face / no chão | 2 / 0 | 3 / 2 | 4 / 3 |

Não são habilidades nem níveis de poder oficiais.

## 5. Tempo (24 quadros/s) e exposições comparadas

| | No 1 | No 2 (padrão) | No 3 |
|---|---|---|---|
| pulso | 1 quadro | 2 quadros | 3 quadros |
| vazio entre pulsos | 1 | 1 | 2 |
| quebra final | 2 | 3 | 3 |

Preparação nos quadros 0–9. Superfície e resíduos até o 36.

Quadros consecutivos das três exposições (de quem lança, lente fechada; `[RENDER]`):

| | Descarga (do 1º pulso ao fim da quebra) | Quadros com o raio inteiro |
|---|---|---|
| No 1 | 7 quadros (0,29 s) | 3 |
| No 2 | 11 quadros (0,46 s) | 6 |
| No 3 | 16 quadros (0,67 s) | 9 |

Minha leitura (`[INF]`, a confirmar vendo o MP4 e no Lab):
- No 1 é o mais "agressivo", mas curto demais para ler as silhuetas na escala do jogo.
- No 3 deixa o raio presente por tempo demais e se aproxima da sensação de algo ligado ao alvo.
- **No 2 com vazio de 1 quadro** é a recomendação.

A decisão é do dono.

## 6. Prévias (`assets/Lightning/prototype/v2/out/`)

| Arquivo | Conteúdo |
|---|---|
| `abc_caster.mp4`, `abc_side.mp4` | A, B e C lado a lado, mesma câmera, distância e luz; dia em cima, noite embaixo |
| `abc_keys_caster.png`, `abc_keys_side.png` | os momentos-chave das três (linhas A, B, C) |
| `b_{caster,side,target}_{day,night}.mp4`, `b_caster_zoom_{day,night}.mp4` | intensidade B em todas as vistas |
| `b_frames_*.png` | quadros consecutivos |
| `exposure_caster.mp4` | B no 1, no 2 e no 3 |
| `v1_vs_v2_caster.mp4`, `v1_vs_v2_side.mp4` | iteração 1 à esquerda, iteração 2 B à direita, mesma cena |
| `textures2.png` | as texturas |

## 7. Técnica no Roblox (atualizada; nada `[RBX]`)

**`Beam`s encadeadas**, com estas adições:
- **Nós**: duas `Beam`s curtas cujas larguras se encontram no vértice (`Width1` largo de uma = `Width0` largo da próxima). É o losango, por largura, sem textura.
- **Borda em serra e farpas**: na textura, `LightningBand2` em `Wrap` (~1,5 stud por repetição), não na geometria.
- **Núcleo interrompido**: trocar a textura por `Beam` conforme a largura. `LightningBand2` (com núcleo) nos trechos grossos, `LightningThread2` (sem núcleo) nos fios.
- **Arcos soltos**: `Beam`s que existem por 1 quadro, fora do canal.
- **Pulsos**: `Enabled` falso no quadro vazio; ou mover todos os `Attachment`s para fora. Nada liga a mão ao alvo.

**Preparação**: billboard ou partícula com `LightningCrackle2` (4×4, 8 desenhos × 2 células) na frente da palma.

**Impacto**:
- billboard com `LightningShards2` (4×4: 0, 1, 2, 3, 3, 4, 4, 5, 5 e células vazias);
- arcos de superfície em `Beam`s curvas, na face do alvo e no chão.

**Brilho**: `LightningGlow2` somado (`LightEmission` 1 só nele) com opacidade baixa nos nós e no impacto, mais `PointLight` em pulsos. Nunca flash de tela.

**Custo a medir no Lab**: canal com nós (~20 `Beam`s), secundárias (~10), arcos pequenos (~5 por quadro), superfície (~5); redesenho a 12–24 Hz.

## 8. Só do raio × reutilizável (acréscimos desta iteração)

**Só do raio**:
- pulsos com quadro vazio entre eles (anti-"cabo");
- arcos que se soltam do canal;
- estrela de energia nos nós;
- borda em serra com farpas.

**Reutilizável**:
- **Diferença extrema de espessura para dar profundidade** na câmera dominante (fino perto, forte longe) `[LIVRO p.252]`: qualquer efeito longo.
- **Contorno anguloso com mitra + contorno escuro por dilatação**: qualquer forma de luz chapada.
- **Linhas interrompidas para dar energia** `[LIVRO p.250]`: cargas de qualquer elemento.
- **Lascas espalhadas na dissipação** `[LIVRO p.255]`: impactos de luz, gelo, escuridão.

## 9. Limitações
- **O mock-up desenha a geometria; o Roblox desenhará `Beam`s com textura.** A borda em serra do jogo vem da textura `Wrap`, que pode esticar ou se repetir de forma visível.
- As estrelas de 4 pontas nos nós foram escritas (`flare_pieces`) **e não usadas** no demonstrador: num teste rápido, viravam clichê de "brilho". Ficam para o Lab, se o dono quiser.
- Um golpe (semente 11), um alvo, 26 studs. A cor ciano é só a do estudo: a cor é parâmetro.
- O halo somado do mock-up é mais macio que o de um billboard do Roblox, e não há bloom.

## 10. Avaliação do dono (2026-11-16) e o que foi feito com ela
**Decisão**: direção preliminar aprovada, para validar no Roblox. Sem terceira rodada de renders externos.

**Preferências** (viram os padrões do Lab):
- **A**: descargas menores, precisas, secundárias;
- **B**: configuração inicial de uma skill comum (padrão do efeito);
- **C**: a favorita, para descargas de alta intensidade;
- **exposição no 2** como configuração inicial (padrão do efeito).

**Problemas menores registrados** e como a implementação do Lab trata cada um (só código e texturas; **o resultado é `TESTE MANUAL`**, ninguém viu ainda):

| Problema | Tratamento (`src/client/Vfx/Effects/LightningStudy/`) |
|---|---|
| Pontas dos segmentos retas e cortadas | Toda ponta livre (ramo, perna, arco pequeno, arco de superfície) termina com largura 0 (`Bolt.luau`). Nas juntas, cada `Beam` passa um pouco do vértice (`JOINT_OVERLAP`), o que fecha o lado de fora da virada e deixa uma farpa curta |
| Nós parecem triângulos artificiais | `Bolt.localize` põe um **ombro** (82% do nó) colado a cada lado do nó antes do fio: o nó vira um losango curto de lados quebrados, não um triângulo comprido |
| Preparação pequena na câmera de gameplay | Flipbook da carga com 4,2 studs (era 2,6), arcos em volta da mão até 1,2 stud, brilho local crescente e um nó na mão nos últimos quadros |
| Trecho inicial do canal reto demais | O primeiro trecho tem 5–10% do caminho e o vértice seguinte é sempre uma virada em V (`earlyTurn`) |
| Impacto poderia ter mais força | Explosão 7 studs × intensidade (era 6,4), um "chute" de tamanho no quadro em que cada pulso chega (×1,3 / ×1,12 / ×1,2), faíscas no pulso 1 e no 3, luz do alvo em pulsos |

