# Passive Loadout P-B — validação pelo MCP (testar2)

- Data: 2026-11-18. Branch `gameplay`, commits `ad3863b` + `c42099a`.
- Instância: testar2 (universo 10777523582), sessão sem persistência (`DATA_SESSION_ONLY`: API de DataStore desligada). Place não salvo.
- Fontes no Studio conferidas com o disco (10 módulos alterados, mesmo tamanho sem CR).
- `rojo serve` da porta 34872 reiniciado. O plugin não reconectou sozinho e não há como clicar nele pelo MCP, então `ReplicatedStorage.Remotes.SetPassive` (RemoteFunction) foi criado à mão no Edit, igual ao `default.project.json`. **Reconectar o plugin Rojo do testar2** antes do próximo teste manual.
- Tudo por remotes reais a partir do Client (`SetPassive`, `EquipSkill`, `AdminRequest`, `CreateBoss`, botão E no portão). Atributos lidos: `Stat*`, `Loadout`, `Passives`, `Skills`. (Um `require` no contexto Server do MCP devolve outra cópia dos módulos, sem estado: não serve para ler o jogo.)

| Caso | Resultado |
|---|---|
| Recusas: Fireball, EnergyBlast → `NotEligible`; skill inexistente → `NotOwned`; slot 6 no nível 1 → `SlotLocked`; slot 0 → `InvalidSlot`; chamadas seguidas → `TooFast` | OK |
| TestRare passiva: Damage/CritChance sobem; equipada: sai das passivas na mesma escrita; ativa ÷ passiva = **5,0** nos dois atributos | OK |
| Ida e volta ativa→passiva→ativa duas vezes: atributos idênticos aos da ativa (sem acúmulo) | OK |
| Substituir TestCommon por TestEpic no slot 3: TestCommon continua em `Skills` | OK |
| `SetLevel` 10 → TestMythic no slot 7; `SetLevel` 1 → some de `Passives` e o bônus sai; `SetLevel` 10 → volta com atributos idênticos | OK |
| `ClearPassives` sem confirmação → `NeedsConfirmation`; com → `Passives` vazio, ativa e coleção intactas | OK |
| Encontro ativo (portão + `CreateBoss`): `SetPassive` (pôr e esvaziar), `EquipSkill` e `ClearPassives` → `InCombat`; nada mudou | OK |
| Após `EndEncounter`: `SetPassive` volta a funcionar | OK |
| Console: só os avisos esperados de sessão sem DataStore e de preload de VFX; recusas em `SKILL_PASSIVE_REFUSED` (debug) | OK |

Não coberto aqui: sistema desligado (`Substats.Enabled = false`) e DevMode desligado (só harness), reconexão e salvamento reais (integração pelo CLI), interface (botão provisório não clicado).
