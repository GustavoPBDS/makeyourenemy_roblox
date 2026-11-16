# Integração `content` × `gameplay` — VFX Lab, runtime de VFX e ArtPipeline

> **Estado (2026-11-16): integração feita na branch `integration`** (worktree `MakeYourEnemy-Integration`), sem tocar
> na `main`: merges de `gameplay@3bb51d6` e `content@ecd7a44`, versionamento dos looks, adaptador da Fireball no lab,
> A/B e suporte ao impostor. **O estado atual e os contratos estão na seção 11**; as seções 0–10 são a análise
> que a precedeu (feita contra `940f691`) e ficam como registro.

Handoff técnico para quem for integrar as duas branches na `main` (dono, ou uma sessão autorizada — Opus).
Escrito em 2026-11-16 na worktree `content`, **só com leitura das referências Git** (`git show`, `git diff`,
`git merge-tree`): nada da worktree `gameplay` foi aberto ou alterado. O que está commitado na `gameplay` é
visível; trabalho não commitado lá, não. Os números e nomes abaixo vêm dos commits, não de suposição.

## 0. Estado das branches

| | `content` | `gameplay` |
|---|---|---|
| Ancestral comum | `3752c50` (Initial commit) | `3752c50` |
| Commits | 4 (`716115f`, `819c605`, `e3a2e94`, `d1c2adf`) | 9 (`a960610` … `940f691`) |
| Arquivos tocados | 78 (+6 493 / −214) | 160 (+7 471 / −37) |
| Em `src/` | `client/Combat.client.luau`, `client/Vfx/{init,Helpers}.luau`, `client/Vfx/Effects/*` (5) | `client/Combat.client.luau` (+6 linhas), `client/Vfx/*` (9 módulos + `Looks/{Fireball,Burn}`), `client/UI/SkillsWindow`, `server/{AbilityService,AdminService,CombatService,ProgressionService,StatusEffects}`, `server/Skills/ExplosiveProjectile`, `shared/Config/{Abilities,GameConfig,VfxAssets}` |
| Remotes | nenhum novo | nenhum novo (`default.project.json` igual nas duas) |
| Harness (`tests/harness`) | `Fake.luau`, `Env.luau` estendidos (cliente falso) | intocado |
| Specs | `Vfx.spec` (10), `VfxLab.spec` (15) | `Fireball.spec` (9); `Config.spec`, `Skills.spec`, `Admin.spec` ajustados |
| Testes passando | 234 | 218 (segundo o `DEV_STATUS` da `gameplay`) |

**Merge simulado** (`git merge-tree <base> content gameplay`): só **7 arquivos conflitam**, todos de
documentação — `CLAUDE.md`, `PROJECT_HANDOFF.md`, `docs/ARCHITECTURE.md`, `docs/DEV_STATUS.md`,
`docs/TOOLKIT.md`, `docs/WORK_IN_PROGRESS.md` — e **`src/client/Combat.client.luau`**, que o Git marca como
"alterado nos dois" mas **funde sozinho sem marcador** (o bloco de 6 linhas da `gameplay` cai depois do
`fx.BossAbility` da `content`, antes do `OnClientEvent`). Nenhum conflito em `src/client/Vfx` (nomes de arquivo
disjuntos), nenhum em testes, nenhum em `tools/`.

## 1. Os dois runtimes de VFX: compatíveis, com papéis diferentes

As duas branches criaram `src/client/Vfx/` com conteúdos disjuntos:

| | `content` — **registro** | `gameplay` — **kit + looks** |
|---|---|---|
| Arquivos | `init.luau` (registro), `Helpers.luau`, `Effects/{BossHit,PlayerHit,BossWindup,EnergyBlastProjectile,BossAbility}.luau` | `SkillEffects`, `Library`, `Particles`, `Scope`, `Cues`, `Quality`, `ProjectileVisual`, `StatusVisual`, `Palettes`, `Looks/Fireball`, `Looks/Burn` |
| Contrato | definição `{ id, name, version, ability, element, phases, duration, components, assets, variants, supportsTimeScale, play(ctx) -> stop, duration }`; `Vfx.play(id, ctx)` devolve handle; tudo sob `ctx.parent` | um `Look` por id (`Looks/<abilityId|statusId>`) com `animation`, `charge(palm, duration, scope)`, `projectile(holder, scope) -> step?`, `impact(position, normal, outcome, radius)`, `status(model, scope) -> update?`; `SkillEffects` recebe os anúncios do servidor e chama o look; cada efeito vive num `Scope` |
| Kinds de `CombatFx` | os antigos: `BossHit`, `PlayerHit`, `BossWindup`, `Projectile`, `BossAbility` | os novos: `SkillCast(castId, abilityId, caster, direction, castTime)`, `SkillCancel(castId)`, `SkillProjectile(castId, abilityId, origin, direction)`, `SkillImpact(castId, abilityId, position, normal, outcome)`, `BossStatus(model, statusId, duration)` |
| Onde as instâncias nascem | `ctx.parent` (jogo: `Workspace.Runtime.Effects`; lab: `Workspace.VfxLab.Effects`) | `Particles.folder()` = `Workspace.Runtime.Effects` (holders) **e** presos à mão do personagem (`Attachment` em `RightHand`) e ao modelo do boss (queimadura) |
| Assets | `assets` declarados na definição (o lab pré-carrega) | `Config/VfxAssets` (ids; `""` = não publicado) via `Library.texture/mesh/animation/sound`, com fallback para partículas nativas e log `VFX_TEXTURE_FALLBACK` |
| Ponte em `Combat.client` | `fx.<Kind>` → `Vfx.play("<Kind>", ctx)` | `for kind, handler in require(Vfx.SkillEffects) do fx[kind] = handler end` |

**Depois do merge, no Rojo:** `Client/Vfx` vira um ModuleScript (o `init.luau` da `content`) cujos filhos são
`Helpers`, `Effects/`, e todos os módulos da `gameplay`. Isso funciona: os módulos da `gameplay` referenciam
`script.Parent.Cues`, `script.Parent.Looks`, `script.Parent.Parent.Library` etc., e um ModuleScript tem filhos como
uma pasta. `init.luau` só carrega `Effects/`; `SkillEffects` só carrega o kit. As duas cadeias de `require` não se
cruzam. `require(script.Parent:WaitForChild("Vfx"))` (content) e
`require(script.Parent:WaitForChild("Vfx"):WaitForChild("SkillEffects"))` (gameplay) resolvem os dois.
O harness monta a mesma árvore (`fromPath` trata `init.luau`): `Vfx.spec` continua válido (os ids registrados
seguem sendo os 5 da `content`; a `gameplay` não acrescenta módulos em `Effects/`).

