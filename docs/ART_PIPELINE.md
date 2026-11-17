# Pipeline artístico: skills, animação, VFX e áudio

Padrão de produção de uma skill, a partir da primeira oficial: **Fireball** (referência de skill básica).
Próximas referências planejadas: Frozen Tide (intermediária) e Abyssal Gaze (endgame). Regras gerais do projeto: `CLAUDE.md`.

**O que foi verificado e onde**
- TESTADO (harness): toda a lógica do servidor (`tests/specs/Fireball.spec.luau`, 9 testes).
- RENDER (Blender): texturas, meshes, poses da animação e mock-ups das etapas (`assets/Fireball/reference/`).
- NÃO TESTADO (depende do Studio): tudo o que o cliente desenha e toca, a animação rodando no personagem e a importação dos assets. Roteiro na seção 9.

## 1. Onde está cada coisa

| Parte | Arquivo |
|---|---|
| Números da skill (dano, cooldown, alcance, queimadura) | `src/shared/Config/Abilities.luau` |
| Ids de texturas, animações e sons (único arquivo a editar ao publicar um asset) | `src/shared/Config/VfxAssets.luau` |
| Limites visuais (distância, níveis de qualidade, sons) | `GameConfig.Vfx` |
| Comportamento de combate no servidor | `src/server/Skills/ExplosiveProjectile.luau` |
| Efeitos que ficam no inimigo (queimadura) | `src/server/StatusEffects.luau` |
| Kit de VFX reutilizável | `src/client/Vfx/*.luau` |
| Aparência de cada skill / status | `src/client/Vfx/Looks/<Id>/v<n>.luau` (`Fireball/v1`, `Burn/v1`); versão no jogo: `src/shared/Config/VfxLooks.luau` (`docs/VFX_LAB_INTEGRATION.md` seção 11) |
| Fontes dos assets (geram tudo de novo) | `assets/Fireball/generate_textures.py`, `generate_meshes.py`, `animation/generate_animation.py` |
| Script que monta a animação no Studio | `tools/animations/BuildFireballCast.lua` (gerado) |
| Imagens de referência | `assets/Fireball/reference/` |

## 2. Estrutura de uma skill

O servidor decide tudo e anuncia cada momento pelo remote `CombatFx`; os clientes só desenham. Cada etapa visual começa no seu próprio anúncio, então animação, VFX e som não saem de sincronia entre si.

| Anúncio | Quando | O cliente faz |
|---|---|---|
| `SkillCast(castId, abilityId, caster, direction, castTime)` | a tecla foi aceita (cooldown já conta) | carga na mão; o cliente de quem lançou vira o personagem para a mira e toca a animação; som `Charge` |
| `SkillCancel(castId)` | quem lançava morreu antes do arremesso | carga some, animação para |
| `SkillProjectile(castId, abilityId, origin, direction)` | `castTime` depois | carga sai da mão, projétil voa; som `Launch` |
| `SkillImpact(castId, abilityId, position, normal, outcome)` | `Hit`, `Surface` ou `Expired` (fim do alcance, sem explosão nem dano) | projétil para ali, explosão; som `Impact` |
| `BossStatus(model, statusId, duration)` | o acerto deixou um efeito | efeito no inimigo pelo tempo dado |

Garantias do servidor (cobertas por teste): um uso = uma esfera = uma explosão; o cooldown por skill barra o spam; a superfície é achada por raycast do servidor; morrer durante a carga cancela; quem morre ou sai da luta com a esfera no ar não causa dano; a queimadura passa por `CombatService.damageBoss` (atributos, contribuição, missões), reinicia em vez de acumular e termina com a morte do dono ou do boss.

## 3. Criar uma skill seguindo o padrão

