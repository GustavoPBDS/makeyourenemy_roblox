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
