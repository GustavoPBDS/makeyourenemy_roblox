# Lava — kit visual, estudo V1 (VFX Lab)

**Status (2026-11-17)**:
- Kit e demonstradores **A/B/C** implementados na `gameplay` (base `main@2c6dc39`).
- 4 texturas novas geradas, **não publicadas**; nenhuma malha nova (as 7 do Earth).
- Nada `[RBX]` até o dono publicar e testar.
- Lava é vertente visual de Earth, não elemento nem skill: sem dano, hitbox, alcance nem cooldown.
- O que já valia para Earth (malhas, curvas de peso, pool, driver, LOD, orçamento) está em `earth/STUDY_V1.md`; aqui só o novo.

## 1. O que foi aberto de fato
| Fonte | O que mostrou | Usado em |
|---|---|---|
| `[FOLHA EL-08]` | Poça cresce pelo contorno em ~1 s. Células amarelas e laranja separadas por veios vermelho-escuros finos; borda escura e quebrada. | `LavaPool` |
| `[FOLHA EL-10]` | Poça larga vermelho-laranja; o vapor perto da lava é claro e quente, não preto; coluna vertical em camadas chapadas. | vapor × cinza, coluna de C |
| `[LIVRO p.44]` (Y-F08, B-6) | Erupção desenhada como blocos de lava alongados na vertical, com gotas soltas acima; o texto cita a variante "chuveiro". | `LavaSplash`, pulsos de C |
| `[FOLHA EL-15]` | Já registrada em `knowledge/Lava.md`. | — |

Lido só como preparação: livro p.41 (A-1, vulcão em repouso).

## 2. Decisões (`[INF]`; prévias `[RENDER]` em `assets/Lava/preview/`)
1. **Rocha de lava = atlas invertido sobre a `Color`.**
   - `LavaRock` usa exatamente o layout UV do `EarthRock`, conferido contra o PNG publicado (erro médio de alpha 0,0014). Por isso não há malha nova.
   - A crosta é quase opaca, em poucas placas grandes; as fissuras entre placas são **transparentes**.
   - Um anel vermelho contorna cada fissura; o contorno escuro em toda aresta foi mantido (leitura de anime do Earth).
   - A cor da fissura é a `Color` da peça. Esfriar é mudar uma propriedade: quente → morna → esfriando → fria, em degraus de 8 por segundo (ritmo "no 3").
   - Faces de baixo têm mais fissuras, mais largas, e poços: derretido embaixo, crosta em cima.
2. **Poça = partícula plana com flipbook OneShot** (técnica da geada do Ice):
   - esfria sozinha ao longo da vida, sem script por quadro;
   - `LightInfluence` 0: brilha à noite sem Neon;
   - células amarelas, veios vermelho-escuros, borda escura `[FOLHA EL-08]`;
   - as placas de crosta crescem da borda para o centro (15% → 35% → quase tudo);
   - a mesma poça serve de impacto colado (parede ou chão), de fluxo e de resíduo.
3. **Respingo = coroa de línguas grossas com gota na ponta** `[LIVRO p.44]`: as línguas sobem, afinam, quebram, e as gotas caem. Nunca spray fino (lê como água).
4. **Fumaça em duas** `[FOLHA EL-10]`: cinza escura subindo (o `EarthDust` tingido) e vapor claro e quente baixo, junto à lava.
5. **Brilho com contenção** (Fire V2):
   - nenhum Neon nas massas;
   - `LightEmission` só nas brasas (0,3), que são poucas e sobem devagar;
   - luz laranja (`PointLight`) só a partir do detalhe 2, no máximo 2 por jogada, sempre no que está mais quente.
6. **Peso**: A é mais pesado que o projétil de Earth (85 em vez de 115 studs/s, aceleração em 0,1 s, giro 0,45 volta/s). B avança em surtos (±60% a cada 0,9 s), sem parar nem voltar. C tem três pulsos, cada um com 75% do anterior.

| | A — projétil de magma | B — fluxo | C — erupção |
|---|---|---|---|
| Antecipação | o chão racha e acende sob a mão; a rocha sai quente e pinga | a fonte racha, acende e solta vapor | rachaduras acendem e se espalham; tremor com lascas escuras e cinza |
| Ação | puxada para trás, arremesso pesado, rastro de cinza, brasas e gotas que caem | frente com uma rocha rolando meio afundada; um lóbulo a cada 1,5 stud; placas de crosta se formam, viajam e quebram | a crosta se ergue inclinada para fora; magma em blocos para cima (3 pulsos), fragmentos quentes, coluna de cinza |
| Impacto | respingo ao longo da superfície; poça colada (parede ou chão) + poça de pingo no chão; fragmentos quentes e mornos | quebra da placa mostra o brilho; respingo na frente | clarão de luz; poças onde o magma cai |
| Dissipação | fragmentos e poça esfriam até a crosta e somem | a cauda já é crosta enquanto a frente é amarela; a rocha afunda no último lóbulo | rochas esfriam e afundam; poças esfriam |

## 3. Implementação (`src/client/Vfx/Lava/`, `Effects/LavaStudy.luau`)
- `LavaPresets` (números artísticos) e `LavaFx` (calor, luzes, poça, rachadura, respingo, vapor, lascas escuras).
- `LavaScenes` (A, B, C) e `init` (presets e ajuste por `Vfx/KitTuning`).
- **Reaproveitado do Earth, sem cópia**: `EarthPlay` (jogada, fragmentos, cinza = poeira, brasas = lascas), `EarthMotion`, `EarthRocks` (o pool é **compartilhado** entre Earth e Lava) e `EarthDriver`. Um heartbeat, prioridade, detalhe, orçamento e `BulkMoveTo` para os dois kits; a linha `EARTH_STUDY_COST` conta os dois.
- **Mudanças no kit Earth** (todas opcionais; com elas nulas o Earth é idêntico, e os 11 testes do Earth não mudaram):
  - `Rocks.take` ganha textura e material opcionais. Os dois são aplicados a cada retirada, então uma rocha que passou pela Lava volta ao Earth com o `EarthRock` e o material da malha (teste).
  - `Play.new` ganha um `look` (textura, material e cor da rocha; cores de poeira e lascas).
  - `play:every` (atualizador por passo; a jogada espera por ele).
  - `play:fragments` devolve os corpos lançados.
