# Ice (vertente visual de Water)

Não é um elemento do jogo: é a cristalização dentro de Water. Ler `Water.md` junto quando a skill tiver fase líquida (Frozen Tide).
**Aberto de fato em 2026-11-16**: folha KA-05. **Só texto**: guia Ice, notas de ES-01, ES-02, ES-05, ES-07. **Livro**: não há capítulo de gelo (Y-S08, vidro, e Y-A04, nevasca, são só analogias e não foram abertos).

## O que só o gelo faz
**Arestas retas e faces.** Cresce em pontas a partir de uma base, em degraus, e depois fica imóvel; quando acaba, racha e estilhaça. É o único estilo rígido: nada nele ondula.

## Observado
- Feixe de agulhas retas (triângulos compridos) de alturas e inclinações diferentes abrindo a partir de uma base comum. `[FOLHA KA-05]`
- Três tons chapados de azul; cada agulha é dividida ao comprido por uma aresta dura: um lado claro, um lado sombreado, às vezes uma faceta quase branca. `[FOLHA KA-05]`
- Na base, névoa fria desenhada em gomos redondos (dois tons), que é a única coisa curva. `[FOLHA KA-05]`
- Crescimento em degraus: o conjunto reaparece maior a cada desenho e agulhas novas entram defasadas (amostras a cada 0,13 a 0,17 s nesta folha). `[FOLHA KA-05]`
- Cristal grande: facetas claras, fragmentos grandes na ruptura, luz breve. `[NOTA ES-02]`

## Decisões para o jogo (`[INF]`)
- **Silhueta**: leque assimétrico de 5 a 9 pontas retas; a mais alta fora do centro; nenhuma paralela a outra.
- **Tons**: azul médio (sombra), azul claro (face iluminada), branco azulado (faceta de brilho, estreita). Contorno escuro fino para o piso claro.
- **Movimento**: só no nascimento (crescer) e na morte (rachar). Parado, não se mexe: sem boil, sem flipbook em loop.
- **Ritmo**: nasce em 4 a 6 desenhos (0,3 a 0,4 s), cada agulha com atraso; segura; quebra em 2 desenhos.
- **Antecipação / impacto / dissipação**: névoa rasteira avança → pontas disparam de baixo para cima → param com um estalo de brilho na aresta → trincas → estilhaços angulosos caem e a névoa some.
- **Partículas**: estilhaços triangulares (poucos, com gravidade e rotação), névoa em gomos (`dust_puff` tingido de azul claro), brilhos pontuais nas arestas.
- **Massa**: rígida e opaca no miolo; translucidez só nas bordas.

## Implementação no Roblox
- Gelo que fica no mundo (parede, prisão, Frozen Tide sólida): **mesh**, com `Material` `Glass` ou `SmoothPlastic` e cor em 2 ou 3 partes; crescer por `Size` a partir da base (pivot no chão), agulhas com atrasos.
- Gelo de impacto curto: flipbook `OneShot` (`ice_spikes`) num plano voltado para a câmera, de pé (`FacingCameraWorldUp`).
- Congelamento de inimigo: casca de mesh por cima das partes do corpo ou `Highlight` azul claro com `FillTransparency` 0,4; o estado vem do servidor.
- Limites: `Glass` custa caro em quantidade e some em qualidade gráfica baixa (ter fallback opaco); mesh não tem flipbook.

## Erros comuns
Onda tingida de azul claro; gelo redondo ou mole; agulhas todas iguais e paralelas; cristal que ondula; "congelar" só deixando o inimigo lento (Frozen Tide congela completamente).

## Combinações
- Frozen Tide: fita e onda de `Water.md` → frente de cristalização (névoa rasteira + `ice_spikes` avançando em sequência) → mesh sólida → estilhaços.
- Projétil de gelo: mesh de estilhaço girando + rastro curto de névoa + `ice_spikes` pequeno no impacto.

Asset: `assets/VfxLibrary` → `ice_spikes` (e `dust_puff` para a névoa).
