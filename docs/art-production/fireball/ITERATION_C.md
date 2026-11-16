# Fireball — Iteração C (protótipo para avaliação do dono)

**Status (2026-11-16)**: protótipo completo de todas as fases, **não aprovado artisticamente** e **não implementado**.
- A Fireball V1, as animações e o gameplay não mudaram. Nada foi registrado em `Config/VfxAssets` nem publicado.
- **Nada foi visto no Roblox Studio.** Os testes passarem e as métricas chegarem perto da referência **não** provam qualidade artística: a decisão é do dono, olhando as prévias.

Antes, leia:
- `docs/art-production/GENERATION_2.md` (método, iterações A e B);
- `knowledge/Fire.md`.

Métodos que nasceram aqui:
- `methods/IMPOSTOR.md`;
- `methods/IMPACTS_AND_EXPLOSIONS.md`;
- `../PRINCIPLES.md`.

## 1. O pedido e o que C fez com cada item

| Crítica do dono à B | O que C faz | Situação |
|---|---|---|
| Idle: flores, manchas de tinta, nuvens; arredondado; poucas rupturas | Línguas de comprimentos diferentes com espaço entre elas, que dão baías fundas. Pontas afinadas. Borda com entalhes só onde rasga. Fragmentos que se soltam de verdade. A carga não é mais uma bola parada (seção 4) | corrigido de lado e a 45–135°; de frente ainda lembra um bolo de pipoca |
| Núcleo como mancha desfocada | Regiões escuras nítidas, ramificadas, na cavidade atrás da cabeça. Encolhem, esticam e se dividem com o corpo | corrigido; de trás ainda lê como "buraco" no centro |
| Regiões internas sem movimento / pétalas sem circulação | Corte de calor por lobo e fendas vermelhas ao longo das linhas de fluxo. Os lobos circulam (nascem na frente, viajam, se soltam) e o corpo gira 30° por desenho | corrigido de lado; a circulação aparece entre desenhos |
| Corpo de voo chapado demais | Três tons em lugar de dois: frente quente, corpo, cauda mais escura. Cada lobo mostra uma face quente, e isso dá volume sem degradê | corrigido |
| Centro escuro concentrado demais | O núcleo ficou menor, alongado e ramificado | corrigido |
| Borda amarela contornando | Não existe mais borda amarela. O amarelo é face, nunca silhueta: as faixas somem perto do contorno | corrigido |
| Ganchos finos | As fitas em S desenhadas na célula liam como ganchos e foram retiradas. As fitas são `Trail`s no mundo | corrigido na célula; a fita no mundo depende do Roblox |
| Direção só pela rotação do sprite | Frente redonda e quente, cauda rasgada e escura, fendas e faces quentes apontando para o mesmo lado. A direção se lê na célula sem girá-la | corrigido de lado; de trás a forma é compacta e a direção vem dos `Trail`s e fragmentos |
| Impostor: mancha vermelha flutuante, pouca velocidade, fitas curtas | No mundo: `Trail`s em hélice com fita interrompida, fragmentos deixados para trás que esfriam, luz própria | parcial: precisa do VFX Lab |
| Cinco perspectivas = mesmo fenômeno e instante | Tudo é definido em 3D, numa janela única. O ruído das bordas é ancorado na matéria | corrigido `[RENDER]` |
| Transição na rotação contínua | Erro de troca medido por número de linhas. Histerese, troca só na mudança de desenho. Vídeo de rotação | medido; recomendação na seção 5 |
| Na escala do jogo, um objeto vermelho pequeno | Sem aumentar a bola: alongamento direcional, fitas, fragmentos, rastro interrompido, contraste interno, dissipação atrás | parcial (seção 7) |
| Fases restantes | Carga, lançamento, resíduo, impacto, queima | protótipos (seção 4) |

## 2. O corpo C (voo): `prototypes/fire/fire_c.py`

