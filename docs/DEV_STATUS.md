# Dev Status

Estado de cada parte. Visão geral: `PROJECT_HANDOFF.md`. Como funciona: `docs/ARCHITECTURE.md`.
Níveis de confiança: **Studio** (o usuário testou no Roblox Studio), **Studio via MCP** (sessão automatizada no Studio; cada resultado marcado como interação real ou diagnóstico Luau), **harness** (testes automáticos da lógica do servidor, fora do Studio), **não testado**.

## Confirmado pelo usuário no Studio
- Seleção de itens e configuração do boss (`BossBuilder`); rig, stats e limpeza (`Boss`), incluindo rigs do Avatar Setup.
- Combate: ataque básico, `BossAI`, Energy Blast, Dash Strike; 8 habilidades de boss; acessórios modulares. (As teclas mudaram depois desse teste: ver "Não testado".)
- Recompensas, drops, inventário e persistência.
- Arena pública (portão, invocação, luta em grupo, fila, morte, fim do encontro): funciona; nem todos os casos extremos foram validados um a um.
- Barra de vida do boss: HP atual/máximo e porcentagem de contribuição dos jogadores.
- No place: FrozenForest, as quatro árvores personalizadas e o BossGate 3D definitivo.
- Depois das correções de 2026-11-14 e da persistência nova (teste com dois jogadores reais): a partida multiplayer funcionou durante a sessão; um item obtido por drop continuou salvo depois de fechar o jogo com Alt+F4 logo após recebê-lo e entrar de novo. Os demais casos do roteiro não foram executados e seguem pendentes para a validação pré-lançamento (`PROJECT_HANDOFF.md` seção 8, `docs/PERSISTENCE.md` seção 6).
- Painel provisório de nível (2026-11-15): jogador novo aparece como "Lv 1 · Early Game", depois de reiniciar o `rojo serve` (remote `EquipSkill`). O resto da Progression V1 e do Skill System V1 segue sem teste no Studio.
- Quest System V1 (2026-11-15, com a missão de teste): progresso de combate, etapas sequenciais, revelação de objetivos ocultos e interação com o objeto de teste (tecla E) funcionaram. Não confirmados: resgate da recompensa, persistência do progresso ao sair e entrar, regiões.

## Confirmado no Studio via MCP (2026-11-18, place de teste testar2, sessão sem salvamento)
Registro completo, com a origem de cada resultado: `docs/studio-validation/2026-11-18-gameplay-mcp.md`.
- Progression V1: sete atributos iniciais no personagem; regeneração própria sem a padrão do Roblox; fórmulas de dano normal, crítico e redução (diagnóstico Luau); XP, nível, excedente, teto 100, slots C/V por nível e de volta travados, nenhum atributo por nível (interação real pelo Owner Panel); +50 XP por boss.
- Skill System V1: M1, Q, E, janela Skills, equipar/mover/desequipar, slots vazios e travados, Z/X disparando Fireball e Energy Blast, cooldown que segue a skill, bloqueio do loadout em combate (pelo remote).
- Ciclo real: portão, criação do boss, arena, vitória, XP, moedas e Voltar ao HUB; derrota por morte.
- Owner Panel: F4 abre; abas Progression e Skills usadas.
- Não validado por esta rodada: persistência real, multiplayer, aparência dos VFX, toque, `OwnerUserId = 0`.

## Confirmado no Studio via MCP (2026-11-18, universo de teste 10776742534, com DataStore, um jogador)
Registro: `docs/studio-validation/2026-11-18-quests-persistence-mcp.md`.
- Quest System V1 com a missão de teste, por interação real: dano com Energy Blast, boss, revelação da etapa 2, objeto `TestBeacon` (E), indicadores (círculo, ponto, "reward waiting"), resgate pelo botão; resgate duplicado recusado pelo remote (`AlreadyClaimed`, `TooFast`, `UnknownQuest`, `InvalidAction`).
- Persistência normal **solo, em Studio**: progresso, resgate, moedas, nível e loadout salvos; lock liberado no Stop; tudo recarregado ao entrar de novo; resgate após reentrar recusado.
- **Não aprovados:** multiplayer, migração real de dados, session lock entre servidores diferentes, recuperação de dados corrompidos, mobile.

