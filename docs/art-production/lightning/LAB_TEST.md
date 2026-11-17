# Lightning — implementação experimental no VFX Lab

**Status (2026-11-16)**: implementação **experimental e isolada** da direção aprovada na iteração 2 (`ITERATION_2.md`, seção 10).
- **Não é skill.** Não há Lightning em `Config/Abilities`; nada aqui é dano, alcance, cooldown, raridade ou mecânica. O jogo nunca toca o efeito (nenhum `CombatFx` o pede): só o VFX Lab.
- **Nada visto no Roblox ainda.** Tudo o que é visual ou de custo real é `TESTE MANUAL` (procedimento abaixo). A aprovação artística final vem depois desses testes.
- Lightning continua sendo vertente visual de Fire (`element = "Fire"`). Fireball, Burn e Water não foram tocados.

## 1. Onde está
| O quê | Arquivo |
|---|---|
| Definição do efeito (registro `client/Vfx`, chave `LightningStudy`) | `src/client/Vfx/Effects/LightningStudy/init.luau` |
| Todos os números (A/B/C, exposições, paletas, qualidade, tamanhos, quadros) | `.../LightningStudy/Settings.luau` |
| Gerador procedural (porte de `bolt2.py` com as correções do dono) | `.../LightningStudy/Bolt.luau` |
| `Beam`s, `Attachment`s, flipbooks e brilho reaproveitados, limpeza | `.../LightningStudy/Pool.luau` |
| Testes do ciclo de vida e do gerador | `tests/specs/LightningStudy.spec.luau` |
| Texturas definitivas + manifesto | `assets/Lightning/publish/` (gerador: `assets/Lightning/prototype/v2/publish_lab.py`) |
| Ids a preencher | `tools/vfx/ids/LightningStudy.txt` |

**Como funciona**: um `Part` invisível ancorado sob a pasta do lab guarda tudo.
- Cada trecho de cada peça é uma `Beam` (`FaceCamera`, `Segments` 1, larguras = espessuras dos vértices) com **duas camadas**: a faixa (`LightningStudyBand`, tingida pela paleta) e, nas partes grossas, o núcleo branco (`LightningStudyCore`, `ZOffset` +0,05).
- As `Beam`s e `Attachment`s são criadas uma vez por descarga e **movidas a cada desenho** (24 por segundo); as que sobram num desenho ficam `Enabled = false`.
- Carga e impacto são flipbooks 4×4 em `BillboardGui` com duas `ImageLabel` (borda tingida + núcleo branco), célula por `ImageRectOffset`.
- Luz: um `PointLight` na mão e um no alvo, em pulsos. Faíscas: um `ParticleEmitter` (`VelocityParallel`) em rajadas.
- O `Part` é destruído no último quadro (40, ≈1,67 s) ou em `stop()`.

## 2. Assets para publicar (8 imagens)
Gere de novo só se mudar o gerador: `D:\Apps\blender.exe --background --python assets/Lightning/prototype/v2/publish_lab.py`.

| Chave (`Config/VfxAssets.Textures`) | Arquivo em `assets/Lightning/publish/` | Tamanho | Uso |
|---|---|---|---|
| `LightningStudyBand` | `LightningStudyBand.png` | 512×128 | `Beam`, `Wrap`, 1,6 stud por repetição; branco = cor da paleta, cinza = contorno |
| `LightningStudyCore` | `LightningStudyCore.png` | 512×64 | `Beam`, `Wrap`, 1,2 stud; branco, sem tingir |
| `LightningStudyCrackle` | `LightningStudyCrackle.png` | 1024×1024 (4×4 de 256) | carga na mão, camada da borda (tingida) |
| `LightningStudyCrackleCore` | `LightningStudyCrackleCore.png` | 1024×1024 | carga, camada do núcleo |
| `LightningStudyShards` | `LightningStudyShards.png` | 1024×1024 | impacto, camada da borda (células 0–5) |
| `LightningStudyShardsCore` | `LightningStudyShardsCore.png` | 1024×1024 | impacto, camada do núcleo |
| `LightningStudySpark` | `LightningStudySpark.png` | 32×128 | partícula de faísca |
| `LightningStudyGlow` | `LightningStudyGlow.png` | 256×256 | brilho local (opacidade ≤ 0,55) |