**Isso é "um segundo runtime"?** Não no sentido de duplicar desenho: a `content` só moveu os efeitos antigos para
módulos e criou o registro que o laboratório dirige; a `gameplay` criou o kit com que os efeitos oficiais são
construídos e o despacho por anúncio do servidor. São camadas: *registro/driver* (content) e *construção/looks*
(gameplay). O que falta é a ligação entre elas, para o laboratório conseguir reproduzir a Fireball — seção 3.
Nada precisa ser reescrito; nenhum dos dois lados deve ser descartado.

## 2. Combate: risco de regressão

- **Servidor** (`gameplay`): `CombatService.damageBoss(player, boss, baseDamage, exceptions, ability?)` ganhou um
  5º parâmetro opcional; `isFighting`; `AbilityService` passa `abilityId` como 6º argumento aos comportamentos
  (`Projectile` e `Dash` da `content` o ignoram sem efeito); `StatusEffects`; `ProgressionService` trata
  `starter`. A `content` **não tocou em servidor**: nenhum conflito e nenhuma regra alterada.
- **Cliente** (`content`): `Combat.client` mantém a ordem dos argumentos de cada kind
  (`BossHit(model, damage, critical)`, `BossWindup(model, windup)`, `Projectile(origin, direction, speed, range,
  radius)`, `BossAbility(abilityId, model, anchor, direction, quiet)`; `fx.Dash` intacto; `BossAbility` sem `model`
  continua não desenhando). `Vfx.spec` prova que cada efeito limpa tudo (instâncias, conexões, tarefas).
- **Ponto único a conferir após o merge**: o bloco `for kind, handler in require(...SkillEffects)` tem de ficar
  **antes** de `Remotes:WaitForChild("CombatFx").OnClientEvent:Connect(...)` (o merge automático já o deixa lá).
- **Studio**: reiniciar o `rojo serve` depois do merge (módulos novos no cliente; nenhum remote novo). Roteiros
  manuais F1–F5 (Fireball) e L1–L7 (lab) de `PROJECT_HANDOFF.md`; o L6/L7 inclui "luta normal igual a antes".

## 3. O que falta para o laboratório reproduzir a Fireball (trabalho pós-merge, lado `content`)

Hoje `Vfx.entries()` lista 12 chaves, nenhuma da Fireball: o look só é acionado pelos anúncios do servidor.
Solução mínima, sem mexer no kit da `gameplay` além de dois pontos de extensão:

1. **Adaptador** `src/client/Vfx/Effects/FireballSkill.luau` (id `Fireball`, `ability = "Fireball"`,
   `element = "Fire"`, `version = "v1"`, `components = { "Charge", "Projectile", "Impact", "Burn" }`,
   `phases = { Cast 0, Travel castTime, Impact castTime + min(distância, range)/speed, Dissipate +1.6 }`,
   `duration = castTime + range/speed + GameConfig.Vfx.ImpactGrace + 1.6`). `play(ctx)` chama os handlers de
   `SkillEffects` na ordem do servidor com um `castId` **negativo decrescente** (os do servidor são positivos: nunca
   colidem): `SkillCast(castId, "Fireball", Players.LocalPlayer, ctx.direction, def.castTime)` → após `castTime`,
   `SkillProjectile(castId, "Fireball", ctx.origin + dir * spawnOffset, dir)` → após o tempo de voo até o alvo
   (`ctx.targets[1]`, senão fim do alcance com `"Expired"`), `SkillImpact(castId, "Fireball", posição, -dir, "Hit")`
   → se `ctx.model`, `BossStatus(ctx.model, "Burn", def.status.duration)`. `stop()` chama `SkillCancel(castId)`
   antes do arremesso; depois dele precisa do item 3. `Vfx.spec`: acrescentar `"Fireball"` à lista esperada de ids
   e um teste de ciclo de vida (o harness já tem `TweenService`, `Debris`, `Heartbeat` por `env.tick`; falta
   simular `RenderStepped` — `env.tick` pode disparar os dois).
2. **Pasta dos efeitos**: `Particles.folder()` devolve sempre `Runtime.Effects`. Para o lab contar instâncias e
   sobras, acrescentar no kit `Particles.useFolder(folder | nil)` (override enquanto o lab roda) — 6 linhas — ou
   fazer o lab medir também `Runtime.Effects`. Mesmo assim a carga (mão) e a queimadura (boss) ficam fora de
   qualquer pasta: a auditoria do lab deve varrer também o personagem local e o modelo `Target` (ambos conhecidos
   do lab) — `countEffects()` em `MYEVfxLab.lua` recebe uma lista de raízes.
3. **Parar efeitos presos a modelos**: `StatusVisual` não expõe como encerrar um status; `SkillEffects` não expõe
   os scopes. Acrescentar `StatusVisual.clear(model, statusId?)` e `SkillEffects.cancelAll()` (ou devolver o scope
   do cast) para `stop()`/`clear()` do lab funcionarem. Sem isso, `clear()` só remove o que está na pasta.
4. **Fallback de textura no relatório do lab**: o lab reconhece só `sparkles_main.dds`; o kit usa também
   `fire_main.dds` e `smoke_main.dds` (`Library.BUILT_IN`). Duas melhorias: tratar qualquer
   `rbxasset://textures/particles/*` como partícula nativa, e escutar `LogService.MessageOut` por
   `[VFX_TEXTURE_FALLBACK]` (como o `MYEDiagnostics` faz) para dizer *qual chave* de `Config/VfxAssets` está vazia.
   Complementos já prontos na `gameplay`: `python -I -X utf8 tools/vfx/check_assets.py` (repositório) e
   `tools/vfx/ReportVfxAssets.lua` (Studio) — o relatório do lab deve apontar para eles em vez de recalcular.
5. **Versões**: o `getLook` do kit resolve o look **pelo id da habilidade** (`Looks/Fireball`): hoje não há lugar
   para duas versões convivendo. Arquitetura proposta na seção 10; implementar antes de produzir a Fireball V2.

## 4. Assets e `Config/VfxAssets`

- 26 ids, todos `""` em `940f691` (0 publicados). `Config.spec` da `gameplay` exige `""` ou `rbxassetid://<n>`; o
  `isAssetId` do lab aceita o mesmo formato (mais `rbxasset://` e URLs): compatíveis.
