# Tarefas em andamento

Cada sessão registra aqui a tarefa que está fazendo, na própria branch, e remove a linha quando a tarefa entra na `main`. Conflitos neste arquivo: manter as linhas das duas branches.

| Branch | Tarefa | Arquivos / áreas principais | Depende de | Mudanças feitas no Studio |
|---|---|---|---|---|
| content | Central HUB Art Pass V1 (entregue, aguardando avaliação visual; nada aplicado ao mapa) | `assets/Hub/*`, `tools/InstallHubArt.lua` | — | nenhuma |
| content | MYE VFX Lab V1: registro de efeitos `client/Vfx` (contrato + efeitos atuais extraídos de `Combat.client`), laboratório `tools/vfxlab`, testes, docs, skill `/mye-vfx-lab` | `src/client/Vfx/*`, `src/client/Combat.client.luau` (só a ponte `CombatFx` → `Vfx.play`), `tests/harness/{Fake,Env}.luau` (fakes de cliente), `tests/specs/{Vfx,VfxLab}.spec.luau`, `tools/vfxlab/`, `docs/VFX_LAB.md` | **Atenção `gameplay`:** se o ArtPipeline criar VFX, registrar como módulos em `client/Vfx/Effects` (contrato em `docs/VFX_LAB.md` §7). Conflito provável em `Combat.client` se a `gameplay` editar os handlers `fx.*` (aqui viraram chamadas `Vfx.play`) e em `tests/harness/Fake.luau` | nenhuma |
