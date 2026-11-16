# Integração com o projeto real (Make Your Enemy!)
Escrito na instalação do ArtPipeline 1.1 (2026-11-15, branch `gameplay`). Os outros arquivos desta pasta vêm do pacote e são genéricos; este diz como eles se aplicam aqui. Não duplica `docs/ART_PIPELINE.md`: aponta para ele.

## Precedência
`CLAUDE.md` → `docs/ART_PIPELINE.md` (regras do projeto, estrutura de skill, kit de VFX, importação) → esta skill (processo: estudo, plano, revisão, registro) → guias da ArtLibrary V7 e índice Yoshida (referência revisável, nunca autoridade sobre o jogo).

## Onde está o quê
| O pacote chama de | Aqui é |
|---|---|
| toolkit / runtime de VFX | `src/client/Vfx/*` (`Particles`, `Scope`, `ProjectileVisual`, `StatusVisual`, `Cues`, `Quality`, `Library`, `Palettes`, `SkillEffects`). Não criar outro |
| aparência de uma skill ou status | `src/client/Vfx/Looks/<id>.luau` |
| contrato de gameplay | `src/shared/Config/Abilities.luau` (números) + `src/server/Skills/<Kind>.luau` + `src/server/StatusEffects.luau`; etapas anunciadas por `CombatFx` (`SkillCast`, `SkillCancel`, `SkillProjectile`, `SkillImpact`, `BossStatus`) |
| ids de textura, animação e som | só `src/shared/Config/VfxAssets.luau` (vazio = não publicado; nunca inventar) |
| níveis de qualidade e distância | `GameConfig.Vfx` + `Vfx/Quality` |
| fontes de assets originais | `assets/<Skill>/` (geradores Blender, texturas, meshes, `reference/`); binários por Git LFS |
| testes de gameplay | `tests/specs/<Skill>.spec.luau`; tudo: `.tools\lune\lune.exe run tools/dev/check` (obrigatório depois de mexer em `src/`) |
| arquivos de trabalho (brief, revisão, registro) | `docs/art-production/<skill-slug>/` — só texto. Capturas, gravações e qualquer mídia externa ficam fora do Git |

## Biblioteca e livro (fora do Git, somente leitura)
- ArtLibrary V7: pasta `MakeYourEnemy-ArtLibrary` ao lado dos worktrees (o seletor a encontra sozinho a partir do worktree) ou `MYE_ART_LIBRARY`. Não versionar caminho pessoal.
- Seletor: `python -I -X utf8 .claude/skills/mye-art-production/scripts/select_refs.py --style Fire --query "projétil chama impacto" --limit 6`.
- Yoshida: `Books/Yoshida-Drawing-Anime-Effects.pdf` dentro da biblioteca ou `MYE_YOSHIDA_PDF`. Edição validada: 322 páginas, SHA-256 `ba44f069…2a9bc0` (completo em YOSHIDA_INDEX.md).
- Abrir páginas: a leitura de PDF da sessão pode não ter renderizador (não instalar ferramentas sem o dono). Alternativa validada: `python -I -X utf8 .claude/skills/mye-art-production/scripts/pdf_page_images.py <pdf> <pasta temporária da sessão> 21 22` e abrir as imagens; apagar a pasta ao terminar. Não deu para abrir = registrar `índice/guia apenas`.

## Regras do jogo que a arte não muda
- Seis elementos oficiais (`Config/Elements`): Fire, Water, Wind, Earth, Light, Darkness. Lightning, Ice e Lava são **vertentes visuais** de Fire, Water e Earth: linguagem de arte, nunca um sétimo elemento em config, dados ou interface.
- Servidor decide acerto, dano, duração e estado; cliente só desenha. Marcador de animação não autoriza hit. `castTime` da skill = marcador `Release` da animação.
- Fireball: 0,45 s de carga, 40 + 6×4, cooldown 6 s (`docs/GAME_DESIGN.md`). Fireball V1 é baseline **não aprovado**; a revisão do dono está na V7, `examples/fireball_v1/REVIEW.md`.
- Frozen Tide (Water, intermediária) congela completamente o inimigo pego na onda líquida. Abyssal Gaze (Darkness, endgame) puxa verticalmente, inclusive bosses, e **não** causa cegueira (cegueira é da Black Mist). Nenhuma das duas existe no código: ler isto não autoriza implementar.
- Skill oficial só entra no catálogo completa; conteúdo do catálogo é definido pelo dono.

## Modos × regras do projeto
- `audit`, `plan`, `review`: nenhum arquivo de jogo muda. (`/audit` sozinho é outra rotina: a auditoria estrutural de código.)
- `build`, `refine`: só com plano aprovado pelo dono; trabalhar na própria worktree, rodar o `check`, commits pequenos, sem push nem merge.
- `record`: registro em `docs/art-production/<skill-slug>/` e estado em `docs/DEV_STATUS.md` / `PROJECT_HANDOFF.md`.
- Sempre marcar: TESTADO (harness) / RENDER (Blender) / NÃO TESTADO / TESTE MANUAL (Studio). Render e mock-up não são prova no Studio.

## Limites desta instalação
- As sessões não têm acesso ao Roblox Studio nem MCP do Studio: `review` depende de capturas ou gravações do dono, guardadas fora do Git.
- O áudio dos clipes da V7 não foi analisado; nenhuma mídia da biblioteca ou do livro vira asset.
- A skill é de invocação explícita (`disable-model-invocation`): só roda quando o dono digita `/mye-art-production …`. Aparece em sessões abertas depois da instalação.
