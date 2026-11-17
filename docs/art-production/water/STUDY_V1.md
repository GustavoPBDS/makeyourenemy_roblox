# Water — estudo e primeiro demonstrador (V1, 2026-11-16)

Sessão `content` (CLI), base `main@5e9d584`. **Protótipo artístico isolado**: nenhuma habilidade oficial, nada em `src/`,
nenhum asset publicado. Os tempos do demonstrador são de desenho, provisórios: Water não tem skill definida
(`docs/GAME_DESIGN.md`: Healing Wave = "cura em área e pequeno dano", sem números; Frozen Tide = referência futura).
Marcas de evidência: as de `knowledge/README.md`. Nada aqui tem `[RBX]`.

## 1. Referências realmente abertas

| Fonte | O que foi aberto | Como |
|---|---|---|
| Guia Water da ArtLibrary V7 | `elements/water/GUIDE.md`, `elements/water/katara/REVIEW.md` | lidos inteiros |
| Yoshida, capítulo 2 (Water) | **todas** as páginas 86–138 em pranchas; em resolução cheia: 87, 101, 106 (coluna "水しぶきはカーブさせる"), 125 (texto da magia), 127, 134 | páginas físicas do PDF (impresso = físico − 1) |
| Yoshida, capítulo 5 | 312–320 (ruptura de balão de água) em prancha; o restante da Parte 5 já estava em `methods/IMPACTS_AND_EXPLOSIONS.md` | prancha |
| Katara (folhas) | KA-07, KA-09, KA-10 (já aberta antes), KA-11, KA-13, KA-15 | folhas inteiras |
| Katara (quadros consecutivos) | clipe 05 @1,2 s, 16 quadros a cada 3 (KA-13: laço → leque → lançamento); clipe 04 @3,7 s, 16 quadros a cada 2 (KA-11: crista crescendo) | `clip_frames.py`, quadro inteiro |
| Felix (W02), Tanjiro/Giyu (W03), Katara a 11:20 (cura, W01) | **não abertos**: sem recorte local ("recorte pendente" no guia) | — |
| Fireball V2 | `V2_STUDIO_RECORD.md` §6, `methods/` (composição, fitas, massas, impactos), `knowledge/Fire.md` | lidos |

Pranchas e quadros ficaram na pasta temporária da sessão (fora do Git, apagados ao fim).

## 2. O que as referências mostram

**Massa e superfície**
- A água "tenta reduzir a superfície e se arredondar": forma com borda e pontas levemente redondas é o certo; ponta aguda só em plano aberto ou para dar velocidade. `[LIVRO p.87]`
- Película fina = parte clara, que deixa a luz passar; parte grossa ou espumada = branca. `[LIVRO p.101]`
- Respingo fino é "como abrir um filme plástico de cozinha": membrana, não gotas soltas. `[LIVRO p.87]`
- Corpo translúcido com borda clara fina, riscos brancos internos paralelos ao fluxo, reflexos ovais alongados. `[FOLHA KA-10]` `[FOLHA KA-13]`
- Espuma desenhada em recortes arredondados (vieiras), não em blocos de borda reta. `[LIVRO p.87, p.101]`; na série, crista em pedaços irregulares. `[FOLHA KA-10]` `[FOLHA KA-11]`

**Movimento e continuidade**
- Uma única massa muda de papel sem se partir: fita que dá voltas no corpo → anel → leque largo empurrado pelos braços → lâmina lançada, que termina num jato de riscos contra o chão. Cerca de 1,5 s, a largura muda devagar e a borda da frente é a mais grossa. `[CLIPE KA-13 @1.2–2.8]`
- Crista de onda: sobe em ~0,5 s, inclina, a ponta enrola e solta gotas; espuma no pé. `[CLIPE KA-11 @3.7–4.7]`
- Magia de ataque: um respingo pequeno "que se faz crescer" e é lançado contra o alvo (a câmera). `[LIVRO p.125]` No caminho, a massa vira um crescente que curva "como desenhando um círculo". `[LIVRO p.127]`
- No impacto contra a câmera, linhas longas curvas e gotas de tamanhos diferentes dão a profundidade. As últimas gotas se espalham de forma irregular. `[LIVRO p.128–131]`
- Na água há mais gotas que faíscas no fogo; aproveitar o arredondado da tensão superficial. `[LIVRO p.125]`
- Magia de defesa: casca de "pétalas" desenhadas em volume, que giram; "a água também precisa ser bonita". `[LIVRO p.133–137]`