1. **Design primeiro**: papel do elemento (`docs/GAME_DESIGN.md`), o que o jogador lê em cada etapa (carga, viagem, impacto, efeito) e os números. Skill oficial só entra no catálogo quando estiver completa.
2. **Dados**: entrada em `Config/Abilities` (campos no cabeçalho do arquivo). Se o comportamento já existe (`ExplosiveProjectile`, `Projectile`), é só isso no servidor.
3. **Comportamento novo**: módulo em `server/Skills/<Kind>.luau` que devolve `function(player, boss, def, origin, direction, abilityId)`. Usar `CombatService.damageBoss`, `CombatService.isFighting` para acertos atrasados, `StatusEffects.apply` para efeitos, e os anúncios da seção 2 (reaproveitar os nomes: o cliente já sabe desenhá-los). Acrescentar os campos obrigatórios em `tests/specs/Config.spec.luau`.
4. **Aparência**: `client/Vfx/Looks/<abilityId>/v1.luau` (pasta com o `init.luau` de uma linha; versões seguintes = `v2.luau`, experimentais até entrarem em `Config/VfxLooks`) com as funções que a skill precisar: `animation` (nome em `VfxAssets.Animations`), `charge(palm, duration, scope)`, `projectile(holder, scope) -> step?`, `impact(position, normal, outcome, radius)`. Efeito no inimigo: `Looks/<statusId>/v1.luau` com `status(model, scope) -> update?`. Cada versão declara `textures` (chaves de `VfxAssets` usadas) e `settle`. Nada mais precisa ser ligado: `SkillEffects` acha o módulo pelo id.
5. **Assets**: texturas, animação e sons novos entram em `VfxAssets` com id vazio e funcionam sem id (fallback ou camada ausente).
6. **Testes**: spec da skill no harness (acerto único, spam, interrupção, fim do encontro, tarefas órfãs). Rodar `.tools\lune\lune.exe run tools/dev/check`.
7. **Referências**: renders/mock-ups em `assets/<Skill>/reference/` e no máximo cinco testes manuais em `PROJECT_HANDOFF.md`.

## 4. Dano e cooldown

Tudo em `Config/Abilities`, entrada da skill. Fireball: `cooldown`, `damage` (explosão), `castTime`, `spawnOffset`, `range`, `speed`, `radius` (acerto direto), `blastRadius` (explosão em superfície), `status = { id, duration, interval, damage, canCrit }`.
- `castTime` tem de ser igual ao marcador `Release` da animação (o gerador da animação confere e falha se divergir).
- `castTime + range / speed` tem de ser menor que `cooldown` (um projétil por jogador por vez; o spec `Config` confere).
- O tamanho da explosão desenhada vem de `blastRadius`: mudar o número muda o efeito junto.
- Valores atuais e justificativa: `docs/GAME_DESIGN.md`, "Provisório".

## 5. Animação

Fonte: `assets/Fireball/animation/generate_animation.py`. As poses são escritas com significado (`torso(turn, lean, side)`, `arm(elev, swing, twist)`, `elbow`), não em ângulos crus. Só o tronco superior, a cabeça e os braços são animados: as pernas continuam com a animação de correr ou pular, então dá para lançar em movimento.

O que faz um arremesso parecer vivo (aplicado na Fireball, vale para as próximas):
- **Antecipação**: o corpo gira para o lado contrário antes de ir. Sem ela o golpe não tem peso.
- **O corpo conduz, o braço atrasa**: no quadro `Whip` o peito já está de frente e o antebraço ainda está para trás.
- **Nada para seco**: a carga assenta um pouco mais fundo (`ChargePeak`); depois do arremesso a mão continua (`FollowThrough`) e só então volta.
- **Tempos desiguais**: preparação lenta (0,36 s), arremesso rápido (0,09 s), recuperação longa (0,5 s). Easing por quadro: sai devagar, chega rápido.
- **O outro braço trabalha**: aponta o alvo na carga e é puxado para o corpo no arremesso.
- A cabeça compensa o giro e a inclinação do tronco: os olhos ficam no alvo.

