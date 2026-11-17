# Tarefas em andamento

Cada sessão registra aqui a tarefa que está fazendo, na própria branch, e remove a linha quando a tarefa entra na `main`. Conflitos neste arquivo: manter as linhas das duas branches.

**Base comum (2026-11-17, segunda):** `main`, `gameplay`, `content` e `integration` no mesmo commit, o merge `--no-ff`
da `integration` na `main` que encerrou a etapa **Terra + Gelo**. Saíram desta tabela, por terem entrado na `main`:
- Terra (`gameplay`): kit `Vfx/Earth`, `EarthStudy`, 7 malhas;
- Gelo (`content`): kit `Vfx/Ice`, `IceStudy`, `Vfx/KitTuning`;
- a validação integrada (`integration`): `assets/Publish/EarthIceV1/`, 11 ids.

Pendências de refinamento: `docs/art-production/earth/STUDY_V1.md` 6 e `ice/STUDY_V1.md` 6. As 7 malhas da Terra
vivem só no place, em `ReplicatedStorage.Assets.Vfx.Earth`.

| Branch | Tarefa | Arquivos / áreas principais | Depende de | Mudanças feitas no Studio |
|---|---|---|---|---|
| `gameplay` | **Lava** (vertente visual de Earth), produção artística pelo ArtPipeline. **base = `main@2c6dc39`**. Kit `Vfx/Lava` + `LavaStudy` A/B/C implementados; 4 texturas geradas, **não publicadas** (`tools/vfx/ids/LavaStudy.txt`); aguarda publicação e teste do dono (`lava/STUDY_V1.md` 4) | `docs/art-production/lava/`, `knowledge/Lava.md`, `assets/Lava/`, `src/client/Vfx/Lava/`, `Effects/LavaStudy.luau`, `tests/specs/LavaStudy.spec.luau`. **Kit Earth estendido sem mudar o comportamento** (opcionais; testes do Earth intactos): `EarthRocks.take` (textura/material), `EarthPlay` (`look`, `every`, `fragments` devolve corpos); `assets/Earth/generate.py` ganhou só a guarda `__main__`. **Compartilhados (coordenar com `content`)**: bloco `Lava*` no fim de `Config/VfxAssets.Textures`, id `LavaStudy` em `tests/specs/Vfx.spec.luau`, seção **16** de `docs/VFX_LAB.md`, `T.Enum` em `tests/run.luau` (1 linha) | Skills de Lava ainda não definidas pelo dono | `Assets.Vfx.Earth` (7 malhas, já no place) |
| `content` | **Vento** (Wind), produção artística pelo ArtPipeline. **Em andamento, base = main@2c6dc39.** Kit `Vfx/Wind` + `Vfx/KitDriver` (genérico), `WindStudy/A|B|C`, 2 texturas a publicar (`tools/vfx/ids/WindV1.txt`); `docs/art-production/wind/STUDY_V1.md` | `src/client/Vfx/Wind/`, `src/client/Vfx/KitDriver.luau`, `Effects/WindStudy`, `assets/Wind/`, `tests/specs/WindVfx.spec.luau`. **Compartilhados (coordenar com `gameplay`)**: bloco `Wind*` no fim do Ice em `Config/VfxAssets.Textures`, `"WindStudy"` na lista de ids de `tests/specs/Vfx.spec.luau`, `docs/VFX_LAB.md` seção 17 (a 16 fica para a Lava) | publicação das 2 texturas pelo dono | nenhuma |
| `integration` | **Lava + Vento** integrados para o teste no Studio (base `main@2c6dc39`): `assets/Publish/LavaWindV1/` (6 texturas novas) e `tools/vfx/ids/LavaWindV1.txt` | só a pasta e o arquivo de ids | publicação das 6 texturas pelo dono | nenhuma (as 7 malhas da Terra já estão no place) |
| content | Central HUB Art Pass V1 (entregue, aguardando avaliação visual; nada aplicado ao mapa) | `assets/Hub/*`, `tools/InstallHubArt.lua` | — | nenhuma |
