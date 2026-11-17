# Fire

Elemento do jogo: Fire (maior dano; combustão e queimadura). Vertente: Lightning (`Lightning.md`).
**Aberto em 2026-11-16 (iteração C)**: Yoshida p. 27, 29, 33, 35, 42, 44, 261, 265-273, 275, 277; clipe 05 de FS-12 @0,6, @10,9, @13,6, @14,45; clipe 04 de FS-08 @13,2 e de FS-10 @45,4 (12 quadros consecutivos cada).
**Aberto de fato em 2026-11-16**: clipe 05 de FS-12 inteiro, um quadro por segundo, mais 12 quadros consecutivos em 6,0 s, 10,9 s e 15,9 s, com o quadro inteiro. **Em 2026-11-15**: Yoshida p. 4, 21, 22 (Y-TIME, Y-F04); folhas FS-12, FS-13; clipe FS-12 @5,7 s (24 quadros, só o miolo do vídeo); gravação real `fireball_v1/cast_b`. **Só texto**: guia Fire, notas de FS-09, FS-11, FS-03, FS-08. **Não aberto**: Y-F01, Y-F06, Y-F09–11, Y-S03, folhas ES-*.

> **Atenção (2026-11-16)**: as decisões da tabela "Decisões para o jogo" abaixo produziram a geração 1, cuja direção artística o dono reprovou (ícone vetorial). O estudo em quadros consecutivos mostrou que a referência é um volume sem contorno, de poucos lobos grandes, com manchas internas suaves convergindo para um foco. Vale o que está em `docs/art-production/GENERATION_2.md`; a tabela fica como registro do que não funcionou (contorno, tons por recuo, cabeça redonda com línguas em leque, sprite único alinhado ao voo).

## O que só o fogo faz
Uma massa única que **ferve**: o contorno e as regiões internas mudam muito de um desenho para o outro, mas o corpo continua reconhecível. Sobe ou é varrida para trás, solta pedaços pelas pontas e morre encolhendo. Não tem arestas (isso é gelo e raio), não escorre (água, lava), não é feita de linhas (vento).

## Observado com o quadro inteiro (2026-11-16, prevalece sobre o que vem abaixo)
Clipe 05 de FS-12 em quadros consecutivos, depois de corrigir `clip_frames.py`. Antes, a ferramenta via só o miolo do vídeo; detalhes em `GENERATION_2.md`, seção 5. `[CLIPE FS-12 @6.0, @10.9, @15.9]`

- **Bola parada**: ciclo de ~4 desenhos-chave muito diferentes, em ~0,33 s, repetidos com pequenas mudanças:
  - cúmulo de 5 lobos;
  - diagonal esticada;
  - bola compacta;
  - guarda-chuva com baía embaixo.

  Medido: mudança entre desenhos consecutivos 0,40. Confirma Yoshida p. 21.
- **Corpo amarelo chapado, sem sombreamento.**
  - Volume = silhueta lobada + 4 a 6 pétalas vermelho-alaranjadas macias, saindo de um foco fora do centro com miolo escuro.
  - Borda = halo laranja macio.
  - Soltos = borrões irregulares.
- **Arremesso e voo**: cores invertidas. Massa vermelha, núcleo quase preto, fitas amarelas em S, nítidas e de largura variável, que abraçam a massa; rastros longos em arco atrás do golpe.
- **Impacto**: campo vermelho, riscos amarelos radiais, lascas pretas angulosas.
- O amarelo tem pouco contraste com o piso claro da arena; o vermelho tem muito.

O método que aplica isto (ciclo de poses-chave, desenho chapado, impostor por ângulo) e as medições estão em `GENERATION_2.md`.

## Iteração C refinada (C2, 2026-11-16)

Detalhes em `fireball/ITERATION_C2.md` e `methods/MASSES_AND_SILHOUETTES.md`. Cada decisão abaixo corrige uma leitura errada de C.

- **Corpo**: poucas massas grandes e fundidas: 3 fluxos × 3 lobos, 1 lobo frontal, 2 fendas largas. Na vista de trás: núcleo escuro grande e duas faixas amarelas largas. `[RENDER]`
  - Formas rejeitadas e o que viravam: muitas formas pequenas (ruído); 3 bolinhas frontais (pipoca); leque torcido (catavento); núcleo visto de frente (olho).
