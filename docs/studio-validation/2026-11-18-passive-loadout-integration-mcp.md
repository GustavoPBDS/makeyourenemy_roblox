# Validação MCP: Passive Loadout integrado (P-A + P-B), 2026-11-18

- **Onde:** Studio "Ovatsugzpo's Place: 11142026_1", universo de teste 10776742534, place 130503403836135. Nenhum outro
  Studio tocado. Place **não salvo** nem publicado. DevMode inalterado.
- **Código:** `main@96f3b01` (P-B integrada), servido pelo `rojo serve` da worktree Content na porta 34873, reiniciado por
  causa do remote novo. Sincronização conferida antes dos testes: 160 scripts e 1.084.750 bytes no Studio iguais ao `src`
  local; `ReplicatedStorage.Remotes.SetPassive` é RemoteFunction.
- **Método:** Play em Studio; pedidos pelo cliente (`SetPassive`, `EquipSkill`, `AdminRequest` do Owner Panel) e cliques
  reais do mouse na janela Skills; DataStore só lido (`GetAsync` em `PlayerData_v1`, chave do dono) no modo Edit.
  Nenhuma escrita direta no DataStore, nenhuma exclusão, nenhum lock manual.

## Estado inicial (GetAsync)
V3 (`migratedFrom = 2`), nível 2 / 0 XP, 102 moedas, 3 Reforge Crystal, `ShadowFang`, missão `TestTrial` concluída e
resgatada, loadout Fireball / Energy Blast, sem `passives`, seis `testRolls`, sem campo `session`.

## Resultados (TESTE MANUAL via MCP)
| Verificação | Resultado |
|---|---|
| Dados V3 preservados ao carregar | ✅ nível, moedas, cristais, item, missão, loadout e `testRolls` iguais ao inicial |
| Skills de teste sem papel dão 0% | ✅ atributos = base (HP 100, Damage 0, CC 5%, CD 100%, Regen 0,01%, Speed 16, DR 0) |
| Passiva a 20% | ✅ `SetPassive(1, TestMythic)` → Damage 0,0117468 (= 20% de 0,058734) |
| Passiva → ativa | ✅ `EquipSkill(2, TestMythic)` → sai das passivas, Damage 0,058734 (100%) |
| Ativa → passiva | ✅ `SetPassive(1, TestMythic)` → slot ativo 2 esvaziado, volta a 20% |
| Passiva → outra passiva | ✅ slot 1 → slot 3, sem duplicação, atributos iguais |
| Sem dupla contagem | ✅ em todos os passos a skill aparece em um só lugar e os atributos batem com a parcela esperada |
| Slots por nível | ✅ nível 2: slots 1–5 preenchidos, slot 6 → `SlotLocked` (log debug `SKILL_PASSIVE_REFUSED`) |
| Fechar e reabrir com o nível | ✅ nível 10: slot 6 aceito (TestLegendary); nível 2: slot 6 continua salvo, bônus some; nível 10: volta com atributos idênticos |
| Botão provisório na janela Skills | ✅ clique real: Test Rare (passiva no slot 4) mostra "Remove from passives (slot 4)" → slot 4 esvaziado; o botão vira "Set as passive" → clique devolve ao primeiro slot vazio (4) |
| Persistência | ✅ Stop → GetAsync: `passives` p1–p6 salvas, `testRolls` idênticos (nenhum novo sorteio), moedas, cristais, item e missão intactos, sem `session` (liberada) |
| Reconexão | ✅ novo Play: mesmas passivas, mesmos atributos (Damage 0,0117468, CD 1,0298208, Speed 16,19095625, DR 0,00152775…), 102 moedas, 3 cristais |
| `ClearPassives` persiste | ✅ com confirmação; Stop → GetAsync: `passives` ausente |
| Liberação da sessão | ✅ sem campo `session` após cada Stop |

Observação: o primeiro clique de teste, numa coordenada errada, caiu no botão do slot ativo Z e desequipou Fireball
(comportamento normal desse botão); restaurado no fim. Na janela, o último item da lista (Test Uncommon, y 356–386) fica
por cima dos botões de slot (y 358–398): sobreposição visual a conferir na etapa D (interface), não corrigida.
Console: só os avisos já conhecidos de preload de texturas da Fireball V2 (`VFX_ASSET_PRELOAD_FAILED`), sem erros.

## Restauração
`ClearPassives`, `SetLevel 2`, `EquipSkill(1, Fireball)`, `EquipSkill(2, EnergyBlast)` pelo painel/remotes. GetAsync
final: V3, nível 2 / 0 XP, 102 moedas, 3 cristais, `ShadowFang`, `TestTrial` resgatada, loadout Fireball / Energy Blast,
sem `passives`, seis `testRolls` com as mesmas qualidades, sem `session`. Só `meta.saveToken`/`updatedAt` mudaram.

## Não testado aqui
Recusa `InCombat` durante encontro (coberta no harness), sessão sem salvamento, multiplayer, servidores diferentes.