**Impacto, ruptura e dissipação**
- Coroa de respingo: a borda sobe em curva para fora, como um botão de flor abrindo (força lateral + vertical); a coluna do meio é vertical. `[LIVRO p.106]`
- A coluna se parte em contas, que caem; no fim, gotas soltas. `[LIVRO p.102–105]`
- Ruptura (balão de água): por um instante a água guarda a forma, depois cai em fitas e gotas. `[LIVRO p.316–319]`
- Queda de jato num copo: o fio se afina e termina em gotas. `[LIVRO p.88–93]` Cascata: luz em faixas longas verticais e borda serrilhada. `[LIVRO p.94–97]`

## 3. Identidade visual adotada (`[INF]` salvo marca)

- **Gramática**: uma massa contínua que obedece a um gesto. Fita, crescente, lâmina e coroa são a mesma película em
  papéis diferentes. Quando se parte, vira fitas e contas redondas, nunca farpas.
- **Tons** (paleta `WATER` em `water_art.py`):
  - azul escuro denso no lado grosso;
  - azul médio no corpo;
  - película clara e mais transparente no lado fino;
  - borda clara fina;
  - riscos de fluxo brancos;
  - reflexo oval;
  - espuma branca com sombra azul clara.

  O branco só aparece como borda, risco, reflexo e espuma. Volume vem do **contraste fino/grosso**, não de
  transparências empilhadas. `[LIVRO p.101]` `[RENDER]`
- **Diferente do fogo**:

  | | Fogo | Água |
  |---|---|---|
  | Unidade de forma | lobos | película contínua |
  | Ritmo | ferve | flui |
  | Ruptura | farpas | contas redondas |
  | Brilho | calor | borda e reflexo |
  | Gravidade | sobe | cai |
  | Corpo em voo | impostor por ângulo | fita contínua |
- **Cura** (paleta `HEAL`): mesma água, valores mais claros. Distingue-se pelo movimento: converge, sobe, mais lenta, e as contas sobem.

## 4. Técnicas experimentadas e comparação

