# Massas, silhuetas e legibilidade em escala pequena — método

Aprendido entre as iterações C e C2 da Fireball (2026-11-16), validado só em mock-up (`[RENDER]`). Vale para qualquer efeito de massa: fogo, água, lava, fumaça, escuridão. Marcas de evidência: as de `knowledge/README.md`.

## 1. O erro que C cometeu

C tinha física e motivo para cada forma:
- 4 fluxos de 4 lobos;
- 3 lobos frontais;
- 4 fendas;
- entalhes finos;
- bordas quentes rasgadas.

O dono viu **excesso de formas pequenas**. A comparação com a referência mostrou o motivo: a referência tem **poucas massas grandes, com transformações grandes** (prancha `MakeYourEnemy-ArtReview/fireball-iteration-C/reference_vs_c.png`, fora do Git). `[CLIPE FS-12 @6.0, @10.9]`

Complexidade artística ≠ quantidade de detalhe. A riqueza da referência está em **como** poucas massas mudam de um desenho para o outro e em como elas se distribuem, não no número delas.

## 2. Regras de simplificação (C → C2)

Números do perfil `prototypes/fire/fire_c2.py`, que não reconstrói o gerador: troca parâmetros do `fire_c`.

| Regra | C | C2 |
|---|---|---|
| Poucas massas principais | 4 fluxos × 4 lobos | 3 fluxos × 3 lobos, maiores (raio 0,3 → 0,37) e mais fundidos (`CONNECT_TOUCH` 0,8 → 0,9) |
| Uma face, não um cacho | 3 lobos frontais | 1, embutido. Os três liam como pipoca |
| Formas internas largas e poucas | 4 fendas de 0,09–0,18 | 2 fendas de 0,2–0,3, longe do polo |
| Detalhe só onde há motivo | entalhes na borda quente e na traseira | nenhum na borda quente; traseira com entalhe raso (0,045 → 0,032) |
| Nada que só some em escala pequena | halo 0,022 | halo 0,014 (franja laranja no vermelho lia como borrão) |
| Uma ideia de cor por região | faces quentes + fendas | faces quentes + **duas faixas amarelas largas** que envolvem o corpo (a "pele" da referência) |

**Teste rápido**: reduzir a célula a 64 px e olhar no piso claro e no escuro. O que não se lê ali é ruído no jogo, e deve ser **unido** (lobos fundidos, regiões juntas), não apagado. `[RENDER]`

## 3. Construir a silhueta pela vista que importa
- **Liste as câmeras e o tempo de cada uma.** Na Fireball, a de quem lança vê a bola **de trás** quase o tempo todo.
- **A vista dominante decide a massa.** De trás, C2 é uma massa vermelha grande, com um núcleo escuro grande e nítido e as faixas amarelas na borda. É a linguagem da referência vista de trás. `[CLIPE FS-12 @10.9]`, `[RENDER]`
  - O que dá direção nessa vista são as `Trail`s em hélice, no mundo (`TRAILS.md`).
- **Evitar formas que lembram outra coisa**:

  | Forma | Lida como | Remédio |
  |---|---|---|
  | línguas simétricas em leque, vistas de trás | catavento, flor | menos torção e abertura |
  | duas línguas altas iguais, de lado | chifres, orelhas | comprimentos bem diferentes |
  | bolinhas frontais, de frente | pipoca | uma massa |
  | ponto escuro no centro, de frente | olho | `core_behind`: o núcleo só aparece onde a superfície visível é a parte de trás da massa |
  | gota de fundo redondo | emoji | base larga presa à superfície, várias línguas |
  | blocos claros na base | tijolos | calor apontando para uma raiz comum |

  `[RENDER]`
- **Silhueta antes do interior**: primeiro uma silhueta reconhecível na vista dominante e na lateral; só depois as regiões internas. Se a silhueta não lê, nenhum detalhe interno salva.

## 4. Legibilidade em escala pequena
- **Contraste por valor, não por brilho.** Escuro dentro do vermelho, amarelo contra vermelho, vermelho contra o piso claro. A fumaça de C (cinza escuro) sumia à noite; a de C2 tem **valor médio** e um lado de baixo aceso. Ela lê nos dois pisos sem brilhar. `[RENDER]`
- **Bordas nítidas.** Halo mínimo; nada de degradê para indicar volume.
- **Tamanho real**: a bola continua com ~3 studs. A escala na tela vem do conjunto:
  - sprite;
  - fitas;
  - fragmentos;
  - luz.

  O dono pediu para não aumentar a bola nem o raio.
- **Sem glow, bloom ou mais partículas para consertar desenho.** Se não lê chapado, o desenho é que está errado.

## 5. Conferir
1. Prancha da vista dominante e da lateral, pisos claro e escuro, 256 e 64 px.
2. A mesma prancha da versão anterior **ao lado**, nas mesmas condições (`fire5_c_vs_c2.png`).
3. Na escala do jogo (`scene_c2.py`): a câmera dominante primeiro.
4. Métricas (`form_metrics.py`) só para confirmar que a forma está na faixa da referência. Elas não julgam a arte.
