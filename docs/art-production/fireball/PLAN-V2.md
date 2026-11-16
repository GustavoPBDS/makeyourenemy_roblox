# Fireball V2 — direção artística, storyboard e assets (proposta)

**Candidata atual (2026-11-16, mais recente): a iteração C refinada (C2)** (`ITERATION_C2.md`). Assets de publicação em `assets/Fireball/v2/publish/` (18 imagens + `manifest.json`); contrato técnico para a sessão de integração em `V2_ASSET_CONTRACT.md`. Próxima avaliação: no VFX Lab, no Roblox Studio.

**Candidata anterior: a iteração C** (`ITERATION_C.md`, nesta pasta). Ela cobre todas as fases, não só o voo. Aguarda a avaliação visual do dono; nada foi implementado. Quando autorizada, entra como `Looks/Fireball/v2.luau` no versionamento de looks do MYE VFX Lab (branch `content`, `docs/VFX_LAB_INTEGRATION.md`), sem sistema paralelo.

**Candidata anterior para o corpo da Fireball V2 (2026-11-16): o protótipo de fogo da iteração B**, desenhado em cinco ângulos e mostrado como impostor (`docs/art-production/GENERATION_2.md`, seções 8 a 11). Aguarda a avaliação do dono e não foi implementado.

**Status anterior, em 2026-11-16: direção artística NÃO aprovada pelo dono** (assets com cara de sprite vetorial). Além disso, o teste em perspectiva de `docs/art-production/GENERATION_2.md` reprovou o corpo em voo proposto aqui: um sprite alinhado ao voo some na câmera de quem lança. Este plano fica como registro da proposta anterior; contrato de gameplay, tempos e fluxo de teste continuam válidos, forma e assets não.

**Status anterior: proposta com assets de demonstração produzidos. Build NÃO autorizado.** A Fireball V1 continua no jogo sem alteração; nada em `src/client/Vfx/Looks`, `src/server` ou `Config/Abilities` foi tocado. Escopo: VFX only (animação e áudio fora). Substitui o plano de demonstração de 2026-11-15, que partia das referências erradas e de nenhuma folha aberta.

Ler antes: `docs/art-production/knowledge/Fire.md` (o porquê de cada decisão) e `docs/ART_PIPELINE.md` seções 2 e 12.

## 1. Contrato de gameplay (imutável)
`Config/Abilities.Fireball` + `server/Skills/ExplosiveProjectile` + `server/StatusEffects`: carga 0,45 s → esfera a 70 studs/s por até 70 studs (≤ 1 s) → uma explosão, raio 6, em inimigo ou superfície (`Hit` / `Surface`; `Expired` sem explosão) → queimadura 3 s. Morte na carga cancela. 9 testes em `tests/specs/Fireball.spec.luau`. `[HARNESS]`

## 2. Baseline: o que a V1 real ensina
- A gravação do dono (`fireball_v1/cast_b`, aberta) mostra névoa difusa e clara em volta do personagem e um ponto laranja pequeno indo embora: aparência de partícula padrão do Roblox, sem anel e sem formas recortadas. Coerente com todos os ids vazios em `Config/VfxAssets`. **Não confirmado**: só o place do dono diz se algum id estava preenchido. Conclusão operacional: a gravação não serve para julgar as texturas da V1. `[FOLHA fireball_v1/cast_b]`
- O que ela ensina de verdade: (a) na câmera de jogo o personagem tem cerca de 40 px de altura, então o projétil ocupa 15 a 20 px; só forma grande e chapada sobrevive a isso; (b) o piso da arena é quase branco, e efeito claro e aditivo some nele; (c) a carga é praticamente invisível.
- Defeitos apontados pelo dono na revisão da V1: línguas que parecem gotas repetidas, impacto em estrela radial, queimadura de sprites iguais, falta de coesão no projétil. Todos são tratados abaixo. As poses da animação ficam para outro escopo.

