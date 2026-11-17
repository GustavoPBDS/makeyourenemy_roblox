# Water

Elemento do jogo: Water (cura, congelamento, dano moderado). Vertente: Ice (`Ice.md`).
**Aberto de fato**:
- Yoshida capítulo 2 inteiro (p. 86–138, em pranchas; resolução cheia nas p. 87, 101, 106, 125, 127 e 134) e p. 312–320 (ruptura);
- folhas KA-07, KA-09, KA-10, KA-11, KA-13 e KA-15;
- quadros consecutivos: clipe 05 @1,2 s (KA-13) e clipe 04 @3,7 s (KA-11);
- guia Water e REVIEW da Katara.

**Não aberto** (sem recorte local): W02 (Felix, cura), W03 (Tanjiro/Giyu), cura da Katara (W01 @11:20).
Estudo completo e demonstrador: `docs/art-production/water/STUDY_V1.md` (2026-11-16).
**Iteração 2** (revisão do dono: fitas aprovadas como direção técnica; vários assets liam como ícone ou emoji):
`docs/art-production/water/ITERATION_2.md`. Ela revisitou as p. 101–102, 122–123, 128–130 e 317 e o clipe 05 @1,6–2,9 s
(KA-13). Onde esta página e a iteração 2 divergem, vale a iteração 2.
**Roblox (experimental, 2026-11-16):** iteração 2 aprovada preliminarmente (B e H2 principais; A, C e H1
preservados), ajustes 2b, biblioteca de 22 texturas e kit `src/client/Vfx/Water/`:
`docs/art-production/water/V1_ASSET_CONTRACT.md`. Nada visto no Studio ainda (`docs/VFX_LAB.md` seção 12).

## O que só a água faz
É **uma película contínua** que obedece a um gesto e troca de papel sem se partir: fita, crescente, lâmina, cortina,
coroa, anel. A borda é redonda (tensão superficial). O fino é claro e deixa a luz passar; o grosso é escuro e denso. O
branco não é brilho: é borda, risco de fluxo, reflexo oval e espuma. Quando se parte, vira fitas e **contas
redondas**, nunca farpas, e cai.

## Observado
**Forma e tons**
- A água tende a se arredondar: borda e pontas levemente redondas; aguda só em plano aberto ou para dar velocidade. `[LIVRO p.87]`
- Película fina = clara, transmite luz; parte grossa ou espumada = branca. `[LIVRO p.101]`
- Respingo fino é membrana ("filme plástico se abrindo"), não gotas soltas. `[LIVRO p.87]`
- Braço de água: corpo translúcido azul-acinzentado, linha branca na borda, riscos internos paralelos ao fluxo, ponta enrolada. `[FOLHA KA-10]`
- Volumes parados: bolas ligadas, reflexos ovais alongados. `[FOLHA KA-10]` Lâmina com anéis ovais claros sobre o corpo. `[FOLHA KA-13]`
- Espuma em vieiras arredondadas `[LIVRO p.87, p.101]`; na série, crista em pedaços irregulares. `[FOLHA KA-10]` `[FOLHA KA-11]`

**Movimento e ritmo**
- Uma massa só: fita em volta do corpo → anel → leque largo → lâmina lançada → jato de riscos no chão, em ~1,5 s, com largura mudando devagar e a borda da frente mais grossa. `[CLIPE KA-13 @1.2–2.8]`
- Crista: sobe em ~0,5 s, inclina, enrola na ponta, solta gotas; espuma no pé. `[CLIPE KA-11 @3.7–4.7]`
- Magia de ataque: um respingo pequeno que se faz crescer `[LIVRO p.125–126]`. No caminho, um crescente que curva "desenhando um círculo" `[LIVRO p.127]`. No impacto, linhas longas curvas e gotas de tamanhos diferentes `[LIVRO p.128–131]`.
- Mais gotas que faíscas no fogo. `[LIVRO p.125]`
- Defesa: casca de pétalas em volume, que giram; "a água também precisa ser bonita". `[LIVRO p.133–137]`

