# Make Your Enemy! — Handoff

Atualizado em 2026-11-16. Jogo Roblox em Luau, sincronizado por Rojo.
Regras de trabalho: `CLAUDE.md`. Como o código funciona: `docs/ARCHITECTURE.md`. Estado por parte: `docs/DEV_STATUS.md`. Ferramentas: `docs/TOOLKIT.md`.
**Pastas (2026-11-19):** o projeto foi migrado da área de trabalho para `D:\MYE` (main, Gameplay, Content, Integration, ArtLibrary, ArtReview, Backups, Notas). Detalhes e portas do Rojo em `docs/WORKFLOW.md` seção 1.

**Aviso principal:** quem escreve este código não tem acesso ao Studio do jogo publicado. O que existe daqui é: testes automáticos da lógica do servidor num Roblox falso (`tests/`), scanner estático, `rojo build` e, desde 2026-11-18, o MCP oficial do Studio num place de teste (testar2 para a sessão Gameplay; sem DataStore). O que foi visto no Studio é o que o usuário relatou ou o que está registrado em `docs/studio-validation/` (`docs/DEV_STATUS.md`). Particularidades do MCP: `docs/TOOLKIT.md` seção 4.

## 1. Ciclo do jogo

Obter itens → ir ao Boss Gate na FrozenForest → montar o boss (1 a 3 itens + corpo) → lutar na arena pública com quem quiser entrar → moedas e drops individuais.

## 2. Onde está cada coisa

Módulos, remotes, fluxos, invariantes e pontos de integração: `docs/ARCHITECTURE.md`.
Índice gerado do código real: `.tools\lune\lune.exe run tools/dev/scan map`.

## 3. Arena pública

Um boss por servidor. Estados em `ArenaService`:

`IDLE` → `RESERVED` (alguém montando o boss) → `STARTING` (teleporte e criação) → `ACTIVE` → `CLEANUP` → `IDLE`

- **Portão (E, ProximityPrompt criado pelo servidor em `GameConfig.Arena.GatePath`):**
  - `ACTIVE`: teletransporta para a arena.
  - `IDLE` sem fila: reserva a arena e abre o criador (o jogador continua na floresta).
  - Qualquer outro caso: entra no fim da fila.
- **Invocar:** só quem tem a reserva. O servidor valida seleção e posse, teletransporta o criador, cria o boss em `BossSpawn` e espera `StartDelay` antes de ele agir.
- **Participante:** jogador que o servidor colocou na arena (portão ou invocação), vivo, dentro de `Radius` do marcador `Center` e sem bloqueio de morte no encontro atual. Estar fisicamente na arena não basta. Só participantes são alvo, causam dano, contam na escala e podem receber drops. O acesso acaba em morte, personagem novo, "Voltar ao HUB" e saída do servidor; para voltar, só pelo portão.
- **Dados carregando:** quem ainda não tem o perfil carregado recebe o aviso "Your data is still loading" no portão e não reserva, não entra na fila nem na luta.
- **Voltar ao HUB:** botão na HUD, validado no servidor, leva ao SpawnLocation.
- **Arena vazia** por `EmptyTimeout`: encontro cancelado, sem recompensa.
- **Arena física:** `Workspace.GameWorld.Arena` com as Parts `Center`, `PlayerSpawn`, `BossSpawn`.

## 4. Fila FIFO

- Um pedido por jogador, sempre no fim. Quem já invocou volta para o fim.
- Entra pela HUD (botão "Request a turn", só na arena) ou pelo portão quando não dá para invocar na hora.
- Quando a arena fica `IDLE`, o primeiro da fila recebe a reserva: o criador abre para ele e ele tem `ReserveTimeout` (60 s).
- Fechar o criador, expirar ou desconectar passa a vez automaticamente.
- Nada nessa parte faz yield, então reserva e confirmação são atômicas.

## 5. Drops de 5%

- Cada dano soma `vida removida ÷ HP máximo naquele momento` à fração do jogador (por UserId). Overkill não conta.
- Na vitória, recebe quem tem fração ≥ `RewardMinShare` (0,05) e ainda está no servidor, mesmo morto, no HUB ou em bloqueio de retorno.
- Cada jogador rola os próprios drops com as chances de `RewardConfig`.
- Limitação: com mais de 20 jogadores contribuindo igual, ninguém atinge 5%.

