# Validação final da Fase 1 pelo MCP (2026-11-18)

Universo de teste 10776742534 (place 130503403836135), Studio do CLI, um jogador (dono, UserId 1055963329), DataStore
real do universo de teste. Código: `integration` em `f8f6c7d` (etapa D integrada), servido pelo `rojo serve` da
`content` na porta 34873. Place não salvo nem publicado. Tudo aqui é TESTE MANUAL (Studio).

## 1. Sincronização do Rojo
- `rojo serve` reiniciado; o plugin foi reconectado pelo dono (necessário depois da troca de servidor).
- 162 scripts, 1.130.766 bytes, iguais ao `rojo build`.
- Remotes criados pelo próprio Rojo: `Reroll` e `GetSkillDetails`. O `Reroll` feito à mão na rodada anterior foi
  apagado antes, para validar a configuração real do `default.project.json`.

## 2. Perfil inicial
V3, nível 2/0, 102 moedas, 3 cristais, loadout Fireball/EnergyBlast, sem passivas, sem `rerollRev`, sem pendências.
Recursos de teste dados pelo Owner Panel: AddCoins 5000 e GiveReforgeCrystal 3, chegando a 5102 moedas e 6 cristais.

## 3. Janela Skills (cliques reais, 1146×544)
- O botão Skills abre a janela, legível, sem sobreposição: a lista termina perto de y 318 e os slots começam em y 379.
  O painel de detalhes rola.
- Test Mythic na P1 e Test Rare no X, por cliques.
- Detalhes:
  - Mythic passiva aplicada a 20%: CritChance 0,063% contra 0,314% a 100%; HP 3,11% contra 15,55%;
  - Epic sem slot aparece como "No role: 0%", com os valores a 100%;
  - marcos: Common 2 possuídas, próximo em 8.

## 4. Rerolls
| Caso | Fluxo por clique | Servidor |
|---|---|---|
| Mythic (passiva) | Reroll → "Spend 1500 coins and 1 Reforge Crystal…" → Confirm → comparação a 20%, selo no botão Skills → Accept | 5102→3602 moedas, 6→5 cristais; rev 0→1→2; candidato da UI = do servidor; rolagem salva = candidato (diferença máx. 6,9e-18) |
| Rare (ativa) | Confirm → Keep | 3602→3252, 5→4; rev 3→4; rolagens intactas, nada devolvido |
| Epic (sem slot) | Confirm, depois Stop com a pendência aberta | 3252→2652, 4→3; rev 5; txn `ea287c1a…` |

- `Start` com rev 2 e com rev 3 (antigos) → `StaleRequest`, sem cobrança; rev -1 → `InvalidRequest`.
- `GetSkillDetails` duas vezes: rev continua 4 (só leitura). Linha da Rare: ativa, share 1, HealthRegen
  `full` = `applied` = 0,00030678 (confere com a fórmula).

## 5. Reconexão
- `GetAsync` depois do Stop: `rerollRev` 5, `testPendingReroll` com o mesmo txn e candidato, débitos salvos, Mythic igual ao
  candidato aceito, Rare intacta, sem sessão.
- Novo Play, clique em Skills: a janela reabre direto na comparação da Epic com o candidato salvo; `Get` devolve o mesmo
  txn e rev 5.
- `Start(rev 4)` → `StaleRequest`; `Start(rev 5)` → `Pending`; nenhuma cobrança.

## 6. Combate
- Encontro pelo portão + `CreateBoss` (itens não consumidos). Durante o encontro, pelo remote: `Accept`, `Decline` e
  `Start` → `InCombat`, rev parado em 5, pendência mantida; `GetSkillDetails` funciona.
- Os dois encontros terminaram em Wipe, com `rewarded = 0`.
- **Observação não bloqueante:** clicar em "Accept" na janela durante a luta não enviou pedido (duas vezes, nenhum log
  `REROLL_*`), então a mensagem `InCombat` da UI não foi vista. Fora de combate, o mesmo clique funciona. A causa não foi
  determinada (entrega de clique pelo MCP com a câmera/arena ativa ou a UI); o bloqueio do servidor está comprovado.

## 7. Resolução e restauração
- Keep (clique) fora de combate: rev 6, Epic intacta.
- Restauração pelo painel: SetCoins 102 (com confirmação), ClearPassives (com confirmação), `EquipSkill(2, EnergyBlast)`,
  TeleportToHub. Os cristais já estavam em 3.
- `GetAsync` final: V3, nível 2/0, 102 moedas, 3 cristais, ShadowFang, TestTrial resgatada, loadout Fireball/EnergyBlast,
  passivas nil, `rerollRev` 6, sem pendências, sem sessão.
- Nova sessão: `GetSkillDetails` ok, rev 6, rolagens como salvas. Stop: sessão liberada.

**Diferenças legítimas que ficam no perfil de teste:**
- `testRolls.TestMythic` é o candidato aceito (CC 9618, Damage 10035, HR 9650, Speed 10272, CD 10116);
- `abilities.rerollRev` = 6.

## 8. Fora do Studio (harness)
Falhas de salvamento, concorrência, perfis corrompidos e pendências inutilizáveis ficam no harness (`Reroll.spec`,
`PlayerData.spec`). Nada foi fabricado no DataStore real.

## 9. Não visto
- `InCombat` na UI (ver seção 6);
- "Cancel" fica parcialmente escondido na resolução menor até rolar o painel;
- DevMode desligado;
- multiplayer e troca de servidor.
