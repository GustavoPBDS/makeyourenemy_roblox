# Validação MCP da etapa C (reroll) integrada, com salvamento real — 2026-11-18

- **Onde:** Studio "Ovatsugzpo's Place: 11142026_1", universo de teste 10776742534 (place 130503403836135). Place
  **não salvo** nem publicado; DevMode inalterado; testar2 não tocado.
- **Código:** `integration@963fa0e` (merge da `gameplay` 1a77caf + 8602d88 + 7403176 sobre `main@c01e304`), servido pelo
  `rojo serve` da worktree Content na porta 34873, reiniciado.
- **Sincronização:** os 161 scripts somam 1.102.113 bytes, iguais ao `src` local. O plugin não criou o remote novo; criei
  `ReplicatedStorage.Remotes.Reroll` (RemoteFunction) à mão na sessão Edit, igual ao `default.project.json`. Mesmo
  procedimento do Desktop no testar2; vale só para esta sessão.
- **Método:**
  - remotes reais pelo Client (`Reroll`, `SetPassive`, `EquipSkill`, `CreateBoss`, `AdminRequest`) e a tecla E no portão;
  - DataStore só lido (`GetAsync`) no modo Edit;
  - nenhuma escrita direta, nenhuma rolagem alterada à mão, nenhuma falha provocada no DataStore real.
  - Falhas de save, concorrência e recuperação ficam no harness (`Reroll.spec`, 18 testes).
- O perfil não tem skill oficial com raridade: o catálogo só tem as iniciais e o Energy Blast. Por isso o reroll foi
  validado com as seis skills de teste (DevMode), que usam `testRolls` / `testPendingReroll`.

## Estado inicial (GetAsync)
V3, nível 2 / 0 XP, 102 moedas, 3 cristais, `ShadowFang`, `TestTrial` resgatada, loadout Fireball / Energy Blast, sem
passivas, sem pendências, seis `testRolls`, sem `session`.

## Resultados (TESTE MANUAL via MCP)
| Verificação | Resultado |
|---|---|
| Preparação pelo painel | `AddCoins 5000`, `GiveReforgeCrystal 2` (5102 / 5); TestMythic na passiva 1, TestRare no slot ativo X, TestEpic sem slot |
| Iniciar com saldo (Mythic, passiva) | ✅ `ok`, `txn ba0bdaf6…`, candidato com 5 stats |
| Consumo exato | ✅ 5102 → 3602 moedas (Mythic 1500) e 5 → 4 cristais |
| Sem cobrança duplicada | ✅ `Start` repetido (mesma skill e outra skill) → `Pending` com o mesmo `txn` e candidato, saldo inalterado |
| Substats antigos preservados com pendência | ✅ atributos idênticos antes e depois do `Start`; `testRolls.TestMythic` salvo inalterado |
| Persistência da pendência | ✅ Stop → GetAsync: `testPendingReroll` com o `txn` e o candidato, `pendingReroll` ausente, débito salvo, sem `session` |
| Nova sessão com a decisão pendente | ✅ `Get` → mesmo `txn` e candidato; saldo 3602 / 4 (sem novo sorteio nem cobrança) |
| Aceitar e atributos na hora | ✅ todos os atributos = valor esperado da troca a 20% (diferença máxima 1,4e-14); `Accept`/`Decline` repetidos com o mesmo `txn` → `NoPending` |
| Recusar (ativa, Rare) | ✅ 350 moedas + 1 cristal gastos, atributos inalterados, rolagem mantida, nada devolvido |
| Reroll sem slot (Epic) aceito | ✅ 600 moedas + 1 cristal; rolagem trocada; atributos inalterados (0%); loadout e passivas preservados |
| Ativa / passiva / sem slot | ✅ os três papéis testados (Rare ativa, Mythic passiva, Epic sem slot) |
| Bloqueio em encontro ativo | ✅ boss criado pelo portão (HumanoidAgile + ShadowFang): `Start`, `Accept`, `Decline` e `SetPassive` → `InCombat`; `Get` responde; pendência mantida |
| Depois do encontro | ✅ a mesma pendência (TestCommon) foi recusada normalmente, sem devolução. O encontro terminou por Wipe (`rewarded=0`) antes do `EndEncounter`: XP e moedas não mudaram |
| Moedas insuficientes | ✅ `SetCoins 50` → `InsufficientCoins`, nada gasto |
| Cristais insuficientes | ✅ 0 cristais e 5000 moedas → `InsufficientResource`, nada gasto |
| Isolamento teste × oficial | ✅ pendências de teste sempre em `testPendingReroll` e rolagens em `testRolls`; `pendingReroll` e `rolls` nunca criados. DevMode não foi alterado: o caso "DevMode desligado" fica no harness |
| Persistência das duas resoluções | ✅ reconexão: TestMythic com a rolagem aceita (passiva: CC 0,0506276, HP 103,1101, DR 0,00117636), TestRare/TestCommon com a rolagem mantida após recusar, sem pendência |
| Liberação da sessão | ✅ sem `session` depois de cada Stop |
| Console | ✅ só os avisos conhecidos de preload da Fireball V2; logs `REROLL_*` coerentes |

Engano meu durante o teste: o primeiro `SetCoins 50` foi enviado sem confirmação (ação destrutiva) e não foi aplicado. O
`Start` seguinte (TestCommon, 100 moedas + 1 cristal) foi um reroll legítimo, aproveitado no teste de combate e depois
recusado.

## Restauração e diferenças restantes
- Restaurado pelo painel: `SetCoins 102`, `GiveReforgeCrystal 3`, `ClearPassives`, `EquipSkill(2, EnergyBlast)`.
- GetAsync final: V3, nível 2 / 0 XP, 102 moedas, 3 cristais, `ShadowFang`, `TestTrial` resgatada, loadout Fireball /
  Energy Blast, sem pendências, sem `session`.
- **Diferenças que ficam:**
  - `testRolls.TestMythic` e `testRolls.TestEpic` são agora os candidatos aceitos. É o resultado legítimo do teste;
    desfazer exigiria escrever rolagens à mão, o que é proibido.
    - TestMythic: CritChance 10460, DamageReduction 9803, MaxHealth 10367, CritDamage 9726, HealthRegen 9673.
    - TestEpic: CritDamage 9608, CritChance 9882, Speed 9514.
  - `abilities.passives` ficou salvo como tabela vazia em vez de ausente; equivale a "nenhuma passiva".

## Revisão de segurança (CLI)
Sem falha crítica: `PHASE1_CONTRACT.md` 9.7.
- S1, decisão C2: uma pendência inutilizável só sai pelo painel.
- S2: um `Start` repetido de propósito depois da resolução cobra de novo; mitigação na interface.
- S3: com as duas pendências salvas, a de teste só aparece depois da oficial.
- Recomendação: manter `Decline` para skill não elegível.