Fluxo:
1. Editar `KEYS` no gerador e rodar `D:\Apps\blender.exe --background --python assets/Fireball/animation/generate_animation.py`. Ele confere os marcadores, reescreve `tools/animations/BuildFireballCast.lua` e renderiza as poses (`animation_keys_side/front/back.png`, `animation_strip.png`). Olhar as imagens antes de ir ao Studio.
2. **Studio, modo Edit**: colar `tools/animations/BuildFireballCast.lua` inteiro na Command Bar. Cria `ReplicatedStorage.Assets.Animations.FireballCast` (KeyframeSequence). Com isso a animação já toca num Play do Studio, sem publicar (prévia; não vale no jogo publicado).
3. **Publicar**: no Explorer, botão direito no KeyframeSequence → "Save to Roblox…" → mesmo criador do jogo (usuário ou grupo) → copiar o id → `VfxAssets.Animations.FireballCast = "rbxassetid://<id>"`.
4. **Editar à mão** (opcional): Avatar → Rig Builder → R15 Block Rig; selecionar o rig; rodar o script de novo (ele copia para `AnimSaves` do rig); Avatar → Animation Editor → clicar no rig → "…" → Load → FireballCast. Publicar pelo próprio editor. A partir daí o gerador Python deixa de descrever a animação: anotar aqui.
5. O jogo precisa usar avatares **R15** (Game Settings → Avatar). Em R6 a animação não toca; o resto funciona.

Marcadores: `Charge` (0,10 s) e `Release` (0,45 s). O jogo não depende deles para sincronizar (a seção 2 explica por quê); servem para detalhes dentro de uma animação e para conferir `castTime`.

## 6. VFX

### Kit (`src/client/Vfx`)

| Módulo | Para quê |
|---|---|
| `Particles` | `emitter(parent, spec)`, `burst`, `trail`, `holder`, `attachment`, `stop`, `release`, e as formas curtas `ns` / `cs` / `range`. Uma camada é uma tabela de propriedades |
| `Scope` | dono de tudo que um efeito cria: `add`, `after`, `fade` (apaga com suavidade), `destroy`. É o que garante que nada sobra |
| `ProjectileVisual` | desenha um projétil que o servidor simula: `launch({ origin, direction, speed, range, from, build })`, `finish(position)` |
| `StatusVisual` | efeito que fica num modelo por um tempo; reaplicar só estende, nunca duplica |
| `Cues` | `sound(grupo, nome, onde)` e `animate(character, nome)`; não fazem nada enquanto o asset não tem id |
| `Quality` | `scale()`, `atLeast("Medium")`, `visible(position)` |
| `Library` | texturas (com fallback), meshes importadas, animações e sons |
| `Palettes` | rampas de cor por elemento (hoje: Fire) |
| `SkillEffects` | recebe os anúncios e chama o `Look` certo; no início, pré-carrega as texturas da versão ativa de cada look |
| `Preload` | `ids(lista)` / `textures(chaves)`: busca cada asset uma vez por sessão, com até `GameConfig.Vfx.Preload.Attempts` tentativas, e avisa uma vez (`VFX_ASSET_PRELOAD_FAILED`, com a chave). `Vfx.preload(id?)` faz o mesmo com o `assets` do registro |

Servem igualmente a habilidades de boss: basta o servidor enviar os mesmos anúncios e existir um `Look` com o id.

### Como fazer um efeito com boa qualidade

- **Ordem de leitura**: decidir o que o olho precisa pegar primeiro em cada etapa e dar o brilho só a isso. Fireball: núcleo → casca de chamas → cauda → brasas → fumaça.
- **Silhueta irregular**: nunca uma esfera limpa. Chamas alinhadas ao próprio movimento (`Orientation = VelocityParallel`): a ponta vai na frente, então elas ficam varridas para trás no projétil, radiais na explosão e subindo na mão.
- **Rampa de cor quente → fria** (`Palettes`): branco quente no nascimento, amarelo, laranja, vermelho, cinza escuro ao morrer. O laranja é a cor que fica; o branco ocupa pouca área.
- **Brilho contido**: `LightEmission` alto só no núcleo e nas brasas (0,9 a 1); chamas em 0,5 a 0,6. Muitas camadas aditivas sobrepostas viram uma mancha branca (aconteceu no primeiro mock-up).
- **Explosão de skill básica**: jogada com força e freada (`Speed` alto + `Drag` alto), do tamanho exato de `blastRadius`. Clarão curto, anel, brasas que caem, pouca fumaça.
- **Camadas com papéis diferentes**, não mais do mesmo: algo preso ao objeto (`LockedToPart`), algo deixado no mundo (cauda), algo que cai (brasas), algo atrás de tudo (`ZOffset` negativo, fumaça).
- **Texturas**: brancas sobre transparente (a cor vem do efeito), forma no alpha, duas faixas de borda dura em vez de degradê (visual desenhado), nada encostando na borda da célula. Chama em flipbook 4×4 em loop: é o que dá o movimento orgânico.
- **Efeito sobre inimigo**: pouco, pequeno e proporcional ao corpo; enfraquece no fim para a duração ser legível; nunca cobre o boss nem os avisos de ataque.