## Testado no harness (373 testes, `tests/specs`)
VFX (cliente falso): versões dos looks (catálogo `Config/VfxLooks` × arquivos, chaves de textura declaradas por versão, ativa, experimental só em DevMode ou pedida pelo nome, reversão para a aprovada, caminho do servidor desenhando a ativa), adaptador da Fireball no lab (carga → voo → acerto → queimadura na ordem do servidor, `Expired`, `stop` em cada fase, A/B com versão experimental, nada sobra na pasta, na mão ou no alvo, nenhum remote), impostor multidirecional (validação, layouts por ângulo e empacotado, escolha de linha com histerese, troca só com o desenho, giro pelo rastro, âncora sem corte, tempo do manifest C2 com entrada do laço no desenho 4, clipe final por `finish`, sprites sem giro, `setScale`, vistas do impacto pela normal com espelhamento, holder `Attachment`, folha ausente, limpeza), Fireball V2 experimental (V1 continua a do jogo; sem textura nenhuma etapa desenha substituto e `VFX_LOOK_NOT_READY` sai uma vez por etapa; com ids de teste: carga e resíduo na mão, lançamento e laço, fitas em hélice a partir do quadro 2, fragmentos, impacto a 2,13 studs pela normal com vistas e espelhamento, `Expired` vazio, chão na vista frontal, queimadura 3 quadros depois no ponto do impacto encolhendo e com clipe final; cancelamento sem resíduo; `stop` em cada fase; opções do lab 5/7 linhas, atlas compacto, histerese, camadas; qualidade Low; `pitch` no chão; reset no `stopLab`); contrato do registro `client/Vfx`, ciclo de vida de cada efeito (nada sobra: instâncias, conexões, tarefas), `stop`, `timeScale`, componentes; VFX Lab sem interface (guarda de execução, palco isolado, reprodução, loop, presets e teto, cenários, câmeras, alvo móvel, avisos de sobras/textura padrão/mesh ausente/asset que falha, degradação medida, captura, comparação, `stopLab` sem sobras).
Config (referências e campos), fórmulas (BossBuilder, EncounterScaling, Geometry), Boss e BossAI (dano, escala, limpeza, áreas), combate e cooldowns, arena (reserva, fila FIFO, participantes, escala, contribuição de 5%, participação autorizada pelo servidor, perfil ainda carregando, morte, derrota, arena vazia, limpeza), controles (E reservada), recompensas (moedas, drops, pity, concessão única), dados (documento V2, migração V1→V2, falhas de carga, API central, gastos, recibos, autosave e save prioritário, retries, orçamento, saída e shutdown), session lock com dois e três servidores (carga simultânea, troca rápida, lock ativo/expirado/abandonado, sessão antiga sem lock), remotes (argumentos hostis, sessão aleatória com invariantes), progressão (sete atributos e composição de modificadores, limites, dano normal e crítico, redução de dano, regeneração, XP e níveis, estágios, XP por boss, coleção e bônus sem duplicação, persistência, poder na escala), skills (concessão única com fonte, slots por nível, equipar/mover/remover, bloqueio em combate, cooldown por skill, execução pelo slot, loadout salvo e saneado), missões (progresso cumulativo e sequencial, missões secretas, pré-requisitos, condições lidas na hora, filtros de combate, descobertas únicas, sequências, regiões, interações inválidas, início manual, resgate único, concessão de skill, persistência e reconexão, dados salvos danificados, catálogo inválido), indicadores de recompensa pendente (contagem derivada das missões, resgate, reconexão, soma por fonte), Fireball (posse inicial em perfil novo e antigo sem nada salvo e sem bônus; carga, voo e explosão única no tempo e lugar do servidor; spam e argumentos inválidos; fim do alcance sem dano; superfície sólida e raio da explosão; queimadura com tiques fixos, creditada à skill, sem crítico, reiniciando em vez de acumular, uma por jogador; cancelamento por morte; fim com o encontro, sem tarefas órfãs), administração do dono (autorização só pelo UserId, validação de ação / alvo / valor / confirmação, nível e slots, concessão e remoção de skills, moedas e itens, conclusão e reset de missões sem recompensa duplicada, persistência, teleportes sem acesso à arena, encerramento da arena sem recompensa, registro). Limites do harness: `docs/TOOLKIT.md` seção 3.