- Meshes (`ReplicatedStorage.Assets.Vfx.<look>.<nome>`) e prévia de animação (`Assets.Animations`) ficam fora do
  Rojo e do Git: o lab não as vê como "asset declarado"; `ReportVfxAssets.lua` diz se estão lá.
- O kit nunca falha por asset ausente (camada `optional` some; textura cai no nativo): bom para o jogo, perigoso
  para avaliação. Regra que as duas branches já afirmam e o lab reforça com `DEFAULT_PARTICLE_TEXTURE`: **não
  avaliar arte com id vazio**.

## 5. Testes e ambientes simulados

- `gameplay` não alterou `tests/harness`; a `content` só acrescentou (classes de GUI, `TweenService`, `Debris`,
  `Stats`, `ContentProvider`, `Lighting`, `Camera`, `Players.LocalPlayer`, `RunService` cliente/servidor por config,
  `os.date`, `env.makeLocalPlayer/client/tick`). `RunService:IsServer()` continua `true` por padrão: os specs da
  `gameplay` (só servidor) não mudam de comportamento.
- `Fireball.spec` usa `env.random.force`, `env.sturdy`, `env.equip`, `GameEvents` — tudo já existe no harness da
  `content`. Esperado após o merge: 234 + 9 = **243 testes** (mais os ajustes de `Config`/`Skills`/`Admin`, que
  substituem testes existentes, não somam). Confirmar com `tests/run`.
- Scanner (`tools/dev/scan`): indexa módulos por nome. Nomes da `gameplay` não colidem com o servidor
  (`StatusVisual` ≠ `StatusEffects`). Regra para o futuro: um `Looks/<X>` ou `Effects/<X>` não pode ter o nome de um
  módulo do servidor (`Projectile` já colidiu e virou `EnergyBlastProjectile`).
- Nenhum teste cobre `SkillEffects`/`Looks` (cliente): o `Vfx.spec` da `content` mostra como fazer num cliente
  falso (`env.makeLocalPlayer`, `env.client("Vfx")`), e é o caminho para testar o adaptador do item 3.1.

## 6. Documentação: os 7 conflitos reais e como resolver

| Arquivo | `content` | `gameplay` | Resolução |
|---|---|---|---|
| `CLAUDE.md` | linha de rotinas (+`/mye-vfx-lab`) e regra "VFX: único runtime em `client/Vfx`…" | linha de rotinas (+`/mye-art-production`), regra "Skill oficial nova segue `docs/ART_PIPELINE.md`…", regra "Arte: …", dois itens em Docs | manter tudo; na linha de rotinas listar as duas skills; reescrever a regra de VFX: *"VFX: `src/client/Vfx` — registro (`init`, `Effects/`, contrato em `docs/VFX_LAB.md`) e kit (`SkillEffects`, `Looks/`, guia em `docs/ART_PIPELINE.md`); `Combat.client` só faz ponte; avaliação pelo VFX Lab"* |
| `PROJECT_HANDOFF.md` | data 2026-11-16; bloco "MYE VFX Lab V1… L7"; `DEV_STATUS` | data 2026-11-16; bloco "Fireball V1… F1–F5"; prioridades 1 e 3 reescritas | manter os dois blocos de testes manuais; prioridades: usar a versão da `gameplay` e acrescentar "L7 do lab" ao item 1 |
| `docs/ARCHITECTURE.md` | linha "Cliente: … `Combat.client` (input; ponte `CombatFx` → `Vfx.play`), `Vfx` (registro…)" e duas linhas na tabela §9 | tabela §1 (`ReplicatedStorage.Assets`), linhas `Skills/<Kind>` e `StatusEffects` em §2, linha "Cliente: … `Vfx/*` (kit…)", remote `CombatFx` em §3, invariantes 22 e 23, quatro linhas em §9 | **duas regiões conflitam**: a linha "Cliente:" (fundir as duas descrições: registro + kit) e a tabela §9 (manter as linhas das duas; a linha "Novo comportamento de combate" fica com a assinatura de 6 argumentos da `gameplay` e "VFX em `client/Vfx/Effects` ou `Looks`") |
| `docs/DEV_STATUS.md` | "234 testes" + parágrafo VFX; item "MYE VFX Lab" em Não testado | "218 testes" + Fireball no parágrafo; itens Fireball e ArtPipeline | contagem real após `tests/run`; juntar os parágrafos e os itens |
| `docs/TOOLKIT.md` | linha `tools/vfxlab` em §1, `/mye-vfx-lab` em §2, parágrafo do cliente falso e `Vfx`/`VfxLab` na cobertura em §3 | `/mye-art-production` em §2 | manter tudo |
| `docs/WORK_IN_PROGRESS.md` | linhas `content` (HUB, VFX Lab) | linhas `gameplay` (ArtPipeline, Fireball) | manter as quatro linhas (regra do arquivo) |
| `src/client/Combat.client.luau` | ponte `Vfx.play` | bloco `SkillEffects` | **funde sozinho**; conferir a posição do bloco (seção 2) |

Sem conflito mas com sobreposição de assunto: `docs/VFX_LAB.md` §7 (contrato do registro) e
`docs/ART_PIPELINE.md` §3 passo 4 e §6 (contrato dos looks). Depois do merge, acrescentar em cada um uma frase
apontando o outro e a divisão de papéis da seção 1.

## 7. Ordem segura de integração (passo a passo)

Na pasta original `C:\Users\ovats\Desktop\MakeYourEnemy` (branch `main`), pelo dono ou com sua autorização
(`docs/WORKFLOW.md` §5). Antes: as duas worktrees com `git status` limpo e tudo commitado.

1. `git merge --no-ff gameplay` → `.tools\lune\lune.exe run tools/dev/check` → **218 testes**, scan e build PASS.
   (A `gameplay` primeiro porque traz a skill oficial, o servidor e `Config`; a `content` não toca em servidor.)
2. `git merge --no-ff content` → conflitos só nos 7 arquivos da seção 6. Resolver cada um juntando as versões
   (nunca `--ours`/`--theirs`). Em `Combat.client`, se por acaso aparecer marcador: ficar com a versão da `content`
   e inserir o bloco de 6 linhas da `gameplay` antes do `OnClientEvent:Connect`.
