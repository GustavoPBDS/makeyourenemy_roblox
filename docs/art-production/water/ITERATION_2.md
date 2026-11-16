# Water — iteração 2 (estudo artístico, 2026-11-16)

Não é habilidade oficial. A, B e C não são níveis de poder, e H1 e H2 não têm números de jogo. Nada foi publicado e
nada foi visto no Roblox: tudo aqui é `[RENDER]` (mock-up), salvo marca. A iteração 1 continua como estava
(`STUDY_V1.md`, `water_art.py`, `water_demo.py`, saídas `water1_*`).

## 1. Revisão do dono (ponto de partida)
- **Aprovado como direção técnica preliminar:** fitas texturizadas.
- **O que preservar:** a corrente em voo. É contínua, com cabeça volumosa e um rastro que afina.
- **O defeito central:** vários assets pareciam ilustração vetorial infantil, ícone ou emoji.
- **O que mais precisava melhorar:** o impacto, que parecia uma flor azul de centro escuro e pétalas; a coroa, que
  parecia coroa de rei; as gotas e a espuma de bolinhas iguais; a dissipação só por opacidade; e a cura, que era uma
  dupla hélice rígida.

## 2. Referências revisitadas (com foco em silhueta e distribuição de massa, não em cor)
| Fonte | Páginas / quadros | O que tirei para a iteração 2 |
|---|---|---|
| Yoshida cap. 2 | p.101–102 (B-2…B-5), p.122–123 (A-4…A-7), p.128–130 (B-4…B-9) | ver §3 |
| Yoshida cap. 5 | p.317 (B-1, B-2: balão de água) | ruptura: a forma se mantém um instante e despenca em fitas |
| Katara | clipe 05, 12 quadros a partir de 1,6 s (KA-13, passo 3) | lâmina larga translúcida que bate no chão e explode em leques verticais rasgados |

## 3. Observações novas (com marca)
- **Mesmo no maior respingo, a massa é uma só película.** Ela tem bordas irregulares e buracos de tamanhos
  diferentes. A espuma é uma faixa irregular por cima, com cortes, e não fila de bolas. `[LIVRO p.101 B-3, B-4]`
- **A película se rasga em pedaços irregulares, em gancho ou em lasca**, enquanto a coluna se ergue. São poucas
  gotas redondas, quase todas pequenas. `[LIVRO p.102 B-5]`
- **A água que sai de uma superfície é uma lâmina alta**, com riscos longos paralelos ao fluxo e a borda em gancho.
  As pontas se partem em lascas que voam. `[LIVRO p.122–123 A-4…A-7]`
- **Em voo, a massa leva riscos longos e curvos que seguem a borda.** Não são faixas horizontais. Os reflexos
  ovais aparecem em poucos pontos, e de tamanhos diferentes. `[LIVRO p.129–130 B-6…B-9]`
- **Na Katara, a lâmina que bate no chão sobe em leques verticais irregulares**, de alturas e inclinações diferentes,
  estreitos na base e abertos em dedos no alto. A base é uma camada baixa e larga. `[CLIPE KA-13 @1.6–2.9]`
- **A lâmina em voo é translúcida, com anéis ovais claros**, e a borda da frente é mais grossa. `[CLIPE KA-13 @1.6–2.0]`