| Técnica | Onde testada | Qualidade (mock-up) | Custo estimado no Roblox `[INF]` | Veredito |
|---|---|---|---|---|
| **Fita texturizada** (`Trail`/`Beam` com textura de fluxo) | corpo da corrente | contínua, curva-se sozinha, lê de lado e do alvo `[RENDER]` | 1–2 `Trail` por corrente; 1 textura 512×128 | **escolhida** para o corpo |
| Fita-película em hélice | lâmina que gira em volta do corpo | dá torção e leitura na câmera de quem lança `[RENDER]` | +1 `Trail` com anexos girando (técnica da Fireball V2) | escolhida |
| Cadeia de partículas redondas translúcidas | mesma trajetória (`water1_approaches.mp4`, em cima) | vira colar de esferas neon, sem massa nem direção `[RENDER]` | 1 emissor, centenas de partículas | **rejeitada** (é o que o guia manda evitar) |
| Impostor por ângulo (Fireball) | não usado | corpo comprido demais para uma célula; a fita já resolve a vista de lado | 5 folhas 4×4 por fase | **não indicado** para o corpo; talvez para uma massa compacta (bolha que paira) |
| Flipbook com eixo vertical (`FacingCameraWorldUp`) | coroa no chão, flor da cura | coroa é simétrica em volta do eixo: a mesma folha serve a qualquer ângulo horizontal `[RENDER]` | 1 folha 4×4 por evento | escolhida para respingos no chão |
| Flipbook voltado à câmera | respingo na superfície atingida | aceitável em contato curto; de lado é um "disco" (trapaça) `[RENDER]` | 1 folha 4×4 | escolhida com limite |
| Decalque deitado (partícula horizontal) | anel de espuma e poça | lê de cima e oblíquo; some quando a câmera está rasante `[RENDER]` | 1 folha 4×4 | escolhida |
| Faixa de pé com lado fixo (`Beam` `FaceCamera = false` em anel) | onda que converge (cura) | lê como parede de água com crista, de todos os lados `[RENDER]` | 12–16 `Beam`s em anel (sem costura se `TextureLength` = segmento) | escolhida para ondas em anel |
| Mesh deformável (ossos) / `EditableMesh` | **não testada** | — | exige mesh publicada ou API de runtime; mudança no kit compartilhado | adiada: só se a fita não bastar numa onda grande (Frozen Tide) |
| Superfície animada (textura rolando) | `TextureSpeed` na fita e na cortina que escorre | rolar riscos dá fluxo sem redesenhar `[RENDER]` | grátis no `Beam`; `Trail` não tem `TextureSpeed` (usar `Stretch`) | escolhida |

**Por que a fita e não o impostor**:
- A corrente é comprida e contínua.
- Uma fita voltada à câmera já é volume de qualquer lado.
- Só falha quando vista exatamente pelo eixo. A trajetória em S e a película em hélice cobrem isso na câmera de quem lança.
- O impostor resolveu um problema da bola de fogo (massa compacta, sem vista lateral útil) que a água não tem.

## 5. Demonstrador: corrente de água (`water_demo.py`, classe `Stream`)

Tempos provisórios de desenho (não são gameplay): formação 0–0,45 s, voo 0,45–1,10 s (~23 studs/s), impacto 1,10 s,
dissipação até ~2,3 s. Distância do alvo ~15 studs.

| Componente | Papel | Técnica | Cadência |
|---|---|---|---|
| Gotas convergindo + espiral na mão | formação: "o respingo pequeno que cresce" `[LIVRO p.125]` | partículas + fita em espiral | aceleram até a mão |
| Corpo | massa, direção, fluxo | fita de fluxo; o corpo é a trajetória da cabeça nos últimos 0,32 s (= `Trail` de `Lifetime` 0,32) | contínuo, riscos rolando para a cabeça |
| Pulsos de largura | alongamento e compressão | largura animada (`WidthScale`/distância dos anexos) | 3 Hz ao longo do corpo |
| Película em hélice | torção, leitura na câmera de quem lança | segunda fita, metade clara da textura, anexos girando | ~5 voltas/s |
| Cabeça enrolada + espuma | crista que curva "como um círculo" `[LIVRO p.127]` | `Beam` curvo girando + 2 tufos de espuma | espuma a 12/s |
| Gotas soltas no caminho | sobra, peso | partículas com gravidade | vida curta |
| Respingo na superfície | contato | flipbook voltado à câmera, 6 desenhos a 14/s | "no 2" |
| Cortina que escorre | a água que bateu cai pelo alvo | `Beam` vertical com textura rolando para baixo | — |
| Coroa no chão | onde a água cai | flipbook de eixo vertical, 8 desenhos a 12/s | "no 2" |
| Anel de espuma + poça | dissipação no chão | decalque deitado, 8 desenhos a 10/s | — |
| Gotas do impacto | fragmentação | partículas: mais gotas que no fogo, tamanhos variados | — |

**Continuidade**: o corpo nasce preso à mão, solta-se quando a cauda passa, e depois do impacto continua chegando e
**escoa para dentro do respingo** (os pontos que passam do instante do impacto ficam no ponto de contato). Nada some de
repente: a água troca de papel (fita → lâmina → cortina → coroa → anel → gotas). `[RENDER]`

