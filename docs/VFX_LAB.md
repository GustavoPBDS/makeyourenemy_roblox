# MYE VFX Lab

Ambiente isolado dentro do Roblox Studio para reproduzir, comparar, medir e diagnosticar os efeitos visuais das
habilidades sem passar pelo fluxo de combate. Ferramenta de desenvolvimento: vive em `tools/vfxlab/MYEVfxLab.lua`
(Command Bar, nunca no place) e usa o **mesmo** runtime de VFX do jogo (`src/client/Vfx`). Jogadores em produção
não têm como alcançá-la: o script recusa rodar fora do Studio, fora do Play ou na visão do servidor, não cria nada
no servidor e não dispara remote algum.

## 1. Peças

| Peça | Onde | O que é |
|---|---|---|
| Registro de efeitos | `src/client/Vfx/init.luau` | `Vfx.register / get / list / entries / play / problems`. Único runtime de VFX do jogo |
| Efeitos | `src/client/Vfx/Effects/<Nome>.luau` | Um módulo por efeito (contrato na seção 7). Hoje: `BossHit`, `PlayerHit`, `BossWindup`, `Projectile` (arquivo `EnergyBlastProjectile`), `BossAbility` (8 variantes, uma por habilidade de boss), `Fireball` (adaptador `FireballSkill`) e `LightningStudy` (estudo experimental, pasta `Effects/LightningStudy/`: o `init.luau` é o efeito, os filhos são módulos dele; não é skill, `docs/art-production/lightning/LAB_TEST.md`), `EarthStudy` (estudo experimental do kit `Vfx/Earth`, variantes A/B/C; não é skill, `docs/art-production/earth/STUDY_V1.md`). O nome do arquivo não pode repetir o de um módulo do servidor (o scanner indexa por nome) |
| Adaptador de looks | `src/client/Vfx/Effects/FireballSkill.luau` | Registra `Fireball` com uma variante por versão do look (`Fireball/v1`, `Fireball/v2`…) e reproduz a sequência do servidor pelos mesmos handlers de `SkillEffects` (`docs/VFX_LAB_INTEGRATION.md` 11.4) |
| Versões dos looks | `src/shared/Config/VfxLooks.luau`, `src/client/Vfx/Looks/<id>/v<n>.luau`, `Vfx/LookVersions.luau` | Qual versão o jogo mostra (ativa / aprovada / experimental); o lab toca qualquer uma pelo nome |
| Impostor | `src/client/Vfx/Impostor.luau` | Sprite multidirecional animado (peça do kit; contrato em `docs/VFX_LAB_INTEGRATION.md` 11.5) |
| Ponte do jogo | `src/client/Combat.client.luau` | Cada mensagem `CombatFx` do servidor vira um `Vfx.play` ou um handler de `SkillEffects` (o servidor não mudou) |
| Laboratório | `tools/vfxlab/MYEVfxLab.lua` | Palco, alvos, cenários, câmeras, reprodução, stress, métricas, avisos, captura, comparação, relatório |
| Testes | `tests/specs/Vfx.spec.luau`, `tests/specs/VfxLab.spec.luau` | Contrato, ciclo de vida dos efeitos (nada sobra), lógica do laboratório num cliente falso |
| Rotina | `.claude/skills/mye-vfx-lab/SKILL.md` | Procedimento para modelos de IA |

## 2. Usar no Studio

1. `rojo serve` na worktree em teste (`content`, ou `integration` para a Fireball e o impostor; o laboratório precisa
   de `client/Vfx` sincronizado). Nenhum remote novo.
2. Play. Mudar a visão para **Client** (botão "Current: Server" na aba Test).
3. Colar `tools/vfxlab/MYEVfxLab.lua` inteiro na Command Bar e dar Enter. O personagem é levado ao palco
   (longe do mapa, em `(0, 0, -7000)`), a interface aparece e `_G.MYEVfxLab` fica disponível.
4. Escolher um efeito na lista (busca por nome, habilidade ou elemento; filtros por elemento) e usar os botões.
5. Para sair: botão **Return & exit** ou `_G.MYEVfxLab.stopLab()` — remove o palco, restaura iluminação, câmera
   e posição do personagem, desliga todos os listeners.

Colar o arquivo de novo substitui o laboratório anterior. Para contar instâncias e sobras também pelo
`MYEDiagnostics`, colá-lo antes na mesma visão: o relatório do laboratório inclui as anomalias dele.

Teclas: **F6** captura o efeito selecionado · **F7** esconde/mostra a interface (esconde também a HUD do jogo,
para gravação; com a interface oculta sobra só um botão **Show UI (F7)** no canto, que some durante a captura) ·
**F8** para e limpa. As teclas são lidas pelo `UserInputService` e valem mesmo com uma caixa de texto focada
ou com a interface desligada. Ao esconder e mostrar, a interface volta exatamente como estava (seleção,
configurações, relatório).

Integração com o ArtPipeline e conflitos de merge: `docs/VFX_LAB_INTEGRATION.md`.

### Comandos (`_G.MYEVfxLab`)

| Comando | Faz |
|---|---|
| `list()` | lista as chaves (`Projectile`, `BossAbility/FireBurst`, ...) |
| `set({ distance = 25, camera = "Side" })` | muda qualquer configuração da tabela abaixo |
| `play("Projectile")` | dispara `count` cópias do efeito; sem argumento usa o selecionado |
| `loop("Projectile")` / `stop()` | repete a cada `interval` segundos / interrompe loop e efeitos ativos |
| `clear()` | para e remove toda instância da pasta de efeitos |
| `preset(5)` | `count` = 1, 5, 10, 20, 50 ou outro valor (máximo 200) |
| `report()` | imprime no Output (`[VFXLAB-REPORT]`) e mostra na caixa de texto; devolve o texto |
| `capture("Projectile")` | captura padronizada (seção 6) |
| `compare("A", "B", "sequential" \| "simultaneous")` | comparação entre versões (seção 6) |
| `ui(false)` / `ui(true)` | esconde / mostra a interface |
| `lookOptions("Fireball/v2", { rows = "7" })` | muda as opções que uma versão de look oferece (seção 11); `nil` volta ao padrão; `stopLab` também |
| `impostorProbe("5" \| "7", { ids }, overrides?)` | registra o efeito provisório `LabImpostorProbe` (seção 10) e o seleciona |
| `stopLab()` | encerra e restaura tudo |

### Configurações (`set`)

| Nome | Valores | Observação |
|---|---|---|
| `distance` | 1–120 studs | do lançador ao alvo |
| `angle` | −180–180 graus | direção do disparo em relação ao "para frente" do palco |
| `pitch` | 0–60 graus | inclina o disparo para baixo (o alvo fica no chão); 15–30 = impacto no piso (normal para cima) |
| `targetMode` | `Static`, `Moving`, `None` | alvo estático, oscilando lateralmente (`targetSpeed`, amplitude 8), ou nenhum |
| `scenario` | `Open`, `Closed` | piso aberto com horizonte de névoa / sala fechada 120×34×120 |
| `background` | `Neutral`, `Light`, `Dark` | cor das paredes, do piso e da névoa |
| `lighting` | `Day`, `Night` | `ClockTime`, `Brightness`, ambientes |
| `camera` | `Free`, `Front`, `Side`, `Top`, `Gameplay` | livre (câmera normal) ou fixa; `Gameplay` = atrás do personagem |
| `captureCamera` | `Front`, `Side`, `Top`, `Gameplay` | câmera usada na captura/comparação |
| `count`, `spread` | 1–200, 0–40 | cópias simultâneas por disparo e distância entre elas |
| `interval` | 0,05–60 s | intervalo do loop |
| `timeScale` | 0,1–10 | velocidade (só efeitos com `supportsTimeScale`; os demais ignoram) |
| `only` | `{ Trail = true }` ou `false` | componentes ligados (só os que o efeito declara); `false` = todos |
| `selected`, `compareA`, `compareB` | chave de efeito | seleção e lados da comparação |