## 6. Escalonamento

`multiplicador = min(teto, 1 + PorPoder × (poder total − 1) ^ expoente)`, para vida e para dano (`GameConfig.Arena.Scaling`).

- Aplicado no mesmo passo em que alguém vira participante. Mudança de HP máximo preserva a porcentagem de vida.
- Quem saiu conta por `LeaveGrace` (20 s); quem não causa dano há `IdleAfter` (60 s) conta `IdleWeight` (0,3).
- `EncounterScaling.getPlayerPower` devolve 1 para todos: o boss escala só pela quantidade. Quando existirem atributos, calcular ali o poder real do jogador com dados do servidor.

## 7. Morte e respawn

- Morte fora da arena: respawn normal.
- Morte de participante durante encontro `ACTIVE`: renasce perto do portão da floresta (`GateRespawnOffset`), fica `DeathReturnCooldown` (20 s) sem poder reentrar naquele encontro pelo portão, e mantém a fração de dano.
- Derrota do grupo: `WipeCheckDelay` (3 s) depois de uma morte, se não há ninguém vivo na arena, o encontro termina sem drops e a fila avança.
- O bloqueio é por UserId e por id de encontro: sobrevive a reset e a sair e voltar ao servidor, e mover o personagem para dentro da arena não o contorna.

## 8. Pendente no Studio (TESTE MANUAL)

Rodados via MCP em 2026-11-18 (`docs/studio-validation/2026-11-18-gameplay-mcp.md`): A2 e a abertura do A1; S1 a S3 e o bloqueio do S4 (pelo remote); P1, P3, P4 e o "+50 XP" do P2. Continuam pendentes: o resto do A1, A3 a A5, a mensagem e a persistência do S4, S5, a subida de nível e a persistência do P2, P5.
Missões e persistência normal solo (resgate, resgate duplicado, salvar, sair e entrar) passaram via MCP no universo de teste com DataStore (`docs/studio-validation/2026-11-18-quests-persistence-mcp.md`). Multiplayer, migração real, lock entre servidores e dados corrompidos continuam pendentes.

Casos extremos da arena ainda não validados um a um (o fluxo principal já foi):
1. Fila: fechar o criador passa a vez; desconectar com a reserva não trava; reserva expira em 60 s.
2. Contribuição: quem causa menos de 5% não recebe; quem causa mais recebe mesmo estando no HUB.
3. Morte: aviso com segundos ao tentar voltar; voltar após 20 s; ponto de respawn do portão cai em chão livre.
4. Todos mortos: derrota em cerca de 3 s, sem drops. Todos saem sem morrer: boss some após 30 s.
5. Invocador sai durante a criação do boss: arena livre de novo em cerca de 35 s.

Fireball V1 (servidor passa no harness; nada do cliente rodou; assets vistos só em renders). Guia e importação: `docs/ART_PIPELINE.md`. Nenhum remote novo.
- F1. Sem importar nada: na janela Skills a Fireball aparece como "Fire · Common · Unlocked" e "How to get: Starter skill", em perfil novo e em perfil antigo. Equipar no Z e apertar Z fora de luta: o personagem vira para a mira, a carga cresce na mão por cerca de 0,45 s, a esfera voa e explode numa parede ou árvore; mirando para o vazio ela apaga sem explodir a 70 studs. Cooldown de 6 s na barra.
- F2. Em luta: acertar o boss mostra "-40" e depois seis "-4" em 3 s, com chamas pequenas no boss que enfraquecem e somem; o boss e os avisos de ataque continuam legíveis. Errar não causa dano; explodir numa superfície colada ao boss causa.
- F3. Animação: colar `tools/animations/BuildFireballCast.lua` na Command Bar (modo Edit) e dar Play: o arremesso toca (avatar R15), a esfera sai da mão no instante do arremesso, e dá para lançar correndo sem as pernas travarem. Comparar com `assets/Fireball/reference/animation_strip.png`.
- F4. Assets: importar as 7 texturas e as 3 meshes e preencher `Config/VfxAssets` (`docs/ART_PIPELINE.md` seção 6). Comparar com `assets/Fireball/reference/stage_*.png`: chamas com a ponta para trás no projétil e para fora na explosão, anel deitado na superfície atingida, nada virando mancha branca.
- F5. Dois jogadores lançando ao mesmo tempo: cada um vê as duas esferas e as duas explosões. Morrer durante a carga cancela o arremesso. Depois da luta, `Workspace.Runtime.Effects` (cliente) fica vazio e não sobra partícula na mão nem no boss. Com gráficos em nível 1 a 3, menos partículas e sem luzes.

