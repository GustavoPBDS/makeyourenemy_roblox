# Lightning (vertente visual de Fire)

Não é um elemento do jogo: é a linguagem de eletricidade dentro de Fire. Leia também `Fire.md` só se a skill misturar chama e raio. Estudo e demonstrador: `docs/art-production/lightning/STUDY.md` (iteração 1, não aprovada: lia como cabo), **`ITERATION_2.md` (direção preliminar aprovada pelo dono em 2026-11-16)** e **`LAB_TEST.md` (implementação experimental no VFX Lab, `Effects/LightningStudy`; nada `[RBX]` até o teste do dono)**.

> **Preferências do dono (2026-11-16)**: A = descargas menores, precisas, secundárias; **B = início de uma skill comum**; **C = a favorita**, alta intensidade; **exposição no 2** para começar. Problemas menores a corrigir no Lab (não em renders): pontas retas e cortadas, nós como triângulos, preparação pequena na câmera de gameplay, início do canal reto demais, impacto com pouca força. Tratamento de cada um: `ITERATION_2.md` seção 10.

> **Iteração 2 (2026-11-16)** substitui as decisões de forma e de tempo da iteração 1 que estão abaixo:
> - **Silhueta**: formas de luz **angulosas**, com borda em serra e farpas, juntas em mitra, sem pontas redondas.
> - **Espessura**: diferenças **extremas** (`[LIVRO p.252]`): fino na mão, **nós em losango curto** nas viradas fortes a partir de 35% do caminho, fios entre eles, forte na chegada.
> - **Núcleo** branco dominante, **interrompido nos fios**.
> - **Percurso** que estala (inclinações sem correlação, viradas em V).
> - **Hierarquia**: canal > secundárias com nó próprio (bifurcadas em "pernas" no alvo) > arcos pequenos, metade **soltos** do canal, redesenhados a cada quadro.
> - **Pulsos** de 2 quadros com **1 quadro vazio** entre eles (nada liga a mão ao alvo), depois o último desenho se parte.
> - **Carga**: fragmentos **interrompidos** que se apertam (`[LIVRO p.249–250]`), sem esfera.
> - **Impacto**: cunhas angulosas que expandem em 3 desenhos no 1 e quebram em lascas (`[LIVRO p.255]`), mais arcos na face do alvo e no chão.
> - **Brilho** só local, somado com opacidade baixa.
>
> Observado para isso: `[CLIPE LT-04 @8.45]` (franjas, pulsos com quadros escuros), `[CLIPE LT-05 @18.85, @21.0]` (V, estrelas nos nós, cunhas), `[CLIPE LT-08 @14.4]` (arcos na mão). Tudo `[RENDER]`; nada `[RBX]`.

**Aberto de fato**:
- **2026-11-16, estudo Lightning**:
  - Yoshida p. 186–193 (Y-L01, Y-L02 inteiros: texto, 4 folhas de timing, desenhos B, C, D, E);
  - 24 quadros consecutivos de LT-06 @0,9 e @4,4, LT-03 @23,4, LT-02 @19,4, LT-07 @6,4 e LD-13 @5,9;
  - folhas LT-02, LT-03, LT-06, LT-07, LD-13;
  - guia Lightning e REVIEW da coleção.
- **Antes**: p. 188 e folha LT-04.

**Só texto**: notas de LT-01, LT-04, LT-05, LT-08, LD-07, LD-09. **Não aberto**: referências externas E01–E05 do guia.

## O que só o raio faz
- Aparece **inteiro num instante**: não cresce, não flui.
- É feito de **trechos retos com quebras bruscas**, em duas escalas: poucas quebras grandes e dentes pequenos.
- Nunca se repete igual de um desenho para o outro.
- Pisca e some em fração de segundo.
- Sobre uma superfície, vira **faixas onduladas grossas** que correm rente a ela.
- Não tem massa.