## Não testado
- **Na `main` desde 2026-11-16 (`7d2e100`)**: integração ArtPipeline × VFX Lab (versões dos looks, adaptador da Fireball no lab, A/B, impostor) e Fireball V2 ativa. Lab: pico de impostores por run, tier de qualidade e folhas desenhadas no relatório. `gameplay` e `content` sincronizadas na mesma base (`docs/WORKFLOW.md` seção 8). A Fireball V2 (que usa versões e impostor) rodou no Studio; os itens V1–V6 não foram confirmados um a um (`PROJECT_HANDOFF.md` seção 8).
- Fireball V2: direção artística aprovada pelo dono no Studio em 2026-11-16; 18 ids publicados e carregados; validação técnica aprovada para a configuração padrão (estresse ×20 e ×50 contra a V1, limpeza, regressão da V1; `docs/art-production/fireball/V2_STUDIO_RECORD.md`). Qualidade Low aprovada (R6). **Ativa** (`234af73`, na `main` desde `7d2e100`; V1 aprovada para comparação e reversão); combate normal com `DevMode` desligado aprovado pelo dono (Z1–Z9). Não visto: 7 linhas, celular; custo de CPU/GPU não medido (teto de 60 FPS).
- **Etapa Terra + Gelo, na `main` desde 2026-11-17** (merge da `integration`): kits visuais V1 aprovados pelo dono no Studio como base reutilizável. Terra: `client/Vfx/Earth`, `EarthStudy/A|B|C`, 4 texturas e 7 malhas importadas à mão em `ReplicatedStorage.Assets.Vfx.Earth` (fora do Rojo). Gelo: `client/Vfx/Ice`, `IceStudy/A|B|C`, 7 texturas; `Vfx/KitTuning` genérico. 59 ids publicados (48 anteriores + 11). Custo de C ×10 e pendências: `earth/STUDY_V1.md` 6 e `ice/STUDY_V1.md` 6 (Gelo com p95 de 30,9 ms e `PERF_DEGRADATION`; a limpeza residual não foi comprovada pelos trechos). Demonstradores não são skills. Seguida pela etapa Lava + Vento.
- **Etapa Lava + Vento, na `main` desde 2026-11-17** (merge da `integration`): kits experimentais V1 aprovados pelo dono no Studio, com refinamento artístico pendente. Lava: `client/Vfx/Lava` sobre o kit Earth (7 malhas e pool compartilhados; extensões opcionais no Earth sem mudar o comportamento original), `LavaStudy/A|B|C`, 4 texturas. Vento: `client/Vfx/Wind`, `WindStudy/A|B|C`, 2 texturas; `Vfx/KitDriver` genérico. 65 ids publicados (59 anteriores + 6). Custo de C ×10 e pendências: `lava/STUDY_V1.md` 6 e `wind/STUDY_V1.md` 6 (a limpeza residual não foi comprovada pelos trechos). Demonstradores não são skills. Seguida pela etapa Luz + Escuridão + Fogo Azul.
- **Etapa Luz + Escuridão + Fogo Azul, na `main` desde 2026-11-17** (merge da `integration`): encerra a **produção inicial dos dez kits visuais** da biblioteca elemental V1 (Fireball V2 com Burn, Lightning, Water com Healing, Terra, Gelo, Lava, Vento, Luz, Escuridão, Fogo Azul). Luz: `client/Vfx/Light`, `LightStudy/A|B|C`, 4 texturas, aprovada artisticamente (preservar a aparência). Escuridão: `client/Vfx/Darkness`, `DarknessStudy/A|B|C`, 3 texturas, experimental com refinamento pendente. Fogo Azul (vertente visual de Fire, não é elemento): `client/Vfx/BlueFire`, `BlueFireStudy/A|B|C`, 4 texturas, experimental, abaixo do esperado. 76 ids publicados (65 anteriores + 11). Custo de C ×10 (B ×10 no Fogo Azul) na seção 6 de `light/`, `darkness/` e `bluefire/STUDY_V1.md` (a limpeza residual não foi comprovada pelos trechos). Todas as pendências dos dez kits: `docs/art-production/BACKLOG.md`. Demonstradores continuam experimentais, não são skills.
- **Etapa Lightning + Water, na `main` desde 2026-11-17** (merge da `integration`): Studio pelo dono, encerrada como satisfatória. Lightning: `LightningStudy` A/B/C otimizado (C ×20 High p95 79,7 → 20,7 ms; C ×50 High 34 ms, 100 descargas ativas, zero sobras; `docs/art-production/lightning/PERFORMANCE.md` 8). Water: kit `client/Vfx/Water`, demonstradores `WaterStream` A/B/C (frente `head-mid` aprovada e padrão; `off`/`reduced` preservados) e `WaterHeal` (H2 aprovada); stress medido com `reduced` (`docs/art-production/water/V1_STUDIO_RECORD.md` 8). 48 ids publicados (18 Fireball + 30 Lightning/Water). Suite do lab (`tools/vfxlab/MYEVfxSuite.lua`) e pré-carga com tentativas (`client/Vfx/Preload`; harness, sem rodada própria no Studio). Demonstradores não são skills. Próxima etapa: Terra (`gameplay`) e Gelo (`content`), a iniciar.
- MYE VFX Lab V1: aprovado pelo usuário no Studio em 2026-11-16 (palco, efeitos, loop, stress, cenários, câmeras, captura, comparação, relatório). Correção do F7 (reexibir a interface) só no harness: conferir no Studio que F7 alterna a interface, que o botão "Show UI (F7)" aparece só com a interface oculta e some na captura, e que a HUD do jogo volta ao sair.
- Owner Administration V1 no Studio: F4 e as abas Progression e Skills rodaram via MCP (2026-11-18); faltam as outras abas, a confirmação de ações destrutivas e F4 com `OwnerUserId = 0` ou com outro jogador.
- Notification System V1 no Studio: círculo e ponto confirmados via MCP (2026-11-18); falta a notificação de conclusão de missão (hoje só há aviso no resgate) e o aprimoramento visual da HUD. Em janela pequena o botão "Claim reward" fica abaixo da área visível do painel.
- Quest System V1 no Studio, o que falta confirmar: detecção de regiões por toque; missões com mais de um jogador.
- Fireball no Studio (só harness no servidor): nada do que o cliente desenha ou toca foi visto rodando: carga, projétil, explosão, queimadura, animação `FireballCast`, sons, níveis de qualidade, importação de texturas e meshes, prévia da animação sem publicar. Texturas, meshes e poses foram conferidas só em renders do Blender. Roteiro F1 a F5 em `PROJECT_HANDOFF.md` seção 8; guia em `docs/ART_PIPELINE.md`.
- Skill System V1 no Studio: rodou via MCP (seção acima); faltam botões de toque, o aviso da janela ao trocar skills em luta e o loadout depois de sair e entrar (persistência).
- Progression V1 no Studio: rodou via MCP (seção acima); faltam subir de nível pelo XP de boss, nível/XP depois de sair e entrar e a regra dos 5% com dois jogadores (P2 e P5).
- Persistência nova (session lock, documento V2 e migração, salvamento híbrido, remoção do jogador quando a carga falha) com DataStore e servidores reais: `docs/PERSISTENCE.md` seção 6.
- No Studio, as três correções de 2026-11-14 (só harness): acesso à arena autorizado pelo servidor (MYE-001), portão recusando quem ainda carrega dados (MYE-002), teclas novas Q = Dash Strike, Z = Energy Blast, E só interação (MYE-004).
- `tools/diagnostics/MYEDiagnostics.lua` no Studio (só contra o jogo falso do harness).
- Cliente (`src/client`) não tem teste automático; HumanoidAgile selecionável e layout em celular não foram confirmados.
- Casos extremos da arena no Studio e verificações pedidas pela auditoria: `PROJECT_HANDOFF.md` seção 8.