Layout de cada imagem (células, ordem, tamanho em studs, tingimento): `assets/Lightning/publish/manifest.json`.

**Procedimento**:
1. Publicar as 8 imagens com o criador do jogo (como as da Fireball V2).
2. Colar cada número depois do `=` em `tools/vfx/ids/LightningStudy.txt`.
3. `python -I -X utf8 tools/vfx/check_assets.py --set-file tools/vfx/ids/LightningStudy.txt`
4. `python -I -X utf8 tools/vfx/check_assets.py`: as 8 chaves `LightningStudy*` devem dizer `published`.
5. Rodar o `check` e commitar o `VfxAssets.luau` atualizado na `gameplay`.

**Sem os ids**, o efeito já roda e diz uma vez `VFX_LOOK_NOT_READY` no Output:
- as `Beam`s aparecem como **silhuetas chapadas** (cor sólida, sem serra): servem para geometria, juntas, tempo, limpeza e custo;
- carga, impacto, brilho e faíscas não são desenhados. Nunca há textura substituta.
- **Não avaliar a arte assim.**

## 3. Testar no Roblox Studio
**Antes**: só uma sessão controla o Studio e roda o `rojo serve` (`docs/WORKFLOW.md`). Combine com a sessão de Water.

1. Na pasta `MakeYourEnemy-Gameplay`: `rojo serve` (ou reinicie o que estiver rodando, para pegar a `VfxAssets` nova). Conecte o plugin do Rojo no Studio.
2. **Play** (F5). Na aba Home ou Test, troque para a visão **Client**.
3. Cole `tools/vfxlab/MYEVfxLab.lua` inteiro na **Command Bar** e pressione Enter. Deve aparecer `ready: N effect(s)`.
4. `_G.MYEVfxLab.list()`: devem aparecer `LightningStudy` e as variantes:

   | Chave | O que é |
   |---|---|
   | `LightningStudy` | o padrão: B, no 2, ciano, qualidade do aparelho |
   | `LightningStudy/A`, `/B`, `/C` | as intensidades |
   | `LightningStudy/B-on1`, `/B-on3` | as outras exposições |
   | `LightningStudy/C-amber`, `/C-violet` | outras paletas (a cor é parâmetro) |
   | `LightningStudy/B-low`, `/C-low` | o que um aparelho fraco desenha |

5. Disparar: `_G.MYEVfxLab.play("LightningStudy/C")`, ou `loop("LightningStudy/B")` (`stop()` para parar). **F8** para e limpa tudo.
6. Gravar e medir: `_G.MYEVfxLab.capture("LightningStudy/C")` (ou F6 com a chave selecionada); a contagem regressiva começa e o relatório `[VFXLAB-REPORT]` sai no Output.

**Ajuste global** (opcional; TESTE MANUAL, depende de a Command Bar compartilhar o módulo com o lab):
```lua
require(game.Players.LocalPlayer.PlayerScripts.Client.Vfx.Effects.LightningStudy).configure({ intensity = "C", exposure = "on3", palette = "amber", seed = 7 })
```
- `seed` fixo = os mesmos desenhos em todo disparo (comparar igual com igual).
- `seed = 0` volta ao sorteio; `quality = "Auto"` volta à qualidade do aparelho.
- Se não fizer efeito, use as variantes.

