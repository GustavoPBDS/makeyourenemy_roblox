# Princípios de produção de VFX — classificados pelo alcance

Consolidado nas iterações C e C2 da Fireball (2026-11-16). Cada princípio diz **até onde vale**. Detalhes e evidência:
- `GENERATION_2.md` (método e iterações);
- `fireball/ITERATION_C.md` e `fireball/ITERATION_C2.md` (o que cada uma fez);
- métodos: `methods/MASSES_AND_SILHOUETTES.md`, `methods/IMPOSTOR.md`, `methods/TRAILS.md`, `methods/IMPACTS_AND_EXPLOSIONS.md`, `methods/COMPOSITION.md`;
- contrato de assets para a integração: `fireball/V2_ASSET_CONTRACT.md`;
- `knowledge/<Estilo>.md`.

Marcas de evidência: as de `knowledge/README.md`. **Nada aqui tem `[RBX]`**: nenhum princípio foi confirmado rodando no Roblox.

## 1. Só do fogo
- **Calor por face**: cada lobo é chapado em dois tons, conforme a face. A que encontra o ar (ou o calor) é amarela, o resto vermelho. `[RENDER]`, `[INF]`
- **A chama esfria ao longo do fluxo**: frente quente, corpo vermelho, pontas e cauda num vermelho mais fundo (`shade`). `[RENDER]`
- **Vida da língua**: nasce rasgada como papel `[LIVRO p.29]`, cresce, balança, a ponta se rasga no balanço máximo e ela se divide ao morrer `[LIVRO p.33]`. Envelhecer dura mais que crescer `[LIVRO p.35]`.
- **Inversão de paleta**:
  - bola parada: corpo amarelo, pétalas vermelhas;
  - em voo: corpo vermelho, faixas amarelas, núcleo escuro.

  `[CLIPE FS-12 @6.0, @10.9]`
- **Luz transmitida**: no impacto, o amarelo aparece nas fendas entre as massas e recua para bolsões. `[LIVRO p.270-275]`
- **Carga**: chamas pequenas pegam em volta da mão, convergem e se fundem numa massa irregular. Não é uma esfera que cresce. `[CLIPE FS-12 @0.6]`, `[LIVRO p.29]`

## 2. Reutilizáveis por outros elementos de massa (água, lava, fumaça, escuridão)
- **Poucas massas grandes, transformações grandes** (C2, `methods/MASSES_AND_SILHOUETTES.md`). Complexidade artística ≠ quantidade de detalhe. O que não se lê numa célula de 64 px é ruído: **une-se**, não se apaga. `[RENDER]`
- **A vista dominante decide a massa** (para a Fireball, a de trás). Formas que lembram outra coisa (catavento, chifres, pipoca, olho, gota de emoji, tijolos) se corrigem na estrutura, não no detalhe. `[RENDER]`
- **Um fenômeno 3D, todas as vistas dele** (`mye_mass`): o desenho é definido em lobos 3D e projetado. Duas vistas do mesmo instante mostram a mesma coisa. `[RENDER]`
- **Corte de dois tons por direção**: o mesmo mecanismo do calor do fogo serve para outros elementos. `[INF]`
  - Água: luz.
  - Lava: o brilho por baixo da crosta.
  - Escuridão: a borda que absorve.
- **Fendas ao longo das linhas de fluxo**: uma única estrutura 3D gera duas leituras (`_gaps`). `[RENDER]`
  - Vista ao longo do fluxo: as pétalas que convergem da referência.
  - Vista de lado: faixas no sentido do movimento.
- **Formas internas não são sombreamento**: são regiões chapadas, com borda nítida e ondulada, que seguem a curvatura do lobo `[LIVRO p.22]`. Nada de mancha desfocada.
- **Redondo onde empurra, incisivo onde rasga**: a borda ganha entalhes (`jag`) só da metade para trás do fluxo. `[LIVRO p.29]`, `[RENDER]`
- **Concavidades**: cadeias de lobos de comprimentos diferentes, com espaço entre elas. É assim que aparecem baías e caudas bifurcadas. `[RENDER]`
  - Medido: solidez 0,71 de lado, contra 0,79 na B e 0,82 na bola parada da referência.
- **Circulação contínua sob poses-chave**: cada lobo nasce, viaja pelo seu fluxo e se solta na ponta como fragmento. Por cima disso, um ciclo de papéis (comprimir, esticar, romper, recuperar) e um giro por desenho, para os ciclos não se repetirem.
  - Assim cada fragmento tem origem, e cada silhueta leva à seguinte.
  - Mudança entre desenhos: 0,40, igual à referência.

  `[CLIPE FS-12 @6.0]`, `[RENDER]`
