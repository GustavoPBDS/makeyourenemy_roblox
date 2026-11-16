# Integração com o projeto real (Make Your Enemy!)
Atualizado em 2026-11-16 (branch `gameplay`). Os outros arquivos desta pasta vêm do pacote ArtPipeline 1.1 e são genéricos; este diz como eles se aplicam aqui e é o **primeiro a ler**. Não duplica `docs/ART_PIPELINE.md`: aponta para ele.

## Roteiro de uma sessão nova (ler nesta ordem, só o necessário)
1. Este arquivo.
2. `docs/art-production/GENERATION_2.md`: por que a primeira geração de assets foi reprovada e o método que a substitui (volume de lobos, movimento separado de aparência, teste nas três câmeras). Obrigatório antes de desenhar qualquer coisa.
3. `docs/art-production/knowledge/<Estilo>.md` do estilo da tarefa (mais o do elemento pai, se for vertente). É conhecimento já extraído das referências e decidido para o jogo: **não refazer o estudo** se a resposta está lá.
4. Se a tarefa é de uma skill que já tem pasta: `docs/art-production/<skill-slug>/` (ex.: `fireball/PLAN-V2.md`).
5. Só se faltar algo: referências novas, com o seletor e as ferramentas abaixo (2 a 4 folhas ou páginas), e registrar o que aprendeu no arquivo do estilo, com a marca de evidência.
6. `docs/ART_PIPELINE.md` seções 2, 6 e 12 quando for mexer em código ou em assets.

## Precedência
`CLAUDE.md` → `docs/ART_PIPELINE.md` (regras do projeto, estrutura de skill, kit de VFX, publicação) → `docs/art-production/knowledge/` (decisões artísticas por estilo) → esta skill (processo) → guias da ArtLibrary V7 e índice Yoshida (referência revisável, nunca autoridade sobre o jogo).

## Três tipos de afirmação (nunca misturar)
Toda frase sobre arte carrega uma marca (tabela em `docs/art-production/knowledge/README.md`):
- **Referência**: `[LIVRO p.N]`, `[FOLHA ID]`, `[CLIPE ID @t]` = visto de fato. `[NOTA ID]` = texto da biblioteca, não conferido.
- **Inferência**: `[INF]` = adaptação nossa para o Roblox; hipótese até ser testada.
- **Validado**: `[RBX]` = visto no Studio com os assets publicados carregados. `[HARNESS]` e `[RENDER]` não substituem `[RBX]`.
Até 2026-11-16 nada tem `[RBX]`. Não escrever "funciona", "fica bom" ou "validado" sem essa marca.