### Assets da Fireball e importação (tudo opcional; sem eles o jogo roda com partículas padrão do Roblox e menos camadas)

- **Texturas** (`assets/Fireball/textures/`, geradas por `generate_textures.py`): `flame_sheet`, `ember`, `smoke_sheet`, `glow`, `shock_ring`, `flame_trail`, `fire_burst`. Studio → View → Asset Manager → importar em lote os PNGs → botão direito em cada imagem → Copy Id → colar como `"rbxassetid://<id>"` em `VfxAssets.Textures`. Sem `shock_ring`, `fire_burst` e `flame_trail` não há substituto: o anel, os raios e a textura do rastro simplesmente não aparecem.
- **Meshes** (`assets/Fireball/FireballVfx.glb`, gerado por `generate_meshes.py`; Shell 1280, Ring 576, Spikes 480 triângulos): Studio → Avatar → Import 3D → escolher o `.glb` → importar. Criar `ReplicatedStorage.Assets.Vfx.Fireball` (pastas) e mover para dentro as três MeshParts `Shell`, `Ring`, `Spikes`. Se a casca aparecer virada, corrigir `SHELL_ALIGN` em `Looks/Fireball/v1.luau`.
- Regenerar: `D:\Apps\blender.exe --background --python assets/Fireball/generate_textures.py` (e `generate_meshes.py`). PNG, GLB e BLEND vão por Git LFS.

### Técnicas reutilizáveis (Lightning e Water, 2026-11, validadas no Studio)
Detalhe e números: `docs/art-production/lightning/PERFORMANCE.md` e `docs/art-production/water/V1_STUDIO_RECORD.md`.
Arte de cada elemento: `docs/art-production/knowledge/<Estilo>.md`.

**Efeito com muitas `Beam`s** (raio, correntes de energia, correntes ramificadas):
- **Gerar por código, desenhar em `Beam`s.** O formato vem de um gerador com semente (reprodutível no lab). Cada
  trecho é uma `Beam` com `FaceCamera` entre dois `Attachment`s: não precisa de impostor por ângulo.
- **Reaproveitar, nunca recriar por quadro.** Cada parte é uma camada reescrita só quando o conteúdo muda; toda
  escrita compara com o valor anterior, e um quadro segurado faz zero escritas. Camada que encolhe devolve
  instâncias a uma lista livre.
- **Reserva comum entre efeitos simultâneos.** As instâncias ociosas saem do palco (`Parent = nil`) e a próxima
  cópia as retoma; a reserva é destruída quando a última termina e tem teto. Mudar o `Parent` também custa: medir
  com a reserva desligada.
- **Compartilhar `Attachment`s.** Faixa e núcleo de um trecho usam os mesmos dois, e juntas quase retas usam um só.
- **Um driver de `Heartbeat` para todas as cópias**, nunca uma conexão por cópia.
- **Prioridade visual:** a do próprio jogador primeiro, depois a mais perto da câmera.
- **LOD pelo tamanho na tela** (largura em pixels), não pela distância em studs. Telas pequenas caem de detalhe
  antes, de propósito.
- **Orçamento pela quantidade:** as primeiras por prioridade mantêm o detalhe máximo e as demais desenham menos. O
  detalhe final é o menor entre tamanho, prioridade e qualidade do aparelho. As partes que dão a leitura (canal,
  nós, carga, impacto) ficam em todos os detalhes.
- **Orçamento adaptativo de tempo:** passado um limite de Lua por heartbeat, as cópias de menor prioridade
  desenham no heartbeat seguinte (no máximo um).