## Observado
**Forma**
- **Partes finas não se cruzam**: o cruzamento parece interrupção e mata o movimento. `[LIVRO p.186]`
- **Nunca reto**; ramifica como raiz ou não; a **espessura muda no caminho**; uma curva leve é aceitável. `[LIVRO p.187–188]`
- **Estilo mangá**: uma faixa que incha e afina e se divide em "pernas" perto do alvo. `[LIVRO p.191–192]`
- **Duas escalas**: trechos longos e retos, serrilhados em detalhe. `[LIVRO p.188–192]`, `[CLIPE LD-13 @5.9]`
- **No chão**, faixas grossas, onduladas e arredondadas, que mudam a cada quadro; o raio que cai é fino. `[CLIPE LD-13 @5.9]`
- **No corpo**, linhas serrilhadas que seguem o contorno, com contas brilhantes, redesenhadas a cada 1 ou 2 quadros. `[CLIPE LT-03 @23.4]`
- Canal de poucos trechos longos com ângulos fechados; núcleo branco com borda colorida. `[FOLHA LT-04]`
- No impacto, clarão rente ao chão; um quadro invertido. `[FOLHA LT-04]`

**Tempo e comportamento**
- **Formação**: nada, depois o raio inteiro. `[LIVRO p.187–188]`
  - **Realista**: 1 desenho segurado com fade.
  - **Realista com movimento**: 1, 2, 3 no 1 e o 1 segurado com fade.
  - **Mangá**: 1, 2, 3 no 2 e o 3 segurado com fade de 6 quadros (0,5 s no total).
- Os desenhos de um golpe mantêm a origem e mudam o percurso nos detalhes; um desenho seguinte pode ganhar ramos. `[LIVRO p.188–191]`
- **Intermitência**: o cenário alterna entre aceso pelo raio e luz normal a cada ~2 quadros. É local, não tela inteira. `[CLIPE LT-06 @0.9, @4.4]`
- **Preparação**: arcos curtos alternados e pontos de carga em volta do emissor. `[NOTA LT-01, LT-07]`
- **Evolução**: cargas locais → ramos preliminares → descarga curta → arcos residuais. `[NOTA guia]`
- Feixes retos longos e cruzados (LT-02 @19,4) são outra linguagem: feixe, não raio. `[CLIPE LT-02 @19.4]`

## Decisões para o jogo (`[INF]`; as marcadas `[RENDER]` foram conferidas no mock-up)

**Geometria procedural, não desenho**: hierarquia de polilinhas 3D com espessura por vértice, sorteada de novo a cada desenho (gerador de referência `assets/Lightning/prototype/lightning.py`). `[RENDER]`
- **Canal**:
  - 5–7 trechos de comprimentos desiguais;
  - deslocamentos correlacionados (não vai-e-vem);
  - uma quebra brusca por golpe;
  - dentes de ~2% do comprimento.
- **Desvio lateral limitado** (≤ 1,3 stud num raio de 26): visto de trás, o desvio não encurta e virava gancho. `[RENDER]`
- **Família**: o golpe fixa o percurso grande e a quebra; cada desenho muda os detalhes. Desenho 1 só canal, 2 com ramos, 3 mais grosso. Re-golpe mais fino no mesmo percurso.
- **Espessura**: faixa que incha e afina, grossa ao chegar e **fina ao sair do emissor** (perto da câmera de quem lança). `[RENDER]`
- **Ramos**: 1 a 3, só nas quebras, por fora, para a frente, afinando até a ponta. Testados para não cruzar.
- **Tons**: núcleo branco largo (48%), borda colorida, contorno escuro fino (o contorno segura o raio no piso claro). **A cor não faz parte da identidade** (decisão do dono, 2026-11-16): cada skill escolhe a sua. O gerador tem ciano, âmbar e violeta, e o mesmo golpe em ciano e em âmbar está nas prévias. `[RENDER]`
- **Tempo** (demonstrador, 24 quadros/s):

  | Quadros | O que acontece |
  |---|---|
  | 0–8 | preparação: arcos redesenhados a cada 2 quadros; ramos preliminares em 6–8 |
  | 9 | o raio inteiro |
  | 9–14 | 3 desenhos no 2 |
  | 15–20 | o último segurado, afinando |
  | 22–23 | re-golpe |
  | até 36 | resíduos piscando |

  Ritmo de luz: aceso, aceso, fraco.