- **Carga**: massas redondas circulando em espiral, que se fundem. As línguas em pé liam como chifres. `[RENDER]`
- **Fitas**: textura contínua em Stretch, hélice de 2,5 voltas/s. A 1 volta/s, saíam retas como um laser; os segmentos em Wrap viravam pontilhado. `[RENDER]`
- **Queima**: um fogo preso, com o calor apontando para uma raiz comum (com uma faixa clara em cada base, liam como tijolos). `[RENDER]`
- **Fumaça**: valor médio, para ler no claro e no escuro. `[RENDER]`

## Fireball V2 no Studio (2026-11-16): aprovada pelo dono

A C2 rodou no Studio com as 18 imagens publicadas, e o dono aprovou a direção artística do conjunto, com as
configurações padrão. Nada foi avaliado isoladamente. Registro, ids e parâmetros: `fireball/V2_STUDIO_RECORD.md`.

- **O que funcionou como parte do conjunto aprovado** `[RBX]`:
  - corpo em voo como impostor por ângulo: 5 linhas, folhas 4×4 de 256, linha escolhida pela câmera com histerese, giro pelo rastro. Substituiu o sprite único alinhado ao voo, que sumia na câmera de quem lança;
  - carga e resíduo numa só folha presa à palma, sem giro; o resíduo aparece só quando a bola sai;
  - duas `Trail`s contínuas em `Stretch` + `FaceCamera`, em hélice de 2,5 voltas/s, com fase 160° entre elas;
  - poucos fragmentos como partícula; todo o resto é desenho;
  - impacto como um único desenho com fogo e fumaça na mesma folha, escolhido pelo ângulo com a superfície;
  - queima como um fogo preso ao alvo, mais poucas línguas, encolhendo e terminando com um clipe próprio;
  - luzes discretas, sem textura.
- **Ainda não visto** `[INF]`: 7 linhas, atlas compacto (qualidade Low), histerese diferente da padrão, oclusão,
  impacto no chão (a vista frontal fica em pé: limitação) e celular.

## Iteração C (2026-11-16): o que a refinou

Detalhes em `fireball/ITERATION_C.md`, `methods/IMPACTS_AND_EXPLOSIONS.md` e `PRINCIPLES.md`.

- **Linguagem do voo** (a referência de perto): massa vermelha com uma "pele" amarela grossa em faixas que envolvem os lobos e se soltam em fitas em S. O núcleo é preto, nítido e irregular. `[CLIPE FS-12 @10.9]`
  - No impacto, as faixas amarelas circulam e envolvem os lobos vermelhos, e se soltam em caudas que se curvam. `[CLIPE FS-12 @13.6, @14.45]`
- **Decisão C**: o amarelo é a face de cada lobo que encontra o ar (corte de calor por lobo), e não uma borda. Fendas vermelhas seguem as linhas de fluxo: de frente viram pétalas, de lado viram faixas. Fica uma estrutura só para as duas leituras. `[RENDER]`
  - Avaliado ao lado da referência, de lado e a 135°.
  - De frente e de trás é mais fraco (ver `ITERATION_C.md`).
- **Núcleo**: na cavidade atrás da cabeça, ramificado entre as raízes das línguas, com borda nítida. Escondido pela frente quente. `[RENDER]`
- **Carga**: uma língua fina → pedaços rasgados → bola irregular, com escurecimento local. `[CLIPE FS-12 @0.6]`
  - Decisão: chamas pequenas que pegam em volta da mão, convergem e se fundem, com cadência acelerando. `[INF]`
- **Queima**: um conjunto de línguas fora de fase sobre uma base baixa. A língua única de fundo redondo foi rejeitada: lida como gota, flutuando, uma chama de emoji. `[RENDER]`
- **Fumaça do impacto**: abre buracos. Encolher em bolinhas também foi rejeitado (lidas como bolhas). `[RENDER]`, `[LIVRO p.261, p.270-275]`

## Observado nas referências (2026-11-15; os itens de clipe viam só o miolo do vídeo)

