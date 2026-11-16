# Geração 2: por que a primeira falhou e o método novo (protótipo de fogo)

**Status em 2026-11-16**: a infraestrutura (kit, gerador, checagens, fluxo de publicação) foi aprovada pelo dono; a **direção artística dos 14 assets da primeira geração não foi**. Eles ficam em `assets/VfxLibrary/` como experimentos, sem aprovação, e não devem servir de modelo.

Este documento registra:
- o diagnóstico da geração 1;
- duas iterações do protótipo de fogo: A, do Fable, e B, que a substitui;
- como as referências foram medidas;
- a comparação entre 2D e 3D.

**Nada aqui foi visto no Roblox Studio.** A Fireball V1 e o gameplay não mudaram, e nada foi registrado em `Config/VfxAssets`.

**Candidata atual (2026-11-16, mais recente)**: a **iteração C refinada (C2)**, a preparação artística da Fireball V2 experimental. Assets de publicação em `assets/Fireball/v2/publish/`, contrato em `fireball/V2_ASSET_CONTRACT.md`, relatório em `fireball/ITERATION_C2.md`. A próxima avaliação é no Roblox Studio.

**Candidata anterior**: a **iteração C**, refinamento da B pedido pelo dono. A B foi aprovada só como fundação experimental, não artisticamente. C está descrita em `fireball/ITERATION_C.md`, e aqui há um resumo na seção 14. Aguarda a avaliação do dono; nada foi implementado no jogo.

Arquivos: `assets/VfxLibrary/prototypes/fire/`. A lista completa está na seção 13.

## 1. O veredito do dono sobre a geração 1
Os problemas apontados:
- sprites vetoriais de jogo casual, ícones de habilidade, emoji;
- contornos grossos e uniformes;
- formas geométricas e redondas demais;
- silhuetas pouco expressivas e simetria;
- núcleos circulares repetidos;
- partículas em gota e bolinha;
- pouco volume, força e fluxo;
- pouca transformação entre quadros.

E a ressalva: não resolver com glow, bloom, partículas ou detalhe aleatório.

## 2. Causa, no próprio gerador
Cada defeito vem de uma decisão de construção de `lib/mye_draw.py` e `styles/*.py`, não de parâmetro:

| Defeito | Causa na geração 1 |
|---|---|
| Contorno grosso e uniforme | os tons são **a mesma forma recuada** (`inset(forma, 0.035)`): um anel de largura constante em toda a volta |
| Tons em "cebola", núcleo circular | região interna e miolo também são recuos ou elipses centradas na cabeça: sempre concêntricos à silhueta |
| Formas redondas e geométricas | a massa é união suave de círculos e de traços de raio linear (cápsulas afiladas): só produz arcos de curvatura constante e pontas iguais |
| Gotas e bolinhas | pedaço solto = o mesmo traço afilado curto; grão = círculo |
| Simetria | cabeça centrada, línguas distribuídas em leque em torno do eixo vertical |
| Pouca transformação | a topologia nunca muda: os mesmos elementos, nos mesmos lugares, oscilando em seno; o "boil" é um tremor de 3% |
| Sem volume, sem fluxo | não existe profundidade nem campo de movimento: é um desenho plano parametrizado, e nada é transportado |
| Sem espaço negativo | nada recorta a massa por dentro; os vãos são só o que sobra entre línguas |

Em resumo: a geração 1 desenha **um símbolo de fogo** e o faz tremer. A referência mostra **uma massa em movimento** vista de algum lugar. A mudança entre desenhos medida depois confirma isso: 0,18 contra 0,40 na referência (seção 7).

## 3. Iteração A (Fable): volume de lobos com movimento contínuo
Arquivos `lobes.py`, `make_fire.py` e `perspective.py`, mantidos como estavam para comparação.

- **Movimento**: uma cabeça com três ombros, quatro braços por onde os lobos viajam e afinam até virar fio, e lascas. Tudo contínuo e periódico em 16 desenhos.
- **Aparência**: campo de altura dos lobos fundidos; o tom depende de quanto a superfície encara uma luz inclinada. Sem contorno.

A iteração A acertou três coisas que continuam valendo:
- a massa é um **volume**, não um símbolo;
- **movimento e aparência ficam separados**;
- **todo efeito direcional é testado nas três câmeras**: quem lança, lateral e alvo.