## 3. Referências realmente usadas
| Fonte | Visto | O que entrou no plano |
|---|---|---|
| Yoshida Y-TIME p. 4 | aberta | 1 s = 24 quadros; "no 2" = 12 desenhos por segundo |
| Yoshida Y-F04 p. 21–22 | abertas | corpo único, regiões internas que acompanham a curvatura e cruzam a borda, ciclo de 3 a 4 desenhos |
| FS-12 (folha) | aberta | massa arredondada com poucas regiões internas grandes que mudam de lugar; pedaços soltos |
| FS-13 (folha) | aberta | alongamento na direção do golpe, fitas curvas, impacto de cor chapada e fragmentos |
| FS-12 (clipe @5,7 s, 24 quadros) | medido | ciclo de cerca de 6 desenhos em 0,25 s, cada um bem diferente do anterior |
| FS-09, FS-11 | só as notas | carga junto à palma, alongada e assimétrica |

## 4. Direção
Uma massa de fogo única, desenhada, de quatro tons chapados (contorno vermelho escuro, corpo laranja, regiões internas amarelas, miolo branco quente), que ferve a 12 desenhos por segundo. Em voo vai de cabeça, com 4 a 5 línguas curvas de comprimentos diferentes para trás, soltando pedaços. Explode em lobos desiguais que se soltam um depois do outro e se enrolam. Na queimadura, línguas soltas presas ao corpo do inimigo.
**Não usar**: glow redondo como corpo, rastro reto, anel em toda explosão, sprite radial, mesh `Spikes`, fumaça em voo, camadas aditivas empilhadas.

## 5. Storyboard temporal
Imagem: `assets/Fireball/v2/storyboard.png` (gerada dos próprios assets por `storyboard.py`; fileiras 1 e 2 a 22 px por stud, fileira 3 a 8 px por stud, que é o tamanho na câmera de jogo). `[RENDER]`

| # | Momento | Tempo (servidor) | Asset e quadro | Tamanho (`Size`, studs) | O que se lê |
|---|---|---|---|---|---|
| 1 | Carga, início | 0,10 s | `fire_kindle`, desenho 2 | 4,6 | uma labareda fina na palma, brasas vindo para ela |
| 2 | Carga, fim | 0,35 s | `fire_kindle`, desenho 6 | 4,6 | já é uma bola com línguas |
| 3 | Arremesso | 0,45 s | `fire_comet` | 6,4 | o corpo sai da mão já deitado na direção do voo |
| 4 | Voo | até +1 s | `fire_comet` em loop, 12 por segundo | 6,4 (cabeça ≈ 2,2) | cometa de cabeça, brasas caindo atrás |
| 5 | Impacto | `SkillImpact` | `fire_burst`, desenhos 1–3 | 11 (≈ 1,85 × `blastRadius`) | clarão de miolo branco e massa desigual |
| 6 | Dissipação | +0,25 s | `fire_burst`, desenhos 5–8 | 11 | lobos soltos, ganchos, brasas caindo |
| 7 | Queimadura | 3 s | `flame_lick` em loop, fases sortidas | 2,6 a 5,5 conforme a parte do corpo | línguas presas ao inimigo, que continua legível |

`Expired` (fim do alcance): o cometa encolhe por 0,15 s e some; sem `fire_burst`.

## 6. Assets produzidos (biblioteca `assets/VfxLibrary/`, todos originais, nenhum publicado)
| Asset | Chave em `VfxAssets.Textures` | Formato | Uso |
|---|---|---|---|
| `fire_comet` | `FireComet` | 4×4, loop, 12 por segundo, colorido | corpo em voo |
| `fire_kindle` | `FireKindle` | 4×4, uma vez em 0,45 s, colorido | nascimento na palma |
| `fire_burst` | `FireBlast` | 4×4, uma vez em 0,5 s, colorido | explosão |
| `flame_lick` | `FlameLick` | 4×4, loop, 12 por segundo, colorido | queimadura e chamas soltas |
| `spark_streak` | `SparkStreak` | 2×2 variantes, branco | brasas |

Prévias: `assets/VfxLibrary/preview/<nome>.png` e `<nome>_anim.png`. Conferidas em render, no claro e no escuro. `[RENDER]`

## 7. Implementação proposta (para quando for autorizada; tudo `[INF]`, nada testado no Studio)
Arquivos: só `src/client/Vfx/Looks/Fireball.luau` e `Looks/Burn.luau`, mais um acréscimo pequeno no kit (abaixo). Servidor, `Config/Abilities` e testes não mudam.