O piso tem grade de 10 em 10 studs, marcas de distância (10–70) no eixo do disparo e um poste de 5 studs
(altura do personagem) como escala.

## 3. O que o laboratório mede (e o que não)

Todo número do relatório vem do motor. Nada é estimado; o que não dá para ler fica declarado no fim do relatório.

| Métrica | Como é medida | Quando |
|---|---|---|
| FPS médio/mínimo, frame time médio, p50, p95, p99, máximo | `RunService.Heartbeat` (dt de cada frame) | durante a "run": do primeiro disparo até 1 s depois do fim declarado do último efeito |
| Memória total (MB) antes/depois/delta; tags Instances, GraphicsParticles, Gui | `Stats:GetTotalMemoryUsageMb`, `GetMemoryUsageMbForTag` | início e fim da run |
| Instâncias do motor e descendentes do Workspace antes/depois | `Stats.InstanceCount`, `Workspace:GetDescendants()` | início e fim da run |
| Pico de instâncias do efeito por classe; emissores ativos, Beams, Trails, MeshParts | varredura por frame de `Workspace.VfxLab.Effects` | durante a run |
| Tempo de criação por disparo | `os.clock()` em volta de `Vfx.play` | cada disparo |
| Tempo de limpeza | frames até a pasta de efeitos esvaziar depois do fim declarado | fim da run |
| Sobras | instâncias ainda na pasta 1 s depois do fim declarado | fim da run |
| Crescimento entre runs | memória, instâncias do motor, Workspace e sobras da 1ª e da última run | relatório |
| Qualidade usada | `Vfx/Quality`: tier (Low/Medium/High) e nível de gráficos (0 = automático) no início e no fim; avisa se mudou durante a run | cada run |
| Impostores | criados, destruídos, ativos, **pico da run** (`Impostor.resetPeak` no início), não desenhados, trocas de linha, custo de atualização | cada run |
| Folhas desenhadas | desenhos por folha de impostor (chave de `Config/VfxAssets`) com o formato lido (`PerAngle 4x4 @256 px`, `Packed 8x8 @128 px`): diz qual atlas foi usado de fato | cada run |

**Não medido aqui:** triângulos e draw calls (View → Stats → Render), tempo por função (MicroProfiler), conexões e
tarefas dentro dos módulos (os testes do harness as contam), qualidade artística (uma pessoa). O laboratório nunca
atribui nota artística: as métricas dizem custo e limpeza, não beleza.

## 4. Avisos

| Código | Significa |
|---|---|
| `EFFECT_LEFTOVER` | instâncias continuam na pasta de efeitos 1 s depois do fim declarado (efeito que não some) |
| `EFFECT_NOT_FINISHED` | o handle não terminou 1 s depois da duração declarada |
| `EFFECT_FAILED` | `play` falhou ou efeito desconhecido (ver logs `VFX_*` no Output) |
| `DEFAULT_PARTICLE_TEXTURE` | `ParticleEmitter` com a textura padrão do Roblox (sparkles): asset provisório |
| `ASSET_MISSING` | textura de partícula, mesh, decal ou imagem vazia |
| `ASSET_ID_UNSET` | id que não é `rbxassetid://<n>` / `rbxasset://` / URL (por exemplo `rbxassetid://0`) |
| `ASSET_LOAD_FAILED` | `ContentProvider:PreloadAsync` devolveu `Failure` para um asset usado ou declarado |
| `EFFECT_LEFTOVER_ATTACHED` | efeito ainda no personagem ou no alvo (carga na mão, queimadura) 1 s depois do fim declarado; a linha de base é tirada no início de cada run |
| `ASSET_KEY_EMPTY` | a versão de look tocada usa chaves de `Config/VfxAssets.Textures` ainda vazias (lista as chaves): não é avaliação de arte |
| `BUILT_IN_PARTICLE_TEXTURE` | `ParticleEmitter` com uma partícula nativa do Roblox (`rbxasset://textures/particles/*`): o fallback do kit para textura não publicada |
| `LOOK_NOT_READY` | versão de look sem substitutos (`strictTextures`, Fireball V2) com textura obrigatória vazia: as etapas que dependem dela **não foram desenhadas**; não está pronta para avaliação artística |
| `IMPOSTOR_TEXTURE_MISSING` | um impostor não foi desenhado porque uma folha não tem id publicado (o log `VFX_IMPOSTOR_MISSING` diz qual) |
| `PERF_DEGRADATION` | p95 do frame time cresceu mais de 30 % e mais de 2 ms entre a 1ª run e a atual (heurística; os valores vão no aviso) |

Os logs `VFX_REGISTER_REJECTED`, `VFX_MODULE_FAILED`, `VFX_UNKNOWN`, `VFX_PLAY_FAILED`, `VFX_STOP_FAILED` vêm do
registro (`Shared/Log`) e aparecem no Output; definições recusadas também entram no relatório.

## 5. Stress

`preset(1 | 5 | 10 | 20 | 50)` ou `set({ count = n })` (até 200) e `play`: as cópias nascem no mesmo frame, em
grade com `spread` studs entre elas. Para sequências longas: `loop` com `interval` e, depois de N runs, `report`
— a linha "growth across N runs" mostra memória, instâncias e sobras da primeira à última run.

## 6. Captura padronizada e comparação

`capture(chave)` (ou F6): limpa o palco, fixa a câmera (`captureCamera`), esconde a interface, mostra contagem
3-2-1 na tela, dispara uma vez e exibe, com o tempo decorrido, a fase declarada pelo efeito (`phases`:
Preparação / Conjuração / Deslocamento / Impacto / Dissipação, conforme o módulo); ao terminar imprime o relatório.
Gravar a tela durante esse intervalo dá um vídeo comparável entre versões: mesma câmera, iluminação, distância,
alvo e timing.

`compare(A, B, "sequential")`: A e depois B, nas mesmas condições, com 1 s entre eles — as métricas de cada um
ficam em runs separadas no relatório. `compare(A, B, "simultaneous")`: A à esquerda e B à direita (±6 studs),
mesma distância e direção, para avaliação visual lado a lado (as métricas dessa run são do par).

Para entregar a uma sessão de IA: o vídeo/frames da captura, o texto `[VFXLAB-REPORT]` do Output e, se usado,
a saída `[MYE-DIAG]`.

## 7. Contrato: registrar um efeito ou uma versão

**Skill oficial com look no kit (Fireball e as próximas):** a versão nova é `src/client/Vfx/Looks/<id>/v<n>.luau`, não
um módulo novo no registro. O adaptador a lista sozinho como `<id>/v<n> [experimental]`; trocar a versão do jogo é
editar `Config/VfxLooks`. Contrato completo em `docs/VFX_LAB_INTEGRATION.md` 11.2–11.4. O que segue vale para efeitos
do registro (os antigos, de boss e de teste).

Um efeito novo é **um módulo** em `src/client/Vfx/Effects/`; nada no registro nem no laboratório muda. Uma versão
nova é outro módulo com id próprio (`Fireball@v2`) e `version = "v2"`; a antiga continua disponível para comparação
até ser removida.