O teste em perspectiva dela (`perspective_compare*.png`) reprovou o sprite alinhado ao voo (some na câmera de quem lança) e os lobos soltos (viram bolinhas).

O que ela errou só ficou visível depois de corrigir a ferramenta de estudo (seção 5):
- movimento contínuo, que dá desenhos parecidos;
- sombreamento de superfície, que dá aspecto de goma;
- uma mancha circular por lobo, que repete o "núcleo circular" reprovado;
- braços finos como chifres.

## 4. Princípios que valem para as duas iterações
| Pedido do dono | Onde está no método |
|---|---|
| Splines com deformação orgânica, espessura e curvatura variáveis | lobos esticados ao longo de um eixo; arcos (guarda-chuva); línguas, fitas e borrões como traços de largura variável |
| Silhueta assimétrica | eixo de cada pose inclinado de forma diferente a cada ciclo; plano do arco girado; nada espelhado |
| Formas internas independentes da silhueta | as pétalas saem de um foco e apontam para os lobos grandes; não seguem a borda |
| Transformação coerente entre quadros | os mesmos sete lobos ("identidades") reorganizados por cada pose |
| Alongar, comprimir, romper, fragmentar | as poses diagonal (estica) e compacta (comprime); fitas que se soltam; borrões arrancados |
| Espaço negativo | a baía do guarda-chuva; os vincos entre lobos |
| Movimento direcional e turbulência | eixo das poses alinhado ao rastro; fitas e línguas inclinadas para trás; ondulação da borda a cada desenho |
| Combinar meshes, flipbooks, Beams, Trails e partículas | seções 9 e 10: o corpo como flipbook-impostor; as fitas longas como `Trail`; malha 3D testada e por que perdeu |

## 5. Correção: a ferramenta de estudo via só o miolo do vídeo
`clip_frames.py` colocava o clipe no Blender em tamanho original (escala 1,0). A renderização, menor, mostrava apenas o **centro** do quadro em resolução nativa.

**Todo estudo de quadros consecutivos feito antes desta correção viu um recorte central ampliado**, não a imagem inteira. Isso inclui o estudo da iteração A (FS-12 a 5,7 s e 6,4 s).

As observações daquele estudo sobre a textura do fogo (sem contorno, manchas suaves) continuam válidas como close-ups. As conclusões sobre a silhueta inteira não continuam.

Corrigido em 2026-11-16: a escala do clipe é calculada a partir da resolução final. A ferramenta também ganhou `--save-frames`, que grava cada quadro para a medição.

## 6. O que a referência mostra com o quadro inteiro
Clipe 05 (FS-12, Sabo), amostrado a cada segundo para mapear os planos e depois em 12 quadros consecutivos (um a cada 1/15 s) em três trechos. `[CLIPE FS-12 @6.0, @10.9, @15.9]`

**Bola parada sobre a mão (6,0 s, plano aberto, a massa inteira cabe no quadro)**
- Não é movimento contínuo. É um ciclo de **cerca de quatro desenhos-chave muito diferentes** que se repetem com pequenas mudanças:
  - **cúmulo**: 5 lobos com pétalas;
  - **diagonal**: massa esticada;
  - **compacto**: bola fechada;
  - **guarda-chuva**: arco largo com uma baía grande embaixo.

  Cerca de 0,33 s por ciclo. Bate com Yoshida: bola de fogo = 3 a 4 desenhos-chave repetidos, "no 2" `[LIVRO p.21]`.
- Corpo **amarelo chapado**: não há sombreamento de volume. O volume vem só dos lobos da silhueta e das pétalas.
- **Pétalas** vermelho-alaranjadas, macias, alongadas, 4 a 6, saindo de **um foco fora do centro** com miolo vermelho escuro e indo em direção aos lobos. Elas acompanham a curvatura `[LIVRO p.22]`.
- Borda = **halo laranja macio**, não contorno. Pequenos borrões irregulares soltos junto à borda (não lascas, não bolinhas).

**Arremesso e voo (10,9 s)**: as cores se **invertem**.
- A massa fica vermelha, com núcleo quase preto grande.
- O amarelo vira **fitas** em S, de borda nítida e largura variável, que abraçam a massa e terminam em pequenos ganchos.
- Atrás do golpe ficam rastros longos em arco: o comportamento de um `Trail`.

**Impacto (15,9 s)**: campo vermelho, riscos amarelos radiais, **lascas pretas angulosas**.

