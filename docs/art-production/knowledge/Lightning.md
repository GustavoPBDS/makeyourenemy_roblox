# Lightning (vertente visual de Fire)

Não é um elemento do jogo: é a linguagem de eletricidade dentro de Fire. Ler também `Fire.md` só se a skill misturar chama e raio.
**Aberto de fato em 2026-11-16**: Yoshida p. 188 (Y-L02, folhas de timing); folha LT-04. **Só texto**: guia Lightning, notas de LD-07, LD-13, LT-01, LT-06, LT-07. **Não aberto**: os desenhos de raio de Y-L02 (p. 189–193), demais folhas LT/LD.

## O que só o raio faz
Aparece inteiro num instante, é feito de **segmentos retos com quebras bruscas**, nunca se repete igual e some em fração de segundo. Não cresce, não flui, não tem massa.

## Observado
- Canal principal de poucos segmentos longos e retos com ângulos fechados (chega a ser um "V"); ramos finos e raros; núcleo branco fino com halo ciano; o fundo escurece em volta. `[FOLHA LT-04]`
- No impacto: clarão em anel rente ao chão e colunas verticais; um quadro de impacto em preto e branco invertido. `[FOLHA LT-04]`
- Ritmo: 3 desenhos **diferentes**, cada um por 2 quadros (0,25 s no total), depois o último fica parado e esmaece ("F.O") por mais 0,25 a 0,5 s. Nas duas variantes da página o raio só entra depois de 6 quadros de espera. `[LIVRO p.188]`
- Antes da descarga: arcos curtos alternando em torno de quem lança; pontos de carga. `[NOTA LT-01, LT-07]`
- Evolução pedida pelo guia: cargas locais → ramos preliminares → descarga curta → arcos residuais. `[NOTA guia]`

## Decisões para o jogo (`[INF]`)
- **Silhueta**: polilinha angular. 4 a 7 segmentos no canal, 1 a 3 ramos saindo de quebras, cada ramo com metade da espessura e terminando em ponta.
- **Tons**: três valores (núcleo, faixa média, fio escuro por fora; o fio escuro é o que segura o raio contra o piso claro da arena). **Cor não faz parte da identidade do raio** (decisão do dono, 2026-11-16): ela é definida por forma, movimento e comportamento, e cada habilidade escolhe a sua cor. As referências abertas são azuis e violeta, e isso não obriga a nada. O asset é neutro (cinzas) e recebe a cor no jogo.
- **Ritmo**: `OneShot` de 4 desenhos em 0,33 s (3 raios diferentes + 1 resíduo fino), transparência subindo só no último terço. Nunca loop contínuo.
- **Antecipação**: 0,1 a 0,25 s de arcos pequenos na origem; a descarga em si não tem aceleração, só aparece.
- **Impacto**: clarão curto e local + anel rente ao chão; sem tela branca.
- **Dissipação**: o próprio desenho afina; 2 a 3 arcos residuais curtos no alvo.
- **Partículas**: poucas faíscas retas (`spark_streak`), rápidas, sem gravidade.

## Implementação no Roblox
- Raio entre dois pontos: `Beam` com `Segments` baixo não dá quebra; usar 3 a 5 `Beam`s encadeadas entre `Attachment`s deslocados aleatoriamente e **ressortear os pontos a cada 1/12 s**; ou um flipbook `OneShot` num plano orientado (`bolt_strike`) para descargas curtas.
- Descarga vertical (coluna): partícula única com `Orientation = FacingCameraWorldUp`, flipbook `OneShot`.
- Luz: `PointLight` de 0,1 s no impacto. Escurecer o fundo não é possível por jogador sem pós-processamento global: não fazer.
- Limite: `Beam` não tem flipbook; a troca de forma tem de vir da troca de posição dos `Attachment`s.

## Erros comuns
Zigue-zague uniforme e permanente; espiral neon; raio que cresce devagar; a mesma forma em todos os pulsos; flash de tela inteira; raio azul liso sem contorno sobre piso claro (some).

## Combinações
- Descarga curta: arcos de carga (2 `Beam`s ressorteadas) → `bolt_strike` → anel rente ao chão + faíscas → 2 arcos residuais.
- Corrente entre alvos: `Beam`s encadeadas ressorteadas por 0,25 s, uma por salto.

Asset: `assets/VfxLibrary` → `bolt_strike`.
