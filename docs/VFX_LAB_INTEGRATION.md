# VFX Lab × ArtPipeline — contratos de integração e conflitos entre branches

Preparação para juntar o trabalho da branch `content` (runtime `client/Vfx` + MYE VFX Lab) com o da branch
`gameplay` (primeira habilidade oficial, ArtPipeline, pipeline de animação e VFX). Escrito só com o que está na
`content`: o conteúdo da `gameplay` não é visível daqui. Quem faz o merge é o dono (`docs/WORKFLOW.md` §5).

## 1. O que a `content` entregou e o que ela espera

| Peça (branch `content`) | Contrato que a `gameplay` deve seguir |
|---|---|
| `src/client/Vfx/init.luau` — registro e **único runtime** de efeitos | Nenhum outro lugar cria geometria de efeito. Um efeito = um módulo em `Vfx/Effects/<Nome>.luau` que devolve a definição (campos em `docs/VFX_LAB.md` §7). Versão nova = módulo novo com `id` próprio (`Fireball@v2`) e `version` |
| `src/client/Vfx/Helpers.luau` | Utilitários opcionais (`wants`, `popup`, `findGround`, `stopper`, `getTargetParts`). Podem ganhar funções; não remover as existentes |
| `src/client/Vfx/Effects/*` | Os 5 efeitos atuais (placeholders). Não editar durante uma comparação; uma versão melhor é outro módulo |
| `src/client/Combat.client.luau` — ponte `CombatFx` → `Vfx.play` | Mensagem `CombatFx` nova = uma função `fx.<Kind>` que monta o `ctx` e chama `Vfx.play("<id>", ctx)`. Nada de desenhar ali |
| `CombatService.sendFx / sendFxAll` (servidor, inalterado) | Continua sendo o único emissor de VFX; a ordem dos argumentos de cada kind é a documentada em cada módulo de efeito |
| `tools/vfxlab/MYEVfxLab.lua` | Lê `Vfx.entries()`; não precisa mudar para efeitos novos. Monta o `ctx` com `origin, direction, anchor, model, root, targets, damage, windup, ignore, parent, timeScale, only` e copia `speed, range, radius, damage` de `Config/Abilities[ability]` quando `ability` está definido |
| `tests/specs/Vfx.spec.luau` | Carrega todos os módulos de `Effects`; recusa contrato inválido. Cada efeito oficial precisa de um teste de ciclo de vida (nada sobra após `duration`; `stop()` limpa) |

### 1.1 Campos do `ctx` que o laboratório preenche (o efeito escolhe o que lê)

| Campo | Valor no jogo (ponte) | Valor no laboratório |
|---|---|---|
| `parent` | `Workspace.Runtime.Effects` | `Workspace.VfxLab.Effects` (contagem exata de instâncias) |
| `timeScale` | 1 | configuração (0,1–10); só efeitos com `supportsTimeScale` o usam |
| `only` | nil | componentes marcados, ou nil |
| `origin`, `direction` | posição/direção enviadas pelo servidor | lançador do palco (+ grade de `spread` quando `count > 1`) e ângulo |
| `anchor` | ponto da habilidade de boss | posição do alvo (ou `origin + direction × distance`) |
| `model` | modelo do boss | dummy "Target" (Humanoid, `PrimaryPart`, `ElementGlow`) ou nil (`targetMode = None`) |
| `root` | `HumanoidRootPart` do jogador local | o mesmo (personagem real, teleportado ao palco) |
| `targets` | nil → raízes de `Runtime.Bosses` | `{ raiz do dummy }` ou `{}` |
| `speed, range, radius, damage` | argumentos do servidor | `Config/Abilities[ability]` quando houver; `damage` 10 |
| `windup` | argumento do servidor | `GameConfig.BossAI.AttackWindup` |
| `ignore` | `{ personagem }` | `{ personagem }` |

Um efeito novo que precise de outro dado (por exemplo `targetPosition`, `chargeTime`, `hitPoints`) deve:
(1) documentá-lo no cabeçalho do módulo, (2) ter fallback sensato quando ausente, (3) se for essencial para
avaliação, pedir à `content` a entrada correspondente em `buildContext` do laboratório (uma linha) — ou
colocá-lo em `variants`, que o laboratório já expõe.

### 1.2 O que o laboratório precisa do ArtPipeline para funcionar bem

- `phases` com os tempos reais (Preparação/Conjuração/Deslocamento/Impacto/Dissipação): aparecem na captura.
- `duration` honesta: é o relógio das sobras (`EFFECT_LEFTOVER`) e da limpeza.
- `assets` com todos os ids de textura/mesh: são pré-carregados e conferidos (`ASSET_LOAD_FAILED`). Texturas
  padrão de `ParticleEmitter` são denunciadas (`DEFAULT_PARTICLE_TEXTURE`) — o pipeline deve sempre definir
  `Texture`.
- `components` para avaliar partes isoladas (`only`).
- `supportsTimeScale = true` quando todas as durações forem divididas por `ctx.timeScale`.
- Nome do arquivo diferente de qualquer módulo do servidor (o scanner indexa por nome; `Projectile` colidiu com
  `server/Skills/Projectile` e virou `EnergyBlastProjectile`).