**Forma**
- Corpo arredondado e cheio, com poucas pontas longas e curvas saindo de um lado; pedaços pequenos soltos além das pontas. `[LIVRO p.22]` `[FOLHA FS-12]`
- Dois a três tons chapados, borda nítida, sem degradê. No livro: massa + regiões internas. Em Sabo: corpo amarelo, regiões internas vermelhas arredondadas e, na intensidade máxima, miolo quase preto. `[LIVRO p.22]` `[FOLHA FS-12, FS-13]`
- As regiões internas são poucas (2 a 5), grandes, arredondadas, e **mudam de lugar** a cada desenho; algumas encostam e cruzam a borda. A nota do livro: desenhá-las acompanhando a curvatura dá volume, e mais ainda quando cruzam a borda que vira para trás. `[LIVRO p.22]` `[FOLHA FS-12]`
- A silhueta do topo muda (pontas nascem, afinam, soltam um pedaço), a base redonda quase não. `[LIVRO p.22]`

**Movimento e ritmo**
- Bola de fogo parada: ciclo de 3 a 4 desenhos-chave repetidos; básico "no 2" (12 por segundo, ciclo de 0,25 s com 3 desenhos); "no 3" para lento, "no 1" para rápido. `[LIVRO p.21]`
- Fogo violento em close: ciclo de cerca de 6 desenhos em 0,25 s (no 1), cada desenho bem diferente do anterior, sem intermediário suave. `[CLIPE FS-12 @5.7]`
- No lançamento a massa **alonga na direção do golpe** e deixa fitas curvas compridas, não um rastro reto. `[FOLHA FS-13]`
- Impacto: um ou dois quadros de cor chapada cobrindo tudo com formas escuras recortadas, depois fragmentos voando. `[FOLHA FS-13]`
- Carga na palma: massa pequena junto à mão, alongada e assimétrica, fragmentos que mudam de forma. `[NOTA FS-09, FS-11]`
- Apaga das bordas para o núcleo. `[NOTA guia Fire]`

## Decisões para o jogo (todas `[INF]` até serem vistas no Studio)

| Aspecto | Decisão | Por quê |
|---|---|---|
| Massa principal | um flipbook colorido do **corpo inteiro** (cabeça redonda + línguas + pedaços soltos), não núcleo de glow com partículas em volta | é o que as três referências mostram; a V1 fazia o oposto |
| Tons | 4, de fora para dentro: contorno vermelho escuro, corpo laranja, regiões internas amarelas, miolo branco quente | hierarquia do livro, com o tom escuro por fora porque a arena é clara |
| Regiões internas | 3 a 4 crescentes amarelos que circulam dentro da cabeça e cruzam a borda | `[LIVRO p.22]`; é o que dá volume sem degradê |
| Pontas | 4 a 5 línguas curvas de comprimentos diferentes, cada uma no seu próprio ponto do ciclo; ao fim do ciclo a ponta se solta e some | assimetria + "partes desprendidas continuam a trajetória" |
| Ritmo | 12 desenhos por segundo em voo e na queimadura; 24 na explosão; a carga acelera | `[LIVRO p.21]` `[CLIPE FS-12]` |
| Ciclo | 8 desenhos por ciclo, 2 ciclos diferentes numa folha 4×4 (16 quadros = 1,33 s a 12 por segundo, mais que o voo de 1 s) | não repete à vista durante um lançamento |
| Orientação | desenhado com a cabeça embaixo e as línguas para cima; uma partícula presa ao projétil com `Orientation = VelocityParallel` e velocidade mínima para trás | a cabeça vai na frente em qualquer ângulo de câmera. **Risco**: nunca testado |
| Explosão | 2 a 3 lobos desiguais que abrem de dentro para fora e se desfazem em fiapos curvos; nada de simetria radial | `[FOLHA FS-13]`, `[NOTA guia Fire]` |
| Brilho | `LightEmission` ≤ 0,3 nas massas desenhadas (cor chapada); aditivo só em brasas e num clarão de 2 quadros | cor chapada é a identidade; aditivo sobre arena clara vira mancha |
| Partículas | só brasas (poucas, seguindo o fluxo, caindo) e um fio de fumaça escura | o resto é desenho |

## Fogo Azul (variação visual, estudo V1, 2026-11-17)

**Aberto**: folhas FS-10 e FS-05, Yoshida p. 52 (Y-F09). Kit e decisões: `bluefire/STUDY_V1.md`.