3. `check` de novo: esperado **≈ 243 testes**, scan sem PROBLEM (nenhuma colisão de nomes), build PASS.
   Falhas possíveis e causa: `Vfx.spec` "every shipped effect registers" — só falha se alguém tiver posto módulo em
   `Effects/`; `Config.spec` — ids de `VfxAssets` fora do formato; `Diagnostics`/`VfxLab` — se o `Fake` tiver sido
   alterado na resolução.
4. Reiniciar o `rojo serve`. Studio: F1 (Fireball sem assets), L1–L2 (lab abre e reproduz `Projectile`), uma luta
   normal (acerto, dano, telegraph, Energy Blast) — os três fluxos do cliente que o merge junta.
5. `git push origin main` (dono). Depois, em cada worktree, `git merge main`.
6. Só então o trabalho pós-merge da seção 3 (branch `content`, com o kit já presente), seguido da decisão sobre
   versões de look (3.5) com o dono.

## 8. Decisões que ficam com o dono

- Manter as duas camadas (registro + kit) como em §1, ou migrar os efeitos antigos para o kit (`Scope`,
  `Particles`) mantendo o registro como fachada. Recomendação: manter; migrar os antigos só quando ganharem arte.
- Aprovar a arquitetura de versionamento de looks (seção 10) antes da Fireball V2.
- Se o lab deve medir `Runtime.Effects` do jogo (fluxo real) além do seu palco — útil para F5 ("depois da luta,
  `Runtime.Effects` vazio"), hoje coberto só pelo `MYEDiagnostics` (`VFX_LEFTOVER`).

## 10. Proposta: versionamento dos looks de VFX (para todas as habilidades) — implementada, ver 11.2

Objetivo: várias versões por habilidade, A/B no lab, versão ativa escolhida por dado, reversão em uma linha,
experimental ≠ aprovada, sem duplicar código nem assets, sem tocar em gameplay nem nos ids de `Config/Abilities`.
Vale para looks de skill (`Fireball`), de status (`Burn`) e, mais tarde, para os efeitos antigos do registro.

### 10.1 Estrutura
```
src/client/Vfx/Looks/
  Fireball/            -- um módulo-pasta por id de habilidade (id da Config/Abilities, nunca muda)
    init.luau          -- resolvedor: devolve a versão pedida ou a ativa (genérico, igual em todas as pastas)
    v1.luau            -- o look atual (hoje Looks/Fireball.luau, movido sem alteração)
    v2.luau            -- próxima versão; pode derivar da v1 (abaixo)
  Burn/ init.luau, v1.luau
src/shared/Config/VfxLooks.luau   -- ÚNICO lugar que diz qual versão está no jogo
```
`SkillEffects.getLook(id)` continua fazendo `Looks:FindFirstChild(id)`: a pasta com `init.luau` é um ModuleScript
com o mesmo nome, então o kit não muda para resolver a versão ativa. Só ganha um parâmetro opcional
`getLook(id, version?)`, usado exclusivamente pelo lab. Servidor, anúncios, remotes e `Config/Abilities` ficam
intocados: a versão é um detalhe do desenho.

### 10.2 Dado, não código: `Config/VfxLooks.luau`
```lua
return {
	Fireball = { active = "v1", approved = { "v1" } },          -- v2 ausente de approved = experimental
	Burn = { active = "v1", approved = { "v1" } },
}
```
- **Ativa**: `active`. Trocar/reverter = editar uma string e sincronizar pelo Rojo; nenhum arquivo apagado.
- **Aprovada × experimental**: uma versão é experimental até entrar em `approved`. O resolvedor só entrega uma
  versão experimental quando `GameConfig.DevMode` está ligado ou quando o lab a pede explicitamente; fora disso,
  `active` que não esteja em `approved` cai na última aprovada e registra `Log.warn("VFX_LOOK_UNAPPROVED")`.
  Jogador em produção nunca vê uma experimental por engano.
- **Sem entrada** em `VfxLooks` = `v1` ativa e aprovada (compatibilidade com o que existe).
- Testes (`Config.spec`): cada id de `VfxLooks` existe em `Abilities` ou é um `status.id`; cada versão citada
  existe como módulo; `active` ∈ `approved` fora do DevMode; nomes `v<n>`.

### 10.3 O resolvedor (`Looks/<Id>/init.luau`, um só modelo copiado — ou um `Vfx/LookVersions.luau` que as
pastas chamam em uma linha: `return require(script.Parent.Parent.LookVersions).resolve(script)`)
```lua
-- resolve(folder): lê VfxLooks[folder.Name]; devolve uma tabela { versions = {v1 = look, ...}, active = "v1",
--   get(version?) -> look } carregando os módulos v* sob demanda (require só quando pedido).
```
O look devolvido pelo `get()` é a mesma forma de hoje (`animation`, `charge`, `projectile`, `impact`, `status`).

### 10.4 Sem duplicar código: derivação entre versões
Uma versão nova reutiliza o que não mudou: `local v1 = require(script.Parent.v1)` e
`return setmetatable({ impact = function(...) ... end }, { __index = v1 })` — só as etapas reescritas são código
novo; paletas (`Palettes`), kit e `Scope` são compartilhados por natureza. Regra: uma versão nunca edita a
anterior; se a anterior deixou de ser aprovada e ativa, o dono a remove (manter sempre a ativa e a última aprovada).

### 10.5 Assets sem duplicação
`Config/VfxAssets` continua com uma chave por textura/animação/som, compartilhada entre versões (`FlameSheet`
serve à v1 e à v2). Versão nova acrescenta chaves novas (`FireComet`, `FireKindle`, … já previstas pela `gameplay`),
nunca copia. `tools/vfx/check_assets.py` já lista chaves vazias; acrescentar a ele a leitura de `VfxLooks` para
dizer quais chaves cada versão usa (`look.assets = { "FireComet", ... }` declarado no módulo da versão) e,
portanto, se a **versão ativa** depende de algo não publicado — a regra "não avaliar arte com id vazio" passa a
ser por versão.

### 10.6 No VFX Lab (A/B)
O adaptador da seção 3.1 passa a expor `variants` = versões da pasta (`Fireball/v1`, `Fireball/v2`), com rótulo
`[active]`, `[approved]` ou `[experimental]` vindo de `VfxLooks`; `play` chama `getLook("Fireball", ctx.variant)`.
`compare("Fireball/v1", "Fireball/v2", "sequential" | "simultaneous")` funciona sem nada novo no lab; o relatório
já imprime chave e versão. Para o lab listar as versões sem conhecer a estrutura, o resolvedor expõe
`versions` (10.3) e `Vfx.entries()` lê isso pelo adaptador.