MYE VFX Lab V1: aprovado no Studio em 2026-11-16 (`docs/VFX_LAB.md`). Falta confirmar só a correção do F7:
- L7. Com uma caixa de texto focada (clicar no relatório) e depois com a interface oculta: F7 alterna esconder/mostrar; oculta, só o botão "Show UI (F7)" fica no canto (clicável) e ele some durante a captura (F6); ao reexibir, seleção, configurações e relatório estão como antes; Return & exit devolve a HUD do jogo.

Integração ArtPipeline × VFX Lab (branch `integration`, worktree `MakeYourEnemy-Integration`; harness 284 testes; nada visto no Studio). `rojo serve` **nessa** worktree e reiniciá-lo (módulos novos; nenhum remote novo). Lab na visão Client (`docs/VFX_LAB.md`).
- V1. Jogo normal: Fireball no Z igual a antes (F1/F2): carga, voo, explosão, queimadura; nenhum aviso `VFX_LOOK_*` no Output; luta normal (acerto, Energy Blast, telegraph) sem diferença.
- V2. Lab: `list()` mostra `Fireball/v1` com "v1 [active, approved]"; `play("Fireball/v1")` com `distance = 20`: carga na mão, esfera, explosão no alvo e queimadura; `report()` sem `EFFECT_LEFTOVER` nem `EFFECT_LEFTOVER_ATTACHED`, com `ASSET_KEY_EMPTY` listando as 7 chaves (esperado: nada publicado).
- V3. `stop()` (F8) no meio da queimadura: chamas somem do alvo na hora; `set({ scenario = "Closed", targetMode = "None" })` + `play`: a esfera explode na parede (Surface) em vez de apagar.
- V4. A/B: `compare("Fireball/v1", "Fireball/v1", "simultaneous")` mostra duas esferas lado a lado (±6 studs) sem carga na mão; quando a v2 existir, o mesmo com `Fireball/v2` (rótulo `[experimental]`).
- V5. Impostor (técnico, assets provisórios): importar `tools/vfxlab/impostor_probe/out/PROBE_flight_atlas5_128.png` num place de teste e seguir o README da pasta (linha certa por câmera, âncora, giro, troca só com o desenho, sem quadro em branco, oclusão, limpeza). Repetir com as folhas de 256 px (`"7"` e `"5x256"`); opcionalmente com as folhas reais da C2 (`assets/Fireball/v2/publish/FireballV2Flight*.png`), ainda como teste técnico.
- V6. Custo: `impostorProbe` + `preset(20)` + `loop()` 30 s, depois `preset(50)`: `report()` sem sobras, `impostor (measured)` com `still active 0`; anotar ms/frame, p95 e memória.

