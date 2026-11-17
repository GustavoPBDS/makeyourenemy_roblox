# Water V1 (e Lightning) no Studio: registro da primeira rodada

Worktree `MakeYourEnemy-Integration`, Play na visão Client, roteiro `tools/vfxlab/MYEVfxSuite.lua`. Relatórios do
dono: `stress`, `mixed`, `cleanup`, `heavy` (2026-11-17, 11:17 a 11:30). A imagem e o vídeo citados pelo dono não
chegaram à sessão: o diagnóstico visual abaixo vem do código, das texturas e dos relatórios.

## 1. Avaliação do dono
- "Gostei da direção artística de Water, especialmente Healing H2." H2 fica **como está** (nenhum ajuste).
- Problema: "em determinadas perspectivas, a frente da massa líquida parece vazia, oca ou incompleta. O rastro e as
  laterais aparecem, mas a cabeça do projétil não possui volume suficiente."
- Desempenho de Water e Healing promissor; limpeza com zero sobras em todas as linhas.

## 2. Falhas de carregamento (investigadas antes de mexer em texturas)
| Id | Chave | Tipo | Nome no Roblox | Moderação | Conteúdo |
|---|---|---|---|---|---|
| 93221227516410 | `LightningStudyCrackle` | Image (1) | igual à chave | Completed | não baixado |
| 103899703537930 | `WaterCrest` | Image (1) | igual à chave | Completed | não baixado |
| 113177408030374 | `WaterPuddle` | Image (1) | igual à chave | Completed | não baixado |
| 113841773454962 | `WaterFilm` | Image (1) | igual à chave | Completed | miniatura confere com o PNG |
| 109723258485401 | `WaterFoam` | Image (1) | igual à chave | Completed | miniatura confere com o PNG |

Fonte: API pública do Roblox (`economy.roblox.com/v2/assets/<id>/details` e `thumbnails.roblox.com/v1/assets`),
consultada em 2026-11-17. As 30 chaves foram conferidas do mesmo jeito, e todas batem. Criador: a conta do dono.
Envio: 13:58 UTC (10:58 no horário do teste), cerca de 20 a 30 minutos antes das rodadas.

**Conclusão:** os ids estão certos, são imagens, pertencem ao dono e foram aprovados na moderação. O Output do
Studio registrou `failed due to: No asset content representation found while do_not_fallback_to_baseline is set to
true`. A hipótese é indisponibilidade logo depois do envio, enquanto o Roblox ainda processava as imagens. Ainda
falta repetir o teste para confirmar. Nenhum id foi trocado e nenhuma textura foi publicada de novo.

**Efeito no teste:** um id com falha deixa a camada invisível, porque não há substituto. Na rodada, a cabeça ficou
sem `WaterFoam` e o corpo sem `WaterFilm`. Isso agravou a frente vazia, mas não a explica sozinho (seção 3).

## 3. Frente oca: diagnóstico
| Hipótese | Resultado |
|---|---|
| Textura ausente | **Contribui**: `WaterFoam` (espuma da cabeça) e `WaterFilm` falharam nessa rodada |
| Orientação do `Trail` | Descartada: mesma convenção (U 0 na ponta nova) da `FireballV2Trail`, aprovada no Studio sem a cópia invertida. `WaterFlow1..4` têm o nariz cheio em U 0 |
| Estiramento | Descartado: corpo de 34 × 0,32 ≈ 10,9 studs por 2,3 de largura (4,7:1) para uma imagem de 5,3:1 |
| Orientação dos `Attachment`s | Sem defeito: os do corpo ficam nos lados da cabeça, e o `Trail` usa `FaceCamera` |
| Geometria do meio arco | **Contribui**: visto de frente, o arco do `WaterCurl` contorna um espaço sem nada dentro |
| Transparência e ordem de desenho | Secundária: corpo com 0,05; sem ordenação garantida entre `Trail` e `Beam` |
| **Perda de volume pela perspectiva** | **Causa principal**: um `Trail` é uma fita. Vista de frente (ou de trás, na ponta), ela se reduz a uma linha. Na cabeça só sobravam o arco e a espuma, que não ficava na cabeça (partículas soltas a 34 studs/s ficam para trás) |

## 4. Correção (Luau, sem textura nova)
- Camada `front` em `WaterCurrent.luau`: partículas `WaterDropRound` voltadas para a câmera, presas à cabeça
  (`LockedToPart`).
  - Ficam a 0,1 da largura atrás da ponta, dentro do nariz do corpo.
  - São cerca de 4 por corrente, em todos os tiers (é o próprio corpo, então não depende da qualidade).
  - Surgem e somem com transparência, e giram até ±20°.
- `WaterDropRound` já tem as três cores do corpo (realce claro, azul médio, lado escuro).
- Presets: `head = { size = 0.95, life = { 0.14, 0.22 }, rate = 24 }`, e C com `size = 0.8`, porque a crista já
  ocupa a frente. `size` é o diâmetro visível em fração da largura. `Water.tune("B", { head = { size = 0 } })`
  desliga a camada, para comparar antes e depois.
- Fica igual: corpo, película, meio arco, espuma, gotas, crista, impacto, qualidade, noite e toda a cura (H1/H2).
- Valores são escolha técnica inicial, ajustáveis por `tune`. **TESTE MANUAL** decide.

## 5. Relatório de carregamento (lab e roteiro)
- **Antes:** `ASSET_LOAD_FAILED x61: ... could not load <id>`. Uma linha por código, a contagem misturava assets e
  rodadas, e só ficava o último id. A pré-carga também repetia o mesmo id para cada emissor.