### 10.7 No ArtPipeline
`build` cria `v<n>.luau` (experimental, derivando da anterior) e, se precisar, chaves novas em `VfxAssets`;
`review` = `compare` no lab + relatório + vídeo; `record` da aprovação = `approved += v<n>`, `active = v<n>`;
reversão = `active` de volta. Nada disso toca `Config/Abilities`, servidor, testes de combate ou o laboratório.

### 10.8 Migração (ordem, tudo em `src/client`)
1. `Looks/Fireball.luau` → `Looks/Fireball/v1.luau`; idem `Burn`. Criar os `init.luau` e `Config/VfxLooks.luau`.
2. `SkillEffects.getLook(id, version?)`; `LookVersions.resolve`; log `VFX_LOOK_UNAPPROVED`.
3. `Config.spec` (10.2) e um teste no cliente falso (`env.client("Vfx.SkillEffects")`) provando: ativa resolve;
   experimental só com DevMode ou pedido explícito; ativa não aprovada cai na aprovada.
4. Adaptador do lab com `variants` por versão; `Vfx.spec` atualizado.
5. `docs/ART_PIPELINE.md` §3 passo 4 e §12 passam a falar em versões; `docs/VFX_LAB.md` §7 aponta para cá.
Nomes de arquivo `v1`, `v2` não colidem com módulos do servidor (scanner).

## 11. Implementado na branch `integration` (2026-11-16)

Branch e worktree isoladas: `integration` em `C:\Users\ovats\Desktop\MakeYourEnemy-Integration`, criada a partir da
`main` (`3752c50`). **Nada foi feito na `main`, na `gameplay` nem na `content`; nenhum push.** As seções 0–10 acima
são a análise original (escrita contra `940f691`); esta seção é o estado real.

### 11.1 Commits usados como base (para incorporar o trabalho seguinte do Desktop)

| Origem | Commit | Conteúdo |
|---|---|---|
| `main` | `3752c50` | Initial commit (ancestral comum) |
| `gameplay` | `3bb51d6` | "Docs for fire iteration C" — tudo até a iteração C (13 commits, `a960610` … `3bb51d6`) |
| `gameplay` | `6bc0d7f` | "Fireball V2 art (iteration C2)…": só `assets/` e geradores (folhas de publicação + `manifest.json`); integrado pelo merge `8a8c371`, sem conflito |
| `gameplay` | `c700d55`, **`ebcb147`** | prévias C2 (MP4/PNG) e docs: `V2_ASSET_CONTRACT.md`, `ITERATION_C2.md`, métodos (`IMPOSTOR`, `TRAILS`, `COMPOSITION`, `MASSES_AND_SILHOUETTES`). Integrados pelo merge `59791a5`: um conflito em `WORK_IN_PROGRESS.md` (ficou a linha nova da `gameplay`). **Base atual da `gameplay` = `ebcb147`.** Mudanças não commitadas da `gameplay` não entraram |
| `content` | **`ecd7a44`** | "Integration doc: proposed versioning architecture" (6 commits) |
| `integration` | `c64d57b` | merge da `gameplay` (sem conflito) |
| `integration` | `5f290e5` | merge da `content`: 6 conflitos, todos de documentação, resolvidos juntando as duas versões (`CLAUDE.md`, `PROJECT_HANDOFF.md`, `ARCHITECTURE`, `DEV_STATUS`, `TOOLKIT`, `WORK_IN_PROGRESS`); `Combat.client` fundiu sozinho. 244 testes |
| `integration` | `ac55cea` … `ad22e00` | versionamento, adaptador, impostor, lab, docs |
| `integration` | `8a8c371` | merge da `gameplay@6bc0d7f` (C2) |
| `integration` | `a1c6fc4` | impostor estendido para o `manifest.json` da C2, presets e folhas de teste no layout C2, docs |
| `integration` | `59791a5` | merge da `gameplay@ebcb147` (contrato V2) |
| `integration` | seguintes | Fireball V2 experimental (11.9) |

**Para trazer commits novos do Desktop**: na worktree `integration`, `git merge gameplay` (nunca rebase). Pontos que
vão conflitar ou exigir atenção:
- Edição em `src/client/Vfx/Looks/Fireball.luau` ou `Burn.luau` feita na `gameplay` depois de `3bb51d6`: aqui esses
  arquivos viraram `Looks/Fireball/v1.luau` / `Looks/Burn/v1.luau` (renomeação + caminhos de `require` + duas
  declarações). O Git costuma seguir a renomeação; se não seguir, aplicar a edição no `v1.luau`, **ou**, se for a
  arte nova, criar `v2.luau` (11.3) em vez de editar a v1.
- `docs/ART_PIPELINE.md` e `.claude/skills/mye-art-production/references/PROJECT.md`: aqui só os caminhos dos looks
  mudaram (`Looks/<Id>/v<n>.luau`). Juntar as duas versões.
- `assets/Fireball/generate_meshes.py` (gerador artístico, **não tocado**) ainda cita `Looks/Fireball.luau` num
  comentário: o caminho certo agora é `Looks/Fireball/v1.luau`. Fica para a sessão Desktop.
- `tests/harness/{Fake,Env}.luau` foram estendidos aqui (11.6): se a `gameplay` também mexer, juntar.

### 11.2 Versionamento dos looks (seção 10, como ficou)

| Peça | Arquivo | Contrato |
|---|---|---|
| Versão ativa | `src/shared/Config/VfxLooks.luau` | `[id] = { active = "v<n>", approved = { ... } }`. **Único lugar** para trocar ou reverter. Id ausente = `v1` ativa e aprovada. Hoje: `Fireball` e `Burn` em `v1` |
| Versões | `src/client/Vfx/Looks/<id>/v<n>.luau` | Mesma forma de look de sempre (`animation`, `charge`, `projectile`, `impact`, `status`) + `textures` (chaves de `VfxAssets.Textures` que a versão usa) + `settle` (segundos do impacto — ou do fim do status — até não sobrar nada) |
| Pasta | `Looks/<id>/init.luau` | Uma linha: `return require(script.Parent.Parent.LookVersions).resolve(script)` |
| Resolvedor | `src/client/Vfx/LookVersions.luau` | `set.versions`, `set.get(version?)`, `set.state(v)`, `set.label(v)`. `get()` sem versão = o que o **jogo** mostra: `active`; se ela não está aprovada e `GameConfig.DevMode` está desligado, ou não existe, cai na aprovada mais nova com `VFX_LOOK_UNAPPROVED` / `VFX_LOOK_MISSING`. `get("v2")` = exatamente essa (lab), aprovada ou não |
| Kit | `SkillEffects.getLook(id, version?)` | O jogo continua achando o look pelo id da habilidade; nenhum anúncio, remote, servidor ou `Config/Abilities` mudou |