- **Criação espalhada:** criar as instâncias durante a antecipação (a carga), nunca no quadro do golpe.
- Resultado (Lightning C ×20 High, Studio): Beams no pico de 7069 para 1847, p95 de quadro de 79,7 para 18,9 ms.

**Projétil líquido** (corrente, jato, onda):
- **Corpo = um `Trail` preso à cabeça** (`Stretch`, `Lifetime` = comprimento ÷ velocidade). Ele nasce na mão e se
  acumula no impacto, então a continuidade vem de graça.
- **Um `Trail` visto pela ponta vira linha.** Tudo o que dá volume à frente precisa encarar a câmera e começar
  **dentro** do corpo.
- **Cabeça aprovada:** um nariz de fitas curtas (`Beam`, `FaceCamera`, textura `Wrap` correndo para trás) que vai
  de uma ponta logo à frente até um anel dentro do corpo, gira devagar e respira com a cabeça. Por cima, duas gotas
  pequenas fora do centro.
- **Erros que não se repetem:**
  - nada na frente: a cabeça lê oca;
  - uma gota grande voltada para a câmera: lê como "água-viva" ou "bola com cauda";
  - um anel fechado: lê como boca de tubo.
- **Variações** (fino / volumoso / onda) diferem no movimento (balanço, subida, respiração, giro do nariz) e no
  volume, não só no tamanho da cabeça.
- Partículas soltas a 30+ studs/s ficam para trás. O que precisa acompanhar a cabeça usa `LockedToPart`.

**Carregamento de assets:**
- Um id certo pode falhar por alguns minutos depois do envio ("No asset content representation found", Studio
  2026-11-17). A camada com falha não aparece, e isso parece defeito de arte.
- Todo id que um efeito usa passa pelo `Preload`, de três formas:
  - texturas de um look (`textures`), automático;
  - `assets` do registro, pelo `Vfx.preload` / lab;
  - o Impostor, automático.
- Antes de julgar arte, a linha `Su.readiness()` do lab precisa dizer "loaded", ou o relatório não pode ter
  `LOAD FAILED`.
- Medir ids pela API pública (tipo Image, nome, criador, moderação) antes de suspeitar do código.

## 7. Áudio

Sons em `VfxAssets.Sounds`, por skill (ou status) e momento. Para trocar: colar o id; ajustar `volume` e `speed` (pitch) na mesma linha. Nenhum código muda. Id vazio = silêncio.

| Cue | Toca em | Duração sugerida |
|---|---|---|
| `Fireball.Charge` | na mão, no início da carga | 0,45 s (some junto com a carga) |
| `Fireball.Launch` | na mão, quando a esfera sai | curto (whoosh) |
| `Fireball.Impact` | no ponto da explosão (`Hit` e `Surface`) | curto, com cauda |
| `Burn.Loop` | no inimigo, enquanto queima (`looped = true`) | loop sem emenda audível |

Atenuação por distância: `GameConfig.Vfx.SoundMinDistance` / `SoundMaxDistance`. Só usar áudio publicado pelo dono do jogo ou com licença.

## 8. Desempenho e multiplayer

- No máximo uma esfera por jogador (cooldown 6 s, voo de até 1 s). Cada efeito vive num `Scope` e some sozinho: carga em até `castTime + 1 s` mesmo sem resposta do servidor, projétil no fim do alcance + `ImpactGrace`, explosão em 1,6 s, queimadura no fim do tempo, na morte ou remoção do boss.
- Um único visual de queimadura por boss, por mais jogadores que a apliquem.
- Efeitos a mais de `GameConfig.Vfx.MaxDistance` da câmera não são criados.
- Qualidade segue o nível gráfico do jogador: `Low` (nível 1 a 3) emite 40% das partículas e não cria luzes, fumaça nem meshes; `Medium` 70%; `High` 100%.
- Efeitos ficam em `Workspace.Runtime.Effects` (local de cada cliente) ou presos à mão / ao boss; o servidor nunca cria instância para efeito.
- Efeito com muitas instâncias: reserva, `Attachment`s compartilhados, LOD por tamanho na tela e orçamento (seção 6,
  "Técnicas reutilizáveis"). Medir no lab com `Su.run("stress" | "heavy")`. As linhas separam o Lua medido do tempo
  de quadro; a diferença não é tempo de GPU.