## Onde está o quê
| O pacote chama de | Aqui é |
|---|---|
| toolkit / runtime de VFX | `src/client/Vfx/*` (`Particles`, `Scope`, `ProjectileVisual`, `StatusVisual`, `Cues`, `Quality`, `Library`, `Palettes`, `SkillEffects`). Não criar outro |
| aparência de uma skill ou status | `src/client/Vfx/Looks/<id>/v<n>.luau`; versão no jogo em `src/shared/Config/VfxLooks.luau`; versão nova nasce experimental (`docs/VFX_LAB_INTEGRATION.md` 11.3) |
| contrato de gameplay | `src/shared/Config/Abilities.luau` (números) + `src/server/Skills/<Kind>.luau` + `src/server/StatusEffects.luau`; etapas anunciadas por `CombatFx` (`SkillCast`, `SkillCancel`, `SkillProjectile`, `SkillImpact`, `BossStatus`) |
| ids de textura, animação e som | só `src/shared/Config/VfxAssets.luau` (vazio = não publicado; nunca inventar) |
| biblioteca de assets originais | `assets/VfxLibrary/` (kit `lib/mye_draw.py`, `styles/<estilo>.py`, `MANIFEST.json`, `README.md` com o procedimento para criar um asset) |
| massa 3D desenhada chapada (geração 2, iteração C) | `assets/VfxLibrary/lib/mye_mass.py`: lobos 3D fundidos vistos de qualquer ângulo, com corte de calor por lobo, faixas e fendas na superfície, núcleo, entalhes onde rasga, buracos (espaço negativo), fragmentos e camadas. Uso de referência: `prototypes/fire/fire_c.py` e `phases_c.py` |
| prévia na escala do jogo e vídeo | `assets/VfxLibrary/lib/mye_scene.py` (arena substituta, câmera de 70°, billboards, `Trail`s, luz; é um mock-up, não o Roblox) e `lib/mye_video.py` (MP4 pelo FFmpeg do Blender). Uso: `prototypes/fire/scene_c.py` |
| métodos reutilizáveis | `docs/art-production/methods/`: `MASSES_AND_SILHOUETTES.md` (simplificar massas, silhueta pela vista dominante, legibilidade em escala pequena), `IMPOSTOR.md` (sprite por ângulo, linhas, histerese, produção), `TRAILS.md` (textura e parâmetros de `Trail`), `IMPACTS_AND_EXPLOSIONS.md` (Yoshida, Parte 5; impacto encoberto pelo alvo), `COMPOSITION.md` (vários componentes numa habilidade); `docs/art-production/PRINCIPLES.md` (princípios por alcance) |
| assets prontos para publicar e o contrato para a integração | `assets/<Skill>/v2/publish/` (só o que se publica, com nome = chave de `Config/VfxAssets` e `manifest.json`) e `docs/art-production/<skill>/V2_ASSET_CONTRACT.md`. Exemplo: Fireball (`prototypes/fire/make_fire_c2.py`) |
| fontes de assets de uma skill | `assets/<Skill>/` (geradores, animação, `v2/storyboard.py`); binários por Git LFS |
| níveis de qualidade e distância | `GameConfig.Vfx` + `Vfx/Quality` |
| testes de gameplay | `tests/specs/<Skill>.spec.luau`; tudo: `.tools\lune\lune.exe run tools/dev/check` (obrigatório depois de mexer em `src/`) |
| arquivos de trabalho (plano, revisão, registro) | `docs/art-production/<skill-slug>/` — só texto. Capturas, gravações e mídia externa ficam fora do Git |
| ambiente de teste visual e benchmarks | **MYE VFX Lab**, em desenvolvimento pela sessão da worktree `content`. Não criar outra infraestrutura de teste visual aqui |

## Ferramentas desta skill (`scripts/`)
Biblioteca fora do Git, só leitura: pasta `MakeYourEnemy-ArtLibrary` ao lado dos worktrees (achada sozinha) ou `MYE_ART_LIBRARY`; livro em `Books/Yoshida-Drawing-Anime-Effects.pdf` dentro dela ou `MYE_YOSHIDA_PDF` (edição validada: 322 páginas, SHA-256 em YOSHIDA_INDEX.md). Não versionar caminho pessoal.

| Para | Comando |
|---|---|
| Candidatos de referência, com as notas de cada folha | `python -I -X utf8 .claude/skills/mye-art-production/scripts/select_refs.py --style Fire --topic Fireball` (`--query` palavras extras, `--include-parent` para vertentes, `--ids A,B` para ids conhecidos) |
| Páginas do livro, uma imagem por página | `D:\Apps\blender.exe --background --python .claude/skills/mye-art-production/scripts/yoshida_pages.py -- --id Y-F04 --out <pasta temporária>` (ou `--pages 4 21`) |
| Quadros consecutivos de um clipe (ritmo, poses-chave) | `D:\Apps\blender.exe --background --python .claude/skills/mye-art-production/scripts/clip_frames.py -- --id FS-12 --start 6.0 --frames 12 --step 4 --crop 0.2,0,0.62,0.62 --save-frames --out <pasta temporária>`. Antes, mapear os planos com `--start 0 --frames 24 --step 60` |
| Medir a forma contra a referência | `D:\Apps\blender.exe --background --python .claude/skills/mye-art-production/scripts/form_metrics.py -- --set ref <quadros salvos> --key notblue --set nosso <folha.png> --grid 4 --out <pasta temporária>` (solidez, simetria, mudança entre desenhos, manchas, alongamento). `--first N` pula as N primeiras células (folhas da iteração C começam com 3 de lançamento) |
| Folha de frames | abrir direto o `sheet` que o seletor devolve (JPG) |

- O seletor ordena primeiro pelas prioridades escritas nos guias (`rank` 4 a 1) e só depois por heurística (`rank` 0); lê também os índices locais das coleções, onde está a maioria das folhas.
- As ferramentas recusam gravar dentro do Git. Usar a pasta temporária da sessão e apagar ao terminar. Sem Blender, `yoshida_pages.py` roda em Python puro e entrega as faixas de cada página.
- Ler `docs/art-production/knowledge/README.md`, "Como as referências devem ser lidas": folhas mostram forma, não ritmo; clipes são 60 quadros por segundo de animação a 24.