- **Impacto**:
  - explosão angulosa assimétrica em flipbook, mais ao longo da superfície;
  - arcos curvos correndo pela face do alvo, a cada quadro e depois a cada 2;
  - faíscas retas;
  - luz em pulsos.

  Nada de estrela regular nem de tela branca. `[RENDER]`
- **Dissipação**: o canal afina e some; 2–3 arcos curtos no alvo e 1 na mão piscam e somem.

## Implementação no Roblox (Lab validado no Studio em 2026-11-17 `[STUDIO]`: `LAB_TEST.md`, desempenho em `PERFORMANCE.md`; técnica geral em `docs/ART_PIPELINE.md` 6)
> **Desempenho** `[RBX]`, medido pelo dono no Studio em 2026-11-17 com o `MYEVfxSuite` (`lightning/PERFORMANCE.md` seção 8):
> - C ×20 High: p95 79,7 → 20,7 ms;
> - C ×50 High: p95 300,6 → 34 ms, 100 descargas ativas, zero instâncias residuais.
> - Vale para o custo; a aparência ainda aguarda a avaliação artística final.
> - Técnicas reutilizáveis (pooling, Attachments compartilhados, LOD por tamanho na tela, prioridade visual, orçamento adaptativo): seção 9.

- **Canal e ramos**: `Beam`s encadeadas, uma por trecho.
  - `Segments` 1, `FaceCamera`, `Width0`/`Width1` = espessuras dos vértices.
  - `LightningBand` em `Stretch`, `LightEmission` 0, `LightInfluence` 0.
  - **Um conjunto reaproveitado**: a cada desenho, mover os `Attachment`s; não recriar.
  - Sem impostor: as `Beam`s encaram a câmera sozinhas.
- **Juntas**: `Beam`s em ângulo deixam uma cunha por fora da quebra. Estender o trecho meia largura além do vértice ou pôr uma pinta na junta. A testar.
- **Arcos em superfície**: `Beam` com `CurveSize0/1` e `LightningArc` (`Wrap`, para as contas não esticarem), sobre a normal do impacto.
- **Explosão**: billboard ou partícula única com `LightningBurst`, 4×4 OneShot (as pausas já estão nas células), ~6 studs.
- **Faíscas**: `ParticleEmitter`, `VelocityParallel`, rajada de ~12, vida 0,12–0,25 s.
- **Luz**: `PointLight` na mão e no alvo, em pulsos. Escurecer o fundo por jogador não é possível sem pós-processamento global: não fazer.
- **Coluna vertical** (raio do céu): o mesmo gerador, de cima para baixo. O flipbook `bolt_strike` da geração 1 não foi aprovado e não serve de modelo.

## Erros comuns
| Erro | Lido como |
|---|---|
| zigue-zague uniforme e permanente | — |
| `Beam` reta com textura de zigue-zague | tubo de neon `[RENDER]` |
| raio que cresce (`Trail`) | — |
| sprite plano para o raio inteiro | colapsa visto de trás `[RENDER]` |
| ramos que cruzam o canal | interrupção `[LIVRO p.186]` |
| a mesma forma em todos os pulsos | — |
| desvio lateral grande | gancho, de trás `[RENDER]` |
| começo grosso na mão | tubo na câmera `[RENDER]` |
| flash de tela inteira | — |
| glow largo para consertar desenho | — |
| raio azul liso sem contorno sobre piso claro | some |

## Combinações
- **Descarga direcional** (o demonstrador): arcos de carga → raio em 3 desenhos → explosão + arcos na superfície + faíscas → re-golpe → resíduos.
- **Corrente entre alvos**: um golpe por salto, cada um com o seu par origem/fim, em sequência curta.
- **Coluna vertical**: o mesmo gerador do céu ao chão + arcos no chão (`LD-13`).

Assets do estudo: `assets/Lightning/study/` (`LightningBand`, `LightningArc`, `LightningBurst`, `LightningSpark`). Não são para publicar.
