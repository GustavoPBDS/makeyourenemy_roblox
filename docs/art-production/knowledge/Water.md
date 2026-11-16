# Water

Elemento do jogo: Water (cura, congelamento, dano moderado). Vertente: Ice (`Ice.md`).
**Aberto de fato em 2026-11-16**: Yoshida p. 126 (Y-W08); folha KA-10. **Só texto**: guia Water, notas de KA-02, KA-03, KA-07, KA-15. **Não aberto**: Y-W02, Y-W04 (respingos), restante de Y-W08; demais folhas KA.

## O que só a água faz
É uma massa **contínua e conectada** que obedece a um gesto: fitas e volumes de contorno redondo, com a ponta enrolando em gancho. Quando se parte, vira contas redondas, nunca farpas. O branco não é brilho: é espuma na crista e reflexo.

## Observado
- Braço de água: corpo azul-acinzentado translúcido, linha branca na borda, riscos brancos internos paralelos ao fluxo, ponta enrolada em espiral. `[FOLHA KA-10]`
- Onda grande: crista de espuma branca quebrada em blocos irregulares e angulosos; corpo escuro por baixo. `[FOLHA KA-10]`
- Volumes parados (bolha, massa): bolas ligadas umas às outras, com reflexos brancos ovais alongados. `[FOLHA KA-10]`
- Fita em movimento: corpo azul escuro, espuma só na borda da frente, riscos curvos por dentro seguindo a direção. `[FOLHA KA-10]`
- A magia de água começa como um respingo pequeno "que se faz crescer" (coroa em Y com gotas). `[LIVRO p.126]`
- Impacto na água: coroa irregular de espuma, anéis que se achatam, gotas em arco. `[NOTA KA-02]`

## Decisões para o jogo (`[INF]`)
- **Silhueta**: curvas contínuas, largura variando devagar, pontas em gancho ou em gota. Nenhuma quina.
- **Tons**: 3 chapados: sombra azul escura, corpo azul médio, branco só em crista, risco de fluxo e reflexo oval. O branco ocupa menos de 20% da forma.
- **Movimento**: tudo segue um arco; a massa chega atrasada em relação ao gesto e passa do ponto (sobra) antes de assentar.
- **Ritmo**: 12 por segundo; crescimento lento (0,3 a 0,5 s), quebra rápida (2 a 3 desenhos), queda das gotas longa.
- **Antecipação / impacto / dissipação**: junta volume → crista cresce e curva → quebra em coroa → gotas em parábola e anel raso que se achata.
- **Partículas**: gotas redondas (não riscos), com gravidade, 6 a 12 por respingo; espuma como pedaços brancos chapados.
- **Massa**: uma só, conectada; partes se soltam nas pontas.

## Implementação no Roblox
- Fita / braço: `Beam` ou `Trail` com textura de fluxo (riscos brancos correndo, `TextureSpeed`), largura variável por `Width0/Width1`; ou mesh curva com `Texture` deslizando.
- Onda: mesh (crista enrolada) + flipbook de espuma na borda.
- Respingo: flipbook `OneShot` (`splash_crown`) num plano voltado para a câmera + gotas em partículas.
- Translucidez: `Transparency` 0,15 a 0,35 no corpo; a espuma opaca.
- Limites: sem refração nem shader; "molhado" tem de vir de desenho (reflexos ovais). `Beam` não colide nem dobra sozinha: a curva vem dos `Attachment`s (`CurveSize`).

## Erros comuns
Chama azul; esfera transparente parada; fumaça azul ou chuva de partículas sem massa; respingo que cobre o alvo; branco demais (vira gelo ou luz).

## Combinações
- Cura em área (Healing Wave): anel raso que converge + respingos pequenos subindo dos aliados + gotas que sobem devagar.
- Golpe de água: fita na mão (`Beam` com fluxo) → `splash_crown` no contato → gotas em arco.

Asset: `assets/VfxLibrary` → `splash_crown`.
