# Earth — kit visual, estudo V1 (VFX Lab)

**Status (2026-11-17)**:
- Kit e demonstradores **A/B/C** implementados na `gameplay` (base `main@278c401`).
- Assets gerados, **não publicados**.
- Nada `[RBX]` até o dono importar as malhas, publicar as texturas e testar.
- Não é skill: sem dano, hitbox, alcance nem cooldown.

## 1. O que foi aberto de fato
| Fonte | O que mostrou | Usado em |
|---|---|---|
| `[FOLHA LD-12]` | Blocos em planos chapados de 2 tons, com rachaduras finas escuras sobre as faces. Fragmentos de tamanhos muito diferentes (de bloco enorme a lasca). Poeira baixa, rolando, com grãos escuros. | atlas `EarthRock` (planos, contorno, rachaduras), tamanhos dos fragmentos |
| `[FOLHA EL-03]` | Massa angulosa escura e, depois, nuvem de gomos claros em 2 tons com detritos alongados dentro. | `EarthDust`, `EarthChips` |
| `[LIVRO p.267]` (Y-S03) | Fumaça como aglomerado de gomos de tamanhos diferentes, cada um com sombra embaixo. Variar a forma de cada gomo para parecer orgânico. | `EarthDust` |
| `[LIVRO p.306]` (Y-S08) | Lascas longas e finas; o brilho fino e comprido de uma lasca dá sensação de força. | `EarthChips`, faixa de brilho do atlas |
| `[FOLHA EL-02]`, `[LIVRO p.266]` | Já registrados em `knowledge/Earth.md`. | erupção em sequência (C), leque de detritos |

Lido só como página de preparação, sem conteúdo útil: livro p.303.

## 2. Decisões (`[INF]`; prévias `[RENDER]` em `assets/Earth/preview/`)
1. **Rochas**: malhas low-poly, não cubos.
   - **Forma**: casco convexo de poucos pontos, cortado por 2 a 4 planos. Isso dá poucos planos grandes de tamanhos diferentes.
   - **Tipos**: 3 blocos, 2 espinhos com joelho e ombro (nunca um cone), 1 pilar de topo quebrado e 1 placa.
   - **Arquivo**: `EarthRocks.glb`, 7 malhas de 9 a 18 faces.
2. **Planos de anime**: um atlas para todas as malhas (`EarthRock`), pintado com alpha sobre a `Color` da peça.
   - Topo mais claro, base mais escura, contorno escuro em toda aresta.
   - Brilho fino logo abaixo do plano de cima; rachaduras nas faces grandes.
   - A cor vem do chão onde o efeito nasce (55% da cor do chão), então a mesma rocha lê como areia, pedra ou terra.
   - Lava reaproveita as malhas e troca só o atlas.
3. **Peso pelas curvas** (`EarthMotion`):
   - sobe rápido e freia (quártica de saída), passa do ponto e assenta;
   - arremesso começa lento (`accel` 0,07 s) e fica rápido;
   - queda acelera e para seco;
   - fragmento quica uma vez, para e afunda;
   - nada flutua.
4. **Hierarquia**: massa principal > fragmentos de tamanhos variados > lascas > poeira.
   - A poeira fica embaixo e nunca encobre o alvo.
   - Sem clarão nem explosão de fogo.
5. **Contorno extra** (`Highlight`) só nas 4 jogadas mais prioritárias em detalhe 3.

| | A — projétil | B — elevação e impacto | C — erupção |
|---|---|---|---|
| Antecipação | rachadura e lascas sob a mão; a rocha sai do chão e passa da mão; puxada para trás | rachadura e tremor (0,24 s); depois o tremor das rochas no alto | rachadura correndo do lançador ao alvo (55 studs/s) |
| Ação | arremesso com aceleração e giro, poeira curta atrás | 5 rochas sobem defasadas mais 2 placas; ficam no alto e caem acelerando | espinhos crescendo e inclinados para a frente e para fora; anel de 5 pilares no fim |
| Impacto | 9 fragmentos refletidos na superfície; lascas, poeira, rachadura onde bateu (parede, chão ou alvo) | rachadura larga, anel de poeira, lascas; rochas pequenas se partem, a grande fica cravada | coluna de fragmentos, anel de poeira, lascas |
| Dissipação | fragmentos param e afundam | tudo afunda | topos se quebram, tudo afunda |

## 3. Implementação (`src/client/Vfx/Earth/`, `Effects/EarthStudy.luau`)
Componentes reutilizáveis:
- `EarthRocks`: malhas e pool.
- `EarthMotion`: movimentos.
- `EarthPlay`: rachadura, poeira, lascas, fragmentos, cor do chão.
- `EarthDriver`: um heartbeat, prioridade, detalhe, contorno, orçamento, `BulkMoveTo`, linha `EARTH_STUDY_COST`.
- `EarthScenes`: A, B e C.

Os números artísticos ficam só em `EarthPresets`. Aproveitado da infraestrutura existente:
- **Pool**:
  - rochas ociosas ficam fora do palco entre jogadas e são destruídas quando a última termina;
  - um fragmento é uma malha do pool, não uma instância nova a cada vez.
- **LOD, prioridade e orçamento**: a técnica do Lightning (`lightning/PERFORMANCE.md` seção 9).
  - O tamanho na tela vem da rocha principal (48 / 20 / 8 px).
  - Detalhe 3 = tudo.
