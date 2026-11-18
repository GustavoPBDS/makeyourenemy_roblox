# Biblioteca elemental V1: backlog de refinamentos artísticos e técnicos

Documento central (2026-11-17), aberto ao fim da produção inicial dos dez kits visuais. **Nada aqui foi resolvido.**
Cada linha aponta o documento original, que continua sendo a fonte (medições, contexto, roteiro). Ao resolver um
item, registrar no documento original e marcar aqui com o commit.

Kits: Fireball V2 (com Burn), Lightning e Fogo Azul (vertentes visuais de Fire), Water com Healing e Gelo (vertente
de Water), Terra e Lava (vertente de Earth), Vento, Luz, Escuridão. Os seis elementos oficiais continuam os mesmos.
Os demonstradores (`*Study`, `WaterStream`, `WaterHeal`) são experimentais e não viram skills sem definição do dono.

**Prioridade:**
- **P1**: afeta a leitura do efeito ou a publicação;
- **P2**: refinamento importante;
- **P3**: melhoria ou confirmação.

**Natureza:** Visual, Performance, Carregamento, Compatibilidade, Bug.

## Bugs
| # | P | Kit | Pendência | Fonte |
|---|---|---|---|---|
| B1 | P1 | Escuridão | Efeitos somem ao mudar o ângulo da câmera. Investigar a orientação das fitas e das Beams, a ordem das camadas (GUI × Beam) e o LOD. | `darkness/STUDY_V1.md` 6 |
| B2 | P2 | Terra | A fumaça de `EarthStudy/A` some com a câmera longe do jogador: LOD, emissão ou visibilidade. | `earth/STUDY_V1.md` 6 (1) |

## Visual
| # | P | Kit | Pendência | Fonte |
|---|---|---|---|---|
| V1 | P1 | Fogo Azul | Abaixo do esperado:<br>- chamas como placas sobrepostas e massas desconectadas;<br>- às vezes lê como água ou gelo.<br>Melhorar continuidade, agressividade, combustão e silhuetas. Rastro sem "sequência de bolinhas". Preservar o azul. | `bluefire/STUDY_V1.md` 6 |
| V2 | P2 | Escuridão | Leitura em ambiente noturno; continuidade, profundidade e presença das massas. | `darkness/STUDY_V1.md` 6 |
| V3 | P2 | Lava | Oito pendências:<br>- identidade própria (hoje parece Terra);<br>- gotas de magma;<br>- viscosidade;<br>- volume do fluxo;<br>- contraste crosta × fissura;<br>- respingos e fumaça;<br>- impactos distintos dos da Terra;<br>- leitura do resfriamento. | `lava/STUDY_V1.md` 6 |
| V4 | P2 | Vento | Legibilidade, principalmente de dia. Transparência e contraste das fitas. Lâminas e correntes sem virar massa sólida. | `wind/STUDY_V1.md` 6 |
| V5 | P3 | Terra | Contraste das rochas em cenário escuro; refinamento dos impactos. | `earth/STUDY_V1.md` 6 (2, 3) |
| V6 | P3 | Gelo | Facetas, fragmentação e brilhos. | `ice/STUDY_V1.md` 6 (2) |
| V7 | P3 | Water / Healing | "Ainda fraco":<br>- H1 discreta no piso claro;<br>- fim da cura com traços retos;<br>- leque do chão parado;<br>- lâminas laterais como penas;<br>- A × B pouco distintos de longe.<br>Registrado antes da aprovação do `head-mid` e da H2: confirmar o que ainda vale. | `water/ITERATION_2.md` 6; `water/V1_STUDIO_RECORD.md` 8 |
| V8 | P3 | Luz | Aprovada artisticamente: **preservar a aparência**. Só o limite conhecido: uma fita reta vista exatamente de ponta colapsa (Beam `FaceCamera`). | `light/STUDY_V1.md` 5 e 6 |

