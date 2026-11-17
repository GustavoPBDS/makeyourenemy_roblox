# Tarefas em andamento

Cada sessão registra aqui a tarefa que está fazendo, na própria branch, e remove a linha quando a tarefa entra na `main`. Conflitos neste arquivo: manter as linhas das duas branches.

**Base comum (2026-11-17, terceira):** `main`, `gameplay`, `content` e `integration` no mesmo commit, o merge `--no-ff`
da `integration` na `main` que encerrou a etapa **Lava + Vento** (65 ids). Saíram desta tabela, por terem entrado na `main`:
- Lava (`gameplay`): kit `Vfx/Lava`, `LavaStudy`;
- Vento (`content`): kit `Vfx/Wind`, `WindStudy`, `Vfx/KitDriver`;
- a validação integrada (`integration`): `assets/Publish/LavaWindV1/`, 6 ids.

Pendências de refinamento artístico (não resolvidas), seção 6 de cada `STUDY_V1.md`:
- `earth/` e `ice/`;
- `lava/` e `wind/`.

As 7 malhas da Terra (usadas também pela Lava) vivem só no place, em `ReplicatedStorage.Assets.Vfx.Earth`.

| Branch | Tarefa | Arquivos / áreas principais | Depende de | Mudanças feitas no Studio |
|---|---|---|---|---|
| `gameplay` | **Luz** (Light), produção artística pelo ArtPipeline. **Base = `main@ce2576a`**. Estudo V1 entregue (kit experimental + `LightStudy/A\|B\|C`, 4 texturas a publicar, sem ids), aguardando publicação e teste no Studio pelo dono (`docs/VFX_LAB.md` seção 18) | `src/client/Vfx/Light/`, `Effects/LightStudy.luau`, `tests/specs/LightStudy.spec.luau`, `docs/art-production/light/`, `assets/Light/`, `tools/vfx/ids/LightStudy.txt`. **Compartilhados (coordenar com `content`)**: bloco Light no fim de `Config/VfxAssets.Textures` (4 chaves vazias), `"LightStudy"` na lista de ids de `tests/specs/Vfx.spec.luau`, seção 18 de `docs/VFX_LAB.md`. Reusa sem alterar `Wind/WindRibbon`, `KitDriver`, `KitTuning`, `IceGlint` | Skills de Light ainda não definidas pelo dono | nenhuma |
| `gameplay` | **Fogo Azul** (variação visual do Fire, não é elemento novo), última produção da biblioteca elemental V1. Base = `main@ce2576a`, depois dos commits de Luz (5f0f86d, 5ec1352), que ficam intactos. Estudo V1 entregue (kit experimental + `BlueFireStudy/A\|B\|C`, 4 imagens a publicar, sem ids), aguardando publicação e teste no Studio pelo dono (`docs/VFX_LAB.md` seção 20) | `src/client/Vfx/BlueFire/`, `Effects/BlueFireStudy.luau`, `tests/specs/BlueFireStudy.spec.luau`, `docs/art-production/bluefire/`, `assets/BlueFire/`, `tools/vfx/ids/BlueFireStudy.txt`. **Compartilhados (coordenar com `content`)**: bloco BlueFire no fim de `Config/VfxAssets.Textures`, `"BlueFireStudy"` na lista de ids de `tests/specs/Vfx.spec.luau`, seção 20 de `docs/VFX_LAB.md`. Reusa sem alterar `Vfx/Impostor`, `KitDriver`, `KitTuning`, `mye_mass`/`fire_c2`; não toca Fireball V2 nem Burn | Luz (mesma branch) | nenhuma |
| `content` | **Escuridão** (Darkness), produção artística pelo ArtPipeline. **Kit experimental V1 entregue, aguardando teste no Studio**; `base = main@ce2576a`. Estudo e demonstradores A/B/C (`DarknessStudy`); ids vazios até a publicação (`tools/vfx/ids/DarknessV1.txt`) | `docs/art-production/darkness/`, `assets/Darkness/`, `assets/VfxLibrary/prototypes/darkness/`, `src/client/Vfx/Darkness/`, `Effects/DarknessStudy`, `tests/specs/DarknessVfx.spec.luau`. Reaproveita sem alterar `Wind/WindRibbon` (reserva e orçamento de Beams compartilhados com Vento), `KitTuning`, `KitDriver`. **Compartilhados (coordenar com `gameplay`)**: os mesmos três pontos da linha acima | Skills de Darkness ainda não definidas pelo dono | nenhuma |
| content | Central HUB Art Pass V1 (entregue, aguardando avaliação visual; nada aplicado ao mapa) | `assets/Hub/*`, `tools/InstallHubArt.lua` | — | nenhuma |
