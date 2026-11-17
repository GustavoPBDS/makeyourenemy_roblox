# Tarefas em andamento

Cada sessão registra aqui a tarefa que está fazendo, na própria branch, e remove a linha quando a tarefa entra na `main`. Conflitos neste arquivo: manter as linhas das duas branches.

**Base comum (2026-11-17):** `main`, `gameplay`, `content` e `integration` no mesmo commit, o merge `--no-ff` da
`integration` na `main` que encerrou a etapa **Lightning + Water** (`docs/WORKFLOW.md` seção 8). Saíram desta tabela, por
terem entrado na `main`: Lightning (`gameplay`: estudo, otimização e medição), Water (`content`: kit e demonstradores
`WaterStream`/`WaterHeal`, `head-mid` padrão) e a validação integrada (`integration`: Suite, pré-carga `Vfx/Preload`,
48 ids publicados = 18 da Fireball + 30 de Lightning/Water). Registros: `docs/art-production/lightning/PERFORMANCE.md` 8,
`docs/art-production/water/V1_STUDIO_RECORD.md` 8. Técnicas reutilizáveis: `docs/ART_PIPELINE.md` 6. Os demonstradores
continuam experimentais (não são skills).

| Branch | Tarefa | Arquivos / áreas principais | Depende de | Mudanças feitas no Studio |
|---|---|---|---|---|
| `gameplay` | **Terra** (Earth), produção artística pelo ArtPipeline. **A iniciar**; registrar `base = main@<hash>` antes do primeiro commit. Começar por `knowledge/Earth.md` e pelas técnicas de `ART_PIPELINE.md` 6 | `docs/art-production/earth/`, `knowledge/Earth.md`, `assets/Earth/`, kit/efeitos próprios em pasta só desta sessão. **Compartilhados (coordenar com `content`)**: bloco próprio no fim de `Config/VfxAssets.Textures`, lista de ids de `tests/specs/Vfx.spec.luau` ("every shipped effect registers", união ordenada), uma seção própria em `docs/VFX_LAB.md` | Skills de Earth ainda não definidas pelo dono (`Config/Abilities` só com definição dele) | nenhuma |
| `content` | **Gelo** (Ice, vertente visual de Water), produção artística pelo ArtPipeline. **base = main@278c401.** Estudo direcionado e kit experimental feitos (2026-11-17): `docs/art-production/ice/STUDY_V1.md`, kit `src/client/Vfx/Ice/` (cristais de placas triangulares, trincas, quebra reaproveitando as placas, reserva e driver compartilhados, LOD), demonstrador `IceStudy/A|B|C` no VFX Lab (estudos, não skills), 7 imagens a publicar (`assets/Ice/v1/publish/`, `tools/vfx/ids/IceV1.txt`). **Aguarda o dono publicar as 7 imagens e avaliar no Studio** (`docs/VFX_LAB.md` seção 14) | Só da sessão: `src/client/Vfx/Ice/`, `src/client/Vfx/Effects/IceStudy.luau`, `src/client/Vfx/KitTuning.luau` (novo, genérico), `tests/specs/IceVfx.spec.luau`, `assets/Ice/`, `assets/VfxLibrary/prototypes/ice/`, `docs/art-production/ice/`, `knowledge/Ice.md`, `tools/vfx/ids/IceV1.txt`. **Compartilhados (juntar no merge com `gameplay`/Terra):** bloco `-- Ice library V1` no fim de `Config/VfxAssets.Textures` (depois de `HealGlint`); lista de ids em `tests/specs/Vfx.spec.luau` (união ordenada; ganhou `"IceStudy"`); `WedgePart = "BasePart"` em `tests/harness/Fake.luau`; seção 14 de `docs/VFX_LAB.md`; parágrafo em `docs/ART_PIPELINE.md` 6. Kits aprovados (Water, Lightning, Fireball) não alterados | Skills de Ice ainda não definidas pelo dono | nenhuma |
| content | Central HUB Art Pass V1 (entregue, aguardando avaliação visual; nada aplicado ao mapa) | `assets/Hub/*`, `tools/InstallHubArt.lua` | — | nenhuma |