## 9. Testar e diagnosticar

- Lógica: `.tools\lune\lune.exe run tests/run Fireball`; tudo: `.tools\lune\lune.exe run tools/dev/check`.
- No Studio (TESTE MANUAL, roteiro F1 a F5 em `PROJECT_HANDOFF.md` seção 8). Reiniciar o `rojo serve` não é necessário (nenhum remote novo).
- Sobra de instâncias: alguns segundos depois de usar a skill, `Workspace.Runtime.Effects` (visão do cliente) tem de estar vazio, e a mão do personagem e o boss sem `ParticleEmitter` a mais.
- Efeito não aparece: conferir no Output se o `Look` deu erro; conferir o id em `VfxAssets`; uma camada `optional` não aparece sem a textura publicada.
- Chamas de lado: trocar `FLAME_ORIENTATION` para `FacingCamera` em `Looks/Fireball/v1.luau` (e a mesma propriedade em `Looks/Burn/v1.luau`).
- Qualidade baixa: Esc → Settings → Graphics Mode Manual → nível 1 a 3 e lançar de novo.

## 10. Imagens de referência (`assets/Fireball/reference/`)

`textures_board.png` (todas as texturas tingidas), `stage_1_charge_1..3.png`, `stage_2_projectile.png`, `stage_3_impact_1..3.png`, `stage_4_burn.png` (mock-ups 2D das etapas, feitos com as texturas e a paleta reais: são o alvo a comparar com o jogo, não capturas de tela), `meshes.png`, `animation_keys_side/front/back.png`, `animation_strip.png` (a cada 0,05 s).

## 11. Produção assistida: `/mye-art-production` (ArtPipeline 1.1)

Este documento continua sendo a fonte das regras do projeto. A skill `.claude/skills/mye-art-production/` é o processo que as aplica: estudo de referências, plano, revisão e registro. Ela não traz runtime nem framework próprio; em conflito, vale este documento (`references/PROJECT.md` da skill liga os dois).

- Modos: `audit` (inventário, só leitura), `plan <skill> | <estilo> | <escopo>` (brief e storyboard, sem código), `build`, `review`, `refine`, `record`. `audit`, `plan` e `review` não alteram arquivo de jogo; `build` e `refine` exigem plano aprovado pelo dono. É de invocação explícita.
- Referências, fora do Git e só para leitura: ArtLibrary V7 na pasta `MakeYourEnemy-ArtLibrary` ao lado dos worktrees (ou `MYE_ART_LIBRARY`) e o livro de Toru Yoshida em `Books/` dentro dela (ou `MYE_YOSHIDA_PDF`). Carregamento seletivo: guia do estilo, até 6 candidatos do seletor, 2 a 4 folhas ou páginas por rodada. Nada disso vira asset.
- Vertentes Lightning, Ice e Lava são linguagem visual de Fire, Water e Earth; os elementos do jogo continuam seis.
- Arquivos de trabalho: `docs/art-production/<skill-slug>/` (só texto; capturas e gravações ficam fora do Git). Exemplo: `docs/art-production/fireball/PLAN-V2.md`.
- Conhecimento por estilo (o que as referências ensinam, já decidido para o jogo): `docs/art-production/knowledge/`. Ler só o arquivo do estilo da tarefa.
- A Fireball V1 é baseline não aprovado: a revisão do dono está na V7 (`examples/fireball_v1/REVIEW.md`).
- Fireball V2 (iteração C2): **primeira direção artística aprovada pelo dono no Studio** (2026-11-16), validada
  tecnicamente e ativa na `integration` (V1 preservada para comparação e reversão).
  Registro, ids, parâmetros congelados e validação técnica: `docs/art-production/fireball/V2_STUDIO_RECORD.md`. Técnicas que funcionaram:
  `knowledge/Fire.md`, seção "Fireball V2 no Studio".
