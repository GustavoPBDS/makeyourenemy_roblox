# Validação MCP — Fase 3: F-CLI, D-A e X-A (2026-11-19)

Universo de teste **10776742534** (place 130503403836135), Rojo da `content` na porta 34873 (`881a98e`), DevMode `true`.
Nada salvo no place, nada publicado. testar2 não foi tocado.

## Método
- **Sincronização:** os 5 remotes novos (`GetDaily`, `DailyUpdate`, `UseConsumable`, `ShopAction`, `EconomyEvent`) e os
  módulos da Fase 3 foram conferidos no Edit antes do Play.
- **Sonda de leitura:** Script temporário criado só durante o Play, com operações fixas e sem execução de código:
  `getSnapshot`, `DailyService.describe` e `AdminService.handle` com o UserId do dono.
  - A sonda foi apagada ao parar o Play (conferido no Edit nos dois Plays).
- **Combate real:**
  1. `TeleportToGate` do painel;
  2. E segurado 2 s no portão (reserva);
  3. `CreateBoss("HumanoidAgile", {"ShadowFang"})` pelo cliente;
  4. Fireball (`UseAbility(1, direção)`) e M1 (`BasicAttack`) pelo cliente.
  - Assistência: `Heal` do painel a cada 2 s, sem efeito no dano ao boss.
  - Uma 1ª tentativa terminou em `Wipe` antes do ataque: `rewarded=0`, nenhuma moeda (correto).
- **Reroll real** pelo remote `Reroll` do cliente.

## Resultados

| Caso | Evidência | Resultado |
|---|---|---|
| Perfil | `version 4`, persistente; seções `daily`, `boosts`, `shop` presentes (as duas últimas vazias) | OK |
| Dados das Fases 1 e 2 | `testRolls` (TestMythic q 9618…), `rerollRev` 8, ShadowFang, quest TestTrial resgatada, Mastery de teste Fire 19 / Water 0, nível 4 | OK, idênticos |
| Fórmula de moedas (B1) | boss vida 240 + ShadowFang (Uncommon): floor((10 + 12 + 6) × 0,5 × 1) = 14. Moedas 42 → 81 = 14 + 25 da missão `DevFinalBlow` paga automaticamente | OK |
| Diárias provisórias | 4 missões (`DevFinalBlow` 1, `DevDefeat` 2, `DevFireball` 0,5, `DevDamage` 1,5), 25 moedas + 65 XP cada | OK |
| Progresso por fatos reais | golpe final 1/1 concluído e pago; Defeat 1/2; Fireball 0,47/0,5; dano 1,0/1,5 | OK |
| Painel | `CompleteDailyMission 1` → `AlreadyDone`. As missões 2 e 3 pagaram +25 e +65 (25 + bônus do dia 1 de 40): ciclo dia 1/7, contado uma vez. A missão 4 pagou só +25 | OK |
| Duplicação | `RetryDailyRewards` 3× → `paid 0 counted false`, moedas inalteradas | OK |
| Sandbox | +24 h: dia 20777, conjunto novo; 3 missões → dia 2/7 com `ExperienceBasic 1`; repetição recusada (`refused 2`). +24 h e +72 h: 3 faltas → `day 0/7 resets 1` | OK |
| Sandbox isolado | perfil real idêntico (JSON igual antes/depois); calendário real no dia 20776 | OK |
| Calendário | agora: dia 20776, quinta (4), semana 2968; +20 h: 20777, sexta | OK |
| Economia (leitura) | moedas 196, ReforgeCrystal 2, multiplicadores ×1, `boosts -`, `shop {}` | OK |
| Reconexão | 2º Play: V4, mesmo dia 20776 e mesmas 4 missões (todas pagas), ciclo `n 1 countedDay 20776`, moedas 196, nível 7 / 105 XP, dados das Fases 1 e 2 iguais | OK |
| Reroll (B5) | `Start TestCommon`: moedas 196 → 96 (100) e cristal 2 → 1; `Decline` manteve HealthRegen q 10420, sem pendência, `rerollRev` 10 | OK |

## Não reproduzível no Studio (coberto no harness)
- Virada real de dia, semana e janela do mercador.
- Dias perdidos offline e reinício do ciclo.
- Troca de servidor.
- Sessão sem salvamento.
- Bônus de poção.

Testes em `Time.spec`, `Daily.spec`, `PlayerData.spec`, `Reward.spec` e `MasteryLive.spec`.

## Fora do escopo
- Poções, mercadores e interfaces (Desktop): `boosts` e `shop` só foram conferidos como preservados.
- Observação: o texto do resumo do painel mostra frações de ponto flutuante (ex. `1.0000000000000002/1.5`). É só exibição.
