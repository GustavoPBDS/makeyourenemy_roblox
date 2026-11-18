# Etapa C (reroll) — validação pelo MCP (testar2)

- Data: 2026-11-18. Branch `gameplay`, commits `1a77caf` + `8602d88`.
- Instância: testar2 (universo 10777523582), sessão **sem salvamento** (`DATA_SESSION_ONLY`; API de DataStore não habilitada, de propósito). Place não salvo.
- Fontes no Studio conferidas com o disco (`RerollService`, `Main`, `Config/Substats`: mesmo tamanho sem CR). O plugin Rojo estava conectado; o remote novo não chega por ele, então `ReplicatedStorage.Remotes.Reroll` (RemoteFunction) foi criado à mão no Edit, igual ao `default.project.json`.
- Tudo por remotes reais a partir do Client (`Reroll`, `AdminRequest`, `GetInventory`, `CreateBoss`, E no portão).

| Caso | Resultado |
|---|---|
| Preparação: `GrantTestSkills`, `GiveReforgeCrystal` 3, `AddCoins` 5000 | OK |
| `Get` sem pendência → `{ ok = true }` | OK |
| `Start` TestMythic / Fireball / argumento `{1}` → `NotPersistent` (D7); moedas 5000 e cristais 3 intactos | OK |
| `Accept`/`Decline` com txn inexistente → `NoPending`; ação desconhecida → `InvalidRequest`; txn de 65 caracteres → `InvalidRequest` | OK |
| 5 pedidos seguidos sem espera → 5 × `TooFast` | OK |
| Painel: `info.pendingReroll = []`; `ClearPendingReroll` sem confirmação → `NeedsConfirmation`; com → `NothingToClear` | OK |
| Encontro ativo: `Start`, `Accept`, `Decline` → `InCombat`; `Get` responde | OK |
| Depois de `EndEncounter`: `Start` volta a `NotPersistent` (sem gasto) | OK |
| Restauração: `TakeReforgeCrystal` 3, `SetCoins` 0 → perfil de volta a 0/0 | OK |
| Console: só os avisos esperados (sessão sem DataStore, preload de VFX); recusas em `REROLL_REFUSED` (debug) | OK |

Não coberto aqui (exige salvamento): cobrança e pendência gravadas juntas, `flush`/`NotConfirmed`, aceitar/recusar com pendência real, reconexão com pendência, isolamento C1 com documento salvo. Tudo isso está no harness (`Reroll.spec`, 18 testes) e fica para a validação real do CLI no universo autorizado.
