# Earth

Elemento do jogo: Earth (dano, proteção, barreiras, stun, explosões). Vertente: Lava (`Lava.md`).
**Aberto de fato**: folha EL-02, Yoshida p. 266 (2026-11-16); folhas LD-12 e EL-03, Yoshida p. 267 (fumaça em gomos) e p. 306 (lascas) (2026-11-17). **Só texto**: guia Earth, notas de EL-04, LD-14. **Kit e estudo V1** (malhas, atlas, A/B/C no lab; nada `[RBX]`): `docs/art-production/earth/STUDY_V1.md`.

## O que só a terra faz
**Peso.** Blocos angulosos de planos chapados que sobem com esforço, assentam com um tranco e deixam poeira. Tudo tem base no chão. É o estilo mais lento no começo e o mais seco no fim.

## Observado
- Rochas como polígonos facetados de 2 a 3 tons de cinza (plano de cima claro, lados escuros) com contorno escuro. `[FOLHA EL-02]`
- Ataque em linha: uma fileira de pontas triangulares que sobem **uma depois da outra** na direção do golpe. `[FOLHA EL-02]`
- Poeira: nuvem em gomos redondos de dois tons, rolando rente à base e avançando junto. `[FOLHA EL-02]`
- Chão rompido: placas poligonais separadas por rachaduras escuras, inclinadas. `[FOLHA EL-02]`
- Explosão pequena no chão: clarão em leque de pontas para cima e para os lados (não um círculo), com grãos escuros de detrito voando. `[LIVRO p.266]`
- Evolução do guia: rachadura → levantamento → assentamento → fragmentação. `[NOTA guia]`
- Blocos em planos chapados de 2 tons com rachaduras finas escuras sobre as faces; fragmentos de tamanhos muito diferentes (de bloco enorme a lasca); poeira baixa rolando com grãos escuros. `[FOLHA LD-12]`
- Poeira em gomos claros de 2 tons, com detritos alongados dentro, depois da massa angulosa. `[FOLHA EL-03]`
- Fumaça = gomos de tamanhos diferentes, cada um com sombra embaixo; variar cada gomo. `[LIVRO p.267]`
- Lascas longas e finas; o brilho fino e comprido dá força. `[LIVRO p.306]`

## Decisões para o jogo (`[INF]`)
- **Silhueta**: polígonos irregulares de 5 a 8 lados, sempre mais largos embaixo; conjuntos de 3 a 5 blocos de tamanhos bem diferentes.
- **Tons**: 3 planos por bloco (topo claro, face média, face escura) + contorno. Cor da rocha vem do mapa.
- **Movimento**: sobe em 0,15 a 0,25 s com easing de saída forte (dispara e freia), passa 5 a 10% do ponto e assenta. Elevações defasadas de 0,04 a 0,08 s entre blocos.
- **Ritmo**: antecipação mais longa que a dos outros estilos (rachadura e tremor de 0,2 a 0,3 s); impacto em 2 desenhos; poeira longa (0,6 a 1 s).
- **Impacto / dissipação**: leque de detrito para cima, poeira rolando para os lados, fragmentos que caem e param; nada flutua.
- **Partículas**: fragmentos angulosos (mesh pequena ou `spark_streak` curto e escuro), com gravidade forte e sem brilho; poeira em gomos (`dust_puff`), opaca na base e rala em cima.
- **Massa**: sólida, opaca, sem emissão de luz.

## Implementação no Roblox
- **Estudo V1** `[INF]`, `[RENDER]`:
  - rocha = malha low-poly de casco convexo cortado por planos (poucos planos grandes, nunca cubo nem cone);
  - um atlas por cima da `Color`: topo claro, base escura, contorno em toda aresta, brilho sob o plano de cima;
  - cor tirada do chão;
  - peso pelas curvas (sobe e freia, cai acelerando, um quique, afunda).
  - Detalhes e o que falta confirmar: `earth/STUDY_V1.md`.
- Rocha, parede, pilar: **mesh** (ou `Part`s com `Material` `Slate`/`Rock`), pivot no chão, subir por `CFrame` com tween `Back`/`Quart` `Out`; colisão e área são do servidor (Stone Wall é barreira real).
- Rachadura no chão: `Decal`/`Texture` num plano fino sobre a superfície, crescendo.
- Poeira: flipbook `OneShot` (`dust_puff`), 3 a 6 instâncias ao longo da base, `ZOffset` negativo.
- Limites: não alterar `Terrain` para efeito temporário; debris físico (`Part`s soltas) só em pequena quantidade e com `Debris`; nada de bloquear caminho permanentemente.

## Erros comuns
Cubos idênticos subindo ao mesmo tempo; rocha que surge instantânea sem antecipação; explosão de fogo para terra; poeira que encobre o alvo; fragmentos que flutuam ou brilham.

## Combinações
- Stone Wall: rachadura (decal crescendo) → 3 a 5 blocos subindo defasados → `dust_puff` na base → ao expirar, afunda com poeira curta.
- Impacto de terra: leque de fragmentos + `dust_puff` + `shock_burst` rente ao chão.

Assets: `assets/VfxLibrary` → `dust_puff`, `shock_burst`.

- **Kit V1 aprovado pelo dono no Studio em 2026-11-17** como base reutilizável `[RBX]`. Números e pendências em `earth/STUDY_V1.md` seção 6.
