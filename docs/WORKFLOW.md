# Git e desenvolvimento paralelo

Regras curtas em `CLAUDE.md` ("Desenvolvimento paralelo"). Aqui: pastas, comandos e procedimentos.

## 1. Pastas

Raiz do projeto: `D:\MYE` (migrado da área de trabalho em 2026-11-19). As ferramentas não dependem da raiz: as
worktrees são pastas irmãs, a ArtLibrary é achada como pasta irmã `MakeYourEnemy-ArtLibrary` (ou por `MYE_ART_LIBRARY`),
o Rojo por `ROJO` ou `D:\rojo\rojo.exe` e o Lune fica em `.tools/` de cada worktree. Fora do Git, em `D:\MYE`:
`MakeYourEnemy-ArtLibrary`, `MakeYourEnemy-ArtReview` (pranchas de estudo), `biblioteca artistica` (zips da ArtLibrary e
do ArtPipeline, PDF Yoshida), `Backups\` e `Notas\` (prompt inicial e respostas antigas). Portas do `rojo serve`:
Desktop (`gameplay`) 34872, CLI (`content`) 34873.

| Pasta | Branch | Quem usa |
|---|---|---|
| `D:\MYE\MakeYourEnemy` | `main` | Só o dono: integração (merge), push, versão estável. Nenhuma sessão do Claude trabalha aqui |
| `D:\MYE\MakeYourEnemy-Gameplay` | `gameplay` | Sessão de gameplay (sistemas, servidor, combate, missões, interface) |
| `D:\MYE\MakeYourEnemy-Content` | `content` | Sessão de conteúdo (skills, missões, bosses, itens, assets, cenário) |
| `D:\MYE\MakeYourEnemy-Integration` | `integration` | Integração do VFX Lab, do versionamento de looks e da Fireball V2 antes da `main` (seção 8) |
| `D:\MYE\Backups\MakeYourEnemy-backup-2026-11-15` | — | Cópia de segurança anterior ao Git. Não editar |

As três pastas são worktrees do mesmo repositório (`.git` fica na pasta original). Remoto: `git@github.com:GustavoPBDS/makeyourenemy_roblox.git`.

## 2. O que não vem pelo Git (cada worktree precisa ter)

| Item | Onde | Como |
|---|---|---|
| Lune | `.tools/lune/lune.exe` (ignorado) | Copiado para cada worktree na criação. Worktree nova: copiar de novo a pasta `.tools/lune` da original |
| Rojo | `D:\rojo\rojo.exe` (caminho absoluto, fora do projeto) | Compartilhado: o `check` o acha sozinho (ou pela variável `ROJO`) |
| Blender | instalado no sistema | Os scripts de `assets/*/*.py` usam caminhos relativos ao próprio arquivo: funcionam em qualquer worktree |
| Git LFS | arquivos binários de `assets/` (`.gitattributes`) | Ativado só neste repositório (`git lfs install --local`); as worktrees compartilham o armazenamento |
| Backups do Blender (`*.blend1`), caches Python | ignorados | Ficam só na pasta onde foram gerados |
| Mapa, Terrain, modelos do Studio, ServerStorage | no place do Roblox, não no repositório | Mudanças no Studio não passam pelo Git (ver seção 6) |

## 3. Abrir cada sessão

Uma conta do Claude por worktree. Em cada uma, abrir o Claude Code com a pasta da worktree como diretório de trabalho:

```bash
cd /d/MYE/MakeYourEnemy-Gameplay && claude
```

```bash
cd /d/MYE/MakeYourEnemy-Content && claude
```

No app desktop: escolher a pasta da worktree ao criar a sessão. Antes de começar, a sessão confere `git branch --show-current` e `git status`.

## 4. Fluxo de uma tarefa

1. Registrar a tarefa em `docs/WORK_IN_PROGRESS.md` (na própria branch).
2. Trabalhar só na sua worktree; rodar `.tools\lune\lune.exe run tools/dev/check`.
3. Commits pequenos e descritivos na própria branch. Push da própria branch quando o dono autorizar: `git push -u origin gameplay` (ou `content`).
4. Avisar o dono do que ficou pronto e de dependências com a outra branch.

## 5. Integrar na main (só o dono, ou uma sessão com autorização explícita)

Na pasta original (`main`), com tudo commitado nas branches:

```bash
cd /d/MYE/MakeYourEnemy
```

```bash
git status
```

```bash
git merge --no-ff gameplay
```

```bash
.tools/lune/lune.exe run tools/dev/check
```

```bash
git merge --no-ff content
```

```bash
git push origin main
```

Conflito: abrir os arquivos, juntar as duas versões à mão, rodar o `check`, `git add` e `git commit`. Nunca resolver escolhendo um lado inteiro sem ler (`--ours`/`--theirs`). Para desistir de um merge em andamento sem perder nada já commitado: `git merge --abort`.

## 6. Atualizar cada worktree depois de um merge na main

Em cada worktree, com o trabalho atual commitado (`git status` limpo):

```bash
cd /d/MYE/MakeYourEnemy-Gameplay && git merge main
```

```bash
cd /d/MYE/MakeYourEnemy-Content && git merge main
```

Depois, rodar o `check` em cada uma. Usar `merge` (não `rebase`) em branches já enviadas ao GitHub.

## 7. Roblox Studio

- Uma sessão controla o Studio por vez. Só ela roda `rojo serve`; para trocar, parar o `rojo serve` dela e iniciar na outra worktree (a porta é a mesma). O Studio passa a receber os scripts da branch que está servindo.
- Mudanças feitas direto no Studio (mapa, Terrain, modelos, ServerStorage) não estão no Git. Anotar em `docs/WORK_IN_PROGRESS.md` o que foi mudado e salvar uma cópia do place (`.rbxl`, versionada por LFS se for para o repositório) quando for importante.
- Testes administrativos e de persistência: usar um place de teste (cópia do jogo) com seus próprios DataStores, nunca o place publicado com dados de jogadores.

## 8. Produção paralela dos próximos estilos (Lightning × Water)

**Sincronização feita em 2026-11-16** (autorização do dono). Produção ainda não iniciada: cada sessão aguarda o seu
prompt. A base traz o VFX Lab, o versionamento de looks, o impostor, o kit sem substitutos (`strictTextures`) e a
Fireball V2 ativa (V1 aprovada para comparação e reversão).

| Etapa | Commit | Verificação |
|---|---|---|
| `main` antes | `3752c50` | — |
| `integration` integrada | `f969f6e` | `check`: 286 testes, scanner e `rojo build` PASS |
| Merge na `main` (`--no-ff integration`, pasta original) | `7d2e100` | sem conflito; `check` na `main`: 286 PASS; arquivos LFS reais; `docs.zip` intacto |
| `gameplay` `ebcb147` → `7d2e100` e `content` `ecd7a44` → `7d2e100` | fast-forward | `check` nas duas: 286 PASS; `LEIA AQUI CLAUDE/` (pessoal, `content`) intacta |
| Registro desta tabela | commit seguinte, levado por fast-forward a `main`, `gameplay`, `content` e `integration` | os quatro com o mesmo hash (`git rev-parse --short HEAD`) |
| Branch `fireball-v2-activation` | `234af73` | contida na `integration`; apagada com autorização |

Push e publicação no Roblox: **não feitos** (dependem do dono).

**Recursos confirmados nas duas worktrees** (2026-11-16):
- ArtPipeline: `.claude/skills/mye-art-production/`, `docs/ART_PIPELINE.md`, `docs/art-production/` (conhecimento por
  estilo com as técnicas aprovadas da Fireball V2, `fireball/V2_STUDIO_RECORD.md`).
- ArtLibrary V7: `D:\MYE\MakeYourEnemy-ArtLibrary`, achada por `select_refs.py` de dentro das duas (Lightning
  e Water responderam).
- Yoshida: `Books/Yoshida-Drawing-Anime-Effects.pdf` (23.582.221 bytes), achado por `yoshida_pages.find_pdf` de dentro
  das duas.
- VFX Lab (`tools/vfxlab/MYEVfxLab.lua`, `src/client/Vfx`), versionamento (`Config/VfxLooks`, `Looks/<id>/v<n>`),
  `tools/vfx/check_assets.py`, `tools/vfx/ids/`, Lune em `.tools/` nas duas, Rojo em `D:\rojo\rojo.exe` e Blender em
  `D:\Apps\blender.exe`.

| Sessão | Worktree / branch | Estilo |
|---|---|---|
| Claude Desktop | `MakeYourEnemy-Gameplay` / `gameplay` | Lightning (vertente visual de Fire, `knowledge/Lightning.md`); **na `main` desde 2026-11-17** |
| Claude CLI | `MakeYourEnemy-Content` / `content` | Water (`knowledge/Water.md`); **na `main` desde 2026-11-17** |

**Etapa seguinte (2026-11-17):** a `integration` (Lightning + Water) entrou na `main` por `--no-ff`, e `gameplay`,
`content` e `integration` foram levadas à mesma `main` por fast-forward. Mesmo arranjo, novos estilos: **Terra** na
`gameplay` (`knowledge/Earth.md`) e **Gelo** na `content` (`knowledge/Ice.md`). Mesmas regras de compartilhados
(`docs/WORK_IN_PROGRESS.md`). Push e publicação: não feitos.

**Etapa seguinte (2026-11-17, segunda):** Terra + Gelo entraram na `main` do mesmo modo (`--no-ff` da `integration`,
fast-forward das outras três). Próximos estilos: **Lava** na `gameplay` (`knowledge/Lava.md`, vertente de Earth) e
**Vento** na `content` (`knowledge/Wind.md`).

**Etapa seguinte (2026-11-17, terceira):** Lava + Vento entraram na `main` do mesmo modo. Próximos estilos: **Luz** na
`gameplay` (`knowledge/Light.md`) e **Escuridão** na `content` (`knowledge/Darkness.md`).

**Etapa seguinte (2026-11-17, quarta, última da produção inicial):** Luz + Fogo Azul (`gameplay`) e Escuridão
(`content`) entraram na `main` do mesmo modo (`--no-ff` da `integration`, fast-forward das outras três; 76 ids, 370
testes). Com isso estão concluídos os **dez kits visuais V1** da biblioteca elemental. Não há estilo seguinte agendado:
refinamentos em `docs/art-production/BACKLOG.md`, e qualquer nova produção depende de um pedido do dono.

**Sincronizar as duas a partir da mesma base** (cada sessão na sua worktree, depois do merge da `integration` na
`main`; seção 6):

```bash
git status --short                 # vazio; senão, commitar o trabalho atual antes
git merge main                     # gameplay@ebcb147 e content@ecd7a44 são ancestrais: fast-forward
git log -1 --format=%h main        # anotar em WORK_IN_PROGRESS.md: "base = main@<hash>"
.tools/lune/lune.exe run tools/dev/check
```

As duas sessões devem registrar o **mesmo** `main@<hash>` em `docs/WORK_IN_PROGRESS.md` antes do primeiro commit.

**Antes de escrever código de skill.** O catálogo (`Config/Abilities`) só recebe skills definidas pelo dono:
- Water tem a Healing Wave em `docs/GAME_DESIGN.md` (cura em área e pequeno dano), sem números.
- Lightning não é elemento do jogo: é a linguagem visual de uma skill Fire, que ainda não existe.

Até o dono definir as skills, as sessões trabalham só a arte: referências, `knowledge/<Estilo>.md`, plano,
protótipos, contrato de assets e `assets/<Skill>/`.

**Onde cada sessão escreve** (para as duas não se tocarem):

| Só da sessão | Arquivos |
|---|---|
| Cada uma | `docs/art-production/<skill-slug>/`, `assets/<Skill>/`, `knowledge/<Estilo>.md` do seu estilo, `src/client/Vfx/Looks/<SkillId>/`, `tools/vfx/ids/<Look>.txt`, testes `tests/specs/<Skill>*.spec.luau` |

| Compartilhado | Regra |
|---|---|
| `Config/VfxAssets.Textures` | cada sessão acrescenta um bloco contíguo próprio, com um comentário de cabeçalho (`-- Healing Wave V1`), no fim da tabela; no merge, manter os dois blocos |
| `Config/VfxLooks` | ninguém mexe durante a produção; ativação é do dono, num commit separado (como a Fireball V2) |
| `Config/Abilities` | só com a definição do dono |
| Kit (`Vfx/Impostor`, `SkillEffects`, `Particles`, `Scope`, `Library`, `LookVersions`) e `tools/vfxlab/` | mudança só se necessária, em commit próprio com testes, anotada em `WORK_IN_PROGRESS.md`; a outra sessão a recebe pela `integration`/`main`, nunca copiando |
| Adaptador do lab | hoje há um por habilidade (`Vfx/Effects/FireballSkill.luau`); uma skill nova precisa do seu (`Effects/<Skill>Skill.luau`) no mesmo padrão |
| `knowledge/README.md`, `ART_PIPELINE.md`, skill `mye-art-production`, `DEV_STATUS`, `PROJECT_HANDOFF`, `WORK_IN_PROGRESS` | acrescentar uma seção ou linha própria, sem reescrever a da outra; no conflito, juntar as duas |

**Processo artístico validado pela Fireball V2:** `docs/ART_PIPELINE.md` (seção 11) e `docs/art-production/fireball/V2_STUDIO_RECORD.md`. Resumo:
contrato de assets, depois look `v1` com `strictTextures`, publicação pelo dono e ids em `tools/vfx/ids/`, avaliação
no lab, registro e ativação só no `VfxLooks`.

**Integrar depois:** na `integration`, `git merge gameplay` e `git merge content`, `check`, Studio (uma sessão por
vez com `rojo serve`), e então a `main` (seção 5).