**Consequência para o jogo**: amarelo sobre o piso quase branco da arena tem pouco contraste de luminosidade, e vermelho tem muito. A paleta de voo da própria referência é a que lê melhor no nosso mapa.

## 7. Medir a forma: `form_metrics.py`
Comparar só no olho deixou a iteração A passar com dois defeitos. A medição usa a mesma régua na referência e nos nossos desenhos.

O comando, as chaves de recorte e as saídas estão no cabeçalho do script. Mede, por desenho:

| Medida | O que é | O que indica |
|---|---|---|
| solidez | área ÷ envoltória convexa | baixa = baías e braços (espaço negativo) |
| simetria | melhor espelhamento entre eixos a cada 15° | mais baixa = mais assimétrica |
| mudança | 1 − sobreposição entre desenhos consecutivos, com o centro alinhado | quanto a silhueta é redesenhada de um desenho para o outro |
| manchas | fração do interior bem mais escura que o corpo | as formas internas |
| alongamento | eixo menor ÷ eixo maior | a **faixa** dele num ciclo mostra o estica-e-achata |

Resultado final (média e faixa), referência = 12 quadros consecutivos do plano aberto de FS-12. `[CLIPE FS-12 @6.0]`

| Conjunto | Solidez | Simetria | Mudança | Manchas | Alongamento |
|---|---|---|---|---|---|
| **Referência** | 0,82 | 0,73 | **0,40** | 0,19 | 0,52–0,87 |
| Geração 1 (`fire_comet`) | 0,84 | 0,79 | 0,18 | 0,02 | 0,54–0,77 |
| Iteração A (lateral) | 0,78 | 0,67 | 0,19 | 0,24 | 0,42–0,65 |
| Iteração B, paleta da referência, 90° | 0,88 | 0,76 | **0,42** | **0,22** | **0,49–0,84** |
| Iteração B, voo, 0° (quem lança) | 0,86 | 0,76 | 0,39 | 0,27 | 0,36–0,98 |
| Iteração B, voo, 45° | 0,78 | 0,72 | 0,38 | 0,26 | 0,38–0,84 |
| Iteração B, voo, 90° (lateral) | 0,79 | 0,73 | **0,44** | 0,24 | 0,46–0,91 |
| Iteração B, voo, 135° | 0,79 | 0,74 | 0,41 | 0,26 | 0,39–0,90 |
| Iteração B, voo, 180° (alvo) | 0,87 | 0,76 | 0,38 | 0,27 | 0,37–0,94 |

**Leitura**:
- O critério que separava as gerações anteriores da referência é a **mudança entre desenhos**, e a iteração B o atinge em todos os ângulos.
- As manchas da paleta de voo ficam um pouco acima da referência porque o núcleo é maior por projeto, como nos planos de voo de 10,9 s.
- A solidez na paleta da referência ainda é alta (0,88): a silhueta é mais convexa que a do anime (seção 11).

**Limites da medição**:
- Os números não substituem o olho.
- Dois quadros da referência tocam o topo do vídeo e ficam fora da média de solidez.
- O recorte que tira o personagem corta um canto da massa.

## 8. Iteração B: ciclo de poses-chave, desenho chapado
Arquivos `keyposes.py` (o modelo) e `make_keyposes.py` (folhas, atlas, prévias, comparações).

### Movimento: `drawing(index)`
- 12 desenhos = **3 ciclos de 4 poses** (`ORDER`). A 12 por segundo, 1 s, o voo mais longo.
- As poses são os mesmos **sete lobos** em volta de um núcleo, reorganizados por cinco parâmetros (`POSES`): afastamento, estiramento ao longo de um eixo, curvatura, giro em torno do eixo e tamanho do núcleo.
- O eixo é o rastro, inclinado de um jeito diferente a cada ciclo: nada se repete igual, mas o ritmo é de ciclo.
- O **guarda-chuva** é construído à parte (`_umbrella`): lobos num arco cuja cabeça fica no ápice, pontas varridas para trás e afinando até virar língua, e o lado de dentro vazio.
  - Um arco visto de perfil vira bolha. Por isso o plano do arco é **girado de propósito** a cada ciclo (`ARC_PLANES`): largo de lado em dois ciclos, largo para quem lança no outro.
- `_connect`: colocados do núcleo para fora, os lobos precisam encostar num lobo já colocado. O corpo é sempre uma peça só, e os arcos sobrevivem.
- `_fit`: se uma pose sair do quadro em **qualquer** ângulo, o desenho inteiro é reduzido em torno da cabeça. A cabeça fica sempre no mesmo pixel em todas as linhas do atlas.

