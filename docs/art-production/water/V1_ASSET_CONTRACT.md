# Water — biblioteca de texturas V1 e kit experimental (contrato)

Branch `content`, 2026-11-16. Origem: iteração 2 aprovada **preliminarmente** pelo dono, com os ajustes pontuais da
"2b" (seção 2). A aprovação artística definitiva acontece no Roblox Studio (`docs/VFX_LAB.md` seção 12).
**Não é skill:** nenhum dano, cura, alcance, cooldown ou raridade. Os demonstradores só desenham.

## 1. Escolhas do dono
| Preset | Uso | Papel no kit |
|---|---|---|
| A | ataques finos e concentrados | preservado (`WaterStream/A`) |
| **B** | **configuração principal do demonstrador ofensivo** | padrão de `WaterStream` |
| C | ataques volumosos (uma onda poderosa futura poderá exigir estrutura própria) | preservado (`WaterStream/C`) |
| H1 | efeitos restauradores discretos | preservado (`WaterHeal/H1`) |
| **H2** | **configuração principal do demonstrador de cura** | padrão de `WaterHeal`, com o reflexo final |

## 2. Ajustes pontuais (2b), sem nova rodada de renders
Todos em `assets/VfxLibrary/prototypes/water/water2_art.py`, salvo a cabeça (no kit):

| Pedido do dono | O que mudou |
|---|---|
| Borda circular na cabeça parecendo boca de tubo | O anel virou **meio arco**: um `Beam` curvo (`WaterCurl`) cujas pontas saem dos dois lados da cabeça e curvam para a frente e para cima. Nunca fecha (teste: as pontas ficam afastadas). |
| Penas e cristais nas lâminas do impacto | Os 6 riscos longos e paralelos viraram 2, curtos e espalhados. |
| Respingos do chão parados por muitos quadros | O colapso começa aos 30% (antes, 42%), com curva que muda a cada quadro. Os jatos se abrem para fora, encurtam até 5% e os dedos caem inteiros. As 16 células de `WaterJets` são todas diferentes. |
| Contraste à noite sem neon | A borda clara de cima ficou mais grossa (1,7 a 4,1 px). A borda quebrada de baixo passou do tom de película ao tom de borda. No jogo: sem iluminação (`LightInfluence 0`), sem `LightEmission`, `Brightness` 1,3 à noite (`WaterPresets.Common.night`). |
| Preservar impacto → escorrimento → poça → dissipação | A sequência ficou igual. Agora uma corrente que não pode desenhar os escorridos ainda chega à poça no tempo da queda. |
| H2: reflexo luminoso que percorre a água e o personagem | Textura nova `HealGlint`: núcleo fino claro, halo ciano, pontas afinando, sem bola de brilho. Uma `Trail` curta sobe uma volta e um quarto em volta do personagem. Começa em 2,0 s e dura 0,55 s. A partir de Medium, uma `PointLight` suave acompanha (brilho máximo 0,8, alcance 7). |
| Pontas retas das correntes de cura | A cauda do desenho agora dobra e termina numa conta redonda. No kit, no fim da vida a cabeça gira mais fechado e sobe, e a ponta vira gancho. |

## 3. Biblioteca (22 imagens, `assets/Water/v1/publish/`)
Uma biblioteca para qualquer look de Water: A/B/C e H1/H2 dividem as imagens, e só largura, transparência, cor e
quantidade mudam nos presets (`src/client/Vfx/Water/WaterPresets.luau`). Cores no arquivo, com alfa direto;
`Color` branco, exceto as contas da cura, que reaproveitam `WaterDropRound` tingida de turquesa. Detalhes por
imagem (modo, uso, quem usa): `assets/Water/v1/publish/manifest.json`. Prancha: `assets/Water/v1/preview_board.png`.

| Chave (`Config/VfxAssets.Textures`) | Tamanho | Instância / modo | Usada por |
|---|---|---|---|
| `WaterFlow1..4` | 1024×192 | `Trail` do corpo, `Stretch`, U 0 = cabeça; trocadas a 12/s. Também nos escorridos da parede | A B C |
| `WaterFilm` | 1024×128 | `Trail` da película em órbita | A B C (não em Low) |
| `WaterCurl` | 512×128 | `Beam` `Wrap` com `TextureSpeed`: meio arco da cabeça e enrolamento na mão | A B C |
| `WaterCrest` | 1024×224 | `Beam` `FaceCamera = false`: crista sobre a corrente | C |
| `WaterSheet1..3` | 512×160 | `Beam` das lâminas do impacto: inteira → fendas → rasgada, trocadas pela idade (0,14 s e 0,26 s) | A B C |
| `WaterJets` | 1024² (4×4 de 256) | partícula `OneShot`. No contato, `VelocityParallel` ao longo do fluxo refletido; no chão, `FacingCameraWorldUp`. Base dos jatos a 87,7% da altura da célula | A B C |
| `WaterPuddle` | 1024² (4×4) | partícula deitada (`VelocityPerpendicular`), `OneShot` | A B C |
| `WaterDropMoving` / `WaterDropRound` / `WaterPiece` | 128² | partículas com gravidade | todos / `Round` também na cura |
| `WaterFoam` | 256² | partícula na cabeça | A B C (não em Low) |
| `HealFlow1..4` | 1024×128 | `Trail` das correntes de cura, trocadas a 12/s | H1 H2 |
| `HealPuddle` | 1024² (4×4) | partícula deitada aos pés | H1 H2 |
| `HealGlint` | 256×64 | `Trail` curta do reflexo final | H2 |