Fireball V2 (mesma worktree; `docs/VFX_LAB.md` seção 11). **Direção artística aprovada pelo dono no Studio em 2026-11-16**; 18 ids publicados em `Config/VfxAssets`; **V2 ativa na `integration`** (`234af73`), V1 aprovada para comparação e reversão. **Validação técnica aprovada para a configuração padrão** (R0–R4, R7, R8; resultados e limitações em `docs/art-production/fireball/V2_STUDIO_RECORD.md` seção 4). R6 (qualidade Low) aprovado; Z1–Z9 aprovados pelo dono (combate normal, `DevMode` desligado). Integração na `main` em `docs/VFX_LAB_INTEGRATION.md` 11.10. Produção paralela seguinte (Lightning × Water): `docs/WORKFLOW.md` seção 8. Os itens abaixo detalham o que olhar; os que não foram vistos continuam valendo.
- W1–W2. Feitos: sem textura nada é desenhado (harness); publicação e ids aplicados.
- Z. **Feito e aprovado pelo dono (2026-11-16).** **V2 no combate normal com `DevMode` desligado** (depois da ativação; worktree `integration`). Preparar: parar outro `rojo serve` e rodar `D:\rojo\rojo.exe serve` em `MakeYourEnemy-Integration`; conectar o plugin; em `src/shared/Config/GameConfig.luau` trocar só `DevMode = true` por `false` e salvar (**não commitar**); no Explorer conferir `ReplicatedStorage.Shared.Config.VfxLooks` com `active = "v2"` e `GameConfig` com `DevMode = false`.
  - Z1. Play (sem o lab): Output sem `VFX_LOOK_UNAPPROVED`, `VFX_LOOK_MISSING` nem `VFX_LOOK_NOT_READY`. Energy Blast não aparece (esperado sem DevMode).
  - Z2. Skills: Fireball no Z. Fora de luta: carga na palma (~0,45 s), resíduo na mão quando a bola sai, voo com as duas fitas em hélice e fragmentos, explosão V2 numa parede ou árvore; mirando para o vazio, some a 70 studs sem explosão. Cooldown de 6 s.
  - Z3. Luta (Boss Gate): acerto mostra "-40" e seis "-4" em 3 s; fogo preso no ponto atingido, encolhendo, e o fim curto quando a queimadura acaba; telegraph e boss legíveis. Errar não causa dano.
  - Z4. Câmera de jogo girando em volta durante o voo: troca de ângulo sem quadro em branco nem sprite cortado.
  - Z5. Morrer durante a carga: nada fica na mão (sem resíduo).
  - Z6. Depois da luta: `Workspace.Runtime.Effects` (visão Client) vazio; buscar `FireballV2` no Explorer: nada no personagem nem no boss.
  - Z7. Gráficos manuais 1–3: sem luzes nem fragmentos; voltar ao automático.
  - Z8. Opcional: Test → 2 clientes, os dois lançando ao mesmo tempo; cada um vê as duas esferas e as duas explosões.
  - Z9. Lab (`tools/vfxlab/MYEVfxLab.lua`, visão Client): `list()` mostra `Fireball/v2 [active, approved]` e `Fireball/v1 [approved]`; `compare("Fireball/v1", "Fireball/v2", "simultaneous")` funciona; `stopLab()`.
  - Ao terminar: voltar `DevMode = true` e conferir `git status` limpo na worktree `integration`. Reverter a V2 a qualquer momento: `active = "v1"` nas duas linhas de `Config/VfxLooks`.
- W3. `play("Fireball/v2")` com `camera = "Gameplay"`, `"Side"`, `"Front"`: carga na palma (acelera), resíduo na liberação, lançamento e voo, fitas em S, fragmentos ficando para trás, explosão de frente para quem lança, fogo preso no alvo encolhendo e o fim (cerca de 0,4 s) quando a queimadura acaba. Sem quadro em branco ao trocar de linha.
- W4. A/B: `compare("Fireball/v1", "Fireball/v2", "simultaneous")` e `"sequential"`; de dia e de noite (`lighting`).
- W5. Linhas e histerese: `camera = "Free"` girando devagar; `lookOptions("Fireball/v2", { rows = "7" })`; `{ compact = true }`; `{ hysteresis = 2 }` e `{ hysteresis = 12 }`; voltar com `lookOptions("Fireball/v2", nil)`.
- W6. Impactos: alvo (Hit); `set({ scenario = "Closed", targetMode = "None" })` (parede); câmera dos dois lados da parede: a imagem espelha (anotar se o lado está certo); `set({ targetMode = "None", pitch = 20 })` (chão: vista frontal em pé, limitação conhecida).
- W7. Oclusão e ordem: sala fechada com alvo, o sprite some atrás do alvo e das paredes; comparar `{ alwaysOnTop = true }`; isolar `{ trails = false }`, `{ fragments = false }` e ver de lado se a fita passa por cima ou por baixo da bola; conferir a ponta nova da fita na bola (senão, `FireballV2TrailReversed.png`).
- W8. Estresse e limpeza: `preset(20)` + `loop()` 30 s, `stop()`, `report()` sem `EFFECT_LEFTOVER*`, `impostor (measured)` com `still active 0`; depois `preset(50)`. `stop()` (F8) no meio da queimadura limpa o alvo na hora.
- W9. Qualidade Low (gráficos 1–3): voo pelo atlas compacto, sem fragmentos nem luzes.