## Performance
| # | P | Kit | Pendência | Fonte |
|---|---|---|---|---|
| F1 | P1 | Todos | Nenhuma medição em celular, em máquina fraca nem no cliente publicado. Validar antes de qualquer uso em combate real. Na Fireball V2, o custo de CPU/GPU não foi medido (teto de 60 FPS). | registros do Studio de cada kit; `DEV_STATUS.md` |
| F2 | P1 | Gelo | `IceStudy/C` ×10 com p95 de 30,9 ms e `PERF_DEGRADATION`. Hipótese: placas (10 por cristal, 18 cristais). Reduzir sob carga alta. | `ice/STUDY_V1.md` 6 (1) |
| F3 | P2 | Lava | FPS mínimo 15 com p95 baixo: picos isolados de causa não isolada. | `lava/STUDY_V1.md` 6 |
| F4 | P2 | Vento, Luz, Escuridão | Reserva compartilhada do `Wind/WindRibbon`:<br>- cada kit esvazia a reserva comum quando a **sua** última execução termina, mesmo com outro kit tocando (perde o reaproveitamento, sem erro);<br>- cada kit usa um teto próprio de reserva (Vento 600, Escuridão 600, Luz 300);<br>- o orçamento de 900 Beams vivas soma os três, então um pode cair para Low pelo custo do outro.<br>Otimizar com um dono único da reserva (contagem global de execuções). | `wind/STUDY_V1.md` 3; `darkness/STUDY_V1.md` 3; `light/STUDY_V1.md` 3 |
| F5 | P3 | Escuridão, Vento | FPS mínimo 26 e 27 em C ×10, com p95 bom: observar junto com F1. | `darkness/STUDY_V1.md` 6; `wind/STUDY_V1.md` 6 |

## Carregamento
| # | P | Kit | Pendência | Fonte |
|---|---|---|---|---|
| C1 | P1 | Todos | Validar no Studio e no cliente publicado o pré-carregamento com tentativas (`client/Vfx/Preload`), que hoje só tem harness. Histórico: falha na primeira busca (`LOAD FAILED` da Healing).<br>2026-11-18 (MCP): `VFX_ASSET_PRELOAD_FAILED` nas texturas da Fireball V2 / Burn nos dois places de teste, variando entre sessões. Hipótese da sessão Gameplay: `PreloadAsync` com strings `rbxassetid://` falha para Image fora do cache, enquanto um `Decal` com a mesma id carrega. Não confirmado se a textura aparece ao desenhar. | `water/V1_STUDIO_RECORD.md` 8; `DEV_STATUS.md`; `studio-validation/2026-11-18-gameplay-mcp.md` 2 |
| C2 | P1 | Terra, Lava | As 7 malhas (`ReplicatedStorage.Assets.Vfx.Earth`) foram importadas à mão e vivem **só no place**, fora do Rojo. Um place novo ou uma cópia sem elas precisa reimportá-las; sem elas os dois kits caem para silhuetas lisas (`VFX_EARTH_NOT_READY`). Conferir antes de publicar. | `earth/STUDY_V1.md` 6; `assets/Publish/EarthIceV1/IMPORT_MESHES.md` |
| C3 | P2 | Vento | Investigar o carregamento das fitas (pendência 2). | `wind/STUDY_V1.md` 6 |

## Compatibilidade
| # | P | Kit | Pendência | Fonte |
|---|---|---|---|---|
| K1 | P2 | Vento, Luz, Escuridão | Compartilham `WindRibbon`. Conferido na integração final: cada Beam reaproveitada recebe de novo textura, comprimento, velocidade, LightEmission, cor e ZOffset do kit que a pega. Ver F4. | este documento, F4 |
| K2 | P3 | Terra, Lava | Malhas e pool compartilhados. As extensões da Lava no kit Earth são opcionais; manter os testes das duas ao mexer no Earth. | `lava/STUDY_V1.md` |
| K3 | P3 | Terra | `Highlight`: limite de 31 por cliente para o jogo todo; o kit usa até 4. Somar com outros sistemas antes de usar em combate. | `earth/STUDY_V1.md` 5 |
| K4 | P3 | Luz | Chave antiga `LightFlash` em `VfxAssets`, vazia e não usada pelo kit. | `light/STUDY_V1.md` 5 |

## Limites das medições
- **Escopo das medições:** C ×10 (B ×10 no Fogo Azul) de cada kit. Uma execução, num computador só (o do dono), no
  Studio.
- **Limpeza residual:** os trechos enviados não a comprovam em Terra, Gelo, Lava, Vento, Luz, Escuridão e Fogo Azul;
  falta a linha de sobras do relatório. Lightning e Water/Healing tiveram sobras zero registradas no Suite.
- **Itens que faltam nos trechos:** a maioria não traz Lua, Beams nem instâncias, então a causa dos picos não foi
  isolada.
- **Harness:** prova ciclo de vida, limpeza, tier e ausência de substitutos; não prova aparência nem tempo. A contagem
  de instâncias do harness concorda com o Studio (Lightning, `lightning/PERFORMANCE.md` 8).
- **Fireball V2:** os itens V1–V6 da integração com o lab não foram confirmados um a um (`PROJECT_HANDOFF.md` 8).
