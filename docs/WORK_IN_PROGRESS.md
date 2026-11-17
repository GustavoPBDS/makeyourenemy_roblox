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
| `gameplay` | **Terra** (Earth), produção artística pelo ArtPipeline. **base = main@278c401.** Estudo V1 feito (2026-11-17): kit `Vfx/Earth`, demonstrador `EarthStudy` A/B/C, 7 malhas e 4 texturas geradas (`docs/art-production/earth/STUDY_V1.md`). **Aguardando**: o dono importar as malhas, publicar as texturas e testar no Studio | `docs/art-production/earth/`, `knowledge/Earth.md`, `assets/Earth/`, kit/efeitos próprios em pasta só desta sessão. **Compartilhados (coordenar com `content`)**: bloco próprio no fim de `Config/VfxAssets.Textures`, lista de ids de `tests/specs/Vfx.spec.luau` ("every shipped effect registers", união ordenada), uma seção própria em `docs/VFX_LAB.md` (seção 14); `tests/harness/Fake.luau` ganhou `Workspace:BulkMoveTo` (só acréscimo) | Skills de Earth ainda não definidas pelo dono (`Config/Abilities` só com definição dele) | nenhuma |
| `content` | **Gelo** (Ice, vertente visual de Water), produção artística pelo ArtPipeline. **A iniciar**; registrar `base = main@<hash>` antes do primeiro commit. Começar por `knowledge/Ice.md` (e `Water.md` quando houver fase líquida) | `docs/art-production/ice/`, `knowledge/Ice.md`, `assets/Ice/`, kit/efeitos próprios em pasta só desta sessão. **Compartilhados (coordenar com `gameplay`)**: os mesmos três pontos da linha acima | Skills de Ice ainda não definidas pelo dono | nenhuma |
| content | Central HUB Art Pass V1 (entregue, aguardando avaliação visual; nada aplicado ao mapa) | `assets/Hub/*`, `tools/InstallHubArt.lua` | — | nenhuma |