### Aparência: `render(lobes, angle, palette)`
- **Silhueta** dos lobos fundidos vistos no ângulo pedido, com ondulação de borda diferente a cada desenho.
- **Corpo chapado e halo macio por fora**: uma queda de cor, não um contorno.
- **Pétalas**: as cinco maiores saem do foco para cada lobo grande. São largas, macias, curvadas e mais estreitas perto do foco. Só aparecem onde a massa é grossa. Calibradas para a fração escura da referência.
- **Núcleo escuro** no foco.
- **Línguas**: rombas e curvas. Pontas finas liam como espinhos e foram trocadas.
- **Borrões**: irregulares, de 2 a 3 pingos fundidos e ondulados; nunca bolinha, nunca agulha.
- **Paleta de voo**:
  - borda amarela de **largura variável**, grossa atrás e zero na frente;
  - vista ao longo do voo, ela fica quebrada, não um anel;
  - fitas em faixa que abraçam a massa e se soltam para trás.
- Tudo que é desenhado por cima (línguas, fitas, borrões) é contido no quadro por `_inside` e pelo descarte dos borrões que sairiam.

Paletas (`PALETTES`): `idle` (a da referência: amarelo, pétalas vermelhas) e `flight` (vermelho, núcleo quase preto, borda e fitas amarelas). O protótipo usa `flight` para o projétil.

## 9. Impostor por ângulo: a resposta para a câmera de quem lança
O fogo é quase simétrico em torno do eixo do voo. Então o que muda de uma câmera para outra é praticamente só o **ângulo entre "na direção de quem olha" e o rastro**: 0° para quem lança, 90° de lado, 180° para o alvo.

O mesmo movimento é desenhado em **cinco ângulos** (0, 45, 90, 135 e 180) e o jogo mostra o mais próximo.

**Atlas** (`fire3_atlas.png`):
- 8×8 células de 128 px, linha de ângulo × 12 desenhos (`célula = linha × 12 + desenho`, 4 vazias).
- Alternativa de mais resolução: as cinco folhas 4×4 de 256 px (`fire3_flight_a*.png`), uma imagem por ângulo.
- Perto de quem lança, nos primeiros instantes, a bola passa de 128 px na tela. A escolha entre as duas é de teste no Studio.

**Troca de ângulo: na troca de desenho, sem cross-fade.**
- Desenhos consecutivos já mudam ~40% da silhueta a cada 1/12 s. A troca de linha some dentro de uma mudança que já acontece.
- O cross-fade das duas linhas vizinhas gera **imagem dupla**. Compare `fire3_turntable.png` (troca seca) com `fire3_turntable_crossfade.png`.

**Regras para o jogo** (usadas igualmente no mock-up `perspective_b.py`):
- **Linha**: o ângulo é `acos(direção_para_a_câmera · rastro)`. A linha é o ângulo mais próximo, recalculado só quando o desenho muda.
- **Giro**: o "para cima" do sprite é o rastro projetado na tela. Quando o rastro aponta quase para a câmera (projeção < 0,15), mantém-se o giro anterior.
- **Âncora**: a cabeça fica no pixel `keyposes.head_pixel(tamanho)` da célula: 128 × 163 numa célula de 256. O sprite é posicionado para esse pixel cair sobre o projétil.

**Implementação proposta no Roblox** `[INF]`, nada testado:
- `ParticleEmitter` não serve, porque toca o flipbook em ordem e não escolhe célula por ângulo.
- Um `BillboardGui` (sempre de frente para a câmera, `AlwaysOnTop = false`, tamanho em studs) com um `ImageLabel` que usa `ImageRectOffset`/`ImageRectSize` para escolher a célula e `Rotation` para o giro.
- Um script de cliente atualiza a célula 12 vezes por segundo e o giro a cada quadro.

A conferir no Studio:
- se o `BillboardGui` fica atrás das paredes como esperado;
- como ele se ordena com partículas e `Trail`s;
- brilho e influência da luz;
- `MaxDistance`;
- o custo com vários lançadores;
- se a imagem de 1024 fica nítida.

## 10. 2D contra 3D, com a iteração B
Montagens em `out/`. `[RENDER]`