- **Cabeça**: lobo principal oblato, comprimido pelo empurrão (cruzado 0,41–0,47, longitudinal 0,32–0,38). Tem três lobos frontais de tamanhos diferentes que fervem a cada desenho.
- **Quatro fluxos**:
  - tamanhos `[1, 0,84, 0,7, 0,92]`, comprimentos `[1, 0,82, 0,64, 0,5]` e abertura `[0,55, 0,42, 0,2, 0,12]`, embaralhados por semente;
  - 4 lobos por fluxo, mais um lobo de ponta longo, que faz a língua terminar em ponta;
  - o lobo nasce pequeno na lateral da frente, cresce, viaja para trás num espiral (`twist`), afina e alonga;
  - na ponta, se solta e vira fragmento: amarelo, depois `ember`, voando para trás por 2 a 3 desenhos.
- **Ciclo**: `compress → stretch → rupture → recover`, os papéis da B.
  - Em `stretch`, a língua que vai romper se alonga e forma um **pescoço** (o que vai romper).
  - Em `rupture`, a ponta se solta e o núcleo se divide.
  - Em `recover`, a peça rasgada vira dois fragmentos mais atrás.
  - Uma língua diferente rompe em cada ciclo.
  - Giro de 30° por desenho: os três ciclos mostram silhuetas diferentes, e o laço fecha em 360°. 12 desenhos a 12 por segundo.
- **Aparência** (`lib/mye_mass.py`, paleta `FLIGHT`):
  - corte de calor por lobo, `above 0,12`, borda que escorre no sentido do fluxo (`grain`) com pequenos entalhes vermelhos (`tear`);
  - `shade` na parte de trás;
  - 4 fendas vermelhas agrupadas (espalhadas por igual viravam flor) e curvas;
  - núcleo de 3 lobos visível onde há pouco corpo na frente (`core_depth 0,4`), com borda nítida;
  - halo estreito e laranja-claro (0,022), mais claro que o corpo, para não virar sombra no piso claro.
- **Janela única** `(-1,5, 1,5, -1,0, 2,0)` para todos os ângulos. Âncora (cabeça) no pixel (128, 171) de 256. Escala da prévia: 2,2 studs por unidade, como a B e a geração 1: bola de ~3 studs, célula de 6,6 studs.

## 3. B × C, diferença por diferença

| | B | C |
|---|---|---|
| Modelo | poses-chave de 7 lobos por desenho | fenômeno contínuo (lobos que circulam) com papéis de pose por cima |
| Volume | silhueta + pétalas de um foco | corte de calor por lobo + fendas no fluxo + cauda mais escura |
| Amarelo em voo | borda assimétrica e fitas na célula | faces voltadas para o ar; nenhuma borda |
| Núcleo | elipse escura macia no foco | regiões nítidas e ramificadas na cavidade, que se dividem na ruptura |
| Bordas | todas redondas, com tremor | redondas na frente, entalhadas para trás |
| Pontas | arredondadas | afinadas e rasgadas |
| Fragmentos | bolinhas soltas aleatórias | pontas que se soltam, com origem e trajetória |
| Fitas | na célula (ganchos) | `Trail`s em hélice no mundo, textura interrompida |
| Mesmo instante entre ângulos | lobos sim, detalhes 2D não | tudo em 3D, ruído ancorado |
| Fases | só voo e bola parada | carga, lançamento, resíduo, voo, impacto, queima |
| Impostor | 5 linhas, mais próxima | erro medido; 5 ou 7 linhas; histerese; vídeo de rotação |

## 4. Fases: `prototypes/fire/phases_c.py`

Tempos em quadros de 24 por segundo (`TIMING`). Os números do jogo vêm de `Config/Abilities`:
- `castTime` 0,45;
- `speed` 70;
- `spawnOffset` 2;
- `blastRadius` 6;
- queimadura de 3 s.

