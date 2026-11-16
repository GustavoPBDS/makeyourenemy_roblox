# Tarefas em andamento

Cada sessão registra aqui a tarefa que está fazendo, na própria branch, e remove a linha quando a tarefa entra na `main`. Conflitos neste arquivo: manter as linhas das duas branches.

| Branch | Tarefa | Arquivos / áreas principais | Depende de | Mudanças feitas no Studio |
|---|---|---|---|---|
| — | — | — | — | — |
| `gameplay` | ArtPipeline 1.1: skill `/mye-art-production` instalada e validada (sem alterar skills do jogo) | `.claude/skills/mye-art-production/`, `docs/ART_PIPELINE.md` seção 11, `docs/art-production/`, `docs/TOOLKIT.md`, `CLAUDE.md`, `AGENTS.md` | A branch `content` só recebe a skill quando isto entrar na `main` (ou repetindo a instalação lá, com autorização). Fora do Git: pasta `MakeYourEnemy-ArtLibrary` ao lado dos worktrees | Nenhuma |
| `gameplay` | Fireball & Artistic Production Standard V1: primeira skill oficial (Fire, inicial), queimadura, toolkit de animação/VFX, pipeline artístico | `src/shared/Config/{Abilities,GameConfig,VfxAssets}`, `src/server/{Skills,StatusEffects,AbilityService,CombatService,ProgressionService}`, `src/client/{Combat.client,Vfx/*,UI/SkillsWindow}`, `assets/Fireball`, `tools/animations`, `tests/specs/Fireball.spec`, `docs/ART_PIPELINE.md` | — | Nenhuma. Pendente para o dono: rodar `tools/animations/BuildFireballCast.lua`, importar texturas e meshes da Fireball para `ReplicatedStorage.Assets` e preencher `Config/VfxAssets` (`docs/ART_PIPELINE.md` seções 5 e 6) |