**Impacto e dissipação**
- Coroa: a borda sobe curvando para fora, como botão de flor abrindo; a coluna central é vertical. `[LIVRO p.106]` A coluna parte em contas, que caem. `[LIVRO p.102–105]`
- Ruptura: a água guarda a forma por um instante e cai em fitas e gotas. `[LIVRO p.316–319]`
- Impacto na água: coroa irregular de espuma, anéis que se achatam. `[NOTA KA-02]`
- **Mesmo o respingo grande é uma película só.** Tem borda irregular e buracos de tamanhos diferentes, e a espuma é
  uma faixa cortada por cima, não fila de bolas. `[LIVRO p.101 B-3, B-4]`
- **A película se rasga em pedaços em gancho ou lasca**, com poucas gotas redondas, quase todas pequenas.
  `[LIVRO p.102 B-5]` `[LIVRO p.123 A-7]`
- **Água que sai de uma superfície é uma lâmina alta** com riscos longos paralelos ao fluxo. `[LIVRO p.122–123]`
- **Lâmina que bate no chão sobe em leques verticais irregulares**: estreitos na base, abertos em dedos no alto,
  de alturas e inclinações diferentes. `[CLIPE KA-13 @1.6–2.9]`

## Decisões para o jogo (`[INF]` salvo marca)
- **Silhueta**: curvas contínuas, largura variando devagar, pontas em gancho ou em conta. Nenhuma quina.
- **Tons** (paleta `WATER`, `prototypes/water/water_art.py`):
  - azul escuro no lado grosso;
  - azul médio no corpo;
  - película clara no lado fino;
  - borda clara fina;
  - riscos e reflexos brancos;
  - espuma branca com sombra azul clara.

  Branco < 20% da forma. Volume pelo contraste fino/grosso, não por transparências empilhadas. `[RENDER]`
- **Movimento**:
  - tudo segue um arco;
  - a massa sai pesada e chega rápida;
  - pulsos de largura correm pelo corpo (alongamento e compressão);
  - uma película gira em hélice em volta do corpo.
- **Ritmo**: fitas contínuas (texturas rolando). Flipbooks "no 2" (12/s): crescimento 0,3–0,5 s, quebra rápida, queda das gotas longa.
- **Antecipação / impacto / dissipação**:
  1. gotas convergem e uma espiral cresce na mão;
  2. a fita sai presa à mão e se solta;
  3. no contato: respingo, cortina escorrendo, coroa no chão, anel de espuma;
  4. o corpo continua chegando e escoa para o respingo;
  5. fitas e contas caem;
  6. a poça seca por buracos irregulares.
- **Partículas**: só gotas (redondas, ou em gota longa quando rápidas), de tamanhos variados, com gravidade; espuma em tufos.
- **Cura**: mesma água mais clara; converge, sobe, mais lenta; contas que sobem. Sem verde, sem estrela, sem brilho. `[RENDER]`

## Implementação no Roblox (kit V1 validado no Studio pelo dono em 2026-11-17; técnica geral em `docs/ART_PIPELINE.md` 6)
- **Corpo de corrente = `Trail` da cabeça** (`Lifetime` = comprimento ÷ velocidade, `FaceCamera`, textura em `Stretch`, afinando por `WidthScale`). O `Trail` já nasce preso à mão e se acumula no ponto de impacto: a continuidade vem de graça. `[INF]`, modelado no mock-up `[RENDER]`
- **Película em hélice**: segundo `Trail` com anexos girando (regra da Fireball: voltas/s ≥ 0,5 / `Lifetime`).
- **Crista da cabeça e cortina**: `Beam` curvo (`CurveSize`) com `TextureSpeed`.
- **Onda em anel**: `Beam`s com `FaceCamera = false` em anel, `TextureLength` = segmento (sem costura).
- **Coroa**: flipbook com `FacingCameraWorldUp`: é simétrica em volta do eixo, então uma folha serve a qualquer ângulo horizontal.
- **Respingo na superfície**: flipbook voltado à câmera (limitação: de lado vira disco).
- **Anel e poça**: partícula deitada (decalque).
- **Gotas**: partículas com `Acceleration` (2 desenhos).
- **Não** usar o impostor por ângulo no corpo de uma corrente (a fita já resolve). Talvez numa massa compacta que paira.
- Translucidez: `Transparency` 0,15–0,35 no corpo, borda, riscos e espuma opacos. Sem `LightEmission` (vira neon). Sem refração: "molhado" vem do desenho.
- **Kit V1** (`[STUDIO]`: direção aprovada, H2 em especial):
  - cabeça com meio arco em `Beam` curvo, nunca anel (o anel lia como boca de tubo, apontado pelo dono);
  - lâminas do impacto como `Beam`s com 3 estágios de textura trocados pela idade;
  - noite: textura sem iluminação e `Brightness` 1,3, nunca emissão;
  - reflexo final da cura: `Trail` curta subindo em volta do personagem, luz só a partir de Medium.
  - **frente da massa**: um `Trail` visto pela ponta vira linha. De frente, a cabeça lia oca (só o meio arco sobre o
    vazio). Visto pelo dono no Studio em 2026-11-17 `[STUDIO]`.
  - Uma gota grande e redonda voltada para a câmera (0,95 da largura) dominava o efeito: "água-viva", "bola azul com
    uma cauda" `[STUDIO]`. Rejeitada.
  - **Aprovado (`head-mid`, padrão de A/B/C)** `[STUDIO]`:
    - nariz de fitas curtas `WaterCurl`, voltadas para a câmera, da ponta até dentro do corpo, girando devagar;
    - duas gotas pequenas fora do centro (0,45 e 0,32 da largura).
  - Os modos `off` e `reduced` ficam no kit para reuso.
  - A/B/C se distinguem pelo movimento: A tenso e rápido, B pesado e rolando, C onda lenta de frente achatada.
  - espuma sem `LockedToPart` fica para trás a 34 studs/s: não serve de volume da cabeça `[INF]`.
  - Uma biblioteca serve todas as variações, e só os presets mudam. `[INF]`

