# Arquitetura de referência

Objetivo: achar o arquivo certo sem reler o projeto. Descreve só o que existe no código.
Índice vivo (linhas, dependências, API pública de cada módulo): `.tools\lune\lune.exe run tools/dev/scan map`.

## 1. O que vive onde

| Lugar | Conteúdo | Quem gerencia |
|---|---|---|
| `src/shared` → `ReplicatedStorage.Shared` | Config (`Config/*`), `Log`, `Geometry` | Rojo |
| `src/server` → `ServerScriptService.Server` | Toda a autoridade do jogo | Rojo |
| `src/client` → `StarterPlayerScripts.Client` | Input, UI, VFX | Rojo |
| `ReplicatedStorage.Remotes` | 8 remotes, declarados em `default.project.json` | Rojo |
| `Workspace.GameWorld` | Mapa, `FrozenForest/BossGate`, `Arena` (`Center`, `PlayerSpawn`, `BossSpawn`) | Studio (usuário) |
| `Workspace.Runtime` | `Bosses` (servidor), `BossGatePrompt` (servidor), `Effects` (cada cliente) | criado em execução |
| `ServerStorage.Rigs/<familyId>`, `Accessories/<asset>`, `EnvironmentAssets`, `EnvironmentBackups` | Modelos importados | Studio (usuário) |
| `ReplicatedStorage.Assets.Vfx/<look>/<nome>`, `Assets.Animations/<nome>` | Meshes de VFX e KeyframeSequences de prévia; opcionais (`docs/ART_PIPELINE.md`) | Studio (usuário) |
| `tools/*.lua` | Scripts de cenário, Command Bar em modo Edit | manual |
| `tools/dev`, `tools/diagnostics`, `tests` | Toolkit (ver `docs/TOOLKIT.md`) | fora do jogo |
| `assets/` | Fontes Blender (`.py` gera `.blend`/`.glb` + relatório) | fora do jogo |

Daqui não há acesso ao Studio: o estado real de `Workspace`/`ServerStorage` só é conhecido pelo que o usuário informa.

## 2. Módulos do servidor

