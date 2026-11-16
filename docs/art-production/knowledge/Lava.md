# Lava (vertente visual de Earth)

Não é um elemento do jogo: é magma e terreno incandescente dentro de Earth. Ler `Earth.md` junto quando houver rocha.
**Aberto de fato em 2026-11-16**: folha EL-15. **Só texto**: guia Lava, notas de EL-06, EL-08, EL-11. **Não aberto**: Y-F08 (erupção, p. 41–50), demais folhas EL.

## O que só a lava faz
É **espessa e gruda**. Uma massa quente com **pedaços escuros de crosta dentro**, que avança devagar, se espalha pela superfície onde cai e esfria escurecendo. É o inverso do fogo: no fogo as regiões internas são as mais claras; na lava são as mais escuras.

## Observado
- Massa laranja-avermelhada com áreas amarelas quentes e muitos blocos vermelho-escuros e pretos embutidos; contorno empelotado, irregular. `[FOLHA EL-15]`
- No impacto ela **adere** a parede e piso e se espalha junto à superfície; gotas grossas e escuras são arremessadas. `[FOLHA EL-15]`
- Ilumina o cenário em volta de laranja. `[FOLHA EL-15]`
- Poça em expansão cresce pelo contorno, com regiões claras e escuras irregulares. `[NOTA EL-08]`
- Faixa incandescente que avança no chão com fragmentos pretos. `[NOTA EL-11]`
- Disco achatado com centro escuro fragmentado e borda amarela. `[NOTA EL-06]`

## Decisões para o jogo (`[INF]`)
- **Silhueta**: empelotada, de lóbulos arredondados e grossos; pingos em gota larga. Nada pontudo, nada fino.
- **Tons**: de fora para dentro: borda vermelho escuro, corpo laranja, veios amarelos estreitos; por cima, placas de crosta quase pretas (15 a 35% da área) com fenda quente entre elas. As placas crescem com o tempo.
- **Movimento**: lento e viscoso; a borda avança e a crosta fica para trás. Jatos sobem pesados e caem em parábola curta.
- **Ritmo**: 8 por segundo ("no 3") para a massa; 12 só no instante do impacto.
- **Antecipação / impacto / dissipação**: a rocha racha e a fenda acende → rompe → a massa se esparrama colada à superfície → a crosta fecha de fora para dentro e o brilho some.
- **Partículas**: pingos grossos e escuros com gravidade forte; poucas faíscas; fumaça escura rala subindo.
- **Massa**: única, aderente, com espessura (não é decal chapado quando grande).

## Implementação no Roblox
- Poça / faixa no chão: mesh rasa ou plano com flipbook de superfície (`Texture` deslizando devagar) crescendo pelo contorno; `PointLight` laranja baixo.
- Respingo de impacto: flipbook `OneShot` (`lava_splat`) num plano **alinhado à superfície atingida** (usar a normal do `SkillImpact`), não voltado para a câmera.
- Resíduo: o mesmo plano com a textura trocada para crosta e `Transparency` subindo.
- Limites: não alterar `Terrain`; nada de colisão por decoração; limitar quantas poças vivem por jogador.

## Erros comuns
Água laranja (fluida, rápida, com respingo fino); partículas de fogo sem massa; brilho uniforme sem crosta; lava que some sem esfriar.

## Combinações
- Erupção curta: rachadura que acende (ver `Earth.md`) → jato grosso para cima → `lava_splat` na queda → crosta esfriando.
- Projétil de magma: mesh de gota com crosta + pingos atrás + `lava_splat` aderindo à superfície do impacto.

Asset: `assets/VfxLibrary` → `lava_splat`.