**Atlas (avaliado):** `Trail` e `Beam` não recortam parte de uma imagem, então as fitas e as lâminas precisam de
arquivos próprios. As partículas animadas já são atlas 4×4 (`Grid4x4`). Juntar as três gotas num 2×2 com
`FlipbookMode Random` economizaria 2 uploads, mas o sorteio por partícula não foi visto no Studio e misturaria a gota
rápida (`VelocityParallel`) com as outras. Ficam separadas, e o assunto fica como teste de laboratório. **Reuso:** o
jogo de 4 desenhos do corpo serve às três larguras; o corpo da cura é um só para H1 e H2.

**Cópias invertidas** (`publish/reference/*_reversed.png`): só se a fita aparecer de trás para a frente no Studio.
Nesse caso, publicar a invertida na **mesma chave**.

## 4. Kit (`src/client/Vfx/Water/`) e demonstradores
| Módulo | Papel |
|---|---|
| `init` (`Vfx.Water`) | API: `current`, `heal`, `preset`, `tune` / `reset`, `forceTier`, `missing`, `duration` |
| `WaterPresets` | todos os números artísticos (A/B/C, H1/H2, regras de qualidade, noite); nunca editado por código |
| `WaterCommon` | prontidão das texturas (`VFX_WATER_NOT_READY` uma vez por etapa, sem substituto), suportes, `Beam` padrão, noite |
| `WaterCurrent` | formação na mão, corpo (`Trail`), frente da massa (`head.mode` off / reduced / intermediate: nariz de fitas `WaterCurl` e, no intermediate, 2 gotas `WaterDropRound` pequenas; `integration`, 2026-11-17), película, meio arco, espuma, gotas, crista (C), raycast, impacto |
| `WaterSplash` | lâminas ao longo da superfície, jatos refletidos, escorridos, jatos e poça no chão, gotas |
| `WaterHealing` | correntes que chegam pelo chão e envolvem sem hélice (nunca dentro do corpo), onda baixa (H2), poça, contas, reflexo final |

Demonstradores no registro (lab): `Effects/WaterStream.luau` (`WaterStream/A|B|C`) e `Effects/WaterHeal.luau`
(`WaterHeal/H1|H2`), sem `ability`. Um look oficial futuro (por exemplo `Looks/HealingWave/v1`) chamaria o kit com o
preset escolhido e os números da skill definidos pelo dono.

**Parâmetros por preset** (todos ajustáveis por `tune` e por `ctx.water`):
- volume: `width`, `lag`, `taper`, `breathe`, `impact.scale`;
- largura: `width`, `film.width`, `lip.width`;
- trajetória: `arc`, `curve`, `sway`, `heave`;
- velocidade: `speed` (só do demonstrador), `breatheRate`, `film.turnsPerSecond`;
- cores: `color`, `transparency`, `dropColor`;
- reflexos: `film.*`, `glint*`;
- fragmentação: `drops.*`, `impact.sheets`, `impact.thrown`, `impact.floorDrops`, `impact.runs`.

**Qualidade** (`WaterPresets.Common.quality`, tier de `Vfx/Quality` ou `Water.forceTier`):

| Tier | O que muda |
|---|---|
| Low | sem película nem espuma; metade das lâminas; 1 escorrido; sem luz |
| Medium | 75% das lâminas; 2 escorridos; luz do reflexo |
| High | tudo |

As taxas e rajadas de partículas também seguem `GameConfig.Vfx.Quality`, pelo `Particles`.

**Limpeza:** tudo vive num `Scope` por chamada (suportes, `Trail`s, `Beam`s, emissores, luz, conexões, tarefas). A
chamada devolve `stop` (interrupção: remove tudo na hora) e a duração, e o `Scope` remove tudo sozinho no fim
(garantia rígida).

## 5. Interpretações técnicas a conferir no Studio
Isto é técnica, não decisão artística:
- **Orientação das fitas:** a cabeça fica em U 0 e a `Trail` é presa à cabeça. Se a fita aparecer invertida, usar as
  cópias `_reversed`.
- **Jatos `VelocityParallel`:** a partícula nasce com velocidade mínima na direção do jato. Se a folha aparecer girada
  90°, `Water.tune("B", { impact = { jetRotation = 90 } })` (ou −90).
- **Meio arco:** a curva do `Beam` vai na direção do eixo X dos anexos (frente e cima da cabeça). Ver de lado e de
  frente.
- **Lâminas:** cada `Beam` é voltado para a câmera, com raiz no contato e ponta ao longo da superfície. De lado, a
  lâmina pode afinar.
- **Ordem de desenho:** fitas, `Beam`s e partículas translúcidas se sobrepõem sem ordenação garantida. Isolar camadas
  com `tune` (`film = { transparency = 1 }` etc.).
