# Wind

Elemento do jogo: Wind (cortes, dano, mobilidade).
**Aberto de fato**: folha W-RAM-05, Yoshida p. 175 (Y-A06) em 2026-11-16; W-RAM-07, W-RAM-08, Yoshida p. 140 (Y-A01), p. 166–167 (Y-A05) em 2026-11-17. **Só texto**: guia Wind, notas de W-RAM-01, 02, 03, 06. **Não aberto**: resto de Y-A01, Y-A05 e Y-A06; demais folhas W-RAM.

## O que só o vento faz
É **linha e espaço vazio**. Não tem corpo: desenha-se pela borda (um arco fino e brilhante) e pelo que arrasta. Aparece já em velocidade, corta e some afinando. É o estilo com menos tinta na tela.

## Observado
- Ar em repouso ou se juntando: faixas esbranquiçadas quase transparentes, curvas, passando na frente e atrás do personagem. `[FOLHA W-RAM-05]`
- Corte: arco crescente verde-ciano; **borda de fora fina, nítida e quase branca**; por dentro o corpo esmaece e termina em **serrilhas** (riscos pontudos na direção do movimento). `[FOLHA W-RAM-05]`
- O corte nasce pequeno junto ao braço e no plano seguinte já ocupa o quadro: cresce em 1 a 2 desenhos. `[FOLHA W-RAM-05]`
- A magia de vento começa como um arco mínimo com alguns fios (crescente de ponta dupla). `[LIVRO p.175]`
- Arcos de conjuração mudam de curvatura e alternam intensidade. `[NOTA W-RAM-01]`
- No contato: lâmina + expansão de poeira quase circular e rala. `[NOTA W-RAM-06]`
- Faixas largas brancas semitransparentes, de contorno rasgado em zigue-zague, cruzam a cena em profundidades diferentes. `[FOLHA W-RAM-07]`
- Arcos finos cruzam o quadro em ângulos diferentes; no chão, cortes cruzados em X, fragmentos levantados e poeira. `[FOLHA W-RAM-08]`
- Vento como linhas de concentração; curvá-las um pouco dá espessura. `[LIVRO p.140]`
- No redemoinho, a capa é puxada, ondula e volta ao repouso; "a ondulação também importa". `[LIVRO p.166–167]`

## Decisões para o jogo (`[INF]`)
- **Silhueta**: crescente (duas curvas que se encontram em pontas agudas), largura máxima a um terço do comprimento; borda interna serrilhada com 4 a 7 dentes desiguais.
- **Tons**: branco na borda de fora (fio de 10% da largura), cor do vento (verde frio claro) no corpo, transparência crescente para dentro. Sem contorno escuro: o vento não tem tinta escura; contra o piso claro quem segura a leitura é a borda branca dupla + a poeira.
- **Movimento**: sem antecipação visual própria (ela está no corpo de quem lança); o arco aparece a 70% do tamanho, chega a 100% em 2 desenhos e viaja.
- **Ritmo**: 24 por segundo ("no 1") na abertura; some em 4 a 6 desenhos afinando pelas pontas e pela cauda.
- **Impacto / dissipação**: no contato o arco se parte em 2 a 3 riscos que continuam; poeira rala em anel; nada fica.
- **Partículas**: riscos finos paralelos ao corte (`spark_streak` branco, comprido), folhas ou poeira do cenário arrastadas; 6 a 10, vida curta.
- **Massa**: nenhuma. Espaço negativo é parte do desenho: nunca fechar o arco num disco.

## Implementação no Roblox
- Corte que viaja: mesh de crescente fino (ou plano) com a folha `wind_crescent` e `Transparency` animada; orientar pelo vetor do golpe, não pela câmera.
- Corte junto ao corpo: flipbook `OneShot` (`wind_crescent`) em partícula com `Orientation = VelocityPerpendicular` ou num `BillboardGui` girado no ângulo do golpe.
- Faixas de ar e dash: `Trail` de 0,15 a 0,25 s, largura afinando, textura de fios; 2 a 3 trails em alturas diferentes.
- Limites: `Trail` precisa de movimento real do `Attachment`; partícula voltada para a câmera perde o ângulo do corte (por isso mesh ou `VelocityPerpendicular`).

## Erros comuns
Fumaça verde opaca; esfera ou disco que esconde o jogador; arco de espessura constante; rastro que fica parado no ar; direção do corte presa à direção do dash (Gale Slash: dash pelo movimento, corte pela mira).

## Combinações
- Gale Slash: 2 trails finos no dash → `wind_crescent` saindo na direção da mira → riscos paralelos → no contato, `dust_puff` ralo + `shock_burst` fino.
- Aura de vento: 3 faixas brancas de baixa opacidade girando em velocidades diferentes, sumindo nas pontas.

Asset: `assets/VfxLibrary` → `wind_crescent`.

## Kit V1 (`docs/art-production/wind/STUDY_V1.md`), aprovado pelo dono no Studio em 2026-11-17 como experimental `[RBX]`; pendências (legibilidade de dia) na seção 6
- Fitas = polilinhas de Beams `FaceCamera` com largura por vértice (pontas zero); a lâmina dobra as pontas para fora do plano para ler de trás. `[INF]`
- Duas máscaras que se repetem (`WindStrands`, `WindBand`); riscos, poeira e detritos reaproveitam ids publicados de Lightning e Earth. `[INF]`
- Pressão = 2 arcos parciais em planos diferentes + linhas de concentração; nunca anel fechado. `[INF]`
