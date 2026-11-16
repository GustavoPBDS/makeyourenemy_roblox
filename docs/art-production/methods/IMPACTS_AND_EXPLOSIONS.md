# Impactos e explosões — método reutilizável (qualquer elemento)

Estudo feito na iteração C da Fireball (2026-11-16). Primeira aplicação: `assets/VfxLibrary/prototypes/fire/phases_c.py` (`impact_fire`, `impact_smoke`), folhas `fire4_impact_a*.png`. **Nada disto foi visto no Roblox**: tudo que é decisão para o jogo é `[INF]` ou `[RENDER]` até o VFX Lab.

Marcas de evidência: as de `docs/art-production/knowledge/README.md`.

## 1. O que foi aberto

| Fonte | Páginas / trecho | Aberto de fato |
|---|---|---|
| Yoshida, Parte 5 (Smoke & Explosion, a partir da p. 260 do PDF) | 261, 265, 266, 267, 268, 269, 270, 271, 272, 273, 275, 277 | sim (página inteira lida) |
| Yoshida, ignição, extinção, erupção | 27, 29, 33, 35, 42, 44 | sim |
| Yoshida | 274 | extraída, **não lida** |
| One Piece (FS-12, clipe 05) | contato @13,6 s e @14,45 s; carga @0,6 s; bola @6,0 s; voo @10,9 s | 12 quadros consecutivos cada |
| Fire Force | FS-08 clipe 04 @13,2 s (massa); FS-10 clipe 04 @45,4 s (impacto) | 12 quadros consecutivos cada |

Os quadros e páginas ficam fora do Git (pasta de estudo temporária e `MakeYourEnemy-ArtReview/`).

## 2. Princípios encontrados

### Expansão inicial e pressão
- A força para fora dá ao fogo de uma explosão a forma de **esfera ou cúpula**. `[LIVRO p.265]`
- O primeiro desenho de uma explosão próxima é um **clarão serrilhado e espinhoso**, com estilhaços e rachaduras vermelhas. Ainda não é a bola de fogo. `[LIVRO p.270-275, desenho B-1]`
- Numa explosão distante, o clarão é um **leque de espinhos** com detritos. `[LIVRO p.266-269, desenho A-1]`
- A propulsão começa **fracamente luminosa**: o brilho máximo não vem no primeiro desenho de um jato. `[LIVRO p.277]`

### Formação e transformação das massas
- Depois do clarão vem uma **esfera distorcida**. `[LIVRO p.270-275]`
- O **amarelo é luz transmitida**: aparece onde a massa é fina ou deixa ver o interior. À medida que a fumaça engrossa, ele **recua para bolsões** cada vez menores. `[LIVRO p.270-275]`
- A fumaça forma **esferas distorcidas**: as pequenas são densas, as grandes ralas. Nunca uniformes. `[LIVRO p.261]`
- As bolas de fumaça surgem **por cima do fogo, como frutas numa árvore**, depois o cercam; o fogo recua para a base e a fumaça se enrola devagar. Cada bola deve ser diferente. `[LIVRO p.266-269]`
- No fim, as bolas de fumaça ficam maiores, como **bolhas ampliadas**. `[LIVRO p.270-275]`

### Assimetria, direção e a "mentira" dirigida
- Uma explosão desenhada pode mentir na direção que convém à cena (a fumaça a favor da composição, não da física). `[LIVRO p.270-275]`
- O contato de One Piece: faixas amarelas grossas que circulam e envolvem os lobos vermelhos, soltando-se em caudas que se curvam. `[CLIPE FS-12 @13.6, @14.45]`
- A nuvem secundária (poeira, detritos) chega **depois**, num plano aberto. `[CLIPE FS-12 @13.6, @14.45]`

### Fragmentação e dispersão
- Faíscas são **trajetórias** que ligam chamas, não pontos soltos. `[LIVRO p.27]`
- Erupção: uma **coroa** como a de uma pedra caindo na água; colunas serrilhadas com muitos fragmentos. `[LIVRO p.42, p.44]`
- Fire Force: massa clara partida em placas por rachaduras escuras, faíscas, onda de choque em **arco parcial** (não um anel). `[CLIPE FS-10 @45.4]`

### Velocidade do núcleo e das extremidades; tempo
- Explosões começam **"no 2"** (cada desenho dura 2 quadros de 24) e desaceleram para **"no 3"**. `[LIVRO p.265, p.27]`
- O fogo nasce e morre como um ser vivo. Na ignição, ele tremula como **papel rasgado**, anguloso, e flui de baixo para cima. `[LIVRO p.27, p.29]`
- Envelhecer leva **mais tempo** que crescer: as brasas são tenazes. `[LIVRO p.35]`
- No balanço máximo, a ponta da chama **se rasga**; ao morrer, a chama **se divide**. `[LIVRO p.33]`

### Combustão → fumaça → dissipação; espaço negativo
- A sequência combustão → fumaça → dissipação é sempre a mesma: o fogo cede o lugar, a fumaça assume e depois se abre. `[LIVRO p.266-275]`
- A dissipação é **espaço negativo**: buracos se abrem dentro da fumaça até sobrarem pedaços rasgados. **Não** é a fumaça encolhendo em bolinhas. `[LIVRO p.261, p.270-275]`, `[RENDER]` (as bolinhas foram testadas e lidas como bolhas)

## 3. Método (para um impacto de qualquer elemento)

1. **Escala primeiro.** O fogo no seu maior desenho = o raio do golpe (`blastRadius`). A compressão do primeiro desenho tem mais ou menos a largura do projétil. `[INF]`
   - Fireball: raio 6 studs, bola de ~3 studs.
