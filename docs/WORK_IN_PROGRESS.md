# Tarefas em andamento

Cada sessão registra aqui a tarefa que está fazendo, na própria branch, e remove a linha quando a tarefa entra na `main`. Conflitos neste arquivo: manter as linhas das duas branches.

**Base comum (2026-11-16):** `main`, `gameplay` e `content` no mesmo commit, o do registro da sincronização logo
depois do merge `7d2e100` (`docs/WORKFLOW.md` seção 8). Saíram desta tabela, por terem entrado na `main`: ArtPipeline
e Fireball V1 (`gameplay`), MYE VFX Lab V1 (`content`) e a integração com a Fireball V2 (`integration`). As
pendências manuais delas continuam em `PROJECT_HANDOFF.md` seção 8.

| Branch | Tarefa | Arquivos / áreas principais | Depende de | Mudanças feitas no Studio |
|---|---|---|---|---|
| `gameplay` | **Lightning** (vertente visual de Fire), produção artística e técnica pelo ArtPipeline. **Não iniciada: aguarda o prompt do dono** | os da `docs/WORKFLOW.md` seção 8 ("Só da sessão") | Skill Fire de Lightning ainda não definida pelo dono (`Config/Abilities` só com definição dele) | nenhuma |
| `content` | **Water**, produção artística (base `main@5e9d584`). **Em andamento desde 2026-11-16**: estudo de referências, `knowledge/Water.md`, demonstrador de corrente/onda e estudo de cura (iteração 1); iteração 2 após revisão do dono (variações A/B/C, curas H1/H2, `water/ITERATION_2.md`); **implementação experimental** após aprovação preliminar: ajustes 2b, biblioteca de 22 texturas (`assets/Water/v1/`), kit `src/client/Vfx/Water/` e demonstradores `WaterStream`/`WaterHeal` no lab (nenhuma skill oficial; `water/V1_ASSET_CONTRACT.md`). **Aguarda o dono publicar as 22 imagens e avaliar no Studio** (`docs/VFX_LAB.md` seção 12) | Só da sessão: `docs/art-production/water/`, `knowledge/Water.md`, `assets/Water/`, `assets/VfxLibrary/prototypes/water/`, `src/client/Vfx/Water/`, `src/client/Vfx/Effects/WaterStream.luau` e `WaterHeal.luau`, `tests/specs/WaterVfx.spec.luau`, `tools/vfx/ids/WaterV1.txt`. **Compartilhados (no merge com Lightning, juntar):** bloco `-- Water library V1` no fim de `Config/VfxAssets.Textures`; lista de ids em `tests/specs/Vfx.spec.luau` ("every shipped effect registers": união ordenada dos ids das duas branches); seção 12 de `docs/VFX_LAB.md`. Kit do lab (`Particles`, `Scope`, `Library`, `Quality`, `tools/vfxlab/`) **não** alterado | Habilidades de Water ainda não definidas pelo dono (Healing Wave em `docs/GAME_DESIGN.md` sem números) | nenhuma |
| content | Central HUB Art Pass V1 (entregue, aguardando avaliação visual; nada aplicado ao mapa) | `assets/Hub/*`, `tools/InstallHubArt.lua` | — | nenhuma |