```lua
-- src/client/Vfx/Effects/Fireball@v2.luau
local Helpers = require(script.Parent.Parent.Helpers)
return {
	id = "Fireball@v2",
	name = "Fireball",
	version = "v2",
	ability = "Fireball",              -- id em Config/Abilities (ou Config/BossAbilities)
	element = "Fire",
	phases = { { name = "Cast", at = 0 }, { name = "Travel", at = 0.1 }, { name = "Impact", at = 0.7 }, { name = "Dissipate", at = 0.9 } },
	duration = 1.4,                    -- depois disso nada pode restar
	components = { "Ball", "Trail", "Impact" },
	assets = { "rbxassetid://123456" }, -- texturas/meshes usados (o lab pré-carrega e confere)
	supportsTimeScale = true,
	play = function(ctx)
		-- ctx.parent (sempre), ctx.timeScale (sempre), ctx.only (nil = tudo), ctx.origin, ctx.direction,
		-- ctx.targets, ctx.model, ctx.root, ctx.damage ... (o que o efeito documentar)
		local created = {}
		if Helpers.wants(ctx, "Ball") then
			-- ... instâncias sob ctx.parent; durações divididas por ctx.timeScale
		end
		return Helpers.stopper(created), 1.4 / ctx.timeScale -- stop() idempotente, duração real
	end,
}
```

Regras: tudo nasce sob `ctx.parent`; `stop()` remove tudo e pode ser chamado mais de uma vez; `play` não pode
depender de estado do combate (sem remotes, sem `ArenaService`); `timeScale` só se declarado; `variants` quando
uma definição serve a vários dados (ver `BossAbility`). O servidor dispara o efeito pelo `CombatFx` → `fx.<Kind>`
em `Combat.client`, que monta o `ctx` e chama `Vfx.play("<id>", ctx)` — para uma habilidade nova de `kind` novo,
é ali que entra a ponte (uma linha), além do módulo de comportamento em `server/Skills`.

Validação automática: `tests/specs/Vfx.spec.luau` carrega todos os módulos e recusa contrato inválido; um teste de
ciclo de vida por efeito oficial (nada sobra depois da duração; `stop()` limpa) é obrigatório ao registrar um.

## 8. Uso no ArtPipeline

| Etapa | No laboratório |
|---|---|
| **Build** | registrar o módulo (`<Id>@v1`), rodar `tests/run Vfx`, abrir o lab, `play` com `camera = Side` e `Front`, conferir avisos de asset (`DEFAULT_PARTICLE_TEXTURE`, `ASSET_*`) antes de qualquer avaliação visual |
| **Review** | `capture` com a câmera de gameplay e fundo neutro; `compare(v1, v2, "sequential")` e `"simultaneous"`; entregar vídeo + `[VFXLAB-REPORT]` à sessão de revisão; componentes isolados com `only` |
| **Refine** | `preset(20)` e `preset(50)` em `loop` por 30 s: p95/p99, sobras e crescimento; fundo claro e escuro para legibilidade; `timeScale = 0.25` para ver fases; repetir `capture` e comparar com a versão anterior |

## 9. Testes e limitações

- **TESTADO (harness), integração:** versões dos looks (`VfxLooks.spec`), adaptador da Fireball (charge → voo →
  acerto → queimadura, `Expired`, `stop` em cada fase, A/B com versão experimental, nada sobra na pasta, na mão ou no
  alvo, nenhum remote), impostor (`Impostor.spec`), lab com Fireball, A/B e sonda do impostor (`VfxLab.spec`).

- **TESTADO (harness):** contrato e registro; ciclo de vida de cada efeito oficial (instâncias, conexões e tarefas
  voltam à linha de base; `stop`; `timeScale`; componentes); laboratório sem interface: guarda de execução, palco
  isolado, `play`/`loop`/`stop`/`clear`, presets e teto, cenários, câmeras, alvo móvel, avisos (sobras, textura
  padrão, mesh ausente, asset que falha), degradação, captura e comparação, `stopLab` sem sobras.
- **TESTE MANUAL (Studio):** interface (layout, botões, caixas de texto, lista, filtros), aparência do palco e das
  câmeras, movimento real do personagem, valores reais de memória/FPS, `PreloadAsync` real, HUD escondida na
  gravação, teclas F6/F7/F8, comportamento com dois jogadores (o lab é por cliente).
- O cliente falso não simula física nem renderização: números do relatório só valem no Studio.
- Conexões criadas dentro dos efeitos não são visíveis em execução; o harness as conta (`Vfx.spec`).
- Efeitos que exigem o personagem (`PlayerHit`) usam o personagem real do cliente; `Dash` é movimento, não VFX,
  e não entra no registro.

## 10. Sonda do impostor (PROVISÓRIA — só técnica)

`impostorProbe(preset, folhas, overrides?)` registra no runtime um efeito de laboratório, `LabImpostorProbe`, que voa
um impostor no caminho da Fireball (velocidade, alcance e `spawnOffset` de `Config/Abilities`). Serve para conferir
no Studio o que o harness não vê: troca de célula sem quadro em branco, giro e nitidez, oclusão por paredes e pelo
alvo, ordem contra partículas, custo. **Não é avaliação artística** e não entra no jogo: o efeito some com `stopLab`.

| Preset | Layout e tempo (os do `assets/Fireball/v2/publish/manifest.json`, C2) | Folhas |
|---|---|---|
| `"5"` | 5 linhas (0, 45, 90, 135, 180), atlas 8×8 de 128 px, 12 desenhos de voo por linha em sequência; histerese 8° | 1 (`FlightAtlas5`) |
| `"5x256"` | as mesmas 5 linhas, uma folha 4×4 de 256 px por linha: células 0–2 lançamento, 3–14 voo; histerese 8° | 5, na ordem dos ângulos |
| `"7"` | 7 linhas densas no eixo (0, 15, 32, 55, 90, 135, 165), mesmo layout de 256 px; histerese 6° | 7, na ordem dos ângulos |

Todos: 24 fps base, lançamento 1 quadro por desenho, voo 2 quadros por desenho, voo entrando no desenho 4, âncora no
centro, 8,8 studs por célula.

`overrides` muda qualquer campo da spec (`hysteresis`, `alwaysOnTop`, `size`, `fps`…; campos em
`src/client/Vfx/Impostor.luau`). As folhas são ids (`rbxassetid://…`) ou chaves de `Config/VfxAssets.Textures`
(chave vazia → `IMPOSTOR_TEXTURE_MISSING`).

Folhas de teste: `tools/vfxlab/impostor_probe/out/PROBE_*.png` (ver o README da pasta). Importar no Studio (Asset
Manager → Bulk Import) num place de teste, copiar os ids e:
```lua
_G.MYEVfxLab.impostorProbe("5", { "rbxassetid://<atlas>" })
_G.MYEVfxLab.set({ camera = "Side", targetMode = "None" }); _G.MYEVfxLab.play(); _G.MYEVfxLab.report()
```
O relatório traz, por run, a linha `impostor (measured)`: criados, destruídos, ativos, pico, não desenhados, desenhos,
trocas de linha e ms de atualização por frame; e `billboards peak`. As folhas reais da sessão de arte
(`fire4_flight_a<ângulo>.png`, `fire4_flight_atlas.png`) entram do mesmo jeito, ainda como teste técnico.

## 11. Fireball V2 (iteração C2: aprovada e ativa na `integration`)

`Looks/Fireball/v2.luau` + `Looks/Burn/v2.luau`, a partir do contrato do Desktop
(`docs/art-production/fireball/V2_ASSET_CONTRACT.md`, `assets/Fireball/v2/publish/manifest.json`). **Direção
artística aprovada pelo dono no Studio em 2026-11-16**; as 18 imagens estão publicadas e os ids em `Config/VfxAssets`.
Registro, ids, parâmetros congelados e a validação técnica que falta antes da ativação: `docs/art-production/fireball/V2_STUDIO_RECORD.md`.
Desde `234af73` a V2 é a versão ativa (`Config/VfxLooks`: Fireball e Burn em `v2`). O lab mostra `Fireball/v2
[active, approved]` e `Fireball/v1 [approved]`; a V1 fica para `compare` e para reverter (`active = "v1"`). Dano, cooldown,
`castTime`, hitbox, animação e servidor não mudaram.

