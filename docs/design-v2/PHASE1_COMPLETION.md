# Fase 1 do Game Design V2: encerramento (2026-11-18)

Escopo: substats, RNG, reroll, recursos empilháveis, marcos de coleção e Passive Loadout (`GAME_DESIGN_V2.md` §4–6, §20,
§21; contrato `PHASE1_CONTRACT.md`). Fase **concluída**. Nenhuma falha crítica aberta; as limitações estão na seção 5.

Legenda: **IMPL** = implementado na `main`; **HARNESS** = TESTADO (harness, `tests/specs`); **STUDIO** = TESTE MANUAL pelo
MCP no universo de teste 10776742534, com DataStore real, um jogador; **NÃO TESTADO**.

## 1. Sistemas entregues
| Sistema | Onde | IMPL | HARNESS | STUDIO |
|---|---|---|---|---|
| Perfil V3: migração V2→V3, `resources`, leitura defensiva das rolagens, `transact` (moedas + recursos + seção juntos) | `Data/ProfileSchema`, `PlayerDataService` | sim | `PlayerData.spec` (44) | sim: carga, salvamento, lock liberado no Stop |
| Recursos empilháveis (`ReforgeCrystal`), atributo `Resource_<id>`, recompensa de missão, Give/Take no painel | `Config/Resources`, `ResourceService`, `Admin/*` | sim | `Resources.spec`, `Admin.spec` | sim |
| Substats por skill: sorteio único no servidor, qualidade 9500–10500, 100% / 20% / 0% sem dupla contagem, chave do sistema | `Progression/SubstatRoller`, `SubstatMath`, `Config/Substats` | sim | `Substats.spec` (21) | sim |
| Passive Loadout: slots 5/10/15/20 nos níveis 1/10/30/60, `SetPassive`, iniciais e Energy Blast inelegíveis, `ClearPassives` | `SkillService`, `ProgressionService` | sim | `Substats.spec`, `Skills.spec` | sim |
| Marcos decrescentes (1–5 ×1, 6–10 ×0,5, 11+ ×0,25) por raridade | `ProgressionService`, `PlayerStatsService.setSource` | sim | `Substats.spec` | sim (contagem na janela) |
| Reroll: `Start` (confirmação, custo atômico, pendência), `Accept`/`Decline` idempotentes por `txn`, `InCombat`, pendência oficial × teste (C1), recusa de inutilizável (C2), revisão `rerollRev` (S2), `ClearPendingReroll` com log | `RerollService`, `Admin/SkillActions` | sim | `Reroll.spec` (22), `PlayerData.spec` | sim (seção 3) |
| Leitura `GetSkillDetails` (só leitura, rate limit próprio) | `SkillDetailsService` | sim | `Reroll.spec` | sim |
| Interface provisória: janela Skills com substats a 100% e aplicados, slots, slots fechados, marcos, custo, comparação, reabertura após reconexão, recusas | `client/UI/SkillsWindow`, `Interface.client` | sim | não (cliente fora do harness) | sim, com cliques reais |
| Remotes `Reroll`, `GetSkillDetails`, `SetPassive` declarados e classificados | `default.project.json`, `Main.server`, `Remotes.spec` | sim | `Remotes.spec` (argumentos hostis, sessão aleatória) | sim: criados pelo Rojo |
| Simulador sobre os módulos reais (custos de `Config/Substats.Reroll`, slots, marcos) | `tools/sim/*` | sim | `Simulation.spec` (6, inclui o custo do `start` real) | n/a |

Check final: 440 testes, scanner e `rojo build` verdes (`integration` `f8f6c7d`).

## 2. Decisões
- D1–D10 (`GAME_DESIGN_V2.md` §20): valores provisórios de substats e raridades, qualidade 9500–10500, cristal como recurso
  empilhável, chave do sistema só em DevMode.
- P1–P4 (§21): Passive Loadout 100/20/0, slots por nível, marcos decrescentes, iniciais e Energy Blast fora.
- C1: `testPendingReroll` separado, pendências nunca descartadas sozinhas, um reroll por vez, continua V3.
- C2: pendência inutilizável com identidade legível pode ser recusada (sem devolução, rolagens intactas); sem identidade, só
  o painel, com log do conteúdo bruto.
