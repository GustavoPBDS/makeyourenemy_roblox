# Git e desenvolvimento paralelo

Regras curtas em `CLAUDE.md` ("Desenvolvimento paralelo"). Aqui: pastas, comandos e procedimentos.

## 1. Pastas

| Pasta | Branch | Quem usa |
|---|---|---|
| `C:\Users\ovats\Desktop\MakeYourEnemy` | `main` | Só o dono: integração (merge), push, versão estável. Nenhuma sessão do Claude trabalha aqui |
| `C:\Users\ovats\Desktop\MakeYourEnemy-Gameplay` | `gameplay` | Sessão de gameplay (sistemas, servidor, combate, missões, interface) |
| `C:\Users\ovats\Desktop\MakeYourEnemy-Content` | `content` | Sessão de conteúdo (skills, missões, bosses, itens, assets, cenário) |
| `C:\Users\ovats\Desktop\MakeYourEnemy-backup-2026-11-15` | — | Cópia de segurança anterior ao Git. Não editar |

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
cd /c/Users/ovats/Desktop/MakeYourEnemy-Gameplay && claude
```

```bash
cd /c/Users/ovats/Desktop/MakeYourEnemy-Content && claude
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
cd /c/Users/ovats/Desktop/MakeYourEnemy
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
cd /c/Users/ovats/Desktop/MakeYourEnemy-Gameplay && git merge main
```

```bash
cd /c/Users/ovats/Desktop/MakeYourEnemy-Content && git merge main
```

Depois, rodar o `check` em cada uma. Usar `merge` (não `rebase`) em branches já enviadas ao GitHub.

## 7. Roblox Studio

- Uma sessão controla o Studio por vez. Só ela roda `rojo serve`; para trocar, parar o `rojo serve` dela e iniciar na outra worktree (a porta é a mesma). O Studio passa a receber os scripts da branch que está servindo.
- Mudanças feitas direto no Studio (mapa, Terrain, modelos, ServerStorage) não estão no Git. Anotar em `docs/WORK_IN_PROGRESS.md` o que foi mudado e salvar uma cópia do place (`.rbxl`, versionada por LFS se for para o repositório) quando for importante.
- Testes administrativos e de persistência: usar um place de teste (cópia do jogo) com seus próprios DataStores, nunca o place publicado com dados de jogadores.
