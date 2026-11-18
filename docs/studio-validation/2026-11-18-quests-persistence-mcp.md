# Validação por MCP: Quest System V1 e persistência normal (solo), 2026-11-18

Branch `content` @ ce69f79 (registro movido para `docs/studio-validation/` na integração). Instância de teste do Studio (universo 10776742534, confirmado pelo dono como separado do
jogo). Interação real (teclado, mouse, navegação) pelo MCP oficial do Roblox Studio; estado lido só por remotes do
cliente, interface, Output e `GetAsync` (leitura). Nada destrutivo no DataStore; nenhum lock manipulado; place não
salvo nem publicado. **Escopo: um jogador, Studio.** Aprovado pelo dono como concluído nos cenários executados.

## Resultado: tudo PASS
| Cenário | Como | Evidência |
|---|---|---|
| Skill no slot X pela janela Skills | real | barra: Z Fireball, X Blast |
| Boss Gate → criador → boss na arena | real (E, cliques) | `ARENA_ENCOUNTER_STARTED` |
| DealDamage 100 com Energy Blast; etapa 2 revelada | real (X) | remote: 100/100, "Find the test beacon" ativa |
| Morte do boss e recompensa | real | moedas 78 → 102, nível 1 → 2, `ARENA_ENCOUNTER_ENDED defeated=true` |
| Objeto de missão (`QuestTestObjects.lua`, visão Server) | real (E) | prompt criado pelo `WorldInteractionService`; `QUEST_COMPLETED` |
| Notificações | leitura | badge "1" em Skills, ponto na linha, "Completed - reward waiting" |
| Claim | real (clique) | `QUEST_CLAIMED`; botão some; badge e ponto apagam |
| Claim duplicado (remote) | leitura | AlreadyClaimed, TooFast, UnknownQuest, InvalidAction |
| Salvamento e lock | `GetAsync` | progresso, moedas, nível, loadout e claim salvos; `session` vazia após Stop |
| Sair e entrar | real (Stop/Play) | tudo recarregado; claim após reentrar: AlreadyClaimed |

## Esclarecimentos (código e testes, sem alterar DevMode)
- **Itens não são consumidos.** Ninguém além da administração remove itens (`InventoryService.removeItem`, só
  `Admin/InventoryActions`). Ember Core é item inicial (sempre possuído) e continuava no criador após reentrar.
- **Skill de teste com DevMode desligado:** `ProgressionService.hasAbility` só aceita skill `provisional` com DevMode
  ligado; `canUnlockAbility` recusa `provisional`, então ela nunca entra na coleção salva; `SkillService.getLoadout`
  filtra pelo `hasAbility`. O loadout salvo continua com `EnergyBlast`, mas o slot fica vazio e inutilizável num servidor
  público. Coberto por `Skills.spec` "a slot whose skill is not usable does nothing" (12/12 PASS em 2026-11-18).

## Observações
- `VFX_ASSET_PRELOAD_FAILED` em texturas da Fireball V2 e do Burn neste universo, variando entre sessões (BACKLOG C1;
  investigação com o Desktop).
- Em janela pequena (1146×544) o botão "Claim reward" fica abaixo da área visível do painel e exige rolar.
- Não há aviso na conclusão da missão (só no claim).

## Pendências (fora desta validação)
Multiplayer; migração real de dados; session lock entre servidores diferentes; recuperação de dados corrompidos;
validação mobile; aprimoramento visual da HUD; notificação de conclusão de missão.