## 6. Estudo de cura (`Heal`)

Conceito para a Healing Wave, sem parâmetros de jogo:
1. A água brota num anel raso em volta do aliado e **converge** girando (corrente em espiral), como uma onda baixa com
   crista de espuma.
2. No encontro com os pés, faz uma pequena coroa.
3. Sobe em **duas espirais lentas** em volta do corpo.
4. As espirais se abrem no alto como uma fonte e soltam contas que **sobem** devagar.
5. A poça seca por buracos.

Duração do desenho ~2,4 s. Primeira versão tinha uma "flor" sobre a cabeça: lida como coroa de rei, trocada pelas
espirais que se abrem `[RENDER]`. Sem estrelas, sem verde, sem brilho: cura é água clara que sobe.

## 7. Arquivos (`assets/VfxLibrary/prototypes/water/`)

| Arquivo | O que é |
|---|---|
| `water_art.py` | todos os desenhos (paletas, texturas de fita, flipbooks, gotas, espuma) |
| `water_kit.py` | extensão local do mock-up: fita **texturizada** com perspectiva correta, decalque no chão, balística. Não altera `lib/mye_scene.py` |
| `water_demo.py` | as duas cenas, câmeras, MP4 |
| `make_board.py` | pranchas de todos os desenhos, piso claro e escuro |
| `out/water1_board_*.png` | pranchas (texturas `flow`, `wave`, coroa, flor da cura, respingo, anel, gotas e espuma) |
| `out/water1_stream_day.mp4`, `_night.mp4` | corrente: quem lança, lateral / quem recebe, close do impacto |
| `out/water1_stream_gameplay.mp4` | câmera alta e distante de jogo, dia e noite lado a lado |
| `out/water1_stream_slow.mp4` | close do impacto a 1/3 da velocidade, dia e noite |
| `out/water1_approaches.mp4` | em cima, cadeia de partículas (rejeitada); embaixo, fitas texturizadas; quem lança e lateral |
| `out/water1_heal_day.mp4` | cura: oblíqua, lateral / alta, close |
| `out/water1_heal_night.mp4`, `out/water1_heal_gameplay.mp4` | **não gerados**: o render foi interrompido pelo sistema por falta de memória depois do `heal_day`. Regerar com o `water_demo.py` |
| `out/water1_stream_frames_*.png`, `water1_heal_frames_*.png` | quadros consecutivos (a cada 2) |
| `out/water1_stills_*.png` | quadros-chave usados na iteração |

Gerar: `D:\Apps\blender.exe --background --python assets/VfxLibrary/prototypes/water/make_board.py` e
`... water_demo.py` (`-- stills` para os quadros-chave, `-- quick` em resolução menor). Nada foi publicado; nenhuma
chave em `Config/VfxAssets`.

## 8. Iterações feitas aqui (autocrítica antes de levar ao dono)

| Desenho | Primeira versão | Problema (lido como) | Correção |
|---|---|---|---|
| Coroa | 7 traços separados com bolinhas na ponta | tufo de grama, palito de fósforo: "respingo infantil" | película única (polígono) que se abre, lobos irregulares, espuma em vieiras, dobras como linhas `[LIVRO p.100–101, p.106]` |
| Respingo na superfície | 9 pétalas radiais | estrela, neurônio (anti-padrão "estrela radial") | mesma gramática da coroa vista pelo eixo; depois, centro escuro redondo lido como **olho** → massa alongada fora do centro |
| Anel | anel liso com cortes retos e furos redondos | plástico partido, bolinhas | arcos com pontas redondas + espuma em vieiras; buracos irregulares que se fundem |
| Cura | flor sobre a cabeça | coroa de rei | espirais que se abrem como fonte + contas que sobem |
| Corpo | 1,3 stud de largura | some na escala de jogo | cabeça ~2,3, corpo ~1,8 studs |

## 9. Limitações