**Sem substitutos.** Enquanto uma textura obrigatória estiver vazia em `Config/VfxAssets`, a etapa que depende dela
não é desenhada, o Output mostra `VFX_LOOK_NOT_READY` (uma vez por etapa) e o lab acusa `LOOK_NOT_READY` e
"readiness: NOT READY" no relatório. Luzes não usam textura e aparecem mesmo assim.

| Texturas | Chaves |
|---|---|
| Obrigatórias (13: padrão de 5 linhas e todas as etapas) | `FireballV2FlightA0/A45/A90/A135/A180`, `Hand`, `ImpactA0/A45/A90`, `Trail`, `Fragment`, `BurnLoop`, `BurnLick` |
| Opcionais (5) | `FireballV2FlightA15/A32/A55/A165` (opção `rows = "7"`), `FireballV2FlightAtlas5` (qualidade Low e opção `compact`) |

**Publicar e configurar** (feito para a V2; o procedimento vale para a próxima versão):
1. Publicar as 18 imagens de `assets/Fireball/v2/publish/` pelo criador do jogo (Asset Manager → Bulk Import, ou
   Creator Hub). Só as opcionais podem esperar. `publish/reference/FireballV2TrailReversed.png` só se a fita aparecer
   invertida.
2. Copiar cada id para `tools/vfx/ids/FireballV2.txt` (uma linha `Chave=número` por imagem; linha vazia é ignorada).
3. `python -I -X utf8 tools/vfx/check_assets.py --set-file tools/vfx/ids/FireballV2.txt`
4. `python -I -X utf8 tools/vfx/check_assets.py --look Fireball/v2 Burn/v2` → "ready" nas duas (código de saída 0).
5. `.tools\lune\lune.exe run tools/dev/check`, reiniciar o `rojo serve` da worktree e, no Studio, colar
   `tools/vfx/ReportVfxAssets.lua` (confirma que os ids carregam).

**No lab (visão Client):**

| Para | Comando |
|---|---|
| Comparar V1 × V2 | `compare("Fireball/v1", "Fireball/v2", "sequential")` ou `"simultaneous"` |
| 5 ou 7 linhas | `lookOptions("Fireball/v2", { rows = "7" })` (padrão `"5"`) |
| Atlas compacto | `lookOptions("Fireball/v2", { compact = true })` (é o que a qualidade Low usa sempre) |
| Histerese | `lookOptions("Fireball/v2", { hysteresis = 4 })`; `false` = a do contrato (8° com 5 linhas, 6° com 7) |
| Câmeras | `set({ camera = "Front" \| "Side" \| "Gameplay" \| "Free" })` |
| Impacto em parede | `set({ scenario = "Closed", targetMode = "None" })` (parede ao fundo) ou o alvo (`targetMode = "Static"`, normal = −direção) |
| Impacto no chão | `set({ targetMode = "None", pitch = 20 })` |
| Oclusão | `scenario = "Closed"` com alvo; comparar com `lookOptions("Fireball/v2", { alwaysOnTop = true })` |
| Ordem de desenho sprite × partículas × `Trail`s | isolar camadas: `lookOptions("Fireball/v2", { trails = false })`, `{ fragments = false }`, `{ lights = false }`, `{ licks = false }`; ver de `Side` e `Gameplay` |
| Estresse e limpeza | `preset(20)` + `loop()` 30 s, `stop()`, `report()`; depois `preset(50)` |

**Limitação do impacto no chão:** as três vistas do impacto foram desenhadas para uma superfície mais ou menos
vertical (a face do boss). Num piso (normal para cima) a vista é sempre a frontal (`ImpactA0`), em pé, centrada a
2,13 studs acima do contato. Um impacto de chão correto precisa de outro jogo de vistas da sessão de arte; nada foi
inventado aqui.

**Interpretações técnicas do contrato** (ponto a conferir no Studio, não decisão artística):
- `Acceleration (0, 0, 1)` dos fragmentos vem de um mock-up com z para cima: no Roblox é `(0, 1, 0)`. Direção dos
  fragmentos: qualquer (`SpreadAngle 180`), como no mock-up.
- Os dois anexos de cada `Trail` ficam separados na direção radial da órbita (com `FaceCamera`, a largura é a distância).
- Partícula não tem âncora: as línguas sobem `(0,79 − 0,5) × 3` studs para a base cair onde o mock-up a pôs.
- A queimadura começa 3 quadros depois do impacto (linha do tempo do contrato; o servidor manda os dois juntos) e
  usa o ponto do impacto da V2; sem ele (status de outra origem), o centro do alvo.
- Tremor da luz da queima e o fim dela: fórmula do mock-up (`scene_c.py`), já que o contrato só diz "tremor lento".
- Luzes e fragmentos seguem a regra de qualidade do kit: luzes a partir de Medium; Low também tira os fragmentos
  (`ITERATION_C.md`).

## 12. Water experimental (kit e biblioteca V1, branch `content`)

Kit reutilizável `src/client/Vfx/Water/` e dois demonstradores no registro: `WaterStream/A|B|C` (corrente
ofensiva; B é a principal) e `WaterHeal/H1|H2` (cura; H2 é a principal). Não são skills e não definem dano, cura,
alcance ou cooldown. O lab é o mesmo: não há versionamento nem `Config/VfxLooks` para eles. Contrato e biblioteca:
`docs/art-production/water/V1_ASSET_CONTRACT.md`.

**Sem substitutos.** Enquanto uma das 22 chaves `Water*`/`Heal*` estiver vazia em `Config/VfxAssets`, a camada que
depende dela não é desenhada e o Output mostra `VFX_WATER_NOT_READY` (uma vez por etapa). Sem os ids publicados, nada
é avaliado como arte.

**Publicar e configurar:**
1. Publicar as 22 imagens de `assets/Water/v1/publish/` pelo criador do jogo (Asset Manager → Bulk Import). As cópias
   `publish/reference/*_reversed.png` só se uma fita aparecer invertida (seção 5 do contrato).
2. Copiar os ids para `tools/vfx/ids/WaterV1.txt`.
3. `python -I -X utf8 tools/vfx/check_assets.py --set-file tools/vfx/ids/WaterV1.txt`
4. `.tools\lune\lune.exe run tools/dev/check`, reiniciar o `rojo serve` da worktree `content` e, no Studio, colar
   `tools/vfx/ReportVfxAssets.lua`.

**Testar os dois demonstradores** (Play, Command Bar na visão Client, colar `tools/vfxlab/MYEVfxLab.lua`;
`L = _G.MYEVfxLab`):

| Para | Comando |
|---|---|
| Corrente principal contra o alvo | `L.play("WaterStream/B")` (A e C: `"WaterStream/A"`, `"WaterStream/C"`) |
| Parede (escorridos → poça) | `L.set({ scenario = "Closed", targetMode = "None", distance = 40 })` e `L.play("WaterStream/B")` |
| Chão | `L.set({ targetMode = "None", pitch = 20 })` |
| Cura principal / discreta | `L.play("WaterHeal/H2")` / `L.play("WaterHeal/H1")` (em volta do seu personagem) |
| Ajuste ao vivo (só este cliente, nada salvo) | `W = require(game.Players.LocalPlayer.PlayerScripts.Client.Vfx.Water)`; `W.tune("B", { width = 2.8, impact = { sheets = 8 } })`; `W.reset()` |
| Qualidade | `W.forceTier("Low")` / `"Medium"` / `"High"`; `W.forceTier(nil)` volta ao nível gráfico do jogador |
| Dia e noite | `L.set({ lighting = "Night" })` / `"Day"`; fundos `background = "Dark"` / `"Light"` |
| Câmeras | `L.set({ camera = "Gameplay" \| "Side" \| "Front" \| "Top" })` |
| Estresse e limpeza | `L.preset(10)`, `L.loop("WaterStream/B")` por 30 s, `L.stop()`, `L.report()`; depois `preset(20)` e `WaterHeal/H2` |
| Sair | `L.stopLab()` |

