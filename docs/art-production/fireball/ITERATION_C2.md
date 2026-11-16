# Fireball — Iteração C refinada ("C2"), a preparação artística da V2 experimental

**Status (2026-11-16)**: última rodada de refinamento fora do Roblox. Os assets de publicação estão prontos em `assets/Fireball/v2/publish/`, e o contrato técnico em `V2_ASSET_CONTRACT.md`. **Implementada como `Looks/Fireball/v2` e com a direção artística aprovada pelo dono no Studio** (registro: `V2_STUDIO_RECORD.md`).
- **Nada foi publicado, nada foi visto no Roblox Studio** e a V2 não foi implementada.
- A Fireball V1, o dano, o cooldown, o `castTime`, as hitboxes, as animações e o gameplay não mudaram.
- A iteração C fica intacta e reproduzível: `fire_c.py`, `phases_c.py`, saídas `fire4_*`.
- O próximo refinamento sai dos resultados no VFX Lab.

Antes, leia `ITERATION_C.md`, `methods/MASSES_AND_SILHOUETTES.md` e `../PRINCIPLES.md`.

## 1. O que o dono apontou em C e o que C2 fez

| Problema | Mudança em C2 | Onde ver |
|---|---|---|
| Excesso de formas pequenas | 3 fluxos × 3 lobos maiores e mais fundidos; 1 lobo frontal; 2 fendas largas; sem entalhes na borda quente; entalhe traseiro raso; halo menor | `fire5_c_vs_c2.png`, linhas 1–6 |
| Carga com chifres | Massas pequenas e redondas circulam em espiral em volta da mão, com a chama curta varrida pelo próprio movimento. Elas se aproximam, se ligam e se fundem na bola, cujas línguas são curtas. Faces quentes viradas para a mão. Mesmo `castTime` | `fire5_hand.mp4`; `fire5_c_vs_c2.png`, linhas 7–8 |
| Vista frontal = pipoca | Uma face quente só, com duas fendas largas; os brotos dos fluxos ficam dentro da cabeça (`REACH_FRONT`). O núcleo **não** aparece através da frente (`core_behind`; antes virava um "olho") | `FireballV2FlightA180.png` |
| Vista traseira compacta | Núcleo maior e nítido; menos torção e abertura (era um catavento). **Duas faixas amarelas largas** envolvem o corpo e passam por trás das línguas. A direção vem das fitas em hélice, que de trás fazem o S que envolve a massa, como na referência | `FireballV2FlightA0.png`, `fire5_scene_caster_*.mp4` |
| Rastro pontilhado | Textura contínua em **Stretch**: raiz, núcleo amarelo apontando para a bola, afinamento longo, uma quebra só perto da ponta velha. Hélice de 2,5 voltas/s com raio que respira ±25%: o S aparece. A 1 volta/s, as fitas saíam retas, como um laser | `FireballV2Trail.png`, `methods/TRAILS.md` |
| Fumaça some no escuro | Fumaça de valor médio (124, 110, 114) com o lado de baixo aceso (198, 128, 84) | `fire5_impact_views.mp4`, metade de baixo |
| Impacto encoberto pelo alvo | Lobos saindo sobretudo para fora da superfície. **Âncora no centro da explosão**, colocada 2,13 studs à frente da parede (a profundidade do fogo): o sprite está onde a massa está, sem ver através de paredes. Fumaça sobe acima do alvo | `fire5_scene_side_*.mp4`, `fire5_scene_target_*.mp4` |
| Queimadura = partículas soltas | **Um** fogo preso ao alvo: cinco línguas em fases diferentes, numa base, num laço de 12 desenhos que encolhe ao longo dos 3 s e depois morre (4 desenhos). Calor apontando para uma raiz comum (antes, a base virava "tijolos"). Mais poucas línguas soltas, cada vez mais raras | `FireballV2BurnLoop.png`, `fire5_burn.mp4` |

O raio do ataque e a intensidade não mudaram: o fogo no seu maior desenho = `blastRadius` 6. Não foi acrescentado glow, bloom nem partícula.

## 2. Corpo C2: `prototypes/fire/fire_c2.py`