- **Agora:**
  - uma linha por asset, com a chave do `Config/VfxAssets`, as vezes e os efeitos;
  - cada rodada do relatório ganha `load failed (this run): <Chave id> xN`;
  - a linha de erro do próprio motor (`ContentId: ... failed due to: ...`) entra na rodada aberta;
  - a pré-carga pede cada id uma vez por rodada.
- Roteiro: cada linha `[VFXSUITE]` ganha `LOAD FAILED <chaves>` daquela etapa. `Su.readiness()` agora carrega cada
  id publicado e lista os que falharem naquele momento.

## 6. Pendente (TESTE MANUAL)
Repetir as rodadas com `ASSET_LOAD_FAILED` e conferir a frente da corrente de vários ângulos
(`docs/VFX_LAB.md` 13.6).

## 7. Segunda rodada (2026-11-17, à tarde)
**Dono:**
- "Todas as texturas da Water e da Healing agora carregam corretamente." Isso confirma a seção 2: a falha era
  temporária.
- "a correção artística exagerou no tamanho e na presença da cabeça do projétil. O resultado parece uma água-viva ou
  uma bola azul com uma cauda". Pediu um meio-termo entre as duas versões.

**Lightning, as "cinco falhas":**
- A única textura da Lightning com falha nos relatórios é `LightningStudyCrackle` (93221227516410).
- O `x5` das linhas "Lightning C x10" da `cleanup` e da `heavy` era o mesmo id contado uma vez por instância que o
  usava. O lab antigo pré-carregava instância por instância, e cada descarga desenha a carga em vários `ImageLabel`.
- Conferido de novo nesta rodada: tipo Image, moderação Completed, e a miniatura é a folha 4×4 dos fragmentos.
- O lab atual conta cada id uma vez por rodada e lista as falhas por chave. Se `Crackle` voltar a falhar, a linha
  `LOAD FAILED` dirá.

**Correção (Luau, sem textura nova):** `head.mode` por preset, com três modos.

| Modo | O que desenha | Variante no lab |
|---|---|---|
| `off` | nada além do meio arco e da espuma (primeira versão) | `WaterStream/<A\|B\|C>-head-off` |
| `reduced` (padrão) | nariz: 3 fitas curtas de `WaterCurl` (4 na C) | `…-head-reduced` = `WaterStream/<A\|B\|C>` |
| `intermediate` | o nariz mais um aglomerado de 2 gotas `WaterDropRound` pequenas e fora do centro | `…-head-mid` |

- **Nariz (`reduced`):**
  - as fitas saem de uma ponta logo à frente da cabeça e entram no corpo atrás dela;
  - um anel que gira devagar e respira com a cabeça;
  - fitas voltadas para a câmera: de frente fecham a cabeça, de lado afinam o corpo num nariz;
  - fluxo da ponta para o corpo (`TextureSpeed`).
- **Aglomerado (`intermediate`):** gotas com 0,45 e 0,32 da largura, contra 0,95 da gota única anterior (redução
  de 53% e 66%).
- **A/B/C** diferem no movimento e no volume, não só no tamanho:

| Preset | Movimento | Nariz |
|---|---|---|
| A | tenso e rápido: balanço 0,12, respiração 3,4/s | longo e pontudo, gira a 1,3 volta/s |
| B | pesado e rolando; continua a referência | igual à referência |
| C | onda lenta: sobe e desce 0,2, respiração 1,6/s | curto, achatado (0,55), 4 fitas, gira a 0,25 volta/s |

- Fica igual: corpo, película, meio arco, espuma, gotas, crista, impacto, escorrimento, poça, dissipação e toda a
  Healing.
- **TESTE MANUAL:** os números são técnicos e iniciais. A escolha do modo e os ajustes são do dono, no Studio.

## 8. Encerramento da etapa (2026-11-17)
**Dono:**
- "Aprovo artisticamente o head-mid da Water." Ele virou o padrão de A, B e C; `off` e `reduced` ficam para reuso.
- "Os resultados dos testes de Lightning, Water, Healing, Mixed, Stress, Cleanup e Heavy são suficientemente
  satisfatórios para encerrarmos esta etapa."

**Registro das medições:**
- As medições de stress da Water (relatórios de 14:18 a 14:22) usaram o modo **reduced**.
- O **head-mid** foi aprovado artisticamente e testado individualmente, sem nova rodada de stress.
- A diferença de custo é de 2 partículas presas por corrente.

| Etapa | p95 / máx. (ms) | fps mín. | Pico de instâncias | Sobras |
|---|---|---|---|---|
| Water B ×20 High | 18,1 / 25,1 | 40 | 3080 | 0 |
| Water B ×50 High | 18,4 / 55,0 | 18 | 7700 | 0 |
| Heal H2 ×20 High | 18,1 / 19,2 | 52 | 1000 | 0 |
| Mixed ×15 High | 22,0 / 40,8 | 25 | 6248 | 0 |
| Cleanup (10 interrupções) | — | — | — | 0 em todas |

Lightning: `docs/art-production/lightning/PERFORMANCE.md` seção 8.

**Carregamento:**
- A primeira etapa de Heal da sessão teve `LOAD FAILED HealFlow2, HealFlow3, HealFlow4, HealGlint, HealPuddle`. O
  Output também registrou `HealGlint` "No asset content representation found".
- A etapa seguinte (Heal ×20) carregou tudo.
- Mesmo padrão das rodadas anteriores: falha temporária na primeira busca.
- Correção:
  - `Vfx/Preload` busca os ids antes do uso, com até 3 tentativas espaçadas (`GameConfig.Vfx.Preload`);
  - o lab chama `Vfx.preload()` ao abrir;
  - os looks oficiais pré-carregam a versão ativa no início do jogo.