## Erros comuns
- Chama azul.
- Esfera transparente parada.
- Colar de partículas redondas translúcidas no lugar da massa `[RENDER]`.
- Respingo em traços separados com bolinhas na ponta (lido como tufo, fósforo) `[RENDER]`.
- Respingo em estrela radial; centro escuro redondo de frente (lido como olho) `[RENDER]`.
- Flor ou coroa sobre a cabeça na cura (lida como coroa de rei) `[RENDER]`.
- Respingo que cobre o alvo; branco demais (vira gelo ou luz).
- **Apontados pelo dono na iteração 1 (o defeito central era "ilustração vetorial infantil, ícone, emoji"):**
  - impacto em flor de frente;
  - coroa simétrica (coroa de rei);
  - gotas com contorno e brilho redondo;
  - espuma de bolinhas iguais;
  - faixas horizontais uniformes no corpo e tile repetido;
  - dissipação só por opacidade;
  - cura em dupla hélice rígida.
- **Achados no render da iteração 2:** `[RENDER]`
  - mancha escura redonda ou anel de contorno dentro da massa (lê como olho ou bolha);
  - leque de pontas agudas com base reta (lê como cristal ou gelo);
  - lâminas irradiando por igual de um ponto (estrela);
  - correntes de cura "unidas" pela média de pontos opostos (passam por dentro do corpo);
  - película clara sobre piso claro sem faixa densa (some).
- **Apontados pelo dono na iteração 2:**
  - anel na cabeça (boca de tubo);
  - riscos paralelos nas lâminas (penas, cristal);
  - respingo do chão parado por muitos quadros;
  - pouco contraste à noite;
  - pontas retas nas correntes de cura.

## Combinações
- Golpe de água: corrente (`Trail` + hélice + crista) → respingo → cortina → coroa → anel → gotas. Demonstrador `Stream`.
- **Iteração 2** (`water2_demo.py`), sempre como uma água só:
  - corrente: um `Trail` em `Stretch` com 4 desenhos, onda lateral e cabeça que respira;
  - impacto: lâminas `Beam` ao longo da face, no sentido do fluxo, que se rasgam;
  - jatos refletidos;
  - escorridos que desaguam no chão;
  - leque no chão;
  - poça que retrai em ilhas;
  - gotas sem contorno.

  Variações A, B e C só por parâmetro.
- **Cura, iteração 2:** correntes não helicoidais que chegam pelo chão, envolvem, se unem e se separam, e dissipam
  esticando para cima. H1 é suave, H2 é envolvente.
- Cura em área (Healing Wave): anel raso que converge girando → coroa pequena nos pés → duas espirais que sobem e se abrem → contas subindo. Estudo `Heal`.
- Água → gelo (Frozen Tide): ver `Ice.md`, "Técnicas de Water que servem ao Ice".

Assets do demonstrador: `assets/VfxLibrary/prototypes/water/` (protótipo; nada publicado). Asset da geração 1: `splash_crown` (reprovado como direção).