2. **Quadro de referência.** `+y` = normal da superfície, `+z` = para cima (a fumaça sobe), `x` = lado. As vistas giram em torno da vertical (`phases_c.impact_view`); o "para cima" da tela é sempre o mundo.
   - Um impacto no chão (normal = para cima) precisa de outro jogo de vistas. `[INF]`
3. **Camadas separadas no tempo.**
   - **Primária**: contato e fogo, desenhos 0 a 5.
   - **Secundária**: fumaça, desenhos 2 a 11.
   - **Fragmentos**: desenhos 0 a 6.
   - **Luz**: clarão de 1 a 3 quadros, depois cai.

   Enquanto o fogo é jovem, ele fica na frente; quando a fumaça o engole, ela é desenhada por cima. `[LIVRO p.266-275]`
4. **Desenho 0, contato.** A massa achata contra a superfície numa lente clara (paleta de clarão: contraste de luminosidade breve). Tem rachaduras vermelhas e **três** espinhos de comprimentos diferentes para um lado. É um respingo, não uma estrela radial. `[LIVRO p.270-275, B-1]`, `[INF]`
5. **Expansão assimétrica.** Lobos de tamanhos diferentes (identidades fixas, com alcance e tamanho próprios) saem da superfície e correm ao longo dela. Eles se desviam para cima (o calor) e para um lado. `connect()` mantém a massa numa peça só. `[LIVRO p.265]`, `[INF]`
6. **O amarelo recua.** Ele é a face de cada lobo voltada para o centro da explosão: aparece nas fendas entre as massas. O limiar sobe a cada desenho (`_POCKETS`), e os bolsões encolhem. `[LIVRO p.270-275]`
7. **Fumaça.**
   - Cada bola nasce **em cima** do fogo, num desenho próprio.
   - Cresce e sobe; só o calor a levanta, então o deslocamento lateral é horizontal.
   - O lado de baixo, aceso pelo fogo, é quente (`hot`) enquanto houver fogo.
   - Depois **abre buracos** (`holes`), que crescem até sobrarem pedaços rasgados (borda serrilhada).

   `[LIVRO p.261, p.266-275]`
8. **Fragmentos direcionais.** Num setor, não em volta toda. Desaceleram (arrasto), caem um pouco, encolhem e esfriam (`fragment` → `ember`). `[LIVRO p.27, p.44]`, `[INF]`
9. **Tempo.** 6 desenhos "no 2", depois 6 "no 3": 30 quadros, 1,25 s (`phases_c.TIMING["impact"]`). `[LIVRO p.265]`
10. **Rejeitar**:
    - estrela radial regular;
    - anel perfeito;
    - explosão maior que o golpe;
    - fumaça que vira bolinhas;
    - amarelo cobrindo tudo depois do terceiro desenho;
    - fragmentos em volta toda.

## 3b. Quando o alvo encobre o impacto (C2, 2026-11-16)
O problema na C: parte do impacto ficava atrás do boss. O billboard era plano e estava ancorado no ponto de contato, e de lado o canto do alvo o cortava.

A correção não é ver através da parede. É compor e colocar a explosão onde ela está fisicamente. `[RENDER]`
1. **Massa para fora da superfície**: os lobos saem sobretudo ao longo da normal (componente 0,55–1,0) e por cima das bordas. O que corre rente à face é pouco; é a parte que o alvo esconde de lado, e escondê-la está certo.
2. **Âncora no centro da explosão**, não no contato. A célula é desenhada com a origem 0,32 unidade à frente da parede. O jogo põe essa origem em contato + normal × 2,13 studs, a profundidade que o fogo tem.
   - Visto de frente, nada muda.
   - Visto de lado, o sprite está onde a massa está, e o que fica atrás do alvo é o que está atrás dele.
3. **Fumaça que sobe acima do alvo**: o que lê por cima do boss quando o fogo some.
4. **Fragmentos num setor voltado para fora**, para quem lançou e para os lados.
5. **Fumaça de valor médio** (corpo (124, 110, 114), lado de baixo aceso (198, 128, 84)): lê no piso claro e no escuro. A fumaça escura de C sumia à noite.

O raio e a intensidade não mudaram: o fogo no maior desenho = `blastRadius`.

## 4. Como cada elemento herda o método (`[INF]`, a validar por estilo)
| Elemento | Primária | Secundária | Fragmentos |
|---|---|---|---|
| Fire | fogo com bolsões de luz transmitida | fumaça escura | brasas |
| Lava (vertente de Earth) | respingo de lava em coroa `[LIVRO p.42]` | fumaça mais pesada e baixa | gotas que esfriam e escurecem |
| Earth | sem fogo; o contato é poeira e placas | nuvem de poeira que chega depois `[CLIPE FS-12 @13.6, @14.45]` | pedras angulosas que caem |
| Water | coroa de respingo `[LIVRO p.42]` | névoa | gotas |
| Darkness / Light | massa que suga ou explode em placas `[CLIPE FS-10 @45.4]` | vazio que se fecha | estilhaços de luz ou de sombra |

## 5. Ferramentas
- `assets/VfxLibrary/lib/mye_mass.py`:
  - `holes` (espaço negativo);
  - `basis` (vistas cujo "para cima" não é o fluxo);
  - `render_layers` (camadas de trás para frente);
  - `transform`, `mix` (paletas entre dois estados).
- `assets/VfxLibrary/prototypes/fire/phases_c.py`: `impact_fire`, `impact_smoke`, `impact_view`, `IMPACT_WINDOW`.
- Prévia na escala do jogo: `prototypes/fire/scene_c.py` (luz do clarão, impacto no boss).