**Validação no Roblox** (anotar OK, ajuste ou falha em cada item):

| # | Item | Como ver | Esperado |
|---|---|---|---|
| W1 | Orientação da textura nas `Trail`s | `camera = "Side"`, `WaterStream/B` | cabeça grossa na frente, cauda afinando atrás; senão, cópias `_reversed` |
| W2 | Troca dos desenhos a 12/s | `timeScale` não vale aqui: gravar a tela e avançar quadro a quadro | o corpo muda de desenho ~12×/s sem piscar nem pular de lugar |
| W3 | Estiramento em distâncias diferentes | `distance` 10, 20, 40 | o corpo mantém a proporção (comprimento = velocidade × `lag`), sem riscos esticados demais |
| W4 | Cabeça do projétil | `Side`, `Front`, `Gameplay` | meio arco por cima, nunca anel ou boca de tubo |
| W5 | Continuidade e costuras entre `Beam`s | parede, `camera = "Front"` | lâminas sem emenda visível com o corpo; meio arco sem corte |
| W6 | Ordem das superfícies translúcidas | `Side` e `Gameplay`; isolar com `tune` (`film = { transparency = 1 }`) | corpo, película, lâminas e partículas sem piscar de ordem |
| W7 | Paredes, chão e personagens | parede, chão, alvo | lâminas ao longo da face e no sentido do fluxo; escorridos até o chão; poça deitada no chão; no alvo, nada atravessa o corpo |
| W8 | Leitura na câmera de jogo | `Gameplay`, `distance` 20–30 | a corrente se lê como água, não como luz ou gelo |
| W9 | Dia e noite | `lighting` Day / Night, fundos Dark e Light | contraste à noite sem neon (sem halo aditivo) |
| W10 | Qualidade Low, Medium, High | `W.forceTier(...)` | Low sem película, espuma e luz; Medium e High completos |
| W11 | Vários efeitos simultâneos | `preset(10)` e `preset(20)` + `loop`, `report()` | FPS e instâncias estáveis; nada acumula |
| W12 | Limpeza | `stop()` no meio do voo, no impacto e na poça; `stopLab()` | nada sobra em `Workspace.VfxLab` nem no personagem |
| W13 | Cura H2 | `Side` e `Gameplay` | correntes chegam pelo chão e envolvem sem atravessar o corpo; pontas em gancho; reflexo suave no fim |
| W14 | Jatos refletidos | parede de lado | jatos inclinados ao longo do fluxo refletido; se girados 90°: `tune("B", { impact = { jetRotation = 90 } })` |

O harness (`tests/specs/WaterVfx.spec.luau`) prova ordem das etapas, presets, qualidade, `tune`, regra da noite,
ausência de substitutos e limpeza total. **Não prova** aparência, orientação, ordem de desenho, física nem desempenho
real: isso é a tabela acima.

## 13. Validação integrada: Lightning + Water (+ Fireball) no mesmo lab (worktree `MakeYourEnemy-Integration`)

Branch `integration` = `main` + `gameplay` (estudo `LightningStudy`) + `content` (kit Water). Um só lab, o de sempre;
`tools/vfxlab/MYEVfxSuite.lua` só o comanda por tempo (estresse e limpeza sem cronômetro na mão). Nada aqui é skill.

**Chaves no lab:** `Fireball/v1`, `Fireball/v2`; `LightningStudy` (padrão B), `/A`, `/B`, `/C`, `/B-on1`, `/B-on3`
(exposição), `/C-amber`, `/C-violet` (cor), `/B-low`, `/C-low`; `WaterStream/A|B|C`; `WaterHeal/H1|H2`.

### 13.1 Publicar e cadastrar (30 imagens)
1. Publicar **exatamente** os 30 arquivos de `assets/Publish/LightningWaterV1/` (nome do arquivo = chave do
   `Config/VfxAssets.Textures`; 8 `LightningStudy*`, 16 `Water*`, 6 `Heal*`).
2. Colar os ids em `tools/vfx/ids/LightningWaterV1.txt`.
3. Na pasta `MakeYourEnemy-Integration`:
   `python -I -X utf8 tools/vfx/check_assets.py --set-file tools/vfx/ids/LightningWaterV1.txt`
   (grava só essas 30 chaves; a Fireball não é listada e não muda; id malformado = nada é gravado).
4. `python -I -X utf8 tools/vfx/check_assets.py`: as 30 chaves `published`, nenhum aviso de id duplicado.
5. `.tools\lune\lune.exe run tools/dev/check`.
6. Studio: só esta sessão no `rojo serve`, **a partir de `MakeYourEnemy-Integration`** (parar o das outras pastas).
   Colar `tools/vfx/ReportVfxAssets.lua` (Edit ou Play): os 30 ids carregam.

### 13.2 Abrir
Play, visão **Client**, Command Bar: colar `tools/vfxlab/MYEVfxLab.lua`, depois `tools/vfxlab/MYEVfxSuite.lua`. Atalhos:
```lua
L = _G.MYEVfxLab; Su = _G.MYEVfxSuite
W = require(game.Players.LocalPlayer.PlayerScripts.Client.Vfx.Water)
LS = require(game.Players.LocalPlayer.PlayerScripts.Client.Vfx.Effects.LightningStudy)
Su.readiness()   -- deve dizer "every texture has an id" para LightningStudy, WaterStream e WaterHeal
```

### 13.3 Fase 1: avaliação artística (manual)
| # | O quê | Comandos | Checklists |
|---|---|---|---|
| A1 | Visão geral | `Su.tour("All", 3)`; por grupo: `Su.tour("Lightning")`, `"Water"`, `"Heal"`, `"Fireball"` | — |
| A2 | Orientação das texturas | `L.set({ camera = "Side", distance = 12 })`; `L.play("LightningStudy/B")`, `L.play("WaterStream/B")`, `L.play("WaterHeal/H2")` | W1, W4; LAB_TEST "Deformação" |
| A3 | Costuras entre `Beam`s | Lightning: `L.set({ only = { Channel = true }, timeScale = 0.25 })`, `L.loop("LightningStudy/C")`, `L.stop()`, `L.set({ only = false, timeScale = 1 })`. Water (sem `timeScale`): `L.set({ scenario = "Closed", targetMode = "None", distance = 40, camera = "Front" })`, `L.play("WaterStream/B")` | W5, W6; LAB_TEST "Juntas" |
| A4 | Ângulos | `angle` −60 / 0 / 60; `pitch = 20` (chão); `camera` Front / Side / Top / Gameplay | W7; LAB_TEST "Distâncias e ângulos" |
| A5 | Distâncias | `distance` 8 / 20 / 40 / 80 | W3 |
| A6 | Iluminação | `lighting` Day / Night × `background` Neutral / Light / Dark | W9; LAB_TEST "Legibilidade" |
| A7 | Qualidade | `LS.configure({ quality = "Low" })` + `W.forceTier("Low")`; depois `"Medium"`, `"High"`; voltar: `LS.configure({ quality = "Auto" })`, `W.forceTier(nil)`. Fireball segue o nível gráfico do aparelho (Esc → Graphics) | W10 |
| A8 | Exposição e cor da Lightning | `L.play("LightningStudy/B-on1")`, `/B-on3`, `/C-amber`, `/C-violet`; mesmo desenho: `LS.configure({ seed = 7 })` (`seed = 0` volta ao sorteio) | LAB_TEST |
| A9 | Ajuste fino da Water | `W.tune("B", { width = 2.8, impact = { sheets = 8 } })`, `W.reset()` | — |
| A10 | Cura | `L.play("WaterHeal/H2")`, `"WaterHeal/H1"`; `camera` Side e Gameplay | W13 |
| A11 | Lado a lado / gravação | `L.compare("Fireball/v2", "LightningStudy/C", "simultaneous")`; `L.capture("WaterStream/B")` | — |