É um **perfil** do `fire_c` (`PROFILE`, aplicado só durante a chamada; o `fire_c` não muda). Parâmetros:
- `LOBES_PER_STREAM` 3, `FRONT_LOBES` 1, `GAPS` 2;
- `LOBE_RADIUS` 0,37, `GAP_WIDTH` (0,2; 0,3), `GAP_START` (26°, 48°);
- `CONNECT_TOUCH` 0,9, `JAG_AMOUNT` 0,032;
- `CORE_DEPTH` 0,75, `CORE_SCALE` 1,45, `CORE_BEHIND` 0,12, `REACH_FRONT` 0,72;
- calor sem rasgos.

**Fluxos** (3):
- tamanho (1,0; 0,84; 0,72), comprimento (1,0; 0,76; 0,55), abertura (0,4; 0,24; 0,1);
- torção 0,4–0,55 (C: 0,75–1,0).

**Papéis com mais contraste que em C**: comprimir 0,78 ↔ esticar 1,42 (C: 0,95 ↔ 1,42), com a cabeça mais achatada na compressão. Sem isso, a mudança entre desenhos caía de 0,40 para 0,33: menos massas pedem transformações maiores.

**Faixas amarelas**:
- 2, largura 0,3 × tamanho do fluxo na frente;
- correm 32° para trás da crista de cada língua, para serem vistas de trás.

**Janela do voo**: `(-2, 2, -2, 2)`, centrada na cabeça. O sprite gira em torno do próprio centro, e a âncora é o centro (`methods/IMPOSTOR.md` §4b). Escala do jogo: 2,2 studs por unidade, como B e C; célula de 8,8 studs.

## 3. Fases: `prototypes/fire/phases_c2.py`

| Fase | Desenhos e tempo | O que muda em relação a C |
|---|---|---|
| Carga | 8 desenhos, pausas 2,2,2,1,1,1,1,1 (0,46 s) | massas redondas em espiral que se fundem (`fire_mass`); bola de línguas curtas |
| Resíduo | 6 desenhos, pausas 2,2,2,3,3,3 | pequenas massas que sobem, encolhem e se rasgam |
| Lançamento | 3 desenhos de 1 quadro | o mesmo de C, com a bola C2 e o estiramento mais curto |
| Impacto | 12 desenhos, 6 "no 2" e 6 "no 3" (1,25 s) | identidades para fora da superfície (`_forward_identities`); âncora no centro (`IMPACT_CENTRE` 0,32); fumaça de valor médio |
| Queima | laço de 12 "no 2" + fim de 4 (2,2,3,3); línguas soltas: 10 desenhos em 16 células | fogo preso único (`burn_loop`, `burn_end`); línguas de C com halo menor |

## 4. Validação

### Métricas (`form_metrics.py`, mesmas condições; referência medida antes, FS-12 @6,0)

| | Solidez | Simetria | Mudança | Manchas | Alongamento |
|---|---|---|---|---|---|
| Referência (bola parada) | 0,82 | 0,73 | 0,40 | 0,19 | 0,75 |
| C de trás (0°) | 0,86 | 0,75 | 0,32 | 0,24 | 0,83 |
| **C2 de trás (0°)** | 0,88 | 0,79 | 0,31 | 0,22 | 0,91 |
| C de lado (90°) | 0,71 | 0,67 | 0,40 | 0,19 | 0,74 |
| **C2 de lado (90°)** | 0,78 | 0,64 | 0,39 | 0,30 | 0,60 (0,42–0,86) |
| C de frente (180°) | 0,86 | 0,75 | 0,32 | 0,21 | 0,83 |
| **C2 de frente (180°)** | 0,88 | 0,80 | 0,31 | 0,18 | 0,91 |
| C carga | 0,79 | 0,67 | 0,48 | 0,08 | 0,73 |
| **C2 carga** | 0,92 | 0,80 | 0,37 | 0,04 | 0,61 |
| C queima (línguas) | 0,73 | 0,65 | 0,21 | 0,07 | 0,72 |
| **C2 fogo preso** | 0,61 | 0,55 | 0,25 | 0,01 | 0,60 |

Medido nos arquivos finais de `publish/`.

Leitura:
- **De lado**, C2 ficou mais perto da referência em solidez (0,78) e mantém a mudança (0,39). Ficou mais alongada (0,60, com faixa larga de compressão e estiramento): direção na silhueta.
- **De trás e de frente**, C2 é mais redonda e mais simétrica: uma massa simples, que é a intenção, e a referência também é. A mudança continua baixa (0,31). Nessa vista, a vida vem do núcleo, das faixas e das fitas, não do contorno.
- Os números só dizem que a forma está na faixa da referência; **não julgam a arte**.