- **Ruído ancorado na matéria** (`frame`): entalhes e bordas andam com a massa. Não rastejam sobre ela nem são redesenhados ao acaso. `[RENDER]`
- **Espaço negativo para dissipar** (`holes`): a fumaça abre buracos até sobrarem pedaços. Ela não encolhe em bolinhas (testado: lido como bolhas). `[LIVRO p.261, p.270-275]`, `[RENDER]`
- **Cadências diferentes por camada**: `[INF]`, `[RENDER]`
  - corpo "no 2" (12 desenhos/s);
  - fendas e faixas a uma velocidade própria;
  - `Trail`s e fragmentos contínuos, no mundo;
  - luz piscando na sua própria frequência (7,3 e 13,1 Hz).
- **Ler nas duas cores de piso**: toda prévia é julgada no piso claro da arena e no escuro.

## 3. Aplicáveis a outros tipos de habilidade
- **Carga**: peças pequenas que convergem e se fundem, com instabilidade e cadência crescentes ("no 2" → "no 1") e luz local proporcional. `[INF]`
- **Lançamento**: compressão → liberação esticada → assentamento no ciclo. A cor muda em três desenhos. Na origem fica um **resíduo**: o que sobra queima até apagar, e isso separa a mão do projétil. `[INF]`
- **Impacto**: o método de `methods/IMPACTS_AND_EXPLOSIONS.md`, que vale para qualquer elemento:
  - escala pelo raio do golpe;
  - camadas separadas no tempo;
  - assimetria;
  - fragmentos direcionais;
  - "no 2" → "no 3".
- **Efeitos de estado** (queimadura e afins):
  - um ciclo de vida inteiro numa folha OneShot, com as pausas embutidas nas células (uma partícula toca as células por igual);
  - variedade por variantes, vida, tamanho e inclinação (±12°);
  - emissão decrescente.

  `[INF]`
- **Pausas embutidas nas células** sempre que o motor toca quadros por igual (flipbook de partícula). Quando um script controla o tempo, as pausas ficam no script. `[INF]`
- **Fitas** (`methods/TRAILS.md`):
  - textura em Stretch para a forma;
  - pelo menos meia volta de hélice ao longo da vida;
  - núcleo quente apontando para a fonte;
  - quebras só onde a fita já morre;
  - nunca um traço reto no eixo (laser, cometa).

  `[RENDER]`
- **Composição** (`methods/COMPOSITION.md`): um papel por componente, cadências diferentes, cada parte onde ela está fisicamente (impacto ancorado no centro da explosão, na frente da parede). `[RENDER]`

## 4. Dependentes do impostor multidirecional
Detalhe em `methods/IMPOSTOR.md`:
- janela única e âncora fixa para todas as linhas;
- giro pelo rastro projetado;
- linhas densas perto do eixo do voo (7: 0, 15, 32, 55, 90, 135, 165);
- troca só na mudança de desenho;
- histerese de 6–8°;
- nunca cross-fade.

Vale para qualquer projétil ou massa que se move, de qualquer elemento.

## 4b. Lightning (estudo, 2026-11-16; detalhes em `lightning/STUDY.md` §7)
- **Só do raio**:
  - aparece inteiro, não cresce;
  - 3 desenhos diferentes e o último segurado com fade `[LIVRO p.187–188]`;
  - serrilhado em duas escalas;
  - ramos só nas quebras e sem cruzar `[LIVRO p.186]`;
  - intermitência por pulsos de luz `[CLIPE LT-06]`.
- **Reutilizável**:
  - geometria procedural em `Beam`s encadeadas: correntes, cortes, raízes, fios. Nenhum impostor é necessário;
  - família de desenhos: percurso fixo por evento, detalhes por desenho;
  - desvio lateral limitado e ponta fina perto da câmera dominante;
  - arcos em superfície com `Beam` curva e textura de contas;
  - luz em pulsos no lugar do flash de tela.

  `[RENDER]`

## 5. Dependentes de validação no Roblox (o VFX Lab decide)
- Se o fogo **se lê na escala do jogo** na câmera de quem lança: o sprite visto de trás é compacto, e a direção depende dos `Trail`s e dos fragmentos.
- **Brilho**: `LightInfluence`, `Brightness`, `LightEmission` e as cores chapadas sob o `Lighting` de dia e de noite. O mock-up não tem bloom nem tonemapping.
- **`Trail`**:
  - orientação da textura (qual ponta de U é a mais nova);
  - comportamento de `TextureMode` `Wrap` contra `Static` (a fita interrompida deve ficar parada no mundo);
  - `WidthScale` e `Lifetime` a 70 studs/s;
  - anexos girando em hélice.
- **Partículas**:
  - flipbook OneShot pela vida (queima);
  - `Rate` decrescente;
  - `Rotation`;
  - fragmentos com velocidade quase nula, deixados para trás.
- **Ordem de desenho e oclusão** entre o billboard, os `Trail`s e as partículas.
- **Troca de célula do impostor** sem quadro em branco; rotação de `ImageLabel`.
- **Desempenho**: muitos lançadores, memória de 5 a 7 folhas de 1024 px, queda para o atlas de 128 px em qualidade baixa.
- **Curva da `PointLight`** do clarão (1 a 3 quadros) e da queima.