- Cada camada plana tem seu próprio emissor, porque `Size` de um emissor vale para as partículas já vivas. Respingos usam um emissor por classe de tamanho.
- Sem substituto: textura vazia = camada não desenhada; malha ausente = silhueta lisa; `VFX_LAVA_NOT_READY` uma vez.

Compartilhados fora da pasta: `Config/VfxAssets` (bloco `Lava*`), `tests/specs/Vfx.spec.luau` (id), `tests/run.luau` (`T.Enum`, só teste).

## 4. Publicar e testar (dono, Studio)
1. **Texturas**: publicar as 4 de `assets/Lava/publish/` (`LavaRock`, `LavaPool`, `LavaSplash`, `LavaCrack`) → `tools/vfx/ids/LavaStudy.txt` → `python -I -X utf8 tools/vfx/check_assets.py --set-file tools/vfx/ids/LavaStudy.txt` → `check` → reiniciar o `rojo serve`. As malhas já estão no place.
2. **Lab**: `L.play("LavaStudy/A")`, `"B"`, `"C"`; câmeras Gameplay, Side e Front; dia e noite; arena clara.
   - Ajuste: `V = require(game.Players.LocalPlayer.PlayerScripts.Client.Vfx.Lava)`; `V.tune("A", { size = 2.4 })`; `V.reset()`.
   - Material das rochas: `V.tune("C", { look = { rockMaterial = Enum.Material.Neon } })`, para comparar com o padrão `SmoothPlastic`.
   - Qualidade: `V.forceTier("Low")`; LOD: `V.setLod(false)`.
3. **Conferir**:

| # | Item | Esperado |
|---|---|---|
| L1 | Fissuras | a `Color` aparece só nas fissuras (amarelo-laranja quente), a crosta fica escura; ao esfriar as fissuras vão a vermelho e somem |
| L2 | Noite | rochas legíveis com a luz; se ficarem apagadas, comparar `rockMaterial` Neon (decisão do dono) |
| L3 | Poças | deitadas no chão e coladas na parede, sem cortar no chão; esfriam em degraus até a crosta |
| L4 | Leitura | não parece água laranja nem Fireball: massa pesada, crosta escura, poucas brasas |
| L5 | B | frente em surtos, cauda em crosta, placas formam e quebram |
| L6 | C | rachaduras → rochas inclinadas → 3 pulsos → poças esfriando |
| L7 | Custo e limpeza | `EARTH_STUDY_COST`, Suite com `L.loop` em C, nada sobra após `L.stop()`; Low sem luz |

## 5. Limites
- As prévias são mock-ups do Blender (luz Workbench, partículas coladas em 2D). Uma rodada, mais uma correção no mesmo turno: menos placas por face e fissuras mais finas, respingo em coroa, rachadura mais grossa.
- **A refinar**: nos desenhos 3 a 5 do `LavaSplash` as línguas afinam cedo e leem como palito com gota.
- O fluxo é plano (partícula); o volume vem só das placas e da rocha da frente.
- **[INF] a confirmar**:
  - `SmoothPlastic` com `Color` quente pode ficar apagado no escuro (L2);
  - partícula `VelocityPerpendicular` colada na parede (o Ice só a usou no chão) (L3).
- Harness: 11 testes de Lava (ciclo de vida, pool compartilhado, parede, `stop()`, calor, luzes, ajuste). Não mede tempo nem aparência.

## 6. Studio (dono, 2026-11-17, `integration`): aprovado como kit experimental V1, com refinamento artístico pendente
Ids das 4 texturas publicados (`assets/Publish/LavaWindV1/`). Usa as 7 malhas da Terra já presentes no place.

`LavaStudy/C` ×10 (`MYEVfxLab`):

| Casts | Quadro médio / p95 | FPS mín. | Lua p95 / máx. | Pico de Parts | Criados / reaproveitados | Efeitos ativos (pico) | Atualizações adiadas |
|---|---|---|---|---|---|---|---|
| 160 | 16,7 / 18,1 ms | 15 | 2,10 / 5,74 ms | 225 | 251 / 1020 | 50 | 486 |

**Limites destes números:**
- uma execução, num computador só (o do dono), no Studio;
- os trechos enviados **não comprovam a limpeza residual**: não trazem a linha de sobras do relatório;
- nada medido em celular nem no cliente publicado.
- O FPS mínimo de 15, com p95 baixo, indica picos isolados, mas a causa não foi isolada nos trechos enviados.

**Pendências para o refinamento artístico (não resolvidas):**
1. Identidade própria: hoje parece Terra demais, mesmo compartilhando malhas e infraestrutura.
2. Gotas de magma: silhueta, proporção, trajetória, deformação e dissipação estranhas.
3. Sensação de viscosidade e de massa parcialmente derretida.
4. Volume visual do fluxo.
5. Contraste entre a crosta escura e as fissuras incandescentes.
6. Respingos e fumaça vulcânica.
7. Impactos de Lava distintos dos de Terra.
8. Leitura do resfriamento e da solidificação.