Voltar ao palco padrão: `L.set({ scenario = "Open", targetMode = "Static", distance = 20, angle = 0, pitch = 0, camera = "Gameplay" })`.
Se `LS.configure` / `W.tune` não mudarem nada (Command Bar sem o mesmo módulo do lab), usar as variantes
(`LightningStudy/B-low`, `/C-low` etc.) e anotar.

### 13.4 Fase 2: desempenho e limpeza (automática)
Cada comando roda sozinho, imprime uma linha `[VFXSUITE]` por etapa (frames avg/p95/p99/max, FPS mínimo, pico de
instâncias com `Beam`s/`Trail`s/emissores, sobras, tempo de limpeza, memória, avisos novos) e no fim o relatório
completo do lab. Não mexer na câmera durante a medição. `Su.stop()` interrompe.

| Comando | Duração aprox. | O que mede |
|---|---|---|
| `Su.run("stress")` | ~2,5 min | Fireball v2 ×10 (referência); Lightning C ×5 e ×20 em High (~2640 `Beam`s) e ×20 Low; Water B ×10/×20, C ×10, B ×20 Low; Heal H2 ×10/×20 |
| `Su.run("mixed")` | ~1 min | Fireball v2 + Lightning C + Water B + Heal H2 juntos, ×3 e ×8 cada (High, Medium, Low) |
| `Su.run("cleanup")` | ~1,2 min | 10 interrupções (`stop()`) em fases diferentes de cada efeito e de todos juntos: `leftover 0`, `attached left 0` |
| `Su.run("heavy")` | ~40 s | **por último**: Lightning C ×50 High (~6600 `Beam`s), Water B ×50, mistura ×15 |
| `Su.run("all")` | ~5 min | os quatro em sequência |

**Lightning C:** até ~132 `Beam`s por descarga em High. Comparar as linhas "C x20 High" × "C x20 Low" (pico de beams,
p95, FPS mínimo) e a linha `LIGHTNING_STUDY_COST` do Output (`Beam`s criadas por lote). Linha com `NEVER EMPTY`,
`DID NOT SETTLE`, `leftover` > 0 ou aviso `EFFECT_LEFTOVER`/`EFFECT_NOT_FINISHED`/`PERF_DEGRADATION` = anotar como falha.
Por fim, à mão: `F8` no meio de um `loop` e `L.stopLab()` (a pasta `Workspace.VfxLab` some, o personagem fica limpo).
Copiar do Output as linhas `[VFXSUITE]` e o bloco do relatório do lab para o registro.

### 13.5 Texturas ausentes (as duas não usam substituto, mas diferem)
| | Lightning (`LightningStudy`) | Water (`WaterStream`/`WaterHeal`) |
|---|---|---|
| O que desenha | `Beam`s como silhuetas chapadas (geometria, juntas, tempo, custo); carga, impacto, brilho e faíscas não | nada da camada sem id (só os suportes invisíveis) |
| Log | `VFX_LOOK_NOT_READY`, uma vez por sessão | `VFX_WATER_NOT_READY`, uma vez por etapa |
| Relatório do lab | só a nota "plain beam/trail" (o aviso `LOOK_NOT_READY` do lab é só de looks versionados) | nada (pelo mesmo motivo) |
| Onde confirmar | `Su.readiness()`, `check_assets.py`, Output | idem |

As duas declaram os ids publicados em `assets` (o lab os pré-carrega antes da medição). O texto do `check_assets.py`
para as chaves `LightningStudy*` vazias diz "layer is skipped", mas as `Beam`s aparecem chapadas (nota acima).
Nenhum dos dois foi mudado no comportamento artístico.

### 13.6 Primeira rodada no Studio (2026-11-17) e reteste
Registro completo: `docs/art-production/water/V1_STUDIO_RECORD.md`.
- Os 5 ids com `ASSET_LOAD_FAILED` estão certos: são do tipo Image, pertencem ao dono e têm moderação Completed.
  A falha parece temporária, logo depois do envio. Nenhum id foi trocado.
- A frente oca da corrente agora tem a camada `front` (`WaterDropRound` voltada para a câmera, presa à cabeça). Para
  comparar: `W.tune("B", { head = { size = 0 } })` desliga; `W.reset("B")` volta.
- Relatório: uma linha por asset que falhou, com a chave; `load failed (this run)` em cada rodada; `LOAD FAILED
  <chaves>` em cada linha do roteiro; `Su.readiness()` carrega cada id e lista o que falhar.

### 13.7 Rodada única: Water corrigida + otimização da Lightning (gameplay `5df2bad`)
Ordem: carregamento → arte (Water e raio) → desempenho. O diagnóstico e as contagens da otimização estão em
`docs/art-production/lightning/PERFORMANCE.md`.
- `Su.run("lightning")`, cerca de 1 min, compara opções da Lightning com a mesma carga do "C x20 High" do `stress`:

| Etapa | Opções |
|---|---|
| C x20 High | todas as otimizações |
| C x20 High | `lod=false` |
| C x20 High | `lod=false`, `sharedReserve=false` |
| C x50 High | todas as otimizações |

- Cada etapa começa com as duas opções ligadas, e o roteiro as religa no fim. `LS.reset()` faz o mesmo à mão.
- Os cenários anteriores (`stress`, `mixed`, `heavy`, `cleanup`) continuam iguais para comparação. `Su.run("all")`
  inclui `lightning`.
- Toda linha `[VFXSUITE]` com Lightning ganha `|| LIGHTNING_STUDY_COST`, somando os lotes daquela etapa:
  - **Lua (medido pelo estudo)**: o tempo do driver de Heartbeat da Lightning, por heartbeat, p95 e máx. Não inclui
    outros scripts;
  - **frame (medido pelo lab)**: o tempo total entre heartbeats, p95;
  - **rest** = frame p95 − Lua p95: tudo o que o Lua não mede (renderização, física, outros scripts, motor). É só
    indicação, **não é tempo de GPU nem de renderização**, porque os dois percentis vêm de amostras diferentes;
  - contagens: Beams alocadas e ativas, por descarga, attachments, instâncias, simultâneas, criadas e reaproveitadas
    (pico da reserva), adiadas e o detalhe (3/2/1/0).

### 13.8 Frente da Water: três modos para comparar (2026-11-17, segunda rodada)
- `Su.tour("WaterHeads", 3)` toca A, B e C com a frente `off`, `reduced` e `mid`, nessa ordem.
- Chaves soltas: `WaterStream/B-head-off`, `WaterStream/B-head-reduced` e `WaterStream/B-head-mid`. O mesmo vale
  para A e C. `WaterStream/B` = `mid`, aprovado pelo dono e padrão desde o encerramento da etapa.
- O lab chama `Vfx.preload()` ao abrir (pré-carga com tentativas, `Vfx/Preload`).
- Ajuste ao vivo:
  - `W.tune("B", { head = { mode = "intermediate" } })` muda o modo;
  - `W.tune("B", { head = { nose = { width1 = 0.4 } } })` muda um número do nariz;
  - `W.reset("B")` volta ao padrão.
- Registro: `docs/art-production/water/V1_STUDIO_RECORD.md` seção 7.

## 14. Earth experimental (kit e estudo V1, branch `gameplay`)