- **Carga** (8 desenhos, pausas 2,2,2,1,1,1,1,1 = 11 quadros = 0,46 s), na mão, vista de lado. Chamas pequenas pegam em volta da mão: rasgadas, em momentos diferentes. Elas se inclinam para dentro, convergem e são engolidas por uma massa que surge no desenho 3 e cresce irregular e instável, com faíscas a partir do desenho 5. A cadência acelera. A luz cresce de 0,12 a 0,52. `[CLIPE FS-12 @0.6]`, `[LIVRO p.29]`, `[INF]`
- **Lançamento** (3 desenhos, 1 quadro cada, nos 5 ângulos):
  1. comprimido, com as cores da bola parada;
  2. liberado: cabeça à frente, corpo esticado para a mão, cor no meio do caminho;
  3. entrada no ciclo de voo (desenho 4).
- **Resíduo na mão** (6 desenhos, pausas 2,2,2,3,3,3): três chamas que encolhem, se dividem e soltam a ponta. Separam visualmente a mão do projétil que partiu.
- **Voo no mundo** (`scene_c.py`):
  - dois `Trail`s em anexos que giram em hélice atrás da cabeça (uma volta por segundo, raios de 0,75 e 0,55 studs);
  - vida de 0,2 s (14 studs a 70 studs/s, proporcional à velocidade);
  - largura de 1,1 a 0,17 studs; cor amarela → vermelho escuro; transparência crescente;
  - textura `fire4_trail.png` em `Wrap` (6 studs por repetição): três segmentos com vãos, o que faz o rastro interrompido;
  - fragmentos emitidos da cauda com velocidade quase nula (ficam para trás), 0,25–0,45 s, encolhendo e esfriando;
  - `PointLight` piscando em 7,3 e 13,1 Hz: uma cadência que não é a do desenho.
- **Impacto** (12 desenhos, 6 "no 2" e 6 "no 3" = 1,25 s; vistas 0, 45 e 90° em volta da vertical; método completo em `methods/IMPACTS_AND_EXPLOSIONS.md`):
  1. contato: lente clara com rachaduras e três espinhos para um lado;
  2. expansão assimétrica;
  3. amarelo recuando para bolsões;
  4. fumaça nascendo em cima e engolindo o fogo;
  5. buracos que abrem a fumaça.

  Na escala do jogo, o fogo no seu maior desenho tem o raio do golpe (6 studs).
- **Queima** (10 desenhos, 16 células com as pausas embutidas: crescimento em 3 células, pico e morte em 13). Uma língua principal e duas menores fora de fase, sobre uma base baixa. A ponta se rasga no balanço máximo, a língua se divide, encolhe e vira brasa. Duas variantes. Na prévia:
  - emissão decrescente (15 → 1,5 por segundo em 3 s);
  - vida de 0,7–1,0 s;
  - tamanho de 2,6–3,8 studs;
  - inclinação de ±12°;
  - subida de 0,8–1,6 studs/s;
  - 80% na face atingida, perto do impacto, e 20% no topo.

## 5. Impostor (resumo de `methods/IMPOSTOR.md`)

Erro de forma na troca de linha:

| Linhas | Erro médio | Erro máximo |
|---|---|---|
| 5 | 0,13 | 0,39 |
| 7 densas perto do eixo (0, 15, 32, 55, 90, 135, 165) | 0,10 | 0,29 |

A mudança entre desenhos é 0,37.

O erro se concentra a 0–30° do eixo, a câmera de quem lança: 0,19 com 5 linhas, 0,07 com 7 densas.

Histerese de 6–8° e troca só na mudança de desenho: uma câmera oscilando sobre a fronteira passa de 3 trocas/s para 0.

**Recomendação para o VFX Lab**: comparar 5 linhas (atlas de 128 px, 60 células) com 7 densas (7 folhas de 256 px), as duas com histerese.

## 6. Validação

### Métricas (`form_metrics.py`, mesmas condições para todos; 128 px; maior massa com buracos fechados)