- **`BulkMoveTo`**: todas as rochas de todas as jogadas numa chamada por heartbeat. Técnica nova; o Lightning move `Attachment`s.
- **Pré-carregamento**: `assets` do registro = ids publicados; o lab pré-carrega.
- **Impostor**: não usado. As rochas são geometria de verdade, encaram a câmera de qualquer ângulo e custam pouco (opacas).
- **Sem substituto**:
  - malha ausente = silhueta lisa (`Part`);
  - textura ausente = camada não desenhada;
  - `VFX_EARTH_NOT_READY` uma vez. Nada disso é avaliado como arte.

Mudança compartilhada fora da pasta: `tests/harness/Fake.luau` ganhou `Workspace:BulkMoveTo` (só teste).

## 4. Publicar e testar (dono, Studio)
1. **Malhas**:
   - Studio → Avatar → Import 3D → `assets/Earth/publish/EarthRocks.glb`;
   - criar `ReplicatedStorage.Assets.Vfx.Earth` e mover para dentro as 7 MeshParts, com os nomes intactos;
   - o jogo troca a textura e o tamanho delas.
2. **Texturas**:
   - publicar as 4 imagens de `assets/Earth/publish/` (`EarthRock`, `EarthDust`, `EarthChips`, `EarthCrack`);
   - colar os ids em `tools/vfx/ids/EarthStudy.txt`;
   - rodar `python -I -X utf8 tools/vfx/check_assets.py --set-file tools/vfx/ids/EarthStudy.txt` e o `check`;
   - reiniciar o `rojo serve`.
3. **Lab**: `L.play("EarthStudy/A")`, `"B"` e `"C"`; câmeras Gameplay, Side e Front; dia e noite.
   - Ajuste ao vivo: `E = require(game.Players.LocalPlayer.PlayerScripts.Client.Vfx.Earth)`, depois `E.tune("A", { size = 2.4 })` e `E.reset()`.
   - Qualidade: `E.forceTier("Low")`.
   - Comparar sem LOD: `E.setLod(false)`; voltar com `E.setLod(true)`.
4. **Conferir**:

| # | Item | Esperado |
|---|---|---|
| E1 | Atlas sobre a cor | planos claros em cima, escuros embaixo, contorno em toda aresta; se a textura cobrir a cor (rocha preta e cinza sem a cor do chão), o Studio não aplica o alpha sobre `Color` e o atlas precisa de outra forma de tingir |
| E2 | Malhas importadas | tamanhos e nomes certos; nenhuma rocha virada ou escalada errado |
| E3 | Peso | sobe e freia, cai e para seco, fragmento quica uma vez e para; nada flutua |
| E4 | Leitura | A concentrado e rápido; B elevação e impacto; C mais forte e amplo; poeira não encobre o alvo |
| E5 | Rachadura | no chão e na parede, sem piscar (z-fighting) |
| E6 | Custo | linha `EARTH_STUDY_COST` e o Suite com `L.loop` em C; nenhum resto depois de `L.stop()` |

## 5. Limites
- As prévias são mock-ups do Blender: luz Workbench, poeira e lascas coladas em 2D por cima. Não são o Roblox.
- **[INF] a confirmar (E1)**: o alpha da `TextureID` de uma MeshPart deixa a `Color` aparecer por baixo.
- O `Highlight` tem limite de 31 por cliente para tudo; o kit usa no máximo 4.
- Harness: 11 testes de ciclo de vida, pool, LOD, qualidade, parede e `stop()`. Não mede tempo nem aparência.

## 6. Studio (dono, 2026-11-17, `integration`): aprovado como kit visual V1 reutilizável
Ids das 4 texturas publicados e as 7 malhas importadas.

`EarthStudy/C` ×10 (`MYEVfxLab`):

| Casts | Quadro médio / p95 | FPS mín. | Lua p95 / máx. | Pico de Parts | Criados / reaproveitados | Efeitos ativos (pico) |
|---|---|---|---|---|---|---|
| 130 | 16,7 / 18,3 ms | 29 | 2,58 / 6,09 ms | 421 | 463 / 3205 | 28 |

**Limites destes números:**
- uma execução, num computador só (o do dono), no Studio;
- os trechos enviados **não comprovam a limpeza residual** (não trazem a linha de sobras do relatório);
- nada medido em celular nem no cliente publicado.

**Malhas fora do Rojo.** As 7 MeshParts ficam em `ReplicatedStorage.Assets.Vfx.Earth`, importadas à mão a partir de
`EarthRocks.glb`. Os nomes e a hierarquia estão em `assets/Publish/EarthIceV1/IMPORT_MESHES.md`:
- `RockChunk1`, `RockChunk2`, `RockChunk3`;
- `RockSpike1`, `RockSpike2`;
- `RockPillar`, `RockSlab`.

Elas existem só no place salvo. O Rojo não as cria nem as apaga, porque `Assets` está fora do `default.project.json`.
Um place novo, ou uma cópia sem elas, precisa reimportá-las. Sem as malhas, o kit desenha silhuetas lisas e avisa
`VFX_EARTH_NOT_READY`.

**Pendências para refinamento futuro (não resolvidas):**
1. A fumaça do `EarthStudy/A` deixa de aparecer com a câmera longe do jogador: investigar LOD, emissão e visibilidade.
2. Contraste das rochas em cenários escuros.
3. Refinamento artístico dos impactos.
