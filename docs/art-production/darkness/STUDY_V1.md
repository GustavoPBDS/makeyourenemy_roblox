# Darkness V1: estudo direcionado e kit experimental (branch `content`, base `main@ce2576a`, 2026-11-17)

Darkness é elemento oficial. Modo: `/mye-art-production build`, plano aprovado pelo dono no pedido ("sem aprovação
intermediária"). Estudos visuais, não skills: nada de dano, puxão, debuff, alcance ou cooldown; a absorção é só desenho.

## 1. Referências realmente abertas
| ID | Observado | Uso no kit |
|---|---|---|
| DK-01 `[FOLHA]` (Re:Zero) | Corredor em tom baixo azul-petróleo; num quadro a cena inteira cai para quase preto e as figuras somem nele; silhuetas escuras (asas, membros) recortadas só por serem mais escuras que um fundo um pouco mais claro; o único brilho é um ponto azul pequeno e isolado. | O escuro é tirar luz, não uma cor acesa: `LightInfluence` 0, `LightEmission` 0, sem luzes. O brilho é escasso: só uma orla fina. |
| DK-02 `[FOLHA]` | Fragmentos claros soltos contra o escuro, depois espalhados pelo chão; formas escuras de borda rasgada sobre o piso de pedra. | Fragmentos (`DarknessFleck`) com orla fina para se recortarem; manchas no chão (`SurfaceGui`). |
| DK-03 `[FOLHA]` | Uma névoa escura enche o corredor e a figura quase desaparece; planos gerais escuros alternados com closes bem iluminados; num quadro, uma moldura escura irregular se fecha em volta do rosto. | Pressão = o escuro se fecha para dentro (convergência, absorção, retração), nunca uma explosão que fica. |
| Yoshida p.261 `[LIVRO]` | Ciclo lento de 4 desenhos, cada um segurado 3 quadros (8 por segundo). | Massas fervem "no 3" (8/s); tendões "no 2" (12/s); explosões "no 1" (24/s). |

LD-08 já estava registrada em `knowledge/Darkness.md` e não foi reaberta. Nas três folhas DK o escuro é azul-petróleo
dessaturado, não roxo: o violeta do kit é pedido do dono, não evidência delas.

## 2. Direção (conceito único)
Uma massa de sombra é **um só corpo**: lóbulos rasgados que se fundem numa silhueta, núcleo quase preto, faixa violeta
profunda por dentro da borda e uma **orla fina violeta só por fora**. Tudo nasce juntando (lóbulos espalhados e
fracos se aproximam), pausa, age, e termina **puxado de volta**: retrai, se parte em lóbulos que se afastam e somem um
a um, perde densidade. Os pedaços caem para dentro, nunca para fora.
- **A, projétil:** a massa se junta na mão em degraus, com fragmentos e linhas escuras sugados; pausa; voa com os
  lóbulos de trás arrastados no sentido da tela e três tendões nadando atrás; no contato abre em dois desenhos, deixa
  uma mancha, espalha tendões que se enrolam sobre a superfície e retrai em quatro degraus.
- **B, corrente:** uma mancha abre aos pés; quatro tendões rastejam pelo chão em caminhos curvos diferentes, brotam
  galhos que se enrolam e recolhem, e sobem em espiral em volta do alvo; uma massa se junta sobre ele; ao soltar,
  os tendões se desprendem da raiz e escorrem para o alvo enquanto tudo se parte.
- **C, vórtice:** uma poça gira cada vez mais rápido; correntes em espiral logarítmica e massas pequenas são
  engolidas pelo núcleo (cada uma o faz pulsar); o núcleo comprime (a orla esquenta), explode em dois desenhos com
  tendões caídos e se desfaz em lóbulos, com resíduos voltando para dentro.

## 3. Técnica (decisões novas)
- **Compositor de massa** (`Darkness/DarknessMass`): 4 a 10 lóbulos num único canvas GUI, em três camadas por
  `ZIndex`: as células dilatadas de todos os lóbulos (orla), depois as do corpo (faixa), depois as erodidas (núcleo).
  - A união lê como uma silhueta, sem emendas entre os lóbulos e com a orla só no contorno externo. Nenhuma esfera.
  - Ar: `BillboardGui` (a mesma massa de qualquer ângulo). Superfície: `SurfaceGui` numa peça fina invisível alinhada
    à normal (mancha legível de cima e de lado; serve para parede).
  - `LightInfluence` 0 nos canvases: as cores são as do desenho; a orla mantém a massa legível em mapa escuro sem
    iluminar nada.
  - Assimetria fixa: um lado de cada massa alcança mais (`bias`); os lóbulos fervem só nos desenhos segurados.
  - Arrasto: os 3 lóbulos de trás de uma massa em movimento se esticam na direção do movimento **vista na tela**
    (eixos da câmera), porque o canvas é sempre de frente.
  - Fragmentação: cada lóbulo voa ao longo do próprio ângulo, encolhe e some no seu próprio momento (`fadeAt`).
- **Tendão** (`Darkness/DarknessTendril`): reaproveita `Wind/WindRibbon` sem alterar.
  - A textura é um perfil só na largura (igual ao longo do comprimento): as juntas da polilinha não mostram costura.
  - Borda rasgada = variação de largura por vértice, segurada por desenho; contorção = onda que percorre a espinha,
    nula na raiz ancorada.
  - Janela da espinha: cresce pela ponta, recolhe para a raiz ou desliza (`detach` afina as duas pontas).
  - `LightEmission` 0 e `ZOffset` -0,5: escuro de verdade, atrás das massas.
- **Absorção**: emissores em esfera com `ShapeInOut = Inward` (velocidade = raio/tempo): fragmentos e linhas escuras
  chegam ao centro ao mesmo tempo. Linhas = `LightningStudySpark` tingida de violeta escuro (sem id novo).
- **Três texturas** (`assets/Darkness/v1/publish/`): `DarknessMass` (5 formas × 3 versões, máscaras brancas),
  `DarknessTendril` (perfil, cores no arquivo), `DarknessFleck` (4 fragmentos, cores no arquivo).
- **Cores:** núcleo (9, 7, 14), faixa (30, 17, 50), orla (128, 88, 186), orla quente (168, 128, 222) só na compressão
  de C, linhas (52, 34, 80). Nenhum Neon, nenhuma luz.
- **Infraestrutura reaproveitada:** `KitTuning`, `KitDriver` (um Heartbeat para todas as execuções), reserva de
  canvases (24) e de Beams (a do `WindRibbon`, compartilhada com Vento), esvaziadas com a última execução; LOD por
  distância (120), Beams vivos (900) e rótulos vivos (420); pré-carregamento pelo `assets` do demonstrador.

## 4. Entregáveis
- Kit: `src/client/Vfx/Darkness/` (`init`, `DarknessPresets`, `DarknessMass`, `DarknessTendril`, `DarknessFx`,
  `DarknessScenes`).
- Demonstrador: `Effects/DarknessStudy` (`DarknessStudy/A|B|C`).
- Assets: `assets/Darkness/v1/publish/` (3 PNG + `manifest.json`); ids em `tools/vfx/ids/DarknessV1.txt`; gerador
  `assets/VfxLibrary/prototypes/darkness/export_darkness_v1.py`.
- Imagens: `assets/Darkness/v1/preview_textures.png` e `preview_scenes.png` (A em voo, A no contato, B, C; piso claro
  em cima, escuro embaixo; composição chapada pela regra do kit: **não é o Roblox**).
- Testes: `tests/specs/DarknessVfx.spec.luau` (registro, três camadas, manchas, tendões, Low, texturas estritas, parar
  a qualquer momento, sobreposição, limpeza, ajuste e LOD).

## 5. Estado e riscos
- **TESTADO (harness):** ciclo de vida e contrato. **NÃO TESTADO:** aparência, leitura por ângulo, ordenação e custo
  no Studio (ids vazios: nada aparece até publicar).
- Riscos a conferir no Studio:
  - ordenação entre os canvases GUI e os Beams (tendão piscando na frente ou atrás da massa);
  - a orla pode sumir em piso claro de dia ou acender demais em mapa escuro (`Common.opacity.rim`, `colors.rim`);
  - borda reta se um lóbulo passar do `span` de uma mancha (`SurfaceGui` corta no limite da peça);
  - a mancha disputando profundidade com o piso em ângulo raso (`canvas.lift` 0,04, `ZOffset` 1);
  - `LightningStudySpark` pode ler elétrica demais mesmo tingida.
- Custo previsto em High (pico): A ~60 Beams + ~55 rótulos; B ~110 Beams + ~70 rótulos; C ~110 Beams + ~100 rótulos.
  Low corta lóbulos, tendões, galhos, satélites e partículas.

## 6. Studio (dono, 2026-11-17, `integration`): kit experimental V1, com refinamento pendente
Ids das 3 texturas publicados (`assets/Publish/LightDarknessBlueFireV1/`, 76 ids no total).

`DarknessStudy/C` ×10 (`MYEVfxLab`):

| Casts | Quadro médio / p95 | FPS mín. |
|---|---|---|
| 150 | 16,7 / 18,9 ms | 26 |

**Limites destes números:**
- uma execução, num computador só (o do dono), no Studio;
- os trechos enviados **não comprovam a limpeza residual**: não trazem a linha de sobras do relatório;
- nada medido em celular nem no cliente publicado;
- o trecho não traz Lua, Beams nem instâncias.

**Pendências (não resolvidas):**
1. Alguns efeitos somem ao mudar o ângulo da câmera: investigar orientação das fitas e das Beams, camadas e LOD.
2. Leitura em ambientes noturnos.
3. Continuidade, profundidade e presença das massas sombrias.

Backlog central: `docs/art-production/BACKLOG.md`.