- S2: revisão monotônica `abilities.rerollRev`, conferida dentro da `transact`.
- S3: comportamento atual mantido.
- §10: interface provisória aprovada.
- Hipótese registrada, não implementada: qualidade ±10%.

## 3. Evidências de segurança (revisão final)
Todas as afirmações abaixo foram conferidas no código integrado, no harness e, onde marcado, no Studio.
- A revisão sobe na mesma gravação de `Start` (dentro da `transact`), `Accept`, `Decline` e `ClearPendingReroll`. Fica
  salva e nunca desce na leitura. HARNESS + STUDIO (0→6).
- A revisão é conferida de novo dentro do mutador da `transact`. Um `Start` antigo recebe `StaleRequest`, sem sorteio nem
  cobrança, inclusive depois de reconectar. HARNESS + STUDIO.
- Dois `Start` simultâneos com a mesma revisão cobram uma vez. HARNESS.
- As pendências oficial e de teste ficam isoladas (`visibleFields`); a de teste fica invisível e intocada com DevMode
  desligado. HARNESS (Studio só com DevMode ligado).
- Pendência inutilizável:
  - com identidade: recusável, sem devolução, rolagens intactas; `Accept` recusado. HARNESS;
  - sem identidade: só `ClearPendingReroll`, destrutiva, com confirmação e log `REROLL_PENDING_RECOVERED`. HARNESS.
- Recusar um candidato nunca muda as substats anteriores. HARNESS + STUDIO (Keep duas vezes).
- `GetSkillDetails` não muda nada. HARNESS + STUDIO (rev inalterado).
- A revisão devolvida, a UI e o estado salvo coincidem. STUDIO (seções 4 e 5 do registro).
- Falha de salvamento (`NotConfirmed`), perfil corrompido e concorrência: HARNESS. Nada foi fabricado no DataStore real.

Registros:
- `docs/studio-validation/2026-11-18-phase1-integration-mcp.md` (A + B);
- `2026-11-18-passive-loadout-integration-mcp.md`;
- `2026-11-18-reroll-integration-mcp.md`;
- `2026-11-18-interface-d-mcp.md` (Desktop, testar2);
- **`2026-11-18-phase1-final-mcp.md`** (este encerramento).

## 4. Correspondência simulador ↔ runtime
`tools/sim` lê os custos de `Config/Substats.Reroll` e usa `PassiveShare`, `slotsAt` e `MilestoneReturns` do runtime
(`Model.withConfig`). `params` só guarda hipóteses: distribuições, cenários e variantes, como ±10% e marcos lineares.
`Simulation.spec` compara slots, papéis, marcos e o custo de um `RerollService.start` real.

## 5. Limitações conhecidas (não bloqueantes)
- O catálogo oficial não tem skill de raridade (só Fireball e as iniciais). O Studio validou com as skills de teste das
  seis raridades (DevMode).
- Durante a luta, os cliques na janela não chegaram ao servidor pelo MCP, então a mensagem `InCombat` da UI não foi
  vista. O bloqueio do servidor está comprovado pelo remote. Repetir à mão no Studio.
- "Cancel" fica parcialmente escondido na resolução menor até rolar o painel.
- Interface provisória: sem arte, ícones nem layout definitivo.
- NÃO TESTADO no Studio: DevMode desligado com a Fase 1; multiplayer; session lock entre servidores; migração de perfis
  reais V2→V3; mobile.
- Um `Start` repetido com a revisão atual, depois de resolver a pendência, é uma nova tentativa intencional (permitida por
  design, S2).

## 6. Pendências futuras (fora da Fase 1)
1. Comparar a margem de RNG: ±5% (atual, 9500–10500) contra ±10% (hipótese).
2. Eficiência marginal do reroll em coleções grandes.
3. Revisão do `EncounterScaling` com os atributos da Fase 1.
4. Balanceamento com o catálogo real de skills (depende do conteúdo do dono).
5. HUD final e refinamentos visuais da janela Skills (incluindo o "Cancel" na resolução menor).
6. Testes multiplayer e entre servidores (lock, pendência e revisão ao trocar de servidor com DataStore real).