| Módulo | Responsabilidade | Depende de |
|---|---|---|
| `Main.server` | Único ponto que liga remotes a serviços; inicia a arena | todos os serviços |
| `ArenaService` | Estado da arena, reserva, fila, invocação, participantes, escala, contribuição, morte, fim do encontro | Boss, BossBuilder, CombatService, EncounterScaling, InventoryService, RewardService |
| `EncounterScaling` | Fórmula poder → multiplicadores; `getPlayerPower` (estimativa pelos atributos reais; 1 para o jogador base) | PlayerStatsService, StatFormulas |
| `BossBuilder` | Valida receita (família + itens) e calcula stats. Dados puros | Items, BodyFamilies |
| `Boss` | Objeto do boss: rig, vida, `TakeDamage`, `SetScale`, callbacks, `Destroy` | BossAI, BossAnimator, BossAppearance |
| `BossAI` | Uma thread por boss: persegue o alvo vivo mais próximo, um ataque por vez | BossAbilityService, CombatService |
| `BossAbilityService` | Executa habilidades em área (Circle, Line, Barrage) | CombatService, Geometry |
| `BossAnimator`, `BossAppearance` | Idle/walk; acessórios por item | — |
| `CombatService` | `getAliveRoot`, dano em boss/jogador (únicos pontos onde os atributos alteram um golpe), ataque básico, envio de VFX | PlayerStatsService, StatFormulas |
| `PlayerStatsService` | Sete atributos finais por jogador, a partir de fontes nomeadas de modificadores; aplica Max HP e Speed ao personagem; regeneração | StatFormulas |
| `ProgressionService` | Nível, XP, estágio; coleção de skills (`unlockAbility` é a única entrada); a rolagem de substats de cada skill possuída (sorteada uma vez, `abilities.rolls`; skills de teste D5 em `abilities.testRolls`); fonte `CollectionMilestones` | PlayerDataService, PlayerStatsService, LevelMath, SubstatRoller, SubstatMath |
| `SkillService` | Os dois loadouts: ativos (quatro slots) e Passive Loadout (20 slots, 5/10/15/20 nos níveis de `GameConfig.Skills.PassiveSlotLevels`); validação de equipar e de `setPassive`, movimentação atômica entre os dois; fonte `Substats` (ativa 100%, passiva em slot aberto `PassiveShare` = 20%, demais 0%); atributos `Loadout` e `Passives`; `clearPassivesAsAdmin` | ProgressionService, PlayerDataService, PlayerStatsService, ArenaService |
| `RerollService` | Reroll de substats (etapa C, contrato seção 9): `get`/`start`/`accept`/`decline` e a entrada do remote `request` (rate limit `GameConfig.Skills.RerollCooldown`); custo `Config/Substats.Reroll` + pendência numa só `PlayerDataService.transact`, `flush` antes de anunciar sucesso; pendências `pendingReroll` / `testPendingReroll` lidas por `ProfileSchema.validatePending`; `describe` e `clearPendingAsAdmin` para o painel | PlayerDataService, ProgressionService, SkillService, ArenaService |
| `SkillDetailsService` | Leitura para a janela Skills provisória (contrato 10.1), remote `GetSkillDetails` com rate limit `GameConfig.Skills.DetailsCooldown`: papel e slot de cada skill possuída, substats com `q`, valor a 100% e aplicado (`SubstatMath`, parcela do papel de `SkillService.getRoles`), marcos por raridade, slots abertos e níveis, custo/saldo/pendência/`rev` do reroll e a comparação atual × candidato calculada no servidor | SkillService, ProgressionService, RerollService, PlayerDataService |
| `Progression/StatFormulas` | Composição de modificadores e fórmulas de dano causado/recebido. Funções puras | — |
| `Progression/LevelMath` | Curva de XP (âncoras de `Config/Progression.Xp`, forma Step), estágios, soma de XP. Funções puras | Progression/StepCurve |
| `Progression/StepCurve` | Curva por âncoras (XP acumulada em alguns níveis; custo constante por nível em cada trecho, ou rampa linear com o mesmo total quando a âncora tem `slope`), usada pela XP do jogador e pela Mastery. Funções puras | — |
| `MasteryService` | Mastery elemental (Fase 2, contrato `PHASE2_CONTRACT.md` 4–6): dona da seção `mastery`; trilha oficial (`Config/Mastery.Enabled`) ou de teste em DevMode (`mastery.test`, A3), isoladas; fatos de `GameEvents` → progresso de provas → prova aberta concluída (aplica a reserva) → MXP; fontes `Mastery` / `MasteryTest` no `setSource`; `describe` para leitura. Ligado no `Main.server` (M-B): lê `category`/`encounterKind`/`statusId`/`delivery` dos fatos de `Combat/CombatFacts`, nunca `kind`; memória de encontro zerada em `EncounterEnded`; fato sem crédito nem prova não toca o perfil; remote `GetMastery` (`request`, só leitura, rate limit) e entradas ADMINISTRATION ONLY para `Admin/MasteryActions` | PlayerDataService, PlayerStatsService, GameEvents, Quests/Requirements, Mastery/* |
| `Mastery/MasteryMath` | Níveis 0–100, curva de MXP, gate a cada 5, reserva limitada ao próximo marco, conclusão de prova, leitura defensiva (usada pelo `ProfileSchema`). Funções puras | Progression/StepCurve |
| `Mastery/MasterySources` | MXP de cada fato: elemento (e derivado → principal), uma regra de dano por fato, golpe final, multiplicador de categoria (A4), esquiva e Wind (A2). Funções puras | — |
| `Mastery/MasteryProofs` | Catálogo de provas: validação (inclui ciclos provas × requisitos de Mastery das skills, `cycles`), índice, disponibilidade (conteúdo, capacidades de `CombatFacts`, eventos, prova não definida), requisitos do jogador (`requirements`, chave `mastery` registrada em `Quests/Requirements`), progresso por escopo (`cumulative`/`open`/`encounter`) com `Quests/ObjectiveTypes` e `QuestLogic` | Quests/ObjectiveTypes, Quests/QuestLogic, Quests/Requirements, Combat/CombatFacts, GameEvents |
| `Progression/SubstatRoller` | Sorteia a rolagem de uma skill (`{ v, stats = { { stat, q } } }`) com `Random` injetado. Função pura | Config/Substats, Config/PlayerStats |
| `Progression/SubstatMath` | Rolagem → modificadores (base × multiplicador × qualidade × parcela); peso e modificadores dos marcos. Funções puras | — |
| `AbilityService` | Executa o Dash fixo e a skill do slot pedido: resolve a skill no servidor, valida direção, vida e cooldown (por skill) | SkillService, CombatService |
| `Skills/<Kind>` | Um módulo por comportamento de combate (`Projectile`, `Dash`, `ExplosiveProjectile`: carga, voo, explosão em inimigo ou superfície), escolhido pelo `kind` da definição | CombatService, StatusEffects |
| `StatusEffects` | Efeitos com duração deixados num boss por um acerto (hoje: dano ao longo do tempo, a queimadura). Um por boss, jogador e id; reaplicar reinicia; cada tique passa por `damageBoss` e só enquanto o jogador ainda luta | CombatService |
| `Combat/CombatFacts` | Fatos de combate com autoria (Fase 2, contrato seção 3): contexto comum (`factId`, `encounterKey` = JobId ou GUID + id do encontro, categoria, tipo, skill, elemento, `soloHealth`, `at`), `damageDealt`/`playerDamaged`/`statusApplied`/`dodged`/`encounterEnded`, registro do movimento aceito (Dash) para esquivas, ponto de extensão `addModifierSource` (buffs futuros; vazio em produção) e `Capabilities` | GameEvents, EncounterScaling, StatFormulas, EncounterLedger |
| `Combat/EncounterLedger` | Por encontro e jogador, só em memória e normalizado: dano (total, por elemento, derivado), golpe final, dano recebido, mortes, cura/absorção (0 sem mecânica), crédito de buff/debuff, suporte recebido por autor, esquivas, interrupções, foto no início. `get(key, userId)`; fechado no fim do encontro e entregue em `EncounterEnded`. Não decide drops | — |
| `GameEvents` | Fatos validados anunciados por quem é dono deles (boss derrotado, dano, dano recebido, status, esquiva, fim de encontro, skill usada, nível, skill desbloqueada, interação, região). Payloads no cabeçalho do módulo. Sem dependências | — |
| `QuestService` | Missões: aplica os eventos aos objetivos que estão contando, conclusão, resgate, início manual e o que o cliente pode ver | GameEvents, PlayerDataService, `Quests/*` |
| `Quests/QuestCatalog` | Definições de `Config/Quests` validadas uma vez e indexadas por evento; missão mal configurada é relatada e fica de fora | ObjectiveTypes, Requirements |
| `Quests/ObjectiveTypes` | Os comportamentos reutilizáveis de objetivo (tabela na seção 12) | ProgressionService |
| `Quests/QuestLogic` | Regras sobre uma definição e um estado salvo: valor, etapa ativa, sequência, descoberta única. Sem serviços | ObjectiveTypes |
| `Quests/Requirements` | Condições "agora" (`level`, `abilities`, `equipped`, `quests`) usadas em pré-requisitos, revelação e `requires` | ProgressionService, SkillService |
| `Quests/QuestRewards` | Concede a recompensa pelas entradas existentes (`unlockAbility`, `addCoins`, `grantXp`) | ProgressionService, PlayerDataService |
| `WorldInteractionService` | Objetos e regiões do mapa marcados por tag: cria o prompt (E), valida cada uso e anuncia em `GameEvents` | CombatService, GameEvents |
| `AdminService` | Administração do dono: autoriza pelo UserId a cada pedido, valida ação / alvo / valor / confirmação, despacha, registra e monta o retrato enviado ao painel. Não contém regra de jogo | `Admin/*`, serviços donos das regras |
| `Admin/AdminConfig` | `OwnerUserId` (0 = desligado) e limites. Só no servidor | — |
| `Admin/<Categoria>Actions` | Lista de ações de cada categoria (Progression, Skills, Inventory, Quests, Player, Arena); cada ação chama o serviço dono da regra | o serviço da categoria |
| `RewardService`, `RewardConfig` | Moedas, drop, pity; uma concessão por jogador por boss | InventoryService, PlayerDataService |
| `InventoryService` | Posse de itens (iniciais sempre possuídos) | PlayerDataService |
| `PlayerDataService` | Única porta para os dados salvos: ciclo de vida do perfil, API de leitura/alteração, agendamento de saves | Data/SessionStore, Data/ProfileSchema |
| `Data/SessionStore` | Protocolo do DataStore: session lock, aquisição, escrita, liberação (um `UpdateAsync` por operação) | Data/ProfileSchema |
| `Data/ProfileSchema` | Documento V4, migrações (V3→V4 converte a XP do jogador uma vez, com a curva antiga congelada), validação (inclui a seção `mastery` pelas regras do `MasteryMath`). Funções puras | Progression/LevelMath, Mastery/MasteryMath |

Cliente: `Interface.client` (controlador: HUD, janela, barra do boss, eventos da arena), `Combat.client` (input; ponte `CombatFx` → `Vfx.play` e `Vfx/SkillEffects`), `Vfx` (único runtime de efeitos visuais, em duas camadas: o registro — um módulo por efeito em `Vfx/Effects`, contrato em `docs/VFX_LAB.md` — e o kit de efeitos de skill — `SkillEffects` recebe os anúncios do servidor e chama a versão ativa de `Vfx/Looks/<id>/v<n>` (`Config/VfxLooks`, `Vfx/LookVersions`), com `Vfx/Impostor` para sprites multidirecionais, `Vfx/Preload` (pré-carga dos ids com tentativas limitadas: texturas da versão ativa de cada look no início, `assets` do registro por `Vfx.preload`) e o gancho opcional `release` (resíduo na mão só quando o projétil sai; Fireball V2 experimental em `Looks/Fireball/v2` + `Looks/Burn/v2`, sem substitutos de textura: `docs/VFX_LAB.md` seção 11); guia em `docs/ART_PIPELINE.md`), `UI/Hud`, `UI/InventoryWindow`, `UI/BossBar`, `UI/Theme`. O cliente não guarda estado de jogo: lê atributos e eventos do servidor.

Estado guardado em módulo (some ao reiniciar o servidor): arena inteira em `ArenaService`; perfis carregados em `PlayerDataService`; cooldowns em `CombatService` e `AbilityService`.

## 3. Cliente ↔ servidor

| Remote | Direção | Conteúdo | Validação no servidor |
|---|---|---|---|
| `GetInventory` (função) | C→S | — → `{ itemIds, coins, saved }` | só dados de quem chamou; espera o perfil carregar |
| `CreateBoss` (função) | C→S | `familyId, itemIds` → `{ ok, reason }` ou `{ ok, boss }` | `ArenaService.summon`: reserva, cooldown, receita, posse, arena, personagem vivo |
| `ArenaAction` | C→S | `"CancelReservation" \| "ReturnToHub" \| "ToggleQueue"` | texto fora da lista é ignorado; rate limit `ActionCooldown`; `ToggleQueue` exige acesso à arena |
| `BasicAttack` | C→S | nada (argumentos são ignorados) | alvo = boss da arena, só participante; cooldown; alcance |
| `UseAbility` | C→S | `ação, direction`; ação = `"Dash"` ou número do slot (1 a 4) | o cliente nunca informa a skill: o servidor lê o loadout; slot liberado, skill possuída, `Vector3` finito, cooldown; acerto calculado no servidor |
| `EquipSkill` (função) | C→S | `slot, abilityId` (`nil` esvazia) → `{ ok, reason }` | `SkillService.equip`: rate limit, perfil, slot válido e liberado, fora de encontro ativo, skill existente e possuída |
| `Reroll` (função) | C→S | `action, arg, rev`: `"Get"`, `"Start"` + abilityId (≤ 100) + `rev` (S2), `"Accept"`/`"Decline"` + txn (≤ 64) → `{ ok, reason?, pending?, confirmed?, rev }`, `pending = { abilityId, txn, current, candidate }` (só `stat`/`q`) ou `{ abilityId, txn, unusable = true }` (C2) | `RerollService.request`: rate limit próprio, ação e argumento; depois perfil, sistema, `InCombat`, `NotPersistent`, posse/elegibilidade, `StaleRequest` (rev antigo), pendência; o cliente nunca envia custo nem rolagem |
| `GetSkillDetails` (função) | C→S | — → retrato da janela Skills (`skills`, `milestones`, `slots`, `reroll`, `systemOn`) | `SkillDetailsService.request`: só leitura, rate limit próprio, só dados de quem chama |
| `SetPassive` (função) | C→S | `slot, abilityId` (`nil` esvazia) → `{ ok, reason }` | `SkillService.requestPassive`: rate limit compartilhado com `EquipSkill`, perfil, sistema ligado, slot 1-20 inteiro e aberto pelo nível, fora de encontro ativo, skill possuída e elegível (`getRolledSkills`); motivos `TooFast`, `NotReady`, `SystemOff`, `InvalidSlot`, `SlotLocked`, `InCombat`, `NotOwned`, `NotEligible` |
| `GetQuests` (função) | C→S | — → lista de visões de missão | só as missões que quem chamou pode ver; secretas não reveladas e textos ocultos não são enviados |
| `QuestAction` (função) | C→S | `"Claim" \| "Activate", questId` → `{ ok, reason, quest, granted }` | rate limit, perfil, missão existente e revelada, concluída e não resgatada (Claim) ou manual e com pré-requisitos (Activate). O cliente não informa progresso |
| `QuestUpdate` | S→C | `{ event, quest, granted }` ou `{ event = "Refresh", quests }` | — |
| `AdminRequest` (função) | C→S | `ação, targetUserId, valor, confirm` → `{ ok, reason, saved, data }` | `AdminService.handle`: só o UserId do dono (qualquer outro recebe apenas `Unauthorized`, sem dados); rate limit; ação de uma lista fixa; alvo conectado e com perfil carregado; valor inteiro dentro da faixa ou id existente; `confirm = true` nas ações destrutivas; recusa durante luta quando a ação interfere |
| `ArenaEvent` | S→C | `"OpenCreator" \| "ReservationEnded" \| "Notice"`, código, valor | — |
| `CombatFx` | S→C | tipo de VFX + dados. Skills com carga, projétil, impacto ou efeito: `SkillCast`, `SkillCancel`, `SkillProjectile`, `SkillImpact`, `BossStatus` (`docs/ART_PIPELINE.md` seção 2) | — |
| `Reward` | S→C | `{ coins, totalCoins, itemId }` | — |

Também replicado por atributo: `Player.InArena`, `Player.QueuePosition`, `Level`, `Xp`, `XpNeeded`, `Stage`, os sete `Stat<Nome>`, `Skills` (ids que o jogador pode equipar) e `Loadout` (um campo por slot) (lidos pelo painel provisório `client/UI/ProgressionPanel`); no modelo do boss `EncounterId`, `Element`, `Shares` (`"userId:fração;..."`, no máximo uma vez por tick).
O portão é um `ProximityPrompt` criado pelo servidor (tecla `GameConfig.Controls.InteractKey`: E, reservada para interação). `Triggered` é tratado no servidor (`onGateTriggered`): distância, rate limit e perfil carregado (`PlayerDataService.isReady`; senão, aviso `DataLoading`).

Acesso à arena (`arenaAccess`, por UserId, em `ArenaService`): concedido só em `teleportToArena` (portão em `ACTIVE` ou invocação); revogado em morte, `CharacterAdded`, `ReturnToHub`, falha de spawn e `PlayerRemoving`. A posição do personagem é controlada pelo cliente e sozinha não concede nada.

## 4. Ciclo de vida do jogador

1. `PlayerAdded`: `PlayerDataService` adquire o lock e carrega o perfil (até `Data.LoadTimeout`). Se não conseguir, fora do Studio o jogador é removido com mensagem; no Studio segue numa sessão sem salvamento. `ArenaService.watchPlayer` liga `CharacterAdded`/`Died`.
2. Cliente pede `GetInventory` (bloqueia até o perfil existir) e monta a interface.
3. Durante a sessão: ações pelos remotes da seção 3. Autosave a cada `Data.AutosaveInterval` (também renova o lock) e saves prioritários após eventos importantes.
4. Morte: fora da arena é respawn normal; dentro, ver seção 5.
5. `PlayerRemoving`: sai da fila, libera reserva, limpa cooldowns; último save do perfil com liberação do lock. `BindToClose` faz o mesmo para todos.

## 5. Ciclo de vida de uma batalha

Estados (`ArenaService`): `IDLE → RESERVED → STARTING → ACTIVE → CLEANUP → IDLE` (também `RESERVED → IDLE` e `STARTING → IDLE` se o boss não nascer).

| Passo | O que acontece | Config |
|---|---|---|
| Portão em `IDLE` sem fila | `reserve`: abre o criador para o jogador | `ReserveTimeout` |
| Portão em outro estado | entra no fim da fila; em `ACTIVE` teletransporta para a luta | `GateRange`, `ActionCooldown` |
| `CreateBoss` | valida, consome a reserva, `STARTING`, teletransporta, `Boss.new`, `ACTIVE` | `StartDelay` |
| Tick (1 s) e cada teleporte | `refreshParticipants` (com acesso, vivo, dentro de `Radius`, sem bloqueio de morte deste encontro) → `applyScaling` → publica `Shares` | `TickInterval`, `Scaling.*` |
| Dano | `Boss:TakeDamage` → `onDamaged` soma `removido ÷ MaxHealth atual` à fração do `UserId` | — |
| Morte de participante | bloqueio de retorno por encontro + respawn no portão; checagem de derrota | `DeathReturnCooldown`, `WipeCheckDelay` |
| Fim | `finishEncounter` (uma única vez): vitória paga quem tem ≥ `RewardMinShare`; derrota/arena vazia/boss removido não paga | `EmptyTimeout` |
| `CLEANUP` | corpo some em `Boss.DespawnDelay`; arena livre em `CleanupDelay`; `advanceQueue` | — |

Fila e reserva não fazem yield: cada checar-e-mudar é atômico. Os únicos yields da invocação (teleporte, criação do rig) acontecem em `STARTING`, quando ninguém mais pode reservar.

## 6. Boss: criação, combate, morte, limpeza

- Criação: `BossBuilder.buildConfig` → `Boss.new` (clona `ServerStorage.Rigs/<familyId>` ou usa placeholder R15; nunca deixa modelo parcial) → `BossAI.new`.
- Combate: `BossAI` escolhe habilidade pronta por distância (a menos usada vence) ou ataque básico; dano sempre por `CombatService.damagePlayer`. Dano no boss sempre por `Boss:TakeDamage`.
- Morte válida: `TakeDamage` leva a vida a 0 ⇒ `onDefeated` uma vez ⇒ `finishEncounter(defeated = true)`.
- Remoção sem derrota (caiu, cancelado, removido): `Destroy` ⇒ `onDestroyed` ⇒ `finishEncounter(defeated = false)`.
- Limpeza: `Boss:Destroy` cancela a thread da IA, desconecta tudo e destrói o modelo (acessórios vão junto).

## 7. Recompensas e persistência

- `RewardService.grantBossDefeat(player, boss)`: moedas = `Base + maxHealth × PerHealth + Σ raridade dos itens` (vida base, sem escala); no máximo um item por derrota, raridade mais baixa primeiro; pity por item em `data.dropMisses`.
- Persistência (detalhes, decisão e parâmetros em `docs/PERSISTENCE.md`): documento V2 por seções na chave `u_<UserId>` do store `PlayerData_v1`, protegido por session lock gravado no próprio documento. Carregar = adquirir o lock; salvar = escrever o documento inteiro conferindo o lock; sair = último save que também libera o lock.
- Salvamento híbrido: autosave periódico (rede de segurança e renovação do lock) + saves prioritários agrupados após eventos importantes. Um save por perfil por vez; mudanças feitas durante um save vão no seguinte.

## 8. Invariantes críticos (cada um tem teste em `tests/specs`)

1. Um único boss por servidor; nada cria boss fora de `ArenaService.summon`.
2. Só quem tem a reserva invoca; a fila é FIFO com uma entrada por jogador.
3. O cliente nunca define alvo, dano, recompensa ou posição de teleporte.
4. Só participante causa dano, é alvo e conta na escala. Participar exige acesso concedido pelo servidor, nunca só a posição; sem perfil carregado não se obtém acesso.
5. Reescala preserva a porcentagem de vida; frações de dano não mudam com a reescala.
6. `finishEncounter` roda uma vez por encontro; `grantBossDefeat` paga uma vez por jogador por boss.
7. Recompensa exige ≥ 5% da vida removida e estar no servidor na vitória.
8. Um perfil só é carregado com o session lock e só é escrito por quem tem o lock. Carga que não conclui nunca escreve nem vira perfil padrão. Nenhum módulo altera dados salvos sem passar pela API do `PlayerDataService`.
9. Depois de um encontro não sobra modelo, conexão nem tarefa (volta à linha de base).
10. Rejeição de pedido inválido nunca gera erro no servidor.
11. Atributos finais nunca são salvos: são recalculados das fontes (só quando uma fonte muda). Cada origem de modificadores é uma fonte nomeada que se substitui, então nenhum bônus é aplicado duas vezes.
12. Os atributos do atacante entram no dano uma única vez, em `CombatService.damageBoss`; a redução de dano, em `CombatService.damagePlayer`. Fórmulas só em `Progression/StatFormulas`.
13. XP de boss sai do mesmo fluxo e da mesma trava de `RewardService.grantBossDefeat` (uma vez por jogador por boss, só em vitória, só com ≥ 5%).
14. Uma skill só entra na coleção por `ProgressionService.unlockAbility`. O cliente nunca diz qual skill usar: informa `"Dash"` ou um número de slot, e o servidor decide.
15. O loadout salvo nunca é confiado como está: só vale skill existente, possuída, sem repetição, em slot liberado pelo nível. Não muda durante participação em encontro ativo. Cooldown pertence à skill, não ao slot.
16. O progresso de missão só nasce de eventos do servidor (`GameEvents`) e do estado atual do jogador. O cliente só pede resgate ou início. Nada é creditado retroativamente.
17. Recompensa de missão é concedida uma vez: a marca `claimed` é gravada antes da concessão, sem yield entre as duas, e vai no mesmo save. Skill de missão entra por `unlockAbility` com a fonte `SkillQuest`; quem já tem a skill não ganha o bônus de novo.
18. Missão secreta não é listada, nomeada nem confirmada ao cliente antes de ser revelada; etapa e objetivo ocultos chegam sem texto.
19. Interação com o mundo é validada no servidor (tag e id lidos do objeto na hora, personagem vivo, distância, rate limit); a mesma descoberta única nunca conta duas vezes.
20. Administração: só o jogador cujo UserId é `AdminConfig.OwnerUserId` (maior que zero) passa, e a checagem é refeita em cada pedido no servidor. Não-donos não recebem dado algum. Não existe execução de código nem edição de perfil offline.
21. Ação administrativa não contorna as regras dos serviços: nível passa por `ProgressionService.setProgress`, skill por `grantAbilityAsAdmin` / `removeAbility` (um bônus, conteúdo de teste nunca coletado, slot esvaziado), missão por `QuestService.forceComplete` / `reset` (a marca de recompensa já entregue sobrevive ao reset), arena por `forceEnd` (sem recompensa) e teleporte por `moveOut` (nunca concede acesso à arena, e o retira).
22. Skill inicial (`starter` em `Config/Abilities`): todo perfil a tem sem nada salvo; não entra na coleção, não tem substats, não pode ser concedida nem removida; conta nos marcos de coleção pela raridade.
23. Substats (V2 Fase 1, chave `GameConfig.Substats`, hoje só com DevMode): cada skill possuída elegível (oficial, não inicial, com raridade) tem uma rolagem, sorteada no servidor ao ser obtida (ou ao carregar, se foi obtida com a chave desligada) e nunca refeita (equipar, reconectar, remover e conceder de novo pelo painel reaproveitam a mesma). Salva-se tipo + qualidade, nunca o valor. Fontes: `Substats` (SkillService, recalculada ao carregar, equipar, mudar de nível e mudar a coleção) e `CollectionMilestones` (ProgressionService, recalculada da posse). Energy Blast fica fora; as skills de teste `Test<Raridade>` só existem com DevMode e só são possuídas depois da ação `GrantTestSkills` do painel.
23c. Reroll S2/C2 (contrato 9.8): `abilities.rerollRev` sobe em 1 na mesma escrita de `Start`, `Accept`, `Decline` e `ClearPendingReroll`; `Start` exige o `rev` atual (conferido de novo dentro da `transact`), senão `StaleRequest` sem sorteio nem cobrança. Pendência inutilizável com identidade legível pode ser recusada pelo jogador (sem devolução, rolagens intactas); sem identidade, só o painel, que registra `REROLL_PENDING_RECOVERED` com o conteúdo bruto antes de remover.
23b. Reroll (contrato seção 9, C1): débito (moedas da raridade + 1 Reforge Crystal) e pendência são gravados juntos; sucesso só depois do `flush` (`NotConfirmed` senão, estado consistente salvo depois). Repetir `Start` devolve a pendência salva sem sortear nem cobrar; resolver remove a pendência do `txn` informado na mesma escrita que aplica (ou não) o candidato. Nenhuma pendência é apagada automaticamente (nem por `SkillRemoved`, sistema desligado, DevMode ou reconexão): só aceitar, recusar ou `ClearPendingReroll`. Com DevMode desligado a pendência de teste fica salva, invisível e não bloqueia a oficial. Aceitar recalcula a fonte `Substats` antes de responder, sem mexer nos slots.
23a. Passive Loadout (contrato seção 8, P1-P4): cada skill ocupa no máximo um papel (ativa, passiva ou nenhum); mover entre ativos e passivos é uma única escrita do perfil, e `equip` tira a skill das passivas. Passiva que não dá nada (slot fechado pelo nível, sistema desligado, teste sem DevMode) continua salva e volta a valer quando a condição volta; só `SkillRemoved` e `ClearPassives` a apagam. Marcos de coleção decrescentes por raridade (`Substats.MilestoneReturns`: 100% nos 5 primeiros, 50% do 6º ao 10º, 25% depois).
24. Acerto atrasado (projétil no ar, tique de queimadura) só vale enquanto o jogador está vivo e ainda entre os que lutam contra aquele boss (`CombatService.isFighting`). Um uso de `ExplosiveProjectile` explode uma única vez; a queimadura reinicia, nunca acumula, e não deixa tarefa depois do encontro.
25. Fatos de combate (Fase 2 E-A): só o servidor os produz, em `server/Combat/CombatFacts`, no ponto em que o efeito já foi medido. Um efeito = um fato: um acerto que mata é um único `DamageDealt` com `killing`; cada tique de DoT e cada alvo de área é um fato; `amount` nunca tem overkill. `Dodged` exige estar na área no telegraph, Dash/skill de movimento aceito pelo servidor durante o windup e não ser atingido; no máximo um por cast e jogador. `EncounterEnded` sai uma vez por participante, adiado um quadro para o golpe final entrar no ledger. `attributed` usa `StatFormulas.attributeDamage` (`removido × (1 − 1/M)`, divisão por `ln m`, sem autocrédito) e fica vazio enquanto não houver buff. Ledger e fatos não mudam a regra de 5% das recompensas.

## 9. Onde integrar coisas novas

| Necessidade | Ponto de entrada |
|---|---|
| Novo remote | `default.project.json` + handler em `Main.server` + classificar e testar em `tests/specs/Remotes.spec.luau` |
| Dado persistente de um sistema de progressão | Seção reservada (`progression`, `abilities`, `relics`, `mastery`, `awakening`, `quests`) alterada por `PlayerDataService.update(player, seção, função, important)`; leitura por `getSection`. Atributos derivados não são salvos |
| Novo campo ou seção persistente | `Data/ProfileSchema` (`newDocument`, `normalize`) + função tipada no `PlayerDataService`; mudança incompatível: subir `VERSION` e escrever a migração em `MIGRATIONS`; testes em `PlayerData.spec` |
| Evento que merece save imediato | `PlayerDataService.requestSave(player)` (ou `important = true` em `update`); `flush(player)` quando é preciso esperar a confirmação |
| Compra com Robux | `PlayerDataService.applyReceipt(player, purchaseId, concessão)` dentro do futuro `ProcessReceipt`; `PurchaseGranted` só se devolver `true` |
| Habilidade de jogador de tipo existente | só dados em `Config/Abilities` |
| Novo tipo de habilidade | handler em `AbilityService.handlers` + efeito em `client/Vfx/Effects` e uma linha de ponte em `Combat.client` |
| VFX de uma habilidade (ou uma versão nova para comparar) | módulo em `src/client/Vfx/Effects/<Nome>.luau` seguindo o contrato de `client/Vfx` (`docs/VFX_LAB.md` seção 7) + teste de ciclo de vida em `Vfx.spec`; avaliar com `tools/vfxlab/MYEVfxLab.lua` |
| Conceder uma skill (quests, drops de boss e de guardião, recompensa diária, contratos, eventos) | `ProgressionService.unlockAbility(player, id, source)`, com `source` de `GameConfig.Skills.Sources`. Devolve `(true)` só na primeira vez; recusa duplicata, id desconhecido, conteúdo de teste e requisito não cumprido; aplica o bônus e salva com prioridade. Nenhum outro caminho deve existir |
| Cadastrar uma skill | entrada em `Config/Abilities` (campos no cabeçalho do arquivo): `element`, `rarity`, `description`, `obtain`, `kind`, `damage`, `cooldown`, opcionais `requirements`, `icon`. Substats não são campo da skill: cada jogador sorteia os seus (`Config/Substats`). O spec `Config` exige os campos das skills oficiais |
| Novo comportamento de combate | módulo `server/Skills/<Kind>.luau` devolvendo `function(player, boss, def, origin, direction, abilityId)`; anunciar as etapas com os tipos `Skill*` de `CombatFx`; VFX em `client/Vfx/Looks` (skills oficiais) ou `client/Vfx/Effects` (efeitos do registro, ponte em `Combat.client`) |
| Aparência de uma skill ou de um efeito no inimigo (VFX, animação, som) | `client/Vfx/Looks/<abilityId ou statusId>/v<n>.luau` com o kit `client/Vfx`; ids de asset só em `Config/VfxAssets`. Passo a passo em `docs/ART_PIPELINE.md` |
| Versão nova de um look / trocar ou reverter a versão do jogo | `Looks/<id>/v<n+1>.luau` (experimental, derivando da anterior; o VFX Lab a lista sozinho para A/B) / editar `active` e `approved` em `Config/VfxLooks`. Contrato em `docs/VFX_LAB_INTEGRATION.md` seção 11 |
| Skill inicial (todos têm) | `starter = true` na definição; nada a salvar nem a migrar |
| Efeito com duração num boss (dano ao longo do tempo) | campo `status` da definição + `StatusEffects.apply(boss, player, def.status, def)` no comportamento |
| Aprimoramento por relíquia e despertar | modificadores sobre a definição (campos reservados `upgrades`, `awakening`) e fontes em `PlayerStatsService`; nunca uma segunda cópia da skill |
| DPS das skills equipadas na escala do boss | `SkillService.getLoadout(player)` já entrega os ids; a fórmula entra em `EncounterScaling.getPlayerPower` quando houver skills e danos definidos |
| Bônus de uma habilidade | Substats por jogador e marcos de coleção (V2): valores em `Config/Substats`, sorteio em `Progression/SubstatRoller`, fórmulas em `Progression/SubstatMath`, regras em `ProgressionService`/`SkillService`. O campo `bonuses` e a fonte `Collection` do V1 foram aposentados (D6) |
| Nova fonte de atributos (relíquia, maestria, despertar, buff, efeito negativo) | `PlayerStatsService.setSource(player, "NomeDaFonte", modificadores)` sempre que a fonte mudar; `clearSource` ao terminar. Não criar outro cálculo de atributos |
| Conteúdo liberado por nível (30: relíquias, bosses Enhanced; 60: despertar, bosses Ascended) | `ProgressionService.meetsLevel` / `getStage` no servidor; `onLevelChanged` para reagir à subida |
| XP diferente por tipo de boss | `category` e `xpMultiplier` na configuração do boss + `RewardConfig.Xp.CategoryMult` |
| Poder do jogador na escala | `EncounterScaling.getPlayerPower`: hoje dano esperado (Damage e críticos) relativo ao jogador base; pesos em `GameConfig.Arena.Scaling.Power`. Falta: DPS das habilidades realmente usadas, regeneração, velocidade e a decisão sobre o peso da sobrevivência |
| Nova habilidade de boss | dados em `Config/BossAbilities` (tipos existentes) ou novo ramo em `BossAbilityService.cast` |
| Dia, semana, janela do mercador (calendário de Brasília, UTC−3) | `TimeService` (`dayId`, `weekId`, `slotId`, `merchantWindow`, `onBoundary`); valores em `Config/Calendar`. Nunca `os.date` local nem conta de fuso fora dele |
| Bônus de ganho (moedas, XP, chance de drop, Mastery XP) | `Economy/GainModifiers.setSource(player, fonte, tipo, bônus)`; aplicado só em `RewardService` (moedas/XP/drop de combate) e `MasteryService.mxpOf` (MXP natural). Missões, diárias e admin nunca passam pelo multiplicador |
| Troca paga com ganho (compra, recompensa idempotente) | `PlayerDataService.exchange` (veto pela função) |
| Missão diária | só dados em `Config/Daily.Pool` (tipos Counter de `Quests/ObjectiveTypes`); sorteio em `Daily/DailyGenerator`, ciclo em `Daily/DailyCycle`, regras em `Daily/DailyService` |
| Ação de painel da Fase 3 | `Admin/DailyActions` (perfil real e sandbox: cópia em memória do `daily` com relógio próprio, nada salvo nem concedido) e `Admin/EconomyActions` (leitura; calendário por aritmética, nunca mexe no relógio) |
| Poções e mercadores | `Economy/BoostService` (valores em `Config/Consumables`; seção `boosts` por tipo `{ tier, remaining }`; ativação num `exchange`; tempo descontado a cada segundo online; fonte `Potion` do `GainModifiers`) e `Economy/ShopService` (`Config/Shop`; seção `shop`; compra num `exchange` com o estoque conferido dentro; viajante por `TimeService.merchantWindow`, ofertas e ponto por semente do slot; NPCs provisórios em `Workspace.Runtime`, tags `Merchant`/`MerchantSpot` vencem). Contrato da Fase 3 seções 5 e 6 |
| Novo item | `Config/Items` (+ `RewardConfig.Drops`, `Config/Accessories`) |
| Novo objeto interativo (NPC, altar, inscrição, fragmento, mecanismo) | No mapa: Model ou BasePart com a tag `QuestObject` e o atributo `QuestObjectId` (seção 12). Nenhum script por objeto. Para algo que não seja missão reagir à interação, ouvir `GameEvents.on("WorldInteraction", ...)` |
| Nova região ou local a descobrir | No mapa: BasePart com a tag `QuestRegion` e o atributo `QuestRegionId` |
| Cadastrar uma missão | entrada em `Config/Quests` (campos no cabeçalho do arquivo; guia na seção 12) |
| Indicador de recompensa pendente num botão da HUD | `Shared/Notifications` (seção 13): quem tem o estado chama `notifications.set(canal, fonte, quantidade)`; nada é salvo |
| Nova ação administrativa | entrada na lista de um `server/Admin/<Categoria>Actions` (formato no cabeçalho de `AdminService`); a regra fica no serviço dono; o painel a mostra sozinho (seção 14) |
| Novo tipo de objetivo | entrada em `Quests/ObjectiveTypes` (tipo `Counter`, `Unique`, `Sequence` ou `Live`) |
| Sistema novo que alimenta missões (guardiões, bosses Enhanced/Ascended, modificadores, dia e noite, eventos, enigmas, movimentação, maestria, relíquias, despertar) | o sistema anuncia o fato: nome novo em `GameEvents.Names` + `GameEvents.fire`; o tipo de objetivo o escuta. Condição "agora": `Requirements.register` e, se o valor mudar, `QuestService.refresh(player)` |
| Nova categoria de missão (diária, contrato semanal, relíquia, despertar, evento) | `GameConfig.Quests.Categories` com a fonte de concessão; expiração e reinício ainda não existem (ficam ao lado de `states` na seção `quests`) |
| Teclas | `GameConfig.Controls`: `DashKey`, `SlotKeys`, `InteractKey` (E, só interação). Skills não têm tecla própria |
| Outro tipo de encontro (tutorial solo, semanal) | `encounter.kind` e `getTargets` por encontro já existem; falta arena própria e regra de participantes |
| Modificadores de boss | aplicar sobre o `config` devolvido por `BossBuilder` antes de `Boss.new` |
| Gasto de moedas | `PlayerDataService.spendCoins(player, valor)`: devolve `false` sem alterar nada se não houver saldo |
| Recurso empilhável novo (cristal, consumível, material) | entrada em `Config/Resources.Definitions` (id estável, nome livre); conceder por `ResourceService.grant(player, id, qtd, fonte)` com fonte de `Config/Resources.Sources`; o cliente lê o atributo `Resource_<id>`; Owner Panel ganha Give/Take sozinho |
| Custo com vários recursos ou custo + mudança de estado (reroll, compras de gameplay) | `PlayerDataService.transact(player, { coins, resources }, seção, função)`: tudo ou nada, recusado sem salvamento; `flush` antes de anunciar sucesso |
| Recompensa de missão com recurso | `rewards.resources = { [id] = qtd }` em `Config/Quests` (validado pelo `QuestCatalog`) |

## 10. Padrões

Regras em `CLAUDE.md`. Na prática do código: serviços são tabelas de funções com estado local ao módulo; objetos com ciclo de vida (`Boss`, `BossAI`) têm `Destroy` idempotente; funções que podem falhar devolvem `(valor, nil)` ou `(nil, "ReasonCode")`; códigos de motivo vão ao cliente e viram texto em `Interface.client`; tempo sempre com `os.clock()`; números só em `Config`.

## 11. Pipeline de assets

`assets/<Nome>/generate_*.py` (Blender) gera `.blend`, `.glb`, renders e `*_stats.json`/`*_report.md` → importação manual no Studio para `ServerStorage` → scripts em `tools/` posicionam no mapa (`ReplaceEnvironmentModels.lua`, `ReplaceBossGate.lua` têm modos `REPORT` e `RESTORE`; `BuildArena.lua` copia o portão para a arena). Triângulos atuais nos relatórios: BossGate 136 k; árvores 38 k a 52 k cada. Nada disso é tocado por Rojo, testes ou diagnósticos.

## 12. Missões (Quest System V1)

Não existe missão oficial. `Config/Quests` só tem `TestTrial`, conteúdo de teste que existe com `DevMode` ligado.

**Fluxo.** Um sistema anuncia um fato já validado em `GameEvents` → `QuestService` procura no índice do catálogo as missões com objetivo que escuta aquele evento → aplica só aos objetivos que estão contando (missão disponível, iniciada, etapa ativa) → grava na seção `quests` → avisa o cliente. Não há loop por frame nem script por missão. O progresso é automático: ninguém precisa aceitar missão (exceto as `activation = "Manual"`).

**Estado salvo** (`quests.states[questId]`): `progress` (contadores, posição de sequência, condições "agora" já cumpridas), `found` (descobertas únicas), `activated`, `completed`, `claimed`. Contadores vão no autosave; objetivo concluído, descoberta, início, conclusão e resgate pedem save prioritário. O que foi salvo é lido com desconfiança (`QuestLogic.readState`); missão que não existe mais é preservada.

**Tipos de objetivo** (`Quests/ObjectiveTypes`):

| Tipo | Conta | Campos |
|---|---|---|
| `DefeatBoss` | vitória recompensada pela arena (≥ 5%) | `count`; filtros `element`, `items`, `family`, `category`, `minItems`; condições `noDeath`, `noDamage`, `maxTime` |
| `DealDamage` | vida realmente removida do boss | `count` (total); `skills`, `element`, `basic` |
| `UseSkill` | uso de skill (o Dash só se listado) | `count`; `skills`, `element` |
| `Interact` | objetos distintos, cada um uma vez | `targets`, `count` opcional |
| `InteractRepeat` | o mesmo objeto várias vezes | `object`, `count` |
| `InteractSequence` | objetos em ordem exata; erro reinicia | `sequence` |
| `Discover` | regiões distintas, cada uma uma vez | `targets`, `count` opcional |
| `ReachLevel` | nível atual (lido na hora) | `level` |
| `UnlockSkills` | skills específicas na coleção (lido na hora) | `skills` |
| `OwnSkills` | tamanho da coleção (lido na hora) | `count` |

Os três últimos são condições do presente: não dependem de histórico e são fixadas como cumpridas na primeira vez em que valem com o objetivo ativo. Os demais só contam o que acontece depois que o objetivo passa a contar.

**Cadastrar uma missão.** Entrada em `Config/Quests` com id permanente:

```lua
EmberTrial = {
	name = "...", description = "...",
	prerequisites = { level = 10 },
	sequential = true,
	steps = {
		{ description = "...", objectives = {
			{ id = "bosses", type = "DefeatBoss", count = 3, element = "Fire", description = "..." },
		} },
		{ description = "...", hidden = true, objectives = {
			{ id = "altar", type = "Interact", targets = { "EmberAltar" }, requires = { equipped = { "SkillId" } }, description = "..." },
		} },
	},
	rewards = { abilities = { "SkillId" } },
},
```

- **Sequencial:** `sequential = true`; cada etapa só conta depois da anterior. Sem isso, todas as etapas contam juntas (missão cumulativa).
- **Secreta:** `secret = true` esconde a missão inteira até o jogador fazer progresso nela (ou até `reveal = { ... }` valer). `hidden = true` numa etapa ou num objetivo esconde só aquele texto até ser alcançado.
- **Conceder uma skill:** `rewards.abilities`. O resgate chama `ProgressionService.unlockAbility(player, id, "SkillQuest")`. `claim = "Auto"` concede na conclusão; o padrão é o botão na janela Skills.
- **Início manual:** `activation = "Manual"` (botão), ou também `activationObject = "IdDoObjeto"` (começa ao interagir com o objeto).
- O id de um objetivo é salvo: não renomear depois de publicado.

**Registrar objetos no mapa** (Studio ou script de cenário; nada no Rojo):

| O quê | Como |
|---|---|
| Objeto interativo | Model ou BasePart, tag `QuestObject`, atributo texto `QuestObjectId`. Opcionais: `ObjectText`, `ActionText`, `InteractDistance` (até 30), `HoldDuration` |
| Região / local | BasePart (volume do lugar; `CanCollide` desligado, invisível, `CanTouch` ligado), tag `QuestRegion`, atributo texto `QuestRegionId` |

O servidor cria o prompt (tecla E) e valida cada uso. Várias instâncias podem ter o mesmo id e contam como a mesma coisa. Limite: exploração depende da posição do personagem, que o cliente controla; o servidor confere distância e volume, mas isso não impede um cliente adulterado de se mover até lá.

## 13. Indicadores de recompensa pendente (Notification System V1)

Círculo vermelho com número no botão da HUD cuja interface tem algo a resgatar. Hoje só as missões alimentam o canal `Skills`.

- `Shared/Notifications`: `Notifications.new()` devolve um contador por **canal** (um botão da HUD) e **fonte** (quem conta dentro do canal; o canal mostra a soma). Canais previstos em `Notifications.Channels`: Skills, Inventory, DailyRewards, WeeklyContracts, Achievements, Relics, ElementalMastery, Awakening, Events.
- Nada é salvo nem lembrado: a quantidade é sempre derivada do estado real que o dono já tem e reenviada com `set` quando esse estado muda. Abrir a janela não apaga nada; só a recompensa deixar de ser resgatável.
- Missões: `QuestText.claimable(views)` filtra as visões com `canClaim` (o servidor só marca missão concluída, não resgatada e visível). `Interface.client` recalcula em `onQuestsChanged`, que a `SkillsWindow` chama na carga, em cada `QuestUpdate` e depois de um resgate. Sem remote novo e sem polling.
- `client/UI/MasteryWindow` (provisória, botão "Mastery" da HUD): só leitura do `GetMastery`, seis elementos na ordem de `Config/Mastery.Elements`, selo TESTE na trilha de teste, estados (em andamento, prova concluída aguardando XP, XP suficiente aguardando a prova, indisponível com motivo, máxima). Lê ao abrir, a cada 3 s enquanto aberta e quando um `Stat<Nome>` muda; nunca abaixo do `ReadCooldown`, nunca fechada; ao fechar desliga conexões e apaga os cartões. Nenhum cálculo de regra no cliente.
- `client/UI/EconomyUi` (provisória, Fase 3): botões Poções / Loja / Diárias da HUD, uma janela de economia por vez (`PotionsWindow`, `ShopWindow`, `DailyWindow`, construídas com `UI/Panel`), cronômetros fixos `EconomyTimers` (poções ativas e viajante aberto), prompt de mercador (E) abre a loja. Só mostra respostas de `GetDaily`, `ShopAction`, `UseConsumable` e os empurrões `DailyUpdate` / `EconomyEvent`; contagens só pelos limites do servidor (`GetServerTimeNow`); pedidos nunca abaixo dos limites de `GameConfig.Economy`, nenhum enquanto fechada.
- `client/UI/Badge`: `Badge.attach(botão)` devolve `setCount(n)`; com `true` no segundo argumento vira um ponto vermelho (usado nas linhas da `SkillsWindow`).
- Na `SkillsWindow`: ponto vermelho na skill cuja missão tem recompensa; sem skill escolhida, a lista "Rewards waiting" mostra todas as missões resgatáveis com o botão.

Conectar uma interface futura:
1. O botão novo na HUD entra na tabela `badges` de `UI/Hud` com o nome do canal (`Badge.attach(botão)`).
2. Onde o cliente recebe o estado daquele sistema, chamar `notifications.set(Notifications.Channels.<Canal>, "<Fonte>", quantidade)` toda vez que o estado mudar, contando a partir do próprio estado.
3. O servidor continua sendo a fonte da verdade: a quantidade vem de dados que ele já envia.

## 14. Administração do dono (Owner Administration V1)

**Ligar:** colocar o UserId numérico do dono em `server/Admin/AdminConfig.luau` (`OwnerUserId`). Com 0 a administração está desligada: todo pedido é recusado e o painel não existe para ninguém.

**Fluxo.** `OwnerPanel.client` pergunta uma vez ao servidor (`AdminRequest("Refresh")`). Só o dono recebe resposta positiva; para os demais o script termina sem criar nada. Para o dono, F4 abre o painel, montado a partir do catálogo de ações e do retrato (`data`) que o servidor devolve em cada resposta. Cada botão só envia `ação, UserId do alvo, valor, confirm`; `AdminService.handle` autoriza e valida tudo de novo.

**Ações** (uma lista fixa; não há comando livre):

| Categoria | Ações |
|---|---|
| Progression | `SetLevel` (1 a 100), `AddXp`, `RemoveXp` (só do nível atual) |
| Skills | `GrantSkill`, `RemoveSkill`*, `GrantAllSkills` (só oficiais) |
| Inventory | `AddCoins`, `RemoveCoins`, `SetCoins`*, `GrantItem`, `RemoveItem`* (itens iniciais não saem) |
| Quests | `CompleteQuest` (a recompensa continua sendo resgatada normalmente), `ResetQuest`* (recompensa já entregue nunca é dada de novo) |
| Player | `Heal`, `TeleportToHub`, `TeleportToGate`, `GoToPlayer` (move o dono), `SaveNow` |
| Arena | `EndEncounter`* (sem recompensa; também libera uma reserva), `ClearQueue`* |

\* destrutiva: o painel pede um segundo clique e o servidor exige `confirm = true`.

- Mudanças de nível, skills e itens são recusadas (`InCombat`) enquanto o alvo participa de um encontro ativo.
- Persistência: tudo passa pelo `PlayerDataService`. A resposta diz `saved = "Pending"` (aplicado em memória, save prioritário pedido), `"Confirmed"` (ação `SaveNow`, que espera o DataStore) ou `"SessionOnly"` (sessão sem salvamento). Só jogadores conectados e com perfil carregado.
- Registro: cada ação executada ou recusada por regra vira uma linha `ADMIN_ACTION` no log e uma entrada em memória (`AdminConfig.LogSize`, as mais antigas saem) com administrador, alvo, ação, valor, antes, depois, horário e resultado. Tentativa de não-dono: `ADMIN_UNAUTHORIZED`, no máximo uma por jogador a cada `WarnInterval`.

**Adicionar uma ação:** uma entrada `{ name, label, arg, destructive, blockedInCombat, persistent, needsTarget, run }` na lista de um módulo `server/Admin/<Categoria>Actions` (ou um módulo novo listado em `ACTION_MODULES` do `AdminService`). `run(context)` chama o serviço dono da regra e devolve `ok, motivo, antes, depois`. Nenhuma mudança no cliente. Se a ação precisar de uma operação que o serviço ainda não tem, criar a entrada no serviço, marcada "ADMINISTRATION ONLY".

Limite conhecido: o código do painel é replicado a todos os clientes (é só interface); o que protege é a checagem no servidor.