- `perspective_b_zoom.png`: lente longa, para julgar formas.
- `perspective_b.png`: lente de 70° como a do Roblox, tamanho real na tela.
- Colunas: quem lança, oblíqua (atrás e ao lado), lateral, alvo.

| Linha | Quem lança | Oblíqua | Lateral | Alvo | Veredito |
|---|---|---|---|---|---|
| 1 Geração 1 num plano alinhado ao voo | **lasca** | ícone | ícone | **lasca** | reprovada |
| 2 Iteração B, **impostor** | massa vermelha, núcleo, borda quebrada | massa com fitas para trás | massa com fitas para trás | massa | **a melhor nas quatro câmeras**, inclusive em tamanho real (20 a 28 px) |
| 3 Iteração B como **malha fundida** (metaballs), cor por vértice, igual de todo lado (o que uma MeshPart carrega sem shader) | — | — | — | — | silhueta certa; vira nuvem de goma: borda amarela vira meia esfera, pétalas quase somem, o núcleo fica **dentro** do volume e não aparece |
| 4 A mesma malha com sombreamento que depende da câmera (exigiria shader) | — | — | — | — | bola de plasma 3D, não anime |

**Voo animado** (`flight_<câmera>_<método>.png` e `_anim.png`, 12 desenhos, 56 studs):
- **Espectador ao lado do trajeto**: o ângulo foi de 150° a 30° enquanto a bola passou. O seletor trocou 135 → 90 → 45 sempre na troca de desenho, e a faixa não mostra salto.
- **Quem lança**: o impostor continua massa vermelha com núcleo. A malha vira **bolha amarela**, porque a borda amarela fixa na superfície fica justamente no lado que quem lança vê, e amarelo some no piso claro.

**Conclusão**: pétalas convergindo para um foco são uma **convenção gráfica ligada à vista**, e cor fixa na superfície de uma malha não a reproduz. A malha 3D só vale para o que é forma pura e próxima. O corpo do fogo fica com o 2D por ângulo.

Malhas continuam sendo a ferramenta certa para outras coisas (`knowledge/<Estilo>.md`): rocha, gelo, onda, lâmina que ficam no mundo.

## 11. O que ainda separa a iteração B da referência (para a avaliação do dono)
Prancha de estudo com a referência acima da iteração B: refeita sob pedido, porque contém quadros do anime e não vai para o Git (seção 12, passo 2).

- **Massa ainda pequena e convexa** na paleta da referência (solidez 0,88). Os lobos do anime são maiores e mais "fervidos", com vincos mais fundos.
- **Fitas de voo**: viraram faixas, mas algumas ainda terminam num gancho fino que lembra chifre.
- **Halo mais estreito e menos luminoso** que o brilho do anime. Aumentá-lo é fácil (`halo`), mas é exatamente o tipo de brilho que o dono pediu para não usar como solução.
- **Rastros longos** (as fitas atrás do golpe, de 10,9 s) não estão no protótipo. São `Trail`s no jogo, com textura de faixa, e ainda não há gerador de textura de `Trail`.
- **Carga e impacto** não foram refeitos na geração 2. A referência de impacto (15,9 s: campo vermelho, riscos radiais, lascas pretas) já está descrita na seção 6.

## 12. Procedimento (para reproduzir ou para o próximo efeito)
1. **Estudar a referência em quadros consecutivos, com o quadro inteiro**: `clip_frames.py --id <ID> --start 0 --frames 24 --step 60` (um quadro por segundo) para mapear os planos.
   - Depois `--start <s> --frames 12 --step 4 --crop ... --save-frames` num trecho em que o efeito caiba inteiro.
   - Anotar: quantos desenhos-chave, que arquétipos, o que é chapado, onde ficam as formas internas, onde está o vazio.
2. **Prancha de estudo** (fora do Git): os quadros da referência acima dos nossos, no mesmo fundo. É o critério visual.
3. **Escrever o movimento** como poses-chave de lobos (ou o que o estilo pedir), com `_connect` e `_fit`. Escrever a aparência no vocabulário do estilo (`knowledge/<Estilo>.md`).
4. **Gerar**: `D:\Apps\blender.exe --background --python assets/VfxLibrary/prototypes/fire/make_keyposes.py`.
5. **Medir**: `form_metrics.py` com a referência e os nossos desenhos. Corrigir o que estiver fora da faixa da referência e **zerar os desenhos que tocam a borda**.
6. **Perspectiva**: `perspective_b.py -- board --zoom`, `-- board` e `-- flight`. Nada que funcione só de lado é aprovado.
7. **Avaliar** contra a referência (passos 2 e 5), não contra a iteração anterior. Parar e levar ao dono; ele aprova.