Owner Administration V1 (servidor passa no harness; o painel nunca rodou). `OwnerUserId` já preenchido em `src/server/Admin/AdminConfig.luau`. Reiniciar o `rojo serve` antes (remote novo `AdminRequest`).
- A1. Com o seu UserId configurado, F4 abre o Owner Panel; com `OwnerUserId = 0` (ou num segundo jogador de teste) F4 não faz nada. Conferir que o F4 não é capturado pelo Studio durante o Play.
- A2. Aba Progression: "Set level" 60 muda o painel de nível e libera os slots C e V na janela Skills; "Set level" 1 volta a bloqueá-los.
- A3. Aba Inventory: "Add coins" 100 atualiza o painel (a HUD de moedas só atualiza na próxima recompensa); "Set coins" pede um segundo clique. Aba Player: "Save now" responde "save confirmed"; sair e entrar mantém o valor.
- A4. Aba Quests: "Complete quest" na Test Trial acende o indicador vermelho no botão Skills; resgatar; "Reset quest" zera o progresso e a missão aparece com a recompensa como já recebida.
- A5. Aba Arena durante uma luta: estado, boss e participantes aparecem; "End current encounter" remove o boss sem recompensa e a fila anda. Aba Player: os teleportes funcionam e, depois de "Teleport to HUB", só o portão devolve a entrada na luta.

Notification System V1 (contagem passa no harness; a parte visual nunca rodou). Sem remote novo.
- N1. Concluir a missão de teste (Q1 a Q3): aparece um círculo vermelho com "1" no canto do botão Skills. Abrir e fechar a janela não o apaga.
- N2. Na janela Skills: ponto vermelho na linha do Energy Blast; sem skill escolhida, aparece "Rewards waiting: 1" com a missão e o botão.
- N3. Resgatar: o círculo e o ponto somem. Sair e entrar sem resgatar: o círculo volta sozinho.

Quest System V1. Confirmado no Studio em 2026-11-15: Q1, Q2 e Q3 (progresso de combate, etapas sequenciais, revelação de objetivos, interação com o objeto de teste). Faltam Q4 e Q5. Remotes `GetQuests`, `QuestAction`, `QuestUpdate`: exigem o `rojo serve` reiniciado.
- Q1. Janela Skills, escolher Energy Blast: abaixo da descrição aparece "Quest: Test Trial (In progress)" com a etapa 1 e a etapa 2 como "???".
- Q2. Equipar o Energy Blast, lutar e acertar o boss com ele: o contador "Deal damage with Energy Blast" sobe (a janela atualiza em cerca de 1 s) e para em 100. Vencer o boss marca "Defeat a boss" e revela a etapa 2.
- Q3. Durante o Play, com a visão no servidor, colar `tools/diagnostics/QuestTestObjects.lua` na Command Bar: aparece um pilar amarelo. Perto dele surge o prompt com a tecla E; apertar conclui a missão (aviso "Quest complete"). De longe o prompt não aparece.
- Q4. Na janela Skills, botão "Claim reward": aviso de resgate, o botão some e o estado vira "Completed". Sair e entrar: continua resgatada, sem botão.
- Q5. Repetir Q2 antes de vencer o boss, sair e entrar: o contador de dano volta com o valor salvo (depois do autosave de 2 min ou de uma vitória).

Skill System V1 (servidor passa no harness; cliente e interface nunca rodaram). Remote novo `EquipSkill`: reiniciar o `rojo serve` antes.
- S1. Q dá o Dash; Z, X, C, V sem nada equipado não fazem nada; E só aciona o portão.
- S2. Botão "Skills" na HUD abre a janela: Energy Blast aparece como skill de teste; escolher e clicar no slot Z equipa; a barra de baixo mostra "Blast" no Z; apertar Z dispara e mostra o cooldown. Slots C e V aparecem bloqueados com "level 30" e "level 60".
- S3. Mover o Energy Blast do Z para o X logo após usar: o cooldown continua. Remover do slot: a tecla para de funcionar.
- S4. Dentro de uma luta, tentar trocar o loadout: aviso "You can't change skills during a battle." Sair e entrar no jogo: o loadout continua.
- S5. No celular: botões de toque para ATK, Dash e para o slot ocupado, sem sobreposição com o pulo.