## 2. Mapa de conflitos prováveis no merge

| Arquivo | Mudança da `content` | Risco com a `gameplay` | Como juntar |
|---|---|---|---|
| `src/client/Combat.client.luau` | handlers `fx.*` reduzidos a `Vfx.play`; `require(script.Parent.Vfx)`; removidos `TweenService`, `RunService`, `Debris` só onde não eram mais usados (Dash ainda usa `Debris`) | **alto** se a `gameplay` adicionou/alterou handlers `fx.*` ou animações aqui | manter a ponte da `content`; cada handler novo da `gameplay` vira módulo em `Vfx/Effects` + uma linha `fx.<Kind>`; animações de personagem podem ficar em `Combat.client` ou num módulo próprio, mas não desenham efeitos |
| `src/client/Vfx/**` | novo | baixo (não existia); **médio** se a `gameplay` criou outro runtime (`VfxService`, `Effects.luau`...) | um só runtime: migrar as definições da `gameplay` para o contrato (`id`, `play(ctx) → stop, duration`); apagar o duplicado |
| `src/shared/Config/Abilities.luau` | sem mudança | baixo (a `gameplay` adiciona a skill oficial) | aceitar a versão da `gameplay`; o efeito da skill referencia o `id` dela em `ability` |
| `src/server/**` | sem mudança | nenhum pela `content` | — |
| `tests/harness/Fake.luau`, `Env.luau` | fakes de cliente (TweenService, Debris, Stats, ContentProvider, Lighting, Camera, GUI events, `makeLocalPlayer`, `client`, `tick`, `os.date`) | **médio** se a `gameplay` também estendeu o fake (animação, `Animator`, `Sound`...) | juntar as duas listas (`SUPER`, `EVENTS`, `DEFAULTS`, `methods`); são tabelas aditivas |
| `tests/specs/Vfx.spec.luau`, `VfxLab.spec.luau` | novos | baixo | — |
| `tools/dev/scan.luau` | sem mudança | baixo | se a `gameplay` mudou o scanner, conferir que o `check` continua passando com `client/Vfx` |
| `docs/WORK_IN_PROGRESS.md` | linha da `content` | **certo** (as duas branches editam) | manter as linhas das duas |
| `docs/ARCHITECTURE.md`, `TOOLKIT.md`, `DEV_STATUS.md`, `PROJECT_HANDOFF.md`, `CLAUDE.md` | trechos de VFX/lab | médio (edições textuais paralelas) | juntar parágrafo a parágrafo; a seção de VFX da `content` é a referência do runtime |
| `default.project.json` | sem mudança (nenhum remote novo) | baixo | se a `gameplay` criou remote, reiniciar `rojo serve` depois do merge |

Ordem recomendada no merge (pasta original, `main`): `gameplay` primeiro (a skill oficial e o pipeline), `check`,
depois `content`; nos conflitos de `Combat.client`, começar pela versão da `content` e reaplicar por cima o que a
`gameplay` adicionou. Rodar `tests/run Vfx` e `VfxLab` após o merge: se a `gameplay` trouxe efeitos, cada um
precisa do teste de ciclo de vida antes de entrar na `main`.

## 3. Checklist para o primeiro efeito oficial passar pelo laboratório

1. Módulo em `Vfx/Effects/<Nome>.luau` com `ability` = id da skill, `element`, `phases`, `duration`, `components`,
   `assets`, `supportsTimeScale`.
2. Ponte: se o `kind` do servidor é novo (`CombatService.sendFx*("<Kind>", ...)`), `fx.<Kind>` em `Combat.client`.
3. `tests/run Vfx` + teste de ciclo de vida do efeito; `check`.
4. No Studio (`docs/VFX_LAB.md` §2): `play` → avisos zerados (sem `ASSET_*`, sem `DEFAULT_PARTICLE_TEXTURE`, sem
   sobras) **antes** da avaliação artística; `preset(20)` em `loop` 30 s → sem `PERF_DEGRADATION` nem crescimento;
   `capture` com câmera Gameplay e fundo neutro → vídeo + `[VFXLAB-REPORT]` para a revisão.
5. Versão seguinte: novo módulo `Nome@v2`; `compare("Nome@v1", "Nome@v2", "sequential")` e `"simultaneous"`.
   A v1 só sai do repositório depois da aprovação da v2.

## 4. Fora do contrato (decisões ainda abertas)

- Animações de personagem (tracks, `Animator`) não fazem parte do runtime de VFX; se o ArtPipeline as acoplar aos
  efeitos, definir onde vivem (módulo próprio no cliente) e como o laboratório as dispara (hoje não dispara).
- Sons: o laboratório conta `Sound` só como instância; não mede áudio.
- Efeitos que precisam do boss real (acessórios, rig): o dummy do laboratório tem `Humanoid`, `PrimaryPart` e
  `ElementGlow`; o que exigir mais deve declarar fallback.
- `Dash` continua movimento (`Combat.client`), não efeito.