## 4. O que mudou (técnica igual: fitas texturizadas, flipbooks, decalques, partículas)
| Componente | Iteração 1 | Iteração 2 | Por quê |
|---|---|---|---|
| Corpo da corrente | tile curto repetido ao longo da fita (`Wrap`), rolando | **uma imagem esticada da cabeça à cauda** (`Trail` em `Stretch`), 4 desenhos trocados a 12/s | some a repetição; o desenho tem cabeça volumosa, massas escuras de tamanhos diferentes que andam com os inchaços e cauda que se abre em fios que acabam em contas |
| Riscos e reflexos | faixas paralelas de mesma espessura | 7 riscos de comprimentos e espessuras diferentes, cada um atravessando o corpo na diagonal e seguindo a borda; uma lente de luz sem contorno | deixam de ser faixas; acompanham a deformação porque estão desenhados presos à borda |
| Deformação | pulsos de largura | pulsos + **onda lateral e vertical** que corre pelo corpo (mais forte na cauda) + **cabeça que respira**: quando incha, ocupa menos comprimento (comprime); quando estreita, mais (alonga) | movimento orgânico sem mudar a técnica (no Roblox: anexos do `Trail` animados e `WidthScale`) |
| Impacto | flor de frente (burst) + coroa simétrica | **massa que se espalha ao longo da superfície** em lâminas 3D (fitas presas ao ponto de contato), quase todas no sentido do fluxo; abrem buracos em fenda, rasgam em pedaços, a raiz escoa | transmite direção e velocidade; nada de flor, estrela ou olho |
| Jatos | coluna central e pétalas | 3–4 leques de alturas, larguras e inclinações diferentes, espaçados de forma irregular; abrem em dedos que terminam em bulbos redondos; se rasgam em pedaços; afundam | Katara KA-13 e Yoshida p.102; reduz a simetria |
| Água que escorre | uma cortina | 2–3 escorridos em velocidades diferentes descendo a face do alvo (o corpo continua chegando), que **desaguam** no respingo do chão | continuidade projétil → impacto → chão |
| Gotas | gota com contorno escuro e brilho redondo (emoji) | sem contorno, sem brilho redondo: película clara, barriga mais escura, um risco no sentido do movimento; alongada quando rápida, redonda e irregular quando cai; lasca de película | "líquido, não ícone" |
| Espuma | fila de bolinhas iguais | massa irregular: um núcleo, fios rasgados e pedaços soltos de tamanhos muito diferentes; zonas densas e vazias | sem repetição |
| Dissipação | anel e poça que somem por opacidade | poça que **espalha, retrai e se divide em ilhas que encolhem** (perda de volume); ondulações em arcos quebrados que afinam até zero | nada some só por transparência |
| Cura | anel de onda + duas hélices regulares + coroa nos pés | correntes que chegam pelo chão e envolvem o corpo em trajetórias **não helicoidais** (raio, altura e velocidade de giro variando), largura que respira, **duas se unem e se separam**, e dissipam esticando para cima em fios e poucas contas | pedido do dono; linguagem restauradora por movimento, transparência e composição |

## 5. As variações (mesma tecnologia, só parâmetros e desenho)
- **A — fina e concentrada.** Fita de 1,25 stud, massas escuras leves, dois fios na cauda. O impacto tem 4 lâminas e
  escala 0,65.
- **B — volumosa, de ataque comum.** Fita de 2,3 studs (a largura da iteração 1). O impacto tem 6 lâminas.
- **C — larga, como onda.** Fita de 3,4 studs, trajetória baixa e uma crista em pé sobre a corrente (faixa
  `crest_texture` com espuma irregular). O impacto tem 8 lâminas e escala 1,45.
- **H1 — suave.** Duas correntes finas e translúcidas (opacidade 0,6), poucas contas, uma poça pequena nos pés.
- **H2 — envolvente.** Três correntes mais cheias (0,85), mais uma onda baixa que envolve as pernas. Tem mais contas
  e uma poça maior.

Os tempos são os da iteração 1 e são de desenho, não de jogo: soltura em 0,45 s e chegada em 1,10 s.

## 6. Resultado e autocrítica (`[RENDER]`)
**Funciona:**
- **A corrente continua uma massa só.** A cabeça respira, a onda corre pelo corpo, e não há repetição nem faixas
  paralelas. A cauda se abre em fios.
- **O impacto se lê como água espalhando na face do alvo, no sentido do fluxo.** Ela se rasga, escorre pela face e
  chega ao chão, onde o leque e a poça continuam a mesma água. A poça se retrai e vira ilhas.
- **A cura H2 envolve o corpo sem hélice regular**, com duas correntes que se unem e se separam. A H1 tem a mesma
  linguagem, mais leve.

**Defeitos que eu mesmo achei e corrigi antes de entregar:**

| Defeito | Correção |
|---|---|
| retângulo claro na cauda do corpo (borda pintada fora da massa) | borda e película só na massa principal |
| mancha escura na cabeça (lia como olho); reflexos em anel enfileirados (bolhas, olhos) | sem massa escura na cabeça; uma lente de luz sem contorno |
| espuma em nuvens com furos redondos (olhos de novo) | massa com fios rasgados e pedaços soltos; furos só em fenda |
| gotas com contorno escuro e brilho em arco (emoji) | sem contorno: película clara, barriga escura, um risco |
| leque no chão parecia cristal ou gelo (pontas agudas, base com corte reto) | leques que alargam para cima e abrem em dedos com bulbos redondos; base com borda irregular |
| lâminas do impacto irradiando por igual de um ponto: estrela escura no centro | lâminas num leque em volta do sentido do fluxo, raízes espalhadas, só uma para trás |
| lâminas atravessando o chão e vindo demais para a câmera | presas ao chão (viram poça); descolam pouco da face |
| cura: correntes "unidas" passavam por dentro do corpo (média de pontos opostos) | união por ângulo, raio e altura, com raio mínimo |
| H1 quase invisível no piso claro | fita com mais corpo (faixa densa, não uma linha) |