O renderizador de lobos serve aos estilos que têm massa: fogo, água, lava, fumaça, escuridão. Os que são linha (vento, raio, luz) precisam de outro modelo de movimento.

## 13. Arquivos
`assets/VfxLibrary/prototypes/fire/`:
- **Iteração C**: `fire_c.py` (voo), `phases_c.py` (carga, lançamento, resíduo, impacto, queima), `make_fire_c.py`, `impostor_c.py`, `scene_c.py`, `compare_c.py`; saídas `fire4_*` (lista em `fireball/ITERATION_C.md`, seção 9). Kit novo em `assets/VfxLibrary/lib/`: `mye_mass.py`, `mye_scene.py`, `mye_video.py`.
- **Iteração A** (preservada): `lobes.py`, `make_fire.py`, `perspective.py`; saídas `fire2_*`, `compare_gen1_gen2.png`, `perspective_compare*.png`.
- **Iteração B**: `keyposes.py`, `make_keyposes.py`, `perspective_b.py`; saídas:
  - folhas `fire3_<paleta>_a<ângulo>.png` e suas animações `_anim.png`;
  - atlas `fire3_atlas.png`;
  - giro de câmera `fire3_turntable*.png` e `_anim.png`;
  - `compare_iterations.png`;
  - `perspective_b*.png`;
  - voos `flight_*.png` e `_anim.png`;
  - `fire3_lobes.json`.

Ferramentas de estudo, em `.claude/skills/mye-art-production/scripts/`: `clip_frames.py` (corrigido; `--save-frames`) e `form_metrics.py` (novo).

Os PNG animados abrem num navegador. Os MP4 da iteração C abrem com dois cliques.

## 14. Iteração C (resumo; detalhes em `fireball/ITERATION_C.md`)
- **Um fenômeno 3D com circulação**, desenhado chapado (`lib/mye_mass.py`):
  - cabeça comprimida com lobos frontais que fervem;
  - quatro fluxos de lobos que nascem na lateral da frente, viajam para trás em espiral, afinam em línguas pontudas e se soltam na ponta como fragmentos;
  - por cima, o ciclo de papéis da B (comprimir, esticar com pescoço, romper, recuperar) e um giro de 30° por desenho.
- **O volume e a direção vêm do corte de calor de cada lobo**: a face que encontra o ar é amarela, o resto vermelho, e a parte de trás é mais escura. Fendas vermelhas correm ao longo das linhas de fluxo:
  - de frente, viram as pétalas da referência;
  - de lado, faixas no sentido do movimento.

  Não há contorno amarelo nem degradê.
- **Núcleo**: regiões escuras ramificadas e nítidas, na cavidade atrás da cabeça. Escondido atrás da frente quente; visível de lado e para dentro da cauda.
- **Fases novas**: carga, lançamento, resíduo na mão, impacto (Yoshida, Parte 5; método em `methods/IMPACTS_AND_EXPLOSIONS.md`) e queima.
- **No mundo**: `Trail`s em hélice com textura de fita interrompida, fragmentos deixados para trás, luz com cadência própria.
- **Impostor testado** (`methods/IMPOSTOR.md`):
  - erro de troca por número de linhas;
  - linhas densas perto do eixo do voo;
  - histerese de 6–8°;
  - troca só na mudança de desenho.
- **Prévias na escala do jogo** (`lib/mye_scene.py`), dia e noite, câmeras do lançador, lateral e do alvo, em MP4 (`lib/mye_video.py`).

## 15. Iteração C refinada (C2)
Resumo; detalhes em `fireball/ITERATION_C2.md`.
- **Poucas massas grandes**: um perfil do `fire_c` (`fire_c2.py`), não um gerador novo.
- **Carga** sem chifres: massas que circulam e se fundem.
- **Fitas** contínuas em hélice: textura em Stretch e S visível.
- **Impacto** ancorado no centro da explosão, na frente da parede.
- **Fumaça** de valor médio.
- **Queimadura** como um fogo preso só.
- **18 arquivos de publicação** com manifesto (`assets/Fireball/v2/publish/`).

Métodos novos:
- `methods/MASSES_AND_SILHOUETTES.md`;
- `methods/TRAILS.md`;
- `methods/COMPOSITION.md`.