A Fireball V1 foi **movida sem alteração visual**: mesmos números, mesmas camadas. Diferença em relação a
`Looks/Fireball.luau` de `3bb51d6`: três níveis de `script.Parent` nos `require`, e as linhas `textures` e `settle`.

### 11.3 Contrato para a Fireball V2 (o que a sessão Desktop entrega)

1. Criar `src/client/Vfx/Looks/Fireball/v2.luau`. Derivar da v1 só o que não muda:
   `local v1 = require(script.Parent.v1)` … `return setmetatable(v2, { __index = v1 })`.
2. Declarar `v2.textures` (todas as chaves usadas, inclusive as herdadas) e `v2.settle`. O `VfxLooks.spec` recusa
   uma chave usada (`texture = "X"`) e não declarada, ou inexistente em `VfxAssets`.
3. Chaves novas em `Config/VfxAssets.Textures` com `""` até o dono publicar (regra antiga). Nunca inventar ids.
4. **Não** mexer em `Config/VfxLooks`: a v2 nasce experimental. O lab já a lista como `Fireball/v2 [experimental]`.
5. Se a queimadura também mudar: `Looks/Burn/v2.luau` (mesmo nome de versão). O adaptador usa a `Burn` de mesmo nome
   quando existe; sem ela, a queimadura que o jogo mostra (a ativa).
6. Aprovação (decisão do dono, ArtPipeline `record`): `approved = { "v1", "v2" }`, depois `active = "v2"`.
   Reverter = `active = "v1"`. Nenhum arquivo apagado.

### 11.4 Adaptador do laboratório: `src/client/Vfx/Effects/FireballSkill.luau`

- Registro `Fireball`, uma variante por versão (`Fireball/v1`, `Fireball/v2`…), rótulo vindo de `VfxLooks`.
- `play(ctx)` refaz no cliente a sequência do servidor (`server/Skills/ExplosiveProjectile`) e entrega cada anúncio
  aos **mesmos** handlers de `SkillEffects`, com a versão: `SkillCast` (se `ctx.caster`) → `castTime` →
  `SkillProjectile(origin + dir × spawnOffset)` → voo a `speed`, acerto no alvo (`radius + 1`), superfície por
  raycast ou `Expired` no fim do alcance → `SkillImpact` → `BossStatus("Burn")` no acerto. Números só de
  `Config/Abilities`; `castId` negativo (os do servidor são positivos); nenhum remote.
- Tudo que o kit cria vai para `ctx.parent` (pasta do lab) por `Particles.within`; carga (mão) e queimadura (alvo)
  ficam no personagem e no alvo, como no jogo, e o lab as conta à parte (11.6).
- `stop()` remove tudo na hora (`SkillEffects.clear`, `StatusVisual.clear`, holders); duração declarada =
  `castTime + range/speed + max(look.settle, status.duration + burn.settle)` (5,55 s na v1); uma garantia final
  remove o que ainda existir nesse instante.
- Queimadura: a versão de `Looks/Burn` com o mesmo nome da versão da Fireball (`Burn/v2` para `Fireball/v2`) quando
  existe; senão a que o jogo mostra. Assim o A/B da v2 nunca fica sem queimadura.
- Não suporta `timeScale` (partículas correm em tempo real) nem `only`.

### 11.5 Impostor multidirecional: `src/client/Vfx/Impostor.luau`

Peça do kit, como `Particles`. Uso dentro de `projectile(holder, scope)` de uma versão:
```lua
local Impostor = require(script.Parent.Parent.Parent.Impostor)
-- Valores do assets/Fireball/v2/publish/manifest.json (C2); chaves = nomes das folhas, "" em VfxAssets até publicar
local FLIGHT = { angles = { 0, 15, 32, 55, 90, 135, 165 }, sheets = { "FireballV2FlightA0", "FireballV2FlightA15", --[[ ... ]] },
	grid = { columns = 4, rows = 4 }, cellPixels = 256, fps = 24, size = 8.8, hysteresis = 6,   -- âncora: centro (padrão)
	intro = { from = 0, count = 3 }, loop = { from = 3, count = 12, holds = table.create(12, 2), startAt = 4 },
	low = { angles = { 0, 45, 90, 135, 180 }, sheets = { "FireballV2FlightAtlas5" }, packing = "Packed",
		grid = { columns = 8, rows = 8 }, cellPixels = 128, cellsPerAngle = 12, fps = 24, size = 8.8, hysteresis = 8,
		loop = { from = 0, count = 12, holds = table.create(12, 2) } } }
function v2.projectile(holder, scope)
	local impostor = Impostor.attach(holder, FLIGHT, scope)
	if not impostor then return v1.projectile(holder, scope) end   -- folha não publicada: cai na v1
	-- Trails, fragmentos e luz no mundo (ITERATION_C.md seção 4) continuam com Particles
end
```