- Processo que a V2 validou para uma versão nova de look:
  1. contrato de assets da sessão de arte (`V2_ASSET_CONTRACT.md` + `manifest.json`);
  2. `Looks/<id>/v<n>.luau` com `textures` e `optionalTextures` literais e `strictTextures = true`;
  3. publicação pelo dono, ids em `tools/vfx/ids/<Look>.txt` (`check_assets.py --set-file`, depois `--look`);
  4. avaliação no lab com `compare` e `lookOptions`;
  5. registro;
  6. ativação só em `Config/VfxLooks`, com a versão anterior preservada.
  A aprovação congela a versão: mudança visual = `v<n+1>`.

## 12. Biblioteca de assets, publicação e conferência

**Biblioteca** (`assets/VfxLibrary/`): assets originais reutilizáveis, desenhados por código com o kit `lib/mye_draw.py`. Como usar e como criar um asset novo: `assets/VfxLibrary/README.md`. Lista e estado de cada um: `MANIFEST.json`.

**Regra**: nenhum efeito é avaliado como arte enquanto algo que ele usa estiver sem id ou sem carregar. Com id vazio o jogo desenha uma partícula padrão do Roblox no lugar, ou pula a camada, e a gravação mostra outra coisa. Toda revisão (`review`, `record`) começa pelo relatório do passo 5 colado no registro.

Fluxo, do arquivo ao jogo:

| Passo | Onde | O que fazer |
|---|---|---|
| 1. Gerar | terminal | `D:\Apps\blender.exe --background --python assets/VfxLibrary/generate.py` (ou `-- <nome>` para um só). Falha se um desenho encostar na borda do quadro |
| 2. Ver antes de publicar | navegador / visualizador | `preview/<nome>.png`: todos os desenhos sobre o piso claro da arena e sobre fundo escuro. `preview/<nome>_anim.png`: o flipbook tocando na velocidade real (PNG animado: arrastar para um navegador). Storyboard de uma skill: `assets/<Skill>/v2/storyboard.png` |
| 3. Publicar | Studio | View → Asset Manager → Import (em lote) → escolher os PNG de `assets/VfxLibrary/textures/` (e os da skill). Publicar pelo mesmo criador do jogo (usuário ou grupo), senão não carrega no jogo publicado. Depois: botão direito em cada imagem → Copy Id |
| 4. Configurar os ids | terminal | `python -I -X utf8 tools/vfx/check_assets.py --set FireComet=<id> FlameLick=<id> ...` (aceita o número puro ou `rbxassetid://número`). Vários de uma vez: `--set-file tools/vfx/ids/FireballV2.txt` (linhas `Chave=id`); prontidão por versão: `--look Fireball/v2 Burn/v2`. Grava em `Config/VfxAssets.luau`, único arquivo com ids. Sem argumentos, o mesmo comando lista o que está vazio e o que o jogo desenha no lugar |
| 5. Confirmar o carregamento (esperar alguns minutos depois do envio) | Studio | com o `rojo serve` conectado, colar `tools/vfx/ReportVfxAssets.lua` na Command Bar. Cada asset sai como `LOADED`, `FAILED` (id errado, de outro criador ou moderado) ou `EMPTY`; a última linha é o veredito |
| 6. Durante o Play | Output | com `DevMode` ligado, cada textura que cai no substituto escreve uma vez `[DEBUG][VFX_TEXTURE_FALLBACK] ... texture=<nome>`. Se essa linha aparece, o que está na tela não é a arte |

- O que o repositório consegue conferir sozinho: formato dos ids (spec `Config`), ids vazios ou repetidos, asset da biblioteca sem chave (`check_assets.py`, com `--strict` para falhar se houver algo não publicado). Se o id carrega de verdade só o Studio diz (passo 5).
- Meshes e a prévia de animação não têm id: ficam em `ReplicatedStorage.Assets` (seções 5 e 6) e o relatório do passo 5 diz se estão lá.
- Publicar é sempre do dono: as sessões não têm conta nem credencial, e nunca escrevem um id que não veio dele.
- Estado em 2026-11-16: 0 de 26 ids publicados. A gravação da Fireball V1 foi feita assim; vale para escala, enquadramento e tempo, não para julgar as texturas.