## Scripts de cenário (`tools/*.lua`, fora do Rojo, rodados à mão em modo Edit)
- `BuildMapBlockout.lua` — blockout V3 em `Workspace.GameWorld` (recusa substituir sem `FORCE_REBUILD`).
- `MigrateToGameWorld.lua` — migração única do antigo `MapBlockout`.
- `BuildFrozenForestArt.lua` — art pass procedural da floresta.
- `ReplaceEnvironmentModels.lua`, `ReplaceBossGate.lua` — trocam modelos procedurais pelos importados (modos `REPORT` e `RESTORE`).
- `BuildArena.lua` — cria `GameWorld.Arena` (`Center`, `PlayerSpawn`, `BossSpawn`, cópia do portão). Sem ela o portão responde "arena não pronta".

Não rodar nenhum deles sem pedido: o mapa atual está aprovado.

## Onde colocar assets (ServerStorage, fora do Rojo)
- `Rigs/<familyId>`: Model com Humanoid + HumanoidRootPart (Motor6D ou AnimationConstraint).
- `Accessories/<asset>`: Model ou BasePart; pivot = ponto de encaixe.
- `EnvironmentAssets/FrozenForest/<nome>`: árvores usadas pelo art pass (pivot na base).

## Regras de dados (não quebrar; cobertas por `PlayerData.spec` e `Reward.spec`)
- Carregar exige o session lock; escrever exige ainda ter o lock. Sessão que perde o lock para de alterar e de escrever.
- Carga que não conclui nunca escreve e nunca vira perfil padrão. Fora do Studio o jogador é removido; sessão sem salvamento só no Studio.
- Dado ilegível ou de versão mais nova não é sobrescrito. V1 é migrado para V2 preservando moedas, itens, pity e campos desconhecidos.
- Dados salvos só mudam pela API do `PlayerDataService`; saldo nunca fica negativo.
- Recompensa: uma por jogador por boss (`boss.rewardedUserIds`); o encontro termina uma única vez (`finishEncounter`).