### Impostor (`fire5_impostor_error.json`, 6 desenhos × 13 ângulos a cada 15°)

| Linhas | Erro médio | Erro máximo | Perto do eixo (0–30°) |
|---|---|---|---|
| 5 | 0,11 (C: 0,135) | 0,32 | 0,15 (C: 0,19) |
| 7 densas | 0,08 | 0,30 | 0,01* |

A mudança entre desenhos é 0,35.

\* Otimista: a amostra a cada 15° cai em cima de linhas do conjunto de 7 (15 e quase 32). A medida de C, a cada 7,5°, deu 0,07.

Com massas maiores, a troca de linha muda menos a forma que em C.

### Visto em imagem estática `[RENDER]`
- **Corpo**: lê como poucas massas grandes. De lado: frente quente, duas ou três línguas de comprimentos diferentes, faixas amarelas largas subindo pelas línguas, núcleo escuro. De trás: massa vermelha, núcleo grande, borda amarela. De frente: face quente com duas fendas.
- **Carga** sem chifres; queima como um fogo só; impacto à frente da face do boss.
- Na prancha `fire5_c_vs_c2.png`, as células de C2 cobrem uma janela maior (centrada na cabeça) e por isso a bola parece menor. **Na cena, a escala do mundo é a mesma** (2,2 studs por unidade).

### Visto em animação
Quadros consecutivos: `fire5_scene_frames_*.png` e as folhas na ordem. Os MP4 são para o dono; eu avalio quadro a quadro.
- As fitas fazem S: de trás, envolvem a bola; de lado, ondulam e se cruzam.
- O impacto lê de lado: a massa à frente da face e a fumaça acima do alvo.
- A queima encolhe e morre como um fogo só.

### Depende do Roblox
`V2_ASSET_CONTRACT.md` §11.

## 5. Problemas que permanecem
1. **Vista de trás**: a forma muda pouco entre desenhos (0,31). Na câmera de quem lança, a vida depende das fitas e dos fragmentos, que só o Roblox mostra de verdade.
2. **Resolução**: com a janela centrada, a bola ocupa ~70 px de 256. Em close, perde detalhe; no jogo, deve bastar. É o VFX Lab que diz.
3. **De lado**, algumas poses ainda formam um "V" de duas línguas.
4. **Fogo preso**: as faixas de luz interna na base são finas e numerosas para o tamanho da célula.
5. **A fita é aproximada no mock-up** (duas camadas). Orientação de U, `FaceCamera` com anexos girando e a ordem de desenho só o Roblox responde.
6. **Impacto**: o conjunto de vistas supõe superfície vertical (a face do boss). Impacto no chão precisa de outro.
7. **Espelhamento do impacto** com `ImageRectSize` negativo: a confirmar.

## 6. Arquivos

**Para publicar** (exatamente estes 18; tabela com chaves, dimensões e uso em `V2_ASSET_CONTRACT.md` §1): `assets/Fireball/v2/publish/*.png` + `manifest.json`. `publish/reference/` não é publicado.

**Prévias** em `assets/VfxLibrary/prototypes/fire/out/`:
- `fire5_c_vs_c2_{caster,side,target}.mp4`: C à esquerda, C2 à direita, mesma cena, câmera e luz; dia em cima, noite embaixo;
- `fire5_scene_{caster,side,target}_{day,night}.mp4`, `fire5_scene_caster_zoom_{day,night}.mp4`: a habilidade inteira com os arquivos de publicação, tocados como o manifesto manda;
- `fire5_turntable.mp4`: rotação contínua (vista exata | 5 linhas com histerese de 8° | 7 linhas com histerese de 6°), claro e escuro;
- `fire5_flight_views5.mp4`, `fire5_flight_views7.mp4`, `fire5_hand.mp4`, `fire5_impact_views.mp4`, `fire5_burn.mp4`: cada folha no seu tempo;
- `fire5_c_vs_c2.png`, `fire5_scene_strip_*.png`, `fire5_scene_frames_*.png`: imagens paradas;
- `fire5_impostor_error.json`.

## 7. Para reproduzir
```
D:\Apps\blender.exe --background --python assets/VfxLibrary/prototypes/fire/make_fire_c2.py
D:\Apps\blender.exe --background --python assets/VfxLibrary/prototypes/fire/scene_c2.py
```
