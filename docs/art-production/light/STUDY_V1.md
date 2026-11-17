# Luz — kit visual, estudo V1 (VFX Lab)

Branch `gameplay`, base `main@ce2576a` (2026-11-17). Kit experimental `src/client/Vfx/Light/`; demonstrador
`LightStudy/A|B|C`. **Não são skills**: nenhum dano, cura, buff, alcance nem recarga. Uma rodada de estudo e de prévias.

- **A, projétil**: concentração num ponto, lançamento rápido com rastros afilados, impacto preciso.
- **B, feixe**: preparação visível, raios convergindo, feixe contínuo com estrutura interna, impacto direcional.
- **C, expansão**: concentração intensa, raios divergentes, ondas no chão, centelhas, dissipação em camadas.

## 1. O que foi aberto de fato
- `knowledge/Light.md` (LD-01, p.212 já estudados antes).
- Folhas Frieren **LD-03** e **LD-05** (Fern), abertas. Delas vêm as linhas finas curvas convergindo, os feixes
  largos e chapados de borda nítida, o anel de pontos no impacto e a dissipação em formas pálidas grandes com pontos.
- Yoshida, abertas:
  - **p.196** (Y-L03): o brilho de lâmina é desenhado na diagonal, como fita enrolada;
  - **p.215** (Y-L05, A-9/A-10): o feixe termina em traços curtos e esparsos, depois vazio;
  - **p.250** (Y-L08): a luz como zonas amarelas chapadas limitadas por linha.
- Re:Zero (L03) e Frieren (L02): só a entrada do catálogo. Nenhuma folha Re:Zero foi encontrada; a Frieren entra
  pelas folhas LD-03..05.

## 2. Decisões (`[INF]`; prévias `[RENDER]` em `assets/Light/preview/`)
- **Hierarquia**:
  - núcleo: estrela de 4 pontas e corpo do feixe, a única coisa larga e branca;
  - estruturas finas: raios, arcos e anéis;
  - residual: uma `PointLight` e centelhas.
  - Nunca uma textura de glow `[INF]`.
- **Não é Lightning recolorido**: raios retos ou levemente curvos, sempre afilados, nunca serrilhados. Nenhuma
  textura do Lightning (só `IceGlint` é reaproveitada, como centelha) `[INF]`.
- **Anéis são arcos abertos**: um anel desenhado deixa 50° vazios, e a imagem `LightRing` se quebra em 4 arcos.
  Assim nunca há um círculo neon fechado `[INF]`, ecoando os anéis de pontos `[FOLHA LD-05]`.
- **O feixe tem interior**, dado pela fita `LightBeam`:
  - núcleo branco com nós de lente que viajam (`TextureSpeed`);
  - 2 filamentos pálidos;
  - destaques diagonais em fita `[LIVRO p.196]`.
  - Por fora, 2 hélices curtas de refração correm ao longo dele, mais pulsos de anel.
  - Ele fecha afinando e termina numa linha de centelhas esparsas `[LIVRO p.215]`.
- **Ritmo**: os raios são redesenhados em 24 desenhos/s (em degraus). Abrem em 2 desenhos, seguram, afinam em
  3–4 desenhos, e a luz residual também desce em 4 degraus `[INF]`.
- **Dia/noite** `[RENDER]`: com `LightEmission` 0,4 o contorno âmbar some no piso claro e tudo lava para branco;
  à noite o dourado lê bem. O kit usa 0,2 com os tons assados e `LightInfluence` 0. Decisão não re-renderizada
  (uma rodada só).

## 3. Implementação (`src/client/Vfx/Light/`, `Effects/LightStudy.luau`)
- `init`: `play`, `KitTuning` (`preset/tune/reset/forceTier`), `missing/published` e `stats`.
  - **LOD**: a play vira Low quando está a mais de 140 studs da câmera ou quando há mais de 900 Beams de fita vivos.
  - **Low**: sem luz, sem ecos, arcos nem segunda onda; menos raios, segmentos e partículas.
- `LightPresets`: todos os números.
- `LightFx`:
  - estrela, anel (plano ou de frente), pulso e centelhas, com emissores compartilhados por play;
  - `PointLight` com orçamento: 1 por play e 4 vivas no total.
- `LightScenes`: as 3 cenas numa timeline sobre o `KitDriver` compartilhado (um Heartbeat).
- **Reuso sem alterar**:
  - `Wind/WindRibbon`: fitas afiladas e pool, também usado para o corpo do feixe com `LightBeam`;
  - `KitDriver`, `KitTuning`, `Scope`, `Particles`;
  - `IceGlint`.
- **Pré-carga**: `assets = Light.published()`.
- **Texturas novas** (4, tons assados, Color branco): `LightStar`, `LightRay`, `LightBeam`, `LightRing`. A fonte é
  `assets/Light/generate.py` e o manifesto fica em `assets/Light/publish/manifest.json`.

## 4. Publicar e testar (dono, Studio)
1. Publicar os 4 PNG de `assets/Light/publish/`. Colar os ids em `tools/vfx/ids/LightStudy.txt`.
2. Rodar `python -I -X utf8 tools/vfx/check_assets.py --set-file tools/vfx/ids/LightStudy.txt`, depois o `check`,
   depois reiniciar o `rojo serve`.
3. Seguir o roteiro em `docs/VFX_LAB.md` seção 18 (L1–L8).

Sem ids, nada de fita, estrela ou anel é desenhado (`VFX_LIGHT_NOT_READY`): não avaliar a arte assim.

## 5. Limites
- **Não visto no Studio**: nada disto. O harness prova a limpeza, o orçamento de luzes, o tier e a ausência de
  substitutos; não prova aparência nem custo.
- **Visto de ponta**: fitas retas vistas exatamente na direção da câmera colapsam (limitação de Beam `FaceCamera`).
  Os raios curvos e as hélices atenuam isso.
- **Partículas que já existem**: as estrelas usam `Lifetime` fixo por emissor. Mudar `tune` de tamanho ou vida
  cria outro emissor na play seguinte, sem efeito nas partículas vivas.
- **Chave antiga**: `LightFlash` (biblioteca `light_flash`, vazia) continua em `VfxAssets` e não é usada por este kit.

## 6. Studio (dono, 2026-11-17, `integration`): aprovada artisticamente como kit experimental V1
Ids das 4 texturas publicados (`assets/Publish/LightDarknessBlueFireV1/`, 76 ids no total).

`LightStudy/C` ×10 (`MYEVfxLab`):

| Casts | Quadro médio / p95 | FPS mín. |
|---|---|---|
| 130 | 16,7 / 18,1 ms | 30 |

**Limites destes números:**
- uma execução, num computador só (o do dono), no Studio;
- os trechos enviados **não comprovam a limpeza residual**: não trazem a linha de sobras do relatório;
- nada medido em celular nem no cliente publicado;
- o trecho não traz Lua, Beams nem instâncias.

**Decisão do dono:** preservar a aparência atual. Nenhuma pendência artística.

Backlog central: `docs/art-production/BACKLOG.md`.