Kit reutilizável `src/client/Vfx/Earth/` e o demonstrador `EarthStudy/A|B|C` (projétil, elevação com impacto, erupção).
Não são skills. Rochas = 7 malhas importadas em `ReplicatedStorage.Assets.Vfx.Earth` (sem id) com o atlas `EarthRock`;
camadas `EarthDust`, `EarthChips`, `EarthCrack`. Enquanto faltar algo, `VFX_EARTH_NOT_READY` e silhuetas lisas: não
avaliar como arte. Importar, publicar, comandos e o que conferir: `docs/art-production/earth/STUDY_V1.md` seção 4.

## 15. Ice experimental (kit e biblioteca V1, branch `content`)

Kit `src/client/Vfx/Ice/` e o demonstrador `IceStudy/A|B|C` (A lança, B cristais erguidos até o alvo, C área
congelando). Não são skills. Direção e técnicas: `docs/art-production/ice/STUDY_V1.md`.

Os cristais são geometria e aparecem mesmo sem ids. Névoa, estilhaços, geada, trincas, estrelas e rastro dependem
das 7 chaves `Ice*`: vazias, não são desenhados e aparece `VFX_ICE_NOT_READY` (sem substitutos).
Publicar: `assets/Ice/v1/publish/` → `tools/vfx/ids/IceV1.txt` →
`python -I -X utf8 tools/vfx/check_assets.py --set-file tools/vfx/ids/IceV1.txt` → `check` → reiniciar o `rojo serve`.

| Para | Comando (`L = _G.MYEVfxLab`) |
|---|---|
| Jogar | `L.play("IceStudy/A")`, `"IceStudy/B"`, `"IceStudy/C"` |
| Ajuste ao vivo | `I = require(game.Players.LocalPlayer.PlayerScripts.Client.Vfx.Ice)`; `I.tune("B", { cluster = { count = 9 } })`; `I.reset()` |
| Material | `I.tune("B", { material = "Glass" })` (padrão `SmoothPlastic`) |
| Qualidade | `I.forceTier("Low" \| "Medium" \| "High")`; `I.forceTier(nil)` |
| Placas vivas / reserva | `I.stats()` |

| # | Conferir | Esperado |
|---|---|---|
| I1 | Facetas (`Side`, `Gameplay`, dia e noite) | faces claras e escuras legíveis, faceta branca estreita, sem aparência de plástico nem neon |
| I2 | Emendas | sem fresta entre as duas cunhas de cada triângulo |
| I3 | Crescimento | em degraus (5 desenhos), parado depois; nada ondula |
| I4 | Trincas | aparecem nas faces claras (não fora delas) em 2 desenhos antes da quebra |
| I5 | Quebra | placas voam girando e somem; estilhaços e névoa; clarão curto só em High |
| I6 | A no alvo e sem alvo (`targetMode = "None"`, parede) | crava, coroa de espinhos; sem alvo, quebra no fim do alcance |
| I7 | Low / Medium / High | Low: menos cristais, sem trincas nem placas voando |
| I8 | Custo e limpeza | `L.preset(10)` + `loop("IceStudy/C")`, `L.report()`; `stop()` em qualquer fase; nada sobra, `I.stats()` em zero |

## 16. Lava experimental (kit e estudo V1, branch `gameplay`)

Kit `src/client/Vfx/Lava/` (vertente visual de Earth: usa o kit Earth inteiro, inclusive o pool e o driver) e o
demonstrador `LavaStudy/A|B|C` (projétil de magma, fluxo, erupção). Não são skills. Rochas = as 7 malhas do Earth com o
atlas `LavaRock`; camadas `LavaPool`, `LavaSplash`, `LavaCrack`, mais `EarthDust` (cinza, vapor) e `EarthChips`
(brasas, lascas). Enquanto faltar algo, `VFX_LAVA_NOT_READY`: não avaliar como arte. Publicar, comandos
(`V = require(...Client.Vfx.Lava)`) e o que conferir (L1–L7): `docs/art-production/lava/STUDY_V1.md` seção 4.

## 17. Wind experimental (kit e biblioteca V1, branch `content`)

O kit está em `src/client/Vfx/Wind/` e o demonstrador é
`WindStudy/A|B|C`: A lâmina, B corrente, C vórtice. Não são skills. Direção e técnicas: `docs/art-production/wind/STUDY_V1.md`.

As fitas (lâmina, arcos, correntes, vórtice) dependem das chaves `WindStrands` e `WindBand`. Com elas vazias, as
fitas não são desenhadas, aparece `VFX_WIND_NOT_READY` e só as partículas reaproveitadas aparecem (sem substitutos).
Publicar: `assets/Wind/v1/publish/` → `tools/vfx/ids/WindV1.txt` →
`python -I -X utf8 tools/vfx/check_assets.py --set-file tools/vfx/ids/WindV1.txt` → `check` → reiniciar o `rojo serve`.

| Para | Comando (`L = _G.MYEVfxLab`) |
|---|---|
| Jogar | `L.play("WindStudy/A")`, `"WindStudy/B"`, `"WindStudy/C"` |
| Ajuste ao vivo | `W = require(game.Players.LocalPlayer.PlayerScripts.Client.Vfx.Wind)`; `W.tune("A", { tilt = 30 })`; `W.reset()` |
| Qualidade | `W.forceTier("Low" \| "Medium" \| "High")`; `W.forceTier(nil)` |
| Beams vivos / reserva | `W.stats()` |

| # | Conferir | Esperado |
|---|---|---|
| W1 | Ângulos (`Side`, `Gameplay`, de frente para o lançador, de cima) | nenhuma camada some inteira; a lâmina continua curva vista de trás |
| W2 | Silhueta de A | crescente inclinado, pontas afiadas, borda clara, corpo pálido; ecos menores atrás |
| W3 | Pressão | arcos parciais abrindo em degraus, linhas de concentração, poeira rala; nada fica |
| W4 | B | faixa translúcida (nunca um tubo), fios girando em sentidos diferentes, riscos arrastados |
| W5 | C | fitas em alturas diferentes, sem anel fechado nem cone; poeira girando; dissipa esticando |
| W6 | Cores e fundo | branco, cinza e verde muito claro, sem neon; legível em piso claro e escuro |
| W7 | Low / Medium / High | Low: menos fitas e segmentos, sem ecos nem riscos das pontas |
| W8 | Custo e limpeza | `L.preset(10)` + `loop("WindStudy/C")`, `L.report()`; `stop()` em qualquer fase; `W.stats()` em zero |

## 18. Light experimental (kit e estudo V1, branch `gameplay`)

O kit está em `src/client/Vfx/Light/` e o demonstrador é `LightStudy/A|B|C`: A é o projétil, B o feixe e C a
expansão. Não são skills. Direção e técnicas: `docs/art-production/light/STUDY_V1.md`.

Raios, feixe, estrelas e anéis dependem de `LightStar`, `LightRay`, `LightBeam` e `LightRing`. Com elas vazias,
nada disso é desenhado, aparece `VFX_LIGHT_NOT_READY` e só as centelhas (`IceGlint`) aparecem.

Publicar: `assets/Light/publish/` → `tools/vfx/ids/LightStudy.txt` →
`python -I -X utf8 tools/vfx/check_assets.py --set-file tools/vfx/ids/LightStudy.txt` → `check` → reiniciar o `rojo serve`.

| Para | Comando (`L = _G.MYEVfxLab`) |
|---|---|
| Jogar | `L.play("LightStudy/A")`, `"LightStudy/B"`, `"LightStudy/C"` |
| Ajuste ao vivo | `G = require(game.Players.LocalPlayer.PlayerScripts.Client.Vfx.Light)`; `G.tune("B", { beam = { hold = 2 } })`; `G.reset()` |
| Qualidade | `G.forceTier("Low" \| "Medium" \| "High")`; `G.forceTier(nil)` |
| Beams, luzes, reserva | `G.stats()` |