## Regras do jogo que a arte não muda
- Seis elementos oficiais (`Config/Elements`): Fire, Water, Wind, Earth, Light, Darkness. Lightning, Ice e Lava são **vertentes visuais** de Fire, Water e Earth: nunca um sétimo elemento em config, dados ou interface.
- Servidor decide acerto, dano, duração e estado; cliente só desenha. Marcador de animação não autoriza hit. `castTime` da skill = marcador `Release` da animação. Ritmo de desenho (`FlipbookFramerate`) nunca altera tempo de gameplay.
- Fireball: 0,45 s de carga, 40 + 6×4, cooldown 6 s. A V1 está no jogo e é baseline **não aprovado**. A V2 (iteração C2, `Looks/Fireball/v2`) teve a **direção artística aprovada pelo dono no Studio em 2026-11-16** e está congelada (mudança visual = `v3`); validada tecnicamente e ativa na `integration` desde 2026-11-16, com a V1 aprovada para comparação e reversão (`docs/art-production/fireball/V2_STUDIO_RECORD.md`).
- Estudar movimento em quadros consecutivos com o quadro inteiro (`clip_frames.py`), não só em folhas, e comparar com números (`form_metrics.py`) além do olho.
- Todo efeito direcional é avaliado nas câmeras de quem lança, oblíqua, lateral e alvo, em tamanho real e ampliado, antes de qualquer aprovação. Ferramentas: `assets/VfxLibrary/prototypes/fire/scene_c.py` (a habilidade inteira em MP4, dia e noite) e `perspective_b.py` (comparação 2D × 3D da iteração B).
- Prévias animadas para o dono em MP4 (`lib/mye_video.py`), que abre com dois cliques; o PNG animado só abre num navegador.
- Antes de desenhar uma massa, ler o procedimento de `GENERATION_2.md`, seção 12. O protótipo de fogo da iteração B é o modelo atual, ainda não aprovado pelo dono.
- Frozen Tide (Water, intermediária) congela completamente o inimigo pego na onda líquida. Abyssal Gaze (Darkness, endgame) puxa verticalmente, inclusive bosses, e **não** causa cegueira (cegueira é da Black Mist). Nenhuma das duas existe no código: ler isto não autoriza implementar.
- Skill oficial só entra no catálogo completa; conteúdo do catálogo é definido pelo dono.

## Assets: publicação é condição da avaliação
Fluxo completo em `docs/ART_PIPELINE.md` seção 12. Em resumo: `python -I -X utf8 tools/vfx/check_assets.py` diz o que está sem id (e o que o jogo desenha no lugar); o dono publica e passa os ids; `--set Chave=id` grava; `tools/vfx/ReportVfxAssets.lua` no Studio confirma o carregamento. **`review` e `record` começam pelo veredito desse relatório.** Efeito com textura `EMPTY` ou `FAILED` não é avaliado como arte: é avaliado só em tempo, escala e leitura.

## Modos × regras do projeto
- `audit`, `plan`, `review`: nenhum arquivo de jogo muda. (`/audit` sozinho é outra rotina: a auditoria estrutural de código.)
- `plan` pode gerar assets de demonstração na biblioteca e um storyboard (`assets/<Skill>/v2/storyboard.py`): isso não é build. Build é mexer em `src/`.
- `build`, `refine`: só com plano aprovado pelo dono; na própria worktree, rodar o `check`, commits pequenos, sem push nem merge.
- `record`: registro em `docs/art-production/<skill-slug>/`, estado em `docs/DEV_STATUS.md` / `PROJECT_HANDOFF.md`, e o que se aprendeu de reutilizável no arquivo do estilo.
- Sempre marcar: TESTADO (harness) / RENDER (Blender) / NÃO TESTADO / TESTE MANUAL (Studio).

## Limites desta instalação
- As sessões não têm acesso ao Roblox Studio: `review` depende de capturas ou gravações do dono (fora do Git) e do relatório de assets.
- O áudio dos clipes da V7 não foi analisado; nenhuma mídia da biblioteca ou do livro vira asset.
- Scripts com barras invertidas não devem ser passados por heredoc do shell (os escapes são alterados): escrever o arquivo e executá-lo.
- A skill é de invocação explícita: só roda quando o dono digita `/mye-art-production …`.