| Conjunto | Solidez | Simetria | Mudança | Manchas | Alongamento |
|---|---|---|---|---|---|
| Referência (FS-12 @6,0, bola parada) | 0,82 | 0,73 | 0,40 | 0,19 | 0,75 |
| Geração 1 (cometa) | 0,84 | 0,79 | 0,18 | 0,02 | 0,62 |
| Iteração A (lado) | 0,78 | 0,67 | 0,19 | 0,24 | 0,53 |
| B parada 90° | 0,88 | 0,76 | 0,42 | 0,22 | 0,66 |
| B voo 0° / 90° | 0,86 / 0,79 | 0,76 / 0,73 | 0,39 / 0,44 | 0,27 / 0,24 | 0,74 / 0,66 |
| **C voo 0°** | 0,86 | 0,75 | 0,32 | 0,24 | 0,83 |
| **C voo 45°** | 0,74 | 0,67 | 0,41 | 0,37 | 0,78 |
| **C voo 90°** | 0,71 | 0,67 | 0,40 | 0,19 | 0,74 |
| **C voo 135°** | 0,73 | 0,66 | 0,39 | 0,30 | 0,78 |
| **C voo 180°** | 0,86 | 0,75 | 0,32 | 0,21 | 0,83 |
| C carga | 0,79 | 0,67 | 0,48 | 0,08 | 0,73 |
| C queima | 0,73 | 0,65 | 0,21 | 0,07 | 0,72 |

Leitura das métricas:
- **De lado e oblíquo**, C tem mais concavidade que a referência e que a B (solidez 0,71–0,74), menos simetria (0,66–0,67) e a mesma mudança entre desenhos (0,40).
- **De trás e de frente**, C é compacta e muda menos (0,32): é o ponto fraco, porque é justamente a câmera de quem lança.
- O alongamento da célula de lado (0,74) **não é maior** que o da B. A abertura das línguas alarga a cauda, e o alongamento do conjunto vem do mundo (`Trail`s, fragmentos).

Os números só dizem que a forma está na faixa da referência. **Não dizem que é bonita.**

### Visto em imagem estática `[RENDER]`
- De lado e a 45–135°, C lê como chama em movimento:
  - frente quente;
  - faixas vermelhas envolvendo os lobos, sobretudo a 135°, a linguagem do contato de One Piece;
  - línguas pontudas e rasgadas, baías, núcleo nítido.
- No piso claro, a 128 px, as fendas vermelhas sobre o amarelo deixam o desenho "recortado" e um pouco ruidoso. No escuro, lê melhor.
- De trás (0°): massa vermelha turbulenta, línguas abertas, núcleo ramificado. Melhor que a "mancha" da B, mas ainda uma massa compacta.
- De frente (180°): face amarela irregular com fendas curvas. Escapa da flor, mas lembra um bolo de pipoca.
- Impacto: a sequência contato → bolsões → fumaça → buracos se lê. A fumaça tardia vira pedaços rasgados.
- Queima: conjunto de línguas fora de fase, não mais uma gota.

### Visto em animação
Avaliado em **desenhos consecutivos**: as folhas, na ordem, e as folhas de quadros consecutivos da cena (`fire4_scene_frames_*.png`). Os MP4 foram gerados para o dono. Eu não os assisto: avalio quadro a quadro.
- O que cresce, o que comprime e o que rompe segue o papel do desenho. A língua com pescoço rompe no desenho seguinte, e a peça reaparece como fragmentos atrás.
- O giro de 30° por desenho torna os ciclos diferentes, sem troca aleatória.
- Na cena: a bola sai da carga, a mão fica com o resíduo, o rastro fica para trás em pedaços e o clarão dura 3 quadros. A fumaça cobre o fogo e se abre.
- **Câmera de quem lança, na escala do jogo** (`fire4_compare_flight_caster.png`): o sprite sozinho de C é uma forma pequena laranja-avermelhada, tal como os outros. A versão completa (sprite + `Trail`s + fragmentos) mostra direção e velocidade. **A leitura nessa câmera vem do mundo, não da célula.**
- **Câmera lateral**: os dois `Trail`s e os fragmentos formam duas linhas tracejadas atrás da bola. Eles se leem como rastro interrompido, mas parecem pontilhado; a fita precisa ser mais longa e mais larga.
- **Câmera do alvo** (ao lado do boss, na frente da face): a bola chega com o rastro, o clarão acende a face por 3 quadros, o fogo cobre a face e as línguas da queima sobem. Parte do impacto é cortada pelo canto do boss (risco do billboard plano).