**Ainda fraco (para a próxima rodada, se o dono quiser):**
- **H1 continua discreta no piso claro e na câmera alta.** É o preço do "suave e translúcido". No Roblox, um
  `LightInfluence` menor pode ajudar, mas precisa ser visto.
- **No fim da cura, as correntes que abrem e sobem viram traços quase retos** por alguns quadros.
- **O leque do chão fica muitos quadros quase igual** enquanto afunda.
- **As lâminas do impacto de lado (câmera close)** ainda leem um pouco como penas claras quando caem sobre o chão.
- **Na câmera lateral distante** a diferença entre A e B é pequena. C se distingue bem.

## 7. Recomendações para o Roblox (`[INF]`, nada visto no Studio)
- **Corpo:** um `Trail` com `TextureMode = Stretch` e quatro imagens trocadas por script a 12/s (ou um flipbook, se
  o `Trail` aceitar, a confirmar no Lab). Os anexos são animados para a onda lateral.
  - **Primeiro teste do Lab:** qual ponta da imagem o `Stretch` põe no anexo da cabeça.
- **Película em volta:** segundo `Trail` fino em hélice irregular (regra da Fireball mantida).
- **Lâminas do impacto:** `Beam`s com `FaceCamera`, curvados por `CurveSize0/1`. Cada um troca três texturas
  (inteira, com fendas, rasgada) e tem a raiz movida para fora ao escoar. São 4 a 8 `Beam`s por impacto, curtos (0,3–0,4 s).
- **Leques:**
  - **jatos no contato:** flipbook voltado à câmera e girado para o sentido do fluxo refletido;
  - **leque do chão:** `FacingCameraWorldUp`.
- **Escorridos:** dois ou três `Beam`s presos à face do alvo, ou um `Trail` num anexo que desce.
- **Poça:** flipbook de 14 quadros numa partícula deitada. A retração e as ilhas estão no desenho.
- **Gotas:** três desenhos (`moving` alinhado à velocidade, `falling`, lasca de película) com `Acceleration`.
- **Cura:** 2 `Trail`s (H1) ou 4 (H2) presos a anexos que percorrem trajetórias por script, mais uma poça deitada.
  - Sem `LightEmission` alto: o brilho controlado é o reflexo desenhado que corre pela fita.
- **Texturas estimadas:**
  - corrente: 4 do corpo, 1 de película, 1 de crista (C), 3 de lâmina, 2 folhas de leque, 1 folha de poça, 3–4 pequenas;
  - cura: 4 de fita e 1 folha de poça.

## 8. Arquivos
`assets/VfxLibrary/prototypes/water/`:
- `water2_art.py` (desenhos da iteração 2, reusa utilitários de `water_art.py`);
- `water2_demo.py` (cenas e vídeos);
- `make_board2.py` (pranchas);
- saídas `out/water2_*`:
  - `water2_ABC_gameplay.mp4`: A | B | C, câmera alta de jogo, dia em cima e noite embaixo;
  - `water2_ABC_views.mp4`: A | B | C nas câmeras de quem lança, lateral e de quem recebe (dia);
  - `water2_ABC_impact.mp4`: impacto em close a 1/2 velocidade, dia e noite;
  - `water2_heal_H1_H2.mp4`: H1 | H2 nas câmeras oblíqua (dia), close (dia) e de jogo (noite);
  - `water2_frames_<A|B|C>_impact.png`, `water2_frames_<A|B|C>_side.png`, `water2_frames_<H1|H2>.png`: quadros consecutivos;
  - `water2_board_*.png`: pranchas de todos os desenhos, piso claro e escuro.

Gerar de novo:
- tudo, em ~10 min (um vídeo por processo, para não estourar a memória como na V1):
  `D:\Apps\blender.exe --background --python assets/VfxLibrary/prototypes/water/water2_demo.py -- <gameplay|views|impact|heal>`;
- quadros-chave: o mesmo comando com `-- stills`.
