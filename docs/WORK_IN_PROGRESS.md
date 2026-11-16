# Tarefas em andamento

Cada sessão registra aqui a tarefa que está fazendo, na própria branch, e remove a linha quando a tarefa entra na `main`. Conflitos neste arquivo: manter as linhas das duas branches.

| Branch | Tarefa | Arquivos / áreas principais | Depende de | Mudanças feitas no Studio |
|---|---|---|---|---|
| content | Central HUB Art Pass V1 (entregue, aguardando avaliação visual; nada aplicado ao mapa) | `assets/Hub/*`, `tools/InstallHubArt.lua` | — | nenhuma |
| content | MYE VFX Lab V1 (aprovado no Studio; F7 corrigido): registro de efeitos `client/Vfx`, laboratório `tools/vfxlab`, testes, docs, skill `/mye-vfx-lab`. Integração com o ArtPipeline preparada em `docs/VFX_LAB_INTEGRATION.md` | `src/client/Vfx/*`, `src/client/Combat.client.luau` (só a ponte `CombatFx` → `Vfx.play`), `tests/harness/{Fake,Env}.luau` (fakes de cliente), `tests/specs/{Vfx,VfxLab}.spec.luau`, `tools/vfxlab/`, `docs/VFX_LAB*.md` | **Atenção `gameplay`:** VFX do ArtPipeline = módulos em `client/Vfx/Effects` (contrato em `docs/VFX_LAB.md` §7). Mapa de conflitos e ordem de merge em `docs/VFX_LAB_INTEGRATION.md` §2 (`Combat.client`, `tests/harness/Fake.luau`, docs) | nenhuma |