| Requisito | Como |
|---|---|
| Atlases animados | `loop` (+ `startAt`: desenho em que o laço entra depois do `intro`), `intro` uma vez, `outro` tocado por `:finish()` (fim da queimadura, resíduo da mão), `holds` por desenho em quadros de `fps`, `once` (impacto) |
| 5 ou 7 ângulos | `angles` livre (crescente, 0–180); `packing = "PerAngle"` (uma folha por linha — as `fire4_flight_a<ângulo>.png`) ou `"Packed"` (linhas em sequência por uma ou mais folhas — o `fire4_flight_atlas.png` 8×8) |
| Perspectiva pela câmera | ângulo entre (câmera − bola) e −direção; 0 = de trás (IMPOSTOR.md §1) |
| Histerese configurável | `hysteresis` graus além do meio do caminho (`Impostor.pickRow`) |
| Troca sincronizada com o desenho | a linha só é reavaliada quando o desenho muda (`drawingAt` devolve uma chave por desenho) |
| Rotação pela direção | `Rotation` = rastro projetado (perspectiva real pela `CFrame` da câmera); com rastro projetado menor que 1/4 do sprite (olhando ao longo do voo), mantém o último giro (`minTrail = 0.25`, regra do manifest). `rotate = false` para os sprites sem giro (mão, impacto, queimadura) |
| Impacto em 3 vistas | `angleMode = "surface"`: linha pelo ângulo horizontal entre (câmera − impacto) e a normal (`LookVector` do holder), limitado à última linha (90°); do outro lado, célula espelhada (`ImageRectSize` com largura negativa; `mirror = false` / `mirrorInvert`) |
| Mão e queimadura | o holder pode ser um `Attachment` (a palma); `:setScale(s)` (queimadura de 1,0 a 0,6); `:finish()` toca o `outro` e remove |
| Âncora fixa | o pixel `anchor` fica sobre o holder em qualquer giro; o billboard tem o tamanho que contém a célula girada (sem corte de cantos) |
| Oclusão | `BillboardGui` com `AlwaysOnTop = false` (paredes e boss escondem), `LightInfluence = 0`, `MaxDistance = GameConfig.Vfx.MaxDistance`, tamanho em studs |
| Limpeza | termina com o scope, com o holder (`Destroying`) ou `:destroy()`; um único `RenderStepped` compartilhado, desligado quando não há impostor |
| Textura ausente | `attach` devolve `nil, { chaves }`, log `VFX_IMPOSTOR_MISSING`; o look decide o fallback |
| Desempenho | `Impostor.stats()`: criados, destruídos, ativos, pico, não desenhados, desenhos, trocas de linha, tempo de atualização por frame (o lab imprime por run) |
| Qualidade baixa | `low` = spec inteira usada no nível Low |

**Não resolvido em código (só o Studio responde, IMPOSTOR.md §5):** quadro em branco ao trocar de folha (há
pré-carga por `ContentProvider` e a primeira célula é posta antes do primeiro frame), nitidez do `ImageLabel` girado,
espelhamento por `ImageRectSize` negativo (o lado certo do espelho do impacto), ordem de desenho contra `Trail`s e
partículas, memória real de 5–9 folhas de 1024 px.

**Fora do impostor** (decisões do look v2, não da infraestrutura): posição do impacto (`contato + normal × 2,13`),
`Trail`s em hélice e fragmentos (`Particles`), curvas de luz, partícula `FireballV2BurnLick` — tudo descrito no
manifest e já possível com o kit atual.

### 11.6 Laboratório e harness

- Lab (`tools/vfxlab/MYEVfxLab.lua`): lista uma entrada por versão com o estado; conta efeitos **no personagem e no
  alvo** (carga, queimadura) com linha de base por run (`EFFECT_LEFTOVER_ATTACHED`); avisa as chaves de textura
  não publicadas da versão (`ASSET_KEY_EMPTY`, apontando `check_assets.py` e `ReportVfxAssets.lua`) e qualquer
  partícula nativa (`BUILT_IN_PARTICLE_TEXTURE`); conta billboards; imprime as medidas do impostor por run; passa
  `caster` só à primeira cópia centrada (um personagem só); `impostorProbe(...)` (11.7).
- Registro: `Vfx.unregister` (só efeitos registrados em execução; os embarcados ficam); `entries()` usa a `version`
  da variante.
- Kit (pontos de extensão, sem mudança de comportamento no jogo): `SkillEffects` (último argumento `lookVersion` em
  cada handler — o servidor nunca o envia — e `SkillEffects.clear(castId)` fora da iteração usada pelo
  `Combat.client`), `Particles.within(folder, fn)`, `ProjectileVisual:destroy()`, `StatusVisual.clear(model, id?)`.
- Harness: `env.tick` dispara `RenderStepped` antes de `Heartbeat`; `typeof` de conexão falsa =
  `RBXScriptConnection` (o `Scope` agora as desconecta no teste); `ParticleEmitter:Emit`, `TimeScale`, `Lifetime`,
  `Trail.Lifetime`, `BasePart.Transparency`, `Attachment.WorldPosition/WorldCFrame`.
- Testes novos: `VfxLooks.spec` (7), `Impostor.spec` (14), `Vfx.spec` +6, `VfxLab.spec` +4 — 275 testes; com a
  Fireball V2 (11.9), **284 testes**.
  Fixture de versão experimental: `tests/fixtures/LookVersionProbe.luau` (não é arte, nunca vai ao jogo).

### 11.7 Asset provisório do impostor (validação técnica, não artística)

`tools/vfxlab/impostor_probe/` — gerador (`make_probe_sheets.py`, só biblioteca padrão) e 10 folhas numeradas
(`out/PROBE_*.png`) no layout de voo da C2 (atlas 8×8 de 128 px e uma folha 4×4 de 256 px por ângulo). Presets do lab
`"5"`, `"5x256"` e `"7"` com o tempo do manifest. Cada célula mostra ângulo, desenho, cor por linha, rastro para
cima, ponto que gira 30° por desenho, cruz na âncora e a palavra PROBE. As folhas reais da C2 entram nos mesmos
presets. Uso e roteiro no README da pasta e em
`docs/VFX_LAB.md` seção 10. Nada disso entra em `Config/VfxAssets` nem no jogo.

### 11.8 O que segue pendente

- ~~Publicação das 18 imagens da C2~~ (feito: ids em `Config/VfxAssets`) e ~~avaliação artística~~ (aprovada pelo
  dono no Studio em 2026-11-16).
- ~~Validação técnica no Studio~~: aprovada nos tiers High/Medium e Low (`docs/art-production/fireball/V2_STUDIO_RECORD.md` seções 4.2 e 4.4).
- ~~Passo A (ativação)~~: feito em `234af73` (fast-forward de `fireball-v2-activation`, autorizado pelo dono). Confirmada
  pelo dono no combate normal com `DevMode` desligado (Z1–Z9, 2026-11-16). Faltam os passos B (merge, com
  autorização) e C.
- Ativação e integração na `main`: só com autorização do dono (11.10).

### 11.9 Fireball V2 experimental (contrato `docs/art-production/fireball/V2_ASSET_CONTRACT.md`)