Progression V1 (passa no harness; falta ver no Studio):
- P1. Ao entrar: painel no canto superior esquerdo mostra "Lv 1 · Early Game" e a barra "0 / 100 XP"; clicar na barra abre os sete atributos (100, 0.01%, +0%, 0%, 16, 5%, 100%).
- P2. Vencer um boss com ≥ 5%: o aviso mostra "+50 XP" e a barra anda; ao completar 100 XP aparece "Level 2!" e a barra recomeça com o excedente. Sair e entrar: nível e XP continuam.
- P3. Levar dano e esperar: a vida quase não volta (0,01 por segundo com 100 de vida). Se voltar cerca de 1 por segundo, a regeneração padrão do Roblox não foi removida.
- P4. Atacar várias vezes: a maioria dos golpes tira 10; cerca de 1 em 20 tira 20 (crítico). Velocidade e dashes iguais a antes.
- P5. Com dois jogadores: quem causa menos de 5% não ganha XP; ninguém ganha XP em derrota.

Correções de 2026-11-14 (passam no harness; falta ver no Studio):
6. Teclas: Q dá o Dash Strike, Z dá o Energy Blast, E só aciona o portão (nenhuma habilidade dispara com E). No celular, os botões "Dash" e "Blast" continuam funcionando.
7. Com 2+ jogadores: entrada pelo portão, invocação, "Voltar ao HUB" e volta após os 20 s continuam funcionando; a HUD da arena some para quem morre ou sai.
8. Entrar no servidor e acionar o portão imediatamente: aparece o aviso de dados carregando (só visível se o DataStore demorar).

Persistência nova (session lock, V2, salvamento híbrido): só harness até agora. Roteiro com DataStore e servidores reais em `docs/PERSISTENCE.md` seção 6 (9 passos, em place de teste, nunca com dados reais de jogadores).

Verificações pedidas pela auditoria (`docs/audits/2026-11-14-baseline.md`):
9. `Workspace.PlayerCharacterDestroyBehavior` está `Enabled`? (MYE-003)
10. Derrubar o boss para fora do mapa: o encontro termina sozinho? (MYE-012)
11. Primeira execução de `tools/diagnostics/MYEDiagnostics.lua` (procedimento em `docs/TOOLKIT.md` seção 4): roda sem erro no servidor e no cliente? Cinco batalhas seguidas sem anomalia?
12. Custo de renderização do portão e das árvores em celular (MYE-019).

## 9. Futuro (nada implementado)

Direção de progressão, conteúdo e o que está fora de escopo: `docs/GAME_DESIGN_V2.md` (normativo desde 2026-11-18). O que o V1 já faz e o que o V2 substitui: `docs/GAME_DESIGN.md`. Fases, dependências e divisão Desktop × CLI: `docs/design-v2/PLAN.md`.
Onde cada sistema se encaixa: `docs/ARCHITECTURE.md` seção 9.

**Tutorial solo (não iniciado):** primeira entrada nasce na FrozenForest diante do portão; primeiro boss sozinho em arena isolada; vencer desbloqueia o respawn permanente no HUB. Já existe: cada encontro tem `id` e `kind` (hoje só `Public`) e os alvos do boss vêm de uma função por encontro. Falta: segundo tipo de encontro, arena própria, flag persistente, regra de respawn.

Servidores VIP usam o recurso nativo do Roblox (nenhuma lógica própria).

## 10. Próximas prioridades recomendadas