## 4. O que validar (cada item é `TESTE MANUAL`)
| Item | Como | O que procurar |
|---|---|---|
| **Juntas e emendas entre `Beam`s** | `set{ camera = "Side", distance = 12 }`, `set{ only = { Channel = true } }`, `loop("LightningStudy/C")`; depois `timeScale = 0.25` | cunha aberta no lado de fora das viradas; farpa curta demais ou longa demais (`JOINT_OVERLAP`); núcleo branco "pulando" na emenda; transparência somada (mancha mais clara) onde duas `Beam`s se sobrepõem |
| **Deformação e repetição da textura** | `camera = "Side"`, distâncias 8, 20, 40 | serra esticada nos trechos longos ou amassada nos curtos; padrão que se repete igual em trechos vizinhos (`BAND_TEXTURE_LENGTH`); a serra recomeça em cada trecho (esperado: a virada esconde) |
| **Legibilidade na câmera de gameplay** | `camera = "Gameplay"`, `background = "Light"` e `"Dark"`, `lighting = "Night"` | se o raio aparece inteiro num instante; se lê como formas de luz angulosas (não cabo/mangueira); se a carga se vê atrás do personagem; se o contorno segura o raio no piso claro |
| **Distâncias e ângulos** | `distance` 8 / 20 / 40 / 80; `angle` −60 / 0 / 60; `pitch` 20 (impacto no chão); `camera` Front / Top | de frente, as `Beam`s encaram a câmera e encurtam; de cima, o desvio lateral; a 80 studs, se ainda há forma ou só um traço |
| **Ordem de desenho** | `camera = "Side"` e `"Front"`; `only` com duas partes de cada vez | canal sobre os ramos (`LEVEL_Z`), núcleo sobre a faixa, explosão e brilho atrás ou na frente do alvo; nada visto através de paredes (`scenario = "Closed"`) |
| **Interrupção e limpeza** | `loop` e `F8` no meio de um pulso; `clear()`; `report()` | nenhum aviso `EFFECT_LEFTOVER` / `EFFECT_NOT_FINISHED`; a pasta do lab volta a 0 instâncias |
| **Custo da atualização procedural** | `capture("LightningStudy/C")` com `count = 1`; ler `LIGHTNING_STUDY_COST` no Output | `avgMs` e `maxMs` (tempo de um desenho, só a parte Lua), `peakBeamsPerDischarge` |
| **Várias descargas simultâneas** | `preset(5)`, `preset(20)`, `preset(50)` + `capture` de `C` e de `C-low` | queda de FPS e `PERF_DEGRADATION` no relatório; `beamsCreated` (todas as `Beam`s vivas do lote); crescimento entre execuções |

**Números do harness** (`TESTADO`; nada de física, render nem tempo real):

| Qualidade | A | B | C |
|---|---|---|---|
| High | 71 | 100 | 132 |
| Medium | 65 | 96 | 99 |
| Low | 45 | 43 | 41 |

- O que a tabela mede: `Beam`s acesas no pico de uma descarga.
- O relógio do harness é virtual: lá o custo sai 0 ms; **o custo real só vem do Studio**.

## 5. O que devolver
- O texto `[VFXLAB-REPORT]` de cada `capture`, as linhas `LIGHTNING_STUDY_COST` e o vídeo de cada condição.
- Para cada item da seção 4: o que viu, com a chave, a câmera e a distância.
- Métricas são custo e limpeza; a aprovação artística é decisão do dono.

## 6. Riscos conhecidos (a confirmar no Studio)
- **`Beam` `FaceCamera` vista de ponta** (olhando ao longo do trecho) fica fina. É o que deixa o raio fino na mão na câmera de quem lança, mas um trecho apontado para a câmera some.
- **A textura recomeça em cada trecho** (`Wrap` conta do `Attachment0`): pode aparecer um degrau na serra numa junta quase reta.
- **Sobreposição nas juntas**: as duas `Beam`s são semitransparentes nas bordas; pode surgir uma mancha.
- **Brilho**: `PointLight` e `BillboardGui` não são o halo do mock-up; sem bloom, o núcleo pode parecer chapado.
- **Desempenho**: o teste de 2026-11-17 mostrou muito mais (C ×20 High: 7069 `Beam`s, p95 79,7 ms). Diagnóstico, otimização técnica (LOD, orçamento por quantidade, reserva comum) e o procedimento de nova medição: `PERFORMANCE.md`. Opções de comparação: `configure({ lod = false })` (tudo em detalhe 3) e `configure({ sharedReserve = false })`.
- **Command Bar**: o `configure` pode não chegar ao módulo do lab (as variantes cobrem os casos principais).