| Camada | Emissor |
|---|---|
| Carga: corpo | `texture = "FireKindle"`, `flipbook = { layout = "Grid4x4", mode = "OneShot" }`, emitir 1, `Lifetime = castTime`, `Size` 4,6 constante, `LockedToPart`, `Speed` 0, `LightEmission` 0,15, cor branca |
| Carga: brasas | `SparkStreak`, forma esférica para dentro (como na V1), `Rate` 30, `Orientation = VelocityParallel` |
| Voo: corpo | `texture = "FireComet"`, `Grid4x4`, `Loop`, `FlipbookFramerate` 12, início não aleatório; emitir 1, `Lifetime` = `range / speed` + `ImpactGrace`, `Size` 6,4, `LockedToPart`, `Orientation = VelocityParallel`, `EmissionDirection = Back`, `Speed` 0,05, `LightEmission` 0,15 |
| Voo: brasas | `SparkStreak`, `Rate` 10, para trás, gravidade, `VelocityParallel`, `LightEmission` 1 |
| Voo: luz | `PointLight` como na V1 (só `Medium`+) |
| Impacto: massa | `texture = "FireBlast"`, `OneShot`, emitir 1, `Lifetime` 0,5, `Size` = 1,85 × `blastRadius`, `Rotation` sorteada de 0 a 360 (cada explosão sai diferente), `LightEmission` 0,2 |
| Impacto: clarão | `Glow`, 1 partícula, `Lifetime` 0,08 (2 desenhos), único uso aditivo |
| Impacto: brasas | `SparkStreak`, rajada de 14, em arco para fora da superfície, gravidade forte |
| Impacto: anel | `ShockRing` só quando a normal aponta para cima (chão); nunca no ar nem em `Hit` |
| Queimadura | `texture = "FlameLick"`, `Loop`, 12 por segundo, início aleatório, `Rate` 3 por parte do corpo, `Lifetime` 0,5 a 0,9, `Orientation = FacingCameraWorldUp`, tamanho pela parte |

Acréscimo necessário no kit: o corpo é **uma** partícula de vida longa presa ao projétil. Hoje `Particles.stop` só desliga o emissor e a partícula ficaria na tela até a vida acabar. `Particles.emitter` precisa aceitar um campo `single = true` que faz `stop` chamar `emitter:Clear()`. É a única mudança no kit.

Riscos a conferir primeiro no Studio (em ordem): (1) `VelocityParallel` com velocidade quase nula orienta mesmo a partícula pelo eixo do voo? Se não, usar uma `Beam` curta ou um `BillboardGui` com a folha recortada por script; (2) uma partícula única `LockedToPart` acompanha o projétil sem atraso a 70 studs/s? (3) o flipbook 4×4 colorido fica nítido a 256 px por quadro no tamanho 6,4? Se não, refazer `fire_comet` em 2×2 (512 px, 4 desenhos, o ciclo do livro).

## 8. Teste (quando houver build)
1. `tools/vfx/check_assets.py` sem `EMPTY` nas cinco chaves e `ReportVfxAssets.lua` com `LOADED`: sem isso a sessão de avaliação não começa.
2. `check` do projeto: os 9 testes da Fireball continuam passando.
3. No Studio, mesmo enquadramento e mapa da V1: comparar com `storyboard.png` momento a momento; conferir a fileira de tamanho real; 1 e vários lançadores; nível gráfico baixo; `Workspace.Runtime.Effects` vazio depois.
4. Gate: `references/QUALITY_GATE.md` da skill. Só o dono aprova.

## 9. Decisões que cabem ao dono
1. A direção (seção 4) e os cinco assets: aprovar, ou dizer o que mudar, olhando as prévias e o storyboard.
2. Publicar os cinco PNG (seção 12 do `ART_PIPELINE.md`) para o primeiro teste no Studio.
3. Autorizar o build da V2 e a pequena mudança no kit.
4. Animação: `plan Fireball | Fire | Animation` para a pose da mão junto à cabeça.