- **Observado**:
  - o azul aparece em lascas finas e angulosas, com núcleo branco e borda ciano, em volta de um contato claro;
  - depois vêm massas escuras de contorno luminoso, que se quebram. `[FOLHA FS-10]`
- **Observado**: línguas longas e chicoteadas, de borda serrilhada, saem de um ponto. `[FOLHA FS-05]`
- **Observado**: o sopro começa curto e vira uma corrente estreita na origem, com a frente rasgada e bifurcada.
  `[LIVRO p.52]`
- **Decisão**: o mesmo kit de massas da V2 (`mye_mass`/`fire_c2`) desenha o Fogo Azul, sob um perfil próprio, sem recolorir. `[INF]`
  - O perfil: lobos mais finos, entalhes mais fundos, línguas frias mordendo a face quente, compressão mais forte.
  - Os valores ficam invertidos: núcleo branco-azulado, corpo azul-celeste, face ciano-pálido e borda azul profundo.
  - Sem amarelo nem preto.
- **Decisão**: o voo é desenhado "no 1" (24/s); a concentração pulsa, com as batidas acelerando. `[INF]`
- **Decisão**: a dissipação esfria para azul-marinho com contorno ciano e se abre em buracos; não vira fumaça cinza. `[INF]`
- **Imagens da V2**: não servem tingidas, porque têm amarelo, vermelho e preto assados.
  - O tingimento só serve em máscara branca ou cinza (`EarthChips`, `EarthDust`).
- **Leitura** `[RENDER assets/BlueFire/preview]`:
  - o azul profundo da borda segura o piso claro, e à noite o ciano lê forte;
  - as camadas jovens puxam para branco-ciano, um risco de "massa branca" na corrente.
- **Erros a evitar** (do pedido do dono): gelo (facetas, ciano liso sem lobos), água (escorrer), eletricidade azul
  (traço serrilhado fino) e neon (aditivo empilhado).

## Implementação no Roblox
- **Como a V2 aprovada faz** `[RBX]`: corpo em voo, carga, impacto e fogo preso usam `Vfx/Impostor` (folha por ângulo, célula por desenho, tempo em quadros de 24 fps). `ParticleEmitter` fica só com fragmentos e línguas. As linhas abaixo descrevem a abordagem anterior por partícula e servem de registro.
- Corpo em voo e chama da queimadura: `ParticleEmitter` com flipbook `Grid4x4`, `FlipbookMode.Loop`, `FlipbookFramerate` 12, `FlipbookStartRandom` ligado para chamas múltiplas e desligado para o corpo único.
- Corpo único do projétil: emitir **uma** partícula de vida ≥ voo máximo (`castTime` não entra: o corpo nasce no `SkillProjectile`), `LockedToPart`, tamanho constante; `emitter:Clear()` no `SkillImpact`.
- Carga e explosão: flipbook `OneShot` (a folha inteira toca uma vez na vida da partícula): vida = duração do evento.
- Limites: uma textura de flipbook tem no máximo 1024×1024 (256 px por quadro em 4×4; 512 em 2×2). Um emissor = um matiz: por isso os tons são assados. Flipbook pode ser desligado pelo motor em aparelhos fracos: manter uma camada simples por baixo.

## Erros comuns (rejeitar)
- Esfera neon ou glow redondo com faíscas em volta.
- "Gotas" idênticas repetidas como línguas (defeito da V1 apontado pelo dono).
- Explosão em estrela radial simétrica (defeito da V1).
- Chama lisa a 60 quadros por segundo (parece simulação, não desenho).
- Camadas aditivas empilhadas até virar branco.
- Laranja uniforme: sem região interna que se mexe não há volume.

## Combinações
- Projétil: corpo-cometa (flipbook) + 6 a 10 brasas por segundo para trás + fio de fumaça + luz local.
- Carga: brasas convergindo (partículas) + flipbook de nascimento na palma.
- Impacto: clarão de 2 quadros (único uso aditivo) + lobos (flipbook `OneShot`) + brasas em arco caindo + anel só se a superfície for plana.
- Queimadura: línguas soltas (flipbook em `Loop`) nascendo da superfície do corpo, fase e escala variadas, 12 por segundo.

Assets que aplicam isto: `assets/VfxLibrary/` (`fire_comet`, `fire_kindle`, `fire_burst`, `flame_lick`). Plano da Fireball V2: `docs/art-production/fireball/`.