| Peça | Onde | Contrato |
|---|---|---|
| Look | `src/client/Vfx/Looks/Fireball/v2.luau` | carga e resíduo (`FireballV2Hand`), voo por impostor (5 ou 7 linhas; `Atlas5` na qualidade Low), duas `Trail`s em hélice, fragmentos, impacto pela superfície, luzes; `textures` (11 obrigatórias), `optionalTextures` (5), `strictTextures = true`, `settle` 1,4; `options` + `setOptions` para o lab; `flightSpec()` / `impactSpec()` |
| Queimadura | `src/client/Vfx/Looks/Burn/v2.luau` | fogo preso (impostor com clipe final no fade), línguas (partícula OneShot), luz; começa 3 quadros depois do impacto, no ponto que `Fireball/v2` marcou (`Burn.markHit`) |
| Chaves | `Config/VfxAssets.Textures` | as 18 da lista do contrato, `""` até publicar |
| Sem substitutos | `Library.missing(keys)` | etapa com textura obrigatória vazia não é desenhada; `VFX_LOOK_NOT_READY` (warn, uma vez por etapa); lab: `LOOK_NOT_READY` |
| Resíduo na mão | `SkillEffects`: `look.release(palm, scope) -> seconds?` | chamado só quando o projétil sai da mão (nunca no `SkillCancel`); o `Scope` do resíduo dura os segundos devolvidos; `SkillEffects.clear` o remove |
| Fim gracioso | `Scope:add(objeto)` | objetos com `:destroy()` e opcionalmente `:fade()`; o `Impostor` entra assim (o fade toca o `outro`) e `impostor:own(instance)` mantém o holder vivo até o clipe acabar |
| Partícula OneShot | `Particles.emitter` | flipbook `OneShot` começa sempre na 1ª célula (`FlipbookStartRandom = false`) |
| Lab | `tools/vfxlab/MYEVfxLab.lua` | `lookOptions(key, options?)` (reset no `stopLab`), `set({ pitch = 0..60 })` para impacto no chão, obrigatórias × opcionais no relatório (inclui a `Burn` da mesma versão), `LOOK_NOT_READY` |
| Assets | `tools/vfx/check_assets.py` | relatório por versão (obrigatórias/opcionais, READY / NOT READY), `--look Fireball/v2 Burn/v2` (código 1 se não pronta), `--set-file tools/vfx/ids/FireballV2.txt` (os 18 ids de uma vez) |
| Testes | `tests/specs/FireballV2.spec.luau` (7), `VfxLab.spec` +2, `VfxLooks.spec` (listas literais e opcionais) | fixture de versão experimental passou a `v9` |

Interpretações técnicas e limitação do impacto no chão: `docs/VFX_LAB.md` seção 11. Nenhum dano, cooldown,
`castTime`, hitbox, animação, remote ou servidor mudou; `Config/VfxLooks` continua com `v1` ativa e aprovada.
`tools/dev/scan`: o ramo `WaitForChild("X")` passou a ignorar um módulo com o mesmo nome do arquivo (como o outro
ramo já fazia), porque `Looks/Fireball/v2` requer `Looks/Burn/v2` e o scanner indexa por nome.

### 11.10 Integração definitiva na `main` (executada em 2026-11-16)

**Feito:** passo A em `234af73`; passo B em `7d2e100` (merge `--no-ff` da `integration@f969f6e` na pasta original,
`check` 286 PASS antes e depois); passo C por fast-forward de `gameplay` e `content` para a mesma base. Hashes e
verificações: `docs/WORKFLOW.md` seção 8. Push não feito. O procedimento abaixo fica como referência.

Pré-requisitos: R0–R8 de `docs/art-production/fireball/V2_STUDIO_RECORD.md` com resultado aceito pelo dono e autorização explícita para (a) ativar a V2 e
(b) fazer o merge. Push só com outra autorização.

**Passo A — ativação, na `integration`** (depois da autorização). **Já preparada e testada** como o commit da
branch local `fireball-v2-activation`, que sai da `integration` e não é servida pelo Rojo. Ativar é
`git merge --ff-only fireball-v2-activation` na worktree `integration`. O commit muda
`src/shared/Config/VfxLooks.luau`:

```diff
-	Fireball = { active = "v1", approved = { "v1" } },
-	Burn = { active = "v1", approved = { "v1" } },
+	Fireball = { active = "v2", approved = { "v1", "v2" } },
+	Burn = { active = "v2", approved = { "v1", "v2" } },
```

Os dois juntos: a queimadura v2 depende do ponto marcado pela Fireball v2 e a v1 da queimadura não conversa com a
Fireball v2. No mesmo commit, os **dois únicos** testes que afirmam o estado de produção passam a afirmar a V2
(`VfxLooks.spec` "catalogue" e o 1º de `FireballV2.spec`, este com `DevMode` desligado). Os testes de mecanismo
fixam um catálogo conhecido e não mudam. Ensaio feito: com a troca, só esses dois falham; com eles atualizados, o
`check` passa. Em seguida, no Studio com `GameConfig.DevMode` **desligado**: F1/F2 do
handoff mostram a V2 sem nenhum `VFX_LOOK_*` no Output; o lab lista `Fireball/v2 [active, approved]` e
`Fireball/v1 [approved]`, e `compare("Fireball/v1", "Fireball/v2")` continua funcionando (a V1 é preservada para
comparações).

**Reverter** (a qualquer momento, antes ou depois do merge): `active = "v1"` nas duas linhas. Nenhum arquivo é apagado.

**Passo B — merge, na pasta original `C:\Users\ovats\Desktop\MakeYourEnemy`** (dono):

```
git branch --show-current                 # main
git status --short                        # vazio
git log --oneline integration..main       # vazio; senão, juntar a main na integration antes (na worktree dela)
git log --oneline integration..gameplay   # vazio; senão, git merge gameplay na integration antes
git log --oneline integration..content    # vazio; idem
git merge --no-ff integration -m "Merge integration: VFX Lab, look versions, Fireball V2"
.tools\lune\lune.exe run tools/dev/check  # testes, scanner, rojo build
```

Depois: `rojo serve` da pasta original e, no Studio, F1/F2 mais um `play("Fireball/v2")` no lab. Push: só com
autorização (`git push origin main`; nunca `--force`).

**Passo C — sincronizar as branches de trabalho** (cada sessão na sua worktree, quando o dono pedir):
`git merge main`. Na `gameplay`, os looks agora são `Looks/Fireball/v1.luau`, `Looks/Fireball/v2.luau` (11.1); arte
nova da Fireball vira `v3.luau`, nunca edição da v2 aprovada.

## 9. Limitações desta análise

- Só o que está commitado na `gameplay` até `940f691` foi lido; mudanças locais não commitadas lá são invisíveis.
- Nenhum código das duas branches foi executado junto: o "merge simulado" é textual (`git merge-tree`); a
  afirmação de que a árvore do Rojo funciona com `init.luau` + módulos irmãos vem da leitura dos `require` e do
  comportamento conhecido de ModuleScripts com filhos, não de um Play no Studio.
- A contagem de 243 testes é esperada, não medida.
