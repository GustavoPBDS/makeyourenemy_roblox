# Water — demonstrador artístico (protótipo)

Não é habilidade oficial nem asset publicado. Estudo, decisões, limitações e recomendações:
`docs/art-production/water/STUDY_V1.md`; conhecimento do estilo: `docs/art-production/knowledge/Water.md`.

| Arquivo | O que é |
|---|---|
| `water_art.py` | desenhos: paletas `WATER` e `HEAL`, textura de fita (`flow_texture`), faixa de onda (`wave_texture`), coroa, respingo na superfície, anel no chão, espuma, gotas |
| `water_kit.py` | extensão local de `lib/mye_scene.py` (sem alterá-lo): fita texturizada com perspectiva correta (`Beam`/`Trail`), decalque no chão, balística |
| `water_demo.py` | cenas `Stream` (corrente) e `Heal` (cura), câmeras, MP4 |
| `make_board.py` | pranchas de todos os desenhos, piso claro e escuro |

```
D:\Apps\blender.exe --background --python assets/VfxLibrary/prototypes/water/make_board.py
D:\Apps\blender.exe --background --python assets/VfxLibrary/prototypes/water/water_demo.py            (tudo, ~10 min)
D:\Apps\blender.exe --background --python assets/VfxLibrary/prototypes/water/water_demo.py -- stills  (quadros-chave)
```
Saídas em `out/` (`water1_*`). Os MP4 abrem com dois cliques.

## Iteração 2 (revisão do dono): `docs/art-production/water/ITERATION_2.md`
A iteração 1 acima fica como estava.

| Arquivo | O que é |
|---|---|
| `water2_art.py` | desenhos: corpo da corrente esticado da cabeça à cauda (4 desenhos), crista (C), lâmina de impacto (inteira / com fendas / rasgada), leque de jatos, poça que retrai, gotas e espuma sem contorno, fita de cura |
| `water2_demo.py` | variações A/B/C da corrente e curas H1/H2, lado a lado, com a mesma câmera, luz e escala |
| `make_board2.py` | pranchas da iteração 2 |

```
D:\Appslender.exe --background --python assets/VfxLibrary/prototypes/water/make_board2.py
D:\Appslender.exe --background --python assets/VfxLibrary/prototypes/water/water2_demo.py -- gameplay   (e views, impact, heal: um por processo)
D:\Appslender.exe --background --python assets/VfxLibrary/prototypes/water/water2_demo.py -- stills
```
Saídas `out/water2_*`.

**Biblioteca V1 para publicação** (ajustes 2b, 22 imagens, manifesto, cópias invertidas e prancha):
```
D:\Apps\blender.exe --background --python assets/VfxLibrary/prototypes/water/export_water_v1.py
```
Saída `assets/Water/v1/`; contrato `docs/art-production/water/V1_ASSET_CONTRACT.md`.