**Desde 2026-11-18 (Game Design V2):** gameplay funcional primeiro; mapa, modelos, HUD, animações e arte ficam para depois.
1. **Fase 1 do V2 concluída em 2026-11-18** (perfil V3, recursos empilháveis, substats, Passive Loadout, marcos decrescentes, reroll com C1/C2/S2, janela Skills provisória): `docs/design-v2/PHASE1_COMPLETION.md`. Contrato: `docs/design-v2/PHASE1_CONTRACT.md`. Próxima: Fase 2 (Mastery elemental, fatos de combate e curva de XP). Decisões do dono em `GAME_DESIGN_V2.md` §22; contrato **congelado** em 2026-11-19 com A1–A4 (`docs/design-v2/PHASE2_CONTRACT.md` seção 11). E-A, X-A, M-A e M-B integrados em 2026-11-19 (perfil **V4**; Mastery ligada aos fatos reais, só trilha de teste em DevMode; validação MCP em `docs/studio-validation/2026-11-19-mastery-mb-v4-mcp.md`). UI provisória da Mastery, F2 (Proposta A) e suavização 50–70 da curva (`docs/design-v2/PHASE2_APPROVED_TUNING_2026-11-19.md`) integradas: **Fase 2 concluída em 2026-11-19** (`docs/design-v2/PHASE2_COMPLETION.md`, validação final em `docs/studio-validation/2026-11-19-phase2-final-mcp.md`). Fase 3 (economia básica, consumíveis, mercadores, diárias e calendário) **concluída em 2026-11-19** (`docs/design-v2/PHASE3_COMPLETION.md`; catálogo oficial das diárias vazio, preços das poções provisórios, NPCs e HUD provisórios; Fase 4 não iniciada): decisões em `GAME_DESIGN_V2.md` §24, contrato **congelado** `docs/design-v2/PHASE3_CONTRACT.md` (B1–B6 aprovadas, §25; divisão CLI × Desktop na seção 2; prompt do Desktop `PROMPT_DESKTOP_PHASE3.md`), simulação `docs/design-v2/SIMULATION_ECONOMY_2026-11-19.md`. F3-a adiada para a revisão do poder no `EncounterScaling`. Direção de Guardiões e customização em `GAME_DESIGN_V2.md` §23. O universo de teste 10776742534 já tem perfil V4: não rodar ali runtime V3.
2. Continuam pendentes da validação de 2026-11-18: multiplayer, migração real, lock entre servidores, dados corrompidos, mobile (`docs/DEV_STATUS.md`).

Lista anterior (histórico; os itens de arte e de skills seguem a ordem do V2 §18):
1. Próxima etapa: Lightning na `gameplay` (Desktop) e Water na `content` (CLI), em paralelo pela `docs/WORKFLOW.md` seção 8. Water: estudo e demonstrador V1 entregues para avaliação do dono (`docs/art-production/water/STUDY_V1.md`, só render). Antes de código de skill, o dono define as skills (`Config/Abilities`). Integrado na `main` em 2026-11-16 (`7d2e100`): VFX Lab, versionamento, impostor e Fireball V2 ativa; push e publicação ainda não.
1. (Concluído) Fireball V2: arte e validação técnica aprovadas (configuração padrão). V2 ativa na `integration` e aprovada no combate normal (Z1–Z9); falta só, com autorização, o merge (`docs/VFX_LAB_INTEGRATION.md` 11.10); depois, sincronizar `gameplay` e `content` para Lightning × Water (`docs/WORKFLOW.md` seção 8). Rodar no Studio os testes da Fireball (seção 8, F1 a F5); depois os do Owner Panel (A1 a A5), do Notification System V1 (N1 a N3), os que faltam do Quest System V1 (Q4, Q5), do Skill System V1 (S1 a S5) e da Progression V1 (P1 a P5). O painel ajuda nos demais: nível, moedas, missões e arena podem ser ajustados por ele.
2. Validar a persistência nova com DataStore real e dois servidores (`docs/PERSISTENCE.md` seção 6) antes de construir a progressão sobre ela.
3. Produzir as outras cinco skills iniciais no padrão da Fireball (`docs/ART_PIPELINE.md`; definições em `docs/GAME_DESIGN.md`) e as referências Frozen Tide e Abyssal Gaze. Definir o resto do conteúdo: o catálogo oficial de skills (elemento, raridade, dano, cooldown), as missões oficiais e os objetos do mapa que elas usam. Os sistemas (coleção, slots, loadout, missões, objetos interativos) estão prontos para recebê-lo; como cadastrar em `docs/ARCHITECTURE.md` seções 9 e 12.
4. Demais achados abertos (MYE-003, MYE-006 e os baixos), conforme autorização.
5. Tutorial solo. Interface definitiva (adiada pelo V2).