## Provisório / limitações conhecidas
- A interface atual é provisória e será substituída. Ícones são emojis; "Voltar ao HUB" em português, resto em inglês.
- Poder do jogador na escala do boss = dano esperado relativo ao jogador base. Como nenhuma habilidade real tem bônus ainda, todos valem 1 e o boss segue escalando só pela quantidade.
- Uma skill oficial: Fireball (Fire, inicial; números provisórios). As outras cinco iniciais estão só planejadas (`docs/GAME_DESIGN_V2.md` §16). Energy Blast segue como teste (`DevMode`). A concessão (`unlockAbility`) é testada com skills de teste, e nenhum sistema de obtenção a chama ainda.
- ArtPipeline (2026-11-16): skill `/mye-art-production`, base de conhecimento dos nove estilos visuais (`docs/art-production/knowledge/`), biblioteca de 14 assets originais de demonstração (`assets/VfxLibrary/`) e proposta da Fireball V2 (`docs/art-production/fireball/PLAN-V2.md`). A biblioteca da geração 1 foi conferida só em render. A Fireball V2 (iteração C2) foi implementada, publicada e aprovada no Studio e é a versão ativa.
- Fireball sem assets publicados: `Config/VfxAssets` está com todos os ids vazios (texturas, animação, sons). Até o dono importar e publicar, o jogo usa partículas padrão do Roblox, sem animação (fora do Studio) e sem som.
- Cooldowns ficam na memória do servidor: sair e entrar zera o cooldown de uma skill.
- Não existe missão oficial nem objeto de missão no mapa: o catálogo só tem `TestTrial` (`DevMode`), e os objetos de teste são criados por `tools/diagnostics/QuestTestObjects.lua` durante o Play.
- Missões não expiram nem reiniciam (diárias e contratos semanais não existem). Exploração depende da posição do personagem, que o cliente controla.
- Atributos base, curva de XP e XP por boss são provisórios.
- Valores de combate, recompensas, drops e arena são iniciais. Moedas sem uso.
- Persistência nova sem uso em produção: riscos restantes em `docs/PERSISTENCE.md` seção 7 (servidor que cai segura o lock por até 15 min).
- Projétil atravessa paredes; sem indicador de cooldown; sem animações de golpe.
- Com mais de 20 contribuintes iguais ninguém atinge 5%.
- `GameConfig.DevMode = true` (logs DEBUG).
- Pré-carga de VFX (`client/Vfx/Preload`) passa strings `rbxassetid://` ao `PreloadAsync`; no testar2 isso falhou para Images ainda fora do cache (`VFX_ASSET_PRELOAD_FAILED` nas 13 texturas da Fireball V2 / Burn), enquanto num `Decal` as mesmas ids carregam. No universo 10776742534 o mesmo aviso variou entre sessões (13 e depois 10). Não corrigido; pendência `docs/art-production/BACKLOG.md` C1.
- Dash anda cerca de 20,5 studs com `distance = 18`: o embalo depois de remover a `LinearVelocity` soma ~2,5 e cada frame de atraso do `Debris` soma 1,5. Não alterado.
- HP não é restaurado ao entrar na arena nem ao voltar ao HUB (decisão pendente).
- ForgeGUI MCP instalado, nunca usado.

## Pendente
- 13 achados abertos em `docs/audits/2026-11-14-baseline.md` (1 médio: MYE-003; 12 baixos). Corrigidos: MYE-001, 002, 004, 005, 006, 017.
- Game Design V2 (`docs/GAME_DESIGN_V2.md`, 2026-11-18): **nada implementado**. Substats, reroll, recursos empilháveis, marcos de coleção, Mastery, relíquias, Awakening, diárias, contratos, bênção, Guardiões, Enhanced/Ascended, modificadores e mercador estão só especificados. Plano e decisões pendentes: `docs/design-v2/PLAN.md`. O bônus fixo por skill (`bonuses`) é o mecanismo V1 a ser substituído.
- Validação 2026-11-18, ainda pendente: multiplayer; migração real de dados; session lock entre servidores diferentes; recuperação de dados corrompidos; mobile; aprimoramento visual da HUD; notificação de conclusão de missão.
- Distância do Dash (~20,5 studs com `distance = 18`; até ~23,5 sob carga): decidir se é aceitável ou corrigir o embalo/`Debris` (registro `docs/studio-validation/2026-11-18-gameplay-mcp.md` seção 2). Não alterado.
- Tutorial solo (não iniciado). Acessórios dos outros 5 itens; peças corporais.