### Depende do Roblox (VFX Lab)
Ver a seção 8. Sobretudo:
- se a bola **se lê na escala do jogo** vista de trás;
- o brilho real sob o `Lighting`;
- o comportamento da textura do `Trail`;
- a troca de célula do impostor.

## 7. Problemas corrigidos e problemas que permanecem

**Corrigidos**: os itens da seção 1 marcados como corrigidos, e mais:
- células que tocavam a borda (todas as 22 folhas limpas: `border_all.py`);
- fumaça em bolinhas;
- queima em gota;
- espinhos das fitas;
- borda amarela.

**Permanecem**:
0. **A maior diferença para a referência é de economia** (prancha `reference_vs_c.png`, fora do Git). A referência usa poucas formas grandes e simples: lobos largos, contornos amplos, faixas amarelas grossas, um núcleo preto grande. C tem muitas formas pequenas: 4 fendas, 3 lobos frontais, entalhes finos. Na célula pequena, isso vira ruído.
   - O próximo passo artístico provável é **simplificar**: menos lobos e mais largos, fendas mais largas e em menor número.
   - A referência é um close, e a comparação é de linguagem, não de escala.
1. **Vista de trás compacta**: é a câmera de quem lança, e a mudança entre desenhos ali é 0,32 contra 0,40. A direção nessa câmera depende dos `Trail`s e dos fragmentos, que só o Roblox mostra de verdade.
2. **Vista de frente "pipoca"**: os lobos frontais aparecem como bolhas amarelas.
3. **Ruído no piso claro** a 128 px: fendas e entalhes finos demais para o tamanho da célula. Pode pedir menos fendas ou fendas mais largas.
4. **O lançamento comprimido** (célula 0) é uma lâmina achatada de lado. Funciona em 1 quadro, mas é estranho parado.
5. **Rastro**: na cena, os segmentos da fita interrompida ficam curtos e finos e parecem tracejado. A largura e o comprimento da repetição precisam de ajuste no Lab.
6. **Impacto visto de lado**: parte dele fica atrás do boss (o billboard é plano). No Roblox, o mesmo vale para partículas grandes, e o remédio provável é deslocá-lo para a câmera (`ZOffset`).
7. **Paleta da carga** (amarelo-branco quente na base) ainda pouco testada contra a referência de carga.
8. **Fumaça no fundo escuro**: o cinza-arroxeado escuro quase some à noite (`compare_phases_c.png`, metade de baixo). No piso claro, ela lê bem. Um tom mais claro ou um lado aceso maior resolveria a noite, mas pioraria o dia. A decisão fica para o Lab, sob o `Lighting` real.

## 8. Riscos técnicos para testar no VFX Lab

Itens repetidos de `methods/IMPOSTOR.md`, seção 5, e mais:

**`BillboardGui` do impostor**:
- troca de `ImageRectOffset` sem quadro em branco;
- rotação do `ImageLabel`;
- `LightInfluence`, `Brightness`, `AlwaysOnTop`;
- `MaxDistance`;
- tamanho em studs.

**Ordem e oclusão**: billboard × `Trail` × partículas (o mock-up ordena o `Trail` pela profundidade média).