| # | Conferir | Esperado |
|---|---|---|
| L1 | Concentração (A, B, C) | raios finos curvos fechando no ponto, um arco que fecha girando, a estrela no fim; nada de esfera de glow |
| L2 | A | ponto rápido com rastro afilado e 2 rastros finos enrolados; impacto: estrela de pé, anel no plano da superfície, raios curtos |
| L3 | B | o feixe mostra o interior (núcleo com nós viajando, filamentos, destaques diagonais) e não parece um laser liso; hélices e pulsos correndo |
| L4 | Impacto de B | luz jogada para um lado (o reflexo), não uma explosão; o feixe fecha afinando e termina em centelhas esparsas |
| L5 | C | clarão curto (nunca tela branca), raios longos e curtos, 2 ondas no chão que se quebram em arcos, centelhas subindo |
| L6 | Dia e noite | `LightEmission` 0,2: o âmbar segura o contorno no piso claro; nenhum bloom; não lembra o Lightning |
| L7 | Low / Medium / High | Low: menos raios e segmentos, sem ecos, hélices, segunda onda nem `PointLight` |
| L8 | Custo e limpeza | `L.preset(10)` + `loop("LightStudy/C")`, `L.report()`; no máximo 4 `PointLight` vivas; `stop()` em qualquer fase; `G.stats()` em zero |

## 19. Darkness experimental (kit e biblioteca V1, branch `content`)

O kit está em `src/client/Vfx/Darkness/` e o demonstrador é `DarknessStudy/A|B|C`: A projétil de sombra, B corrente de
sombra, C vórtice de sombra. Não são skills; a absorção é só visual. Direção e técnicas: `docs/art-production/darkness/STUDY_V1.md`.

Massas e manchas dependem de `DarknessMass`; tendões, correntes e espirais de `DarknessTendril`; fragmentos de
`DarknessFleck`. Com uma chave vazia, aquela camada não é desenhada e aparece `VFX_DARKNESS_NOT_READY` (sem
substitutos). As linhas de sucção reaproveitam `LightningStudySpark`. Publicar: `assets/Darkness/v1/publish/` →
`tools/vfx/ids/DarknessV1.txt` → `python -I -X utf8 tools/vfx/check_assets.py --set-file tools/vfx/ids/DarknessV1.txt`
→ `check` → reiniciar o `rojo serve`.

| Para | Comando (`L = _G.MYEVfxLab`) |
|---|---|
| Jogar | `L.play("DarknessStudy/A")`, `"DarknessStudy/B"`, `"DarknessStudy/C"` |
| Ajuste ao vivo | `D = require(game.Players.LocalPlayer.PlayerScripts.Client.Vfx.Darkness)`; `D.tune("C", { core = { radius = 1.5 } })`; `D.tune("A", { colors = { rim = Color3.fromRGB(150, 110, 210) } })`; `D.reset()` |
| Qualidade | `D.forceTier("Low" \| "Medium" \| "High")`; `D.forceTier(nil)` |
| Rótulos e Beams vivos / reservas | `D.stats()` |

| # | Conferir | Esperado |
|---|---|---|
| D1 | Ângulos (`Side`, `Gameplay`, de frente para o lançador, de cima) | as massas leem iguais de qualquer lado; manchas legíveis de cima e de lado; tendões não somem inteiros |
| D2 | Silhueta | uma massa só, assimétrica, de borda rasgada; orla fina só por fora, faixa violeta por dentro, núcleo quase preto; nunca uma esfera |
| D3 | A | junta na mão em degraus com fragmentos sugados, pausa, voa com a traseira arrastada e tendões; abre, mancha, retrai em degraus |
| D4 | B | tendões em caminhos curvos diferentes pelo chão, galhos que brotam e recolhem, espiral em volta do alvo; ao soltar, escorrem para o alvo |
| D5 | C | poça girando, espirais e massas pequenas engolidas (o núcleo pulsa), compressão com orla mais clara, explosão curta, desfaz em lóbulos para dentro |
| D6 | Cores e fundo | preto, cinza muito escuro, violeta profundo; sem Neon nem luz; legível em piso claro de dia e em mapa escuro; não parece fogo roxo, fumaça nem raio recolorido |
| D7 | Ordenação | tendões atrás das massas, manchas sem disputar com o piso, nenhum corte reto nas manchas |
| D8 | Low / Medium / High | Low: menos lóbulos, tendões, satélites e partículas, sem galhos nem linhas |
| D9 | Custo e limpeza | `L.preset(10)` + `loop("DarknessStudy/C")`, `L.report()`; `stop()` em qualquer fase; `D.stats()` em zero |

## 20. Blue Fire experimental (kit e estudo V1, branch `gameplay`)

O kit está em `src/client/Vfx/BlueFire/` e o demonstrador é `BlueFireStudy/A|B|C`: A é o tiro concentrado, B a
corrente e C a erupção. É uma variação visual do Fire (elemento `Fire` no lab), não uma skill. Direção e
técnicas: `docs/art-production/bluefire/STUDY_V1.md`.

Corpo, línguas, erupção e rastros dependem de `BlueFireFlight`, `BlueFireTongue`, `BlueFireBurst` e
`BlueFireTrail`. Com elas vazias, nada disso é desenhado, aparece `VFX_BLUEFIRE_NOT_READY` e só os fragmentos e
a fuligem reaproveitados aparecem.

Publicar: `assets/BlueFire/publish/` → `tools/vfx/ids/BlueFireStudy.txt` →
`python -I -X utf8 tools/vfx/check_assets.py --set-file tools/vfx/ids/BlueFireStudy.txt` → `check` → reiniciar o `rojo serve`.

| Para | Comando (`L = _G.MYEVfxLab`) |
|---|---|
| Jogar | `L.play("BlueFireStudy/A")`, `"BlueFireStudy/B"`, `"BlueFireStudy/C"` |
| Ajuste ao vivo | `F = require(game.Players.LocalPlayer.PlayerScripts.Client.Vfx.BlueFire)`; `F.tune("B", { outer = { rate = 24 } })`; `F.reset()` |
| Qualidade | `F.forceTier("Low" \| "Medium" \| "High")`; `F.forceTier(nil)` |
| Plays, jobs, luzes | `F.stats()` |

| # | Conferir | Esperado |
|---|---|---|
| F1 | Identidade | não lembra gelo, água, eletricidade nem a Fireball V2 recolorida; núcleo branco-azulado, nunca uma massa toda branca |
| F2 | Concentração (A, C) | a massa pulsa (comprime e solta), as línguas lambem por fora; nada de esfera de glow |
| F3 | A em voo | pequeno e rápido, a vista certa em qualquer ângulo (impostor), duas fitas em hélice que não viram laser nem pontilhado |
| F4 | Impacto de A | jogado para um lado (entre a normal e o reflexo), com línguas e fragmentos na mesma direção, curto |
| F5 | B | massas sobrepostas que crescem e deformam, estreita na mão, rebentando na ponta; densidade e custo do `Rate` |
| F6 | C | três massas numa silhueta só, línguas subindo, fragmentos caindo, combustão residual afinando |
| F7 | Dia e noite | a borda azul profunda segura no piso claro; à noite o ciano lê sem neon; a dissipação vira silhueta escura de contorno ciano |
| F8 | Low / custo / limpeza | Low: um rastro, sem camada interna nem massas laterais, sem `PointLight`; `L.preset(10)` + `loop("BlueFireStudy/B")`, `L.report()`; `stop()` em qualquer fase; `F.stats()` em zero |
