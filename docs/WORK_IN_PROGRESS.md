# Tarefas em andamento

Cada sessão registra aqui a tarefa que está fazendo, na própria branch, e remove a linha quando a tarefa entra na `main`. Conflitos neste arquivo: manter as linhas das duas branches.

**Base comum (2026-11-16):** `main`, `gameplay` e `content` no mesmo commit, o do registro da sincronização logo
depois do merge `7d2e100` (`docs/WORKFLOW.md` seção 8). Saíram desta tabela, por terem entrado na `main`: ArtPipeline
e Fireball V1 (`gameplay`), MYE VFX Lab V1 (`content`) e a integração com a Fireball V2 (`integration`). As
pendências manuais delas continuam em `PROJECT_HANDOFF.md` seção 8.

| Branch | Tarefa | Arquivos / áreas principais | Depende de | Mudanças feitas no Studio |
|---|---|---|---|---|
| `gameplay` | **Lightning** (vertente visual de Fire), produção artística e técnica pelo ArtPipeline. **base = main@5e9d584.** Iteração 2 com direção preliminar aprovada (`docs/art-production/lightning/ITERATION_2.md` seção 10). Em andamento: **implementação experimental no VFX Lab** (efeito `LightningStudy`, não é skill), aguardando a publicação das 8 texturas e o teste do dono no Studio (`LAB_TEST.md`). Iterações 1 e 2 preservadas | `src/client/Vfx/Effects/LightningStudy/` (pasta só desta sessão), `tests/specs/LightningStudy.spec.luau`, `tools/vfx/ids/LightningStudy.txt`, `assets/Lightning/`, `docs/art-production/lightning/`, `knowledge/Lightning.md`. **Compartilhados (coordenar com `content`/Water)**: (1) `tests/specs/Vfx.spec.luau`, lista de ids do teste "every shipped effect registers" ganhou `"LightningStudy"`; se Water acrescentar o seu adaptador, a mesma linha muda nas duas branches: no merge, manter os dois ids em ordem alfabética. (2) `src/shared/Config/VfxAssets.luau`, bloco próprio "Lightning study" no fim de `Textures` (depois de `FireballV2Fragment`); o bloco de Water no mesmo ponto conflita: manter os dois blocos inteiros. (3) `docs/VFX_LAB.md`, uma frase na lista de efeitos. Kit, lab, `Config/VfxLooks` e `Config/Abilities` não foram tocados | Skill Fire de Lightning ainda não definida pelo dono (`Config/Abilities` só com definição dele) | nenhuma |
| `content` | **Water**, produção artística e técnica pelo ArtPipeline. **Não iniciada: aguarda o prompt do dono** | os da `docs/WORKFLOW.md` seção 8 ("Só da sessão") | Healing Wave definida em `docs/GAME_DESIGN.md` sem números | nenhuma |
| content | Central HUB Art Pass V1 (entregue, aguardando avaliação visual; nada aplicado ao mapa) | `assets/Hub/*`, `tools/InstallHubArt.lua` | — | nenhuma |