**`Trail`**:
- qual ponta de U é a mais nova;
- `Wrap` contra `Static` para a fita ficar parada no mundo;
- `Lifetime` 0,2 s a 70 studs/s;
- anexos girando em hélice a 1 volta/s;
- o que acontece com o rastro quando a bola some (desligar o `Enabled` e deixar apagar, em vez de destruir na hora).

**Partículas**:
- fragmentos com `Speed` quase 0;
- queima com `FlipbookMode` OneShot pela vida, `Rate` decrescente, `Rotation` ±12° e duas texturas;
- flipbook de fragmento 2×2.

**Impacto**:
- billboard grande perto do boss (corte pela geometria, `ZOffset`);
- impacto no chão (normal para cima) pede outro jogo de vistas.

**`PointLight`**:
- curva do clarão (1,5 → 0,9 em 3 quadros, depois queda);
- brilho da bola e da queima.

**Desempenho**:
- vários lançadores;
- memória de 5 a 9 folhas de 1024 px contra o atlas de 128 px;
- qualidade baixa: atlas e 5 linhas, sem fragmentos.

**Integração**: quando o dono aprovar, C entra como `Looks/Fireball/v2.luau` no versionamento de looks do Lab (`content`, `docs/VFX_LAB_INTEGRATION.md`), com a V1 ativa até a troca. Nada de sistema paralelo.

## 9. Arquivos

Tudo em `assets/VfxLibrary/prototypes/fire/out/` (as iterações A e B ficam intactas):

**Folhas**:
- `fire4_flight_a{0,15,32,45,55,90,135,165,180}.png` (4×4: lançamento 0–2, voo 3–14);
- `fire4_flight_atlas.png` (8×8, 128 px, 5 linhas);
- `fire4_hand.png` (carga 0–7, resíduo 8–13);
- `fire4_impact_a{0,45,90}.png`;
- `fire4_burn.png`, `fire4_burn_b.png`;
- `fire4_trail.png`;
- `fire4_fragment.png`;
- `fire4_lobes.json`.

**Prévias animadas (MP4)**:
- `fire4_flight_views.mp4` (5 ângulos lado a lado), `fire4_launch_views.mp4`, `fire4_hand.mp4`, `fire4_impact_views.mp4`, `fire4_burn.mp4`;
- `fire4_turntable.mp4` (rotação contínua, impostor);
- `fire4_scene_{caster,side,target}_{day,night}.mp4` e `fire4_scene_caster_zoom_{day,night}.mp4` (a habilidade inteira);
- `fire4_compare_flight_{caster,side}.mp4` (gen1, A, B, C só sprite, C completa; dia em cima, noite embaixo), e as versões `.png`, com dois momentos do voo como imagens paradas;
- `fire4_compare_phases_caster.mp4` (gen1 × C, todas as fases).

**Prévias estáticas**:
- `compare_iterations_c.png`, `compare_phases_c.png`;
- `fire4_scene_strip_*.png`, `fire4_scene_frames_*.png`;
- `fire4_impostor_error.png`.

**Números**: `fire4_impostor_error.json`, `fire4_impostor_switching.json`.

**Fora do Git**:
- `C:\Users\ovats\Desktop\MakeYourEnemy-ArtReview\fireball-iteration-C\reference_vs_c.png`: as folhas da referência acima das fases de C;
- os quadros e páginas de estudo, na pasta temporária da sessão.

## 10. Para reproduzir
```
D:\Apps\blender.exe --background --python assets/VfxLibrary/prototypes/fire/make_fire_c.py
D:\Apps\blender.exe --background --python assets/VfxLibrary/prototypes/fire/impostor_c.py
D:\Apps\blender.exe --background --python assets/VfxLibrary/prototypes/fire/scene_c.py
D:\Apps\blender.exe --background --python assets/VfxLibrary/prototypes/fire/compare_c.py -- <pasta de revisão> <pasta das referências>
```
Métricas: `form_metrics.py` com `--first 3 --count 12` para as folhas de voo de C.