- **Mock-up, não Roblox**: sem bloom, `LightInfluence`, ordenação de transparência nem MSAA. A fita do mock-up interpola
  a textura em perspectiva; o `Trail` real em `Stretch` estica pela idade dos pontos (`TRAILS.md` §4).
- Translucidez: o mock-up mistura por alfa em ordem fixa. No Roblox, `Beam`/`Trail`/partículas se ordenam entre si de
  outro jeito. Sobreposição de duas fitas translúcidas pode escurecer ou piscar. Testar no Lab.
- Respingo na superfície é um sprite voltado à câmera: de lado vira disco. Na lateral do demonstrador isso aparece.
- Câmera de quem lança: o próprio personagem cobre parte do lançamento; a corrente fica pequena a ~15 studs.
- Sem áudio, sem animação de personagem (o gesto da mão é implícito).
- Referências de cura em anime (Felix, Katara 11:20) **não** foram vistas: a cura é inferência a partir de Yoshida
  (defesa, p.133–137) e do guia.
- Ritmo do mock-up é 24 quadros/s; os flipbooks já estão "no 2" (12/s). Nada medido com `form_metrics.py` (a água da
  referência é translúcida sobre fundo colorido: a chave de cor do script não a separa com segurança).

## 10. Recomendações para a implementação no Roblox (quando o dono definir a skill)

Contrato de assets provável (a confirmar contra a skill real; nomes ilustrativos, **nenhum id existe**):

| Chave sugerida | Arquivo | Uso |
|---|---|---|
| `<Skill>Flow` | fita 512×128, `Wrap` no `Beam`, `Stretch` no `Trail` | corpo, película, cortina, espirais |
| `<Skill>Wave` | faixa 512×160 | onda em anel (`Beam`s com lado fixo) |
| `<Skill>Burst` | 4×4, 6 desenhos "no 2" (+ hold) | contato na superfície, `FacingCamera` |
| `<Skill>Crown` | 4×4, 8 desenhos "no 2" | coroa no chão, `FacingCameraWorldUp`, âncora na base |
| `<Skill>Ring` | 4×4, 8 desenhos | anel e poça, partícula deitada (`VelocityPerpendicular` com velocidade para cima) |
| `<Skill>Foam` | 2×2 | tufos de espuma na cabeça |
| `<Skill>Drop` | 2×1 (redonda, gota longa) | gotas (`VelocityParallel` para a longa) |

Passos (processo validado pela Fireball V2, `ART_PIPELINE.md` §11–12):
1. O dono define a skill (números em `Config/Abilities`).
2. Plano curto: tempos reais, câmera e raio no lugar dos provisórios daqui.
3. Assets de publicação + manifesto.
4. Look `Looks/<SkillId>/v1` com `strictTextures` e adaptador do lab `Effects/<Skill>Skill.luau`.
5. O dono publica e os ids vão para `tools/vfx/ids/<Look>.txt`.
6. VFX Lab: nas câmeras de quem lança, lateral e alvo, de dia e de noite.

O que testar primeiro no Lab, por risco:
- Ponta de U do `Trail` (qual lado fica no anexo).
- Costura entre `Beam`s encadeados (`TextureLength` = comprimento do segmento).
- Ordem de desenho de duas fitas translúcidas.
- Partícula deitada em piso claro.
- Custo com várias correntes ao mesmo tempo.

Orçamento estimado `[INF]` por corrente:

| Momento | Instâncias |
|---|---|
| Voo | 2 `Trail`, 1 `Beam`, 2 emissores |
| Impacto | 1 `Beam` (cortina) e 4 emissores, todos one-shot |

São 6–7 texturas pequenas no total. A Fireball V2 tem 18. Menos imagens porque a fita substitui o impostor.

**Não fazer**: chama azul; esfera translúcida; nuvem de partículas no lugar da massa; respingo que cobre o alvo; branco
dominante (vira gelo ou luz); `LightEmission` alto (vira neon).
