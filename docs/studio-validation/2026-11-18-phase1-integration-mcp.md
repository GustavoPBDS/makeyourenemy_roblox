# Validação MCP — V2 Fase 1, etapas A + B integradas (2026-11-18)

Universo de teste **10776742534** (place 130503403836135, "11142026_1"), Studio único controlado por esta sessão.
Owner = UserId 1055963329, DevMode ligado (não alterado). Place **não salvo**. Nenhuma operação destrutiva: o DataStore
foi só lido (`GetAsync`) fora das sessões; os salvamentos foram os normais do jogo ao sair.

## Sincronização
Código do Studio = `main@3c5272f`: 160 scripts e 1.069.963 bytes em `Server` + `Shared` + `Client`, iguais a `src/`
(sem CR); `ResourceService`, `PlayerDataService`, `ProgressionService`, `SkillService`, `AdminService`, `Main`,
`SubstatRoller`, `ProfileSchema`, `Config/Substats` e `Config/Resources` com o mesmo tamanho, arquivo por arquivo.

## Roteiro e resultado
| Passo | Evidência | Resultado |
|---|---|---|
| Perfil antes | `GetAsync`: `version 2`, nível 2, XP 0, 102 moedas, `items.ShadowFang`, `TestTrial` resgatada, loadout Fireball/EnergyBlast, sem `session` | V2 real |
| Migração V2→V3 | `[INFO][DATA_MIGRATED] from=2 to=3`; salvo com `version 3`, `meta.migratedFrom 2`, `resources {}` | ✔ migração real |
| Preservação | Owner Panel (Refresh): nível 2, XP 0, 102 moedas, ShadowFang, `TestTrial:Claimed`, loadout igual, `persistent = true` | ✔ |
| Reforge Crystal | `GiveReforgeCrystal 3` → `ok`; atributo `Resource_ReforgeCrystal = 3`; salvo `resources.ReforgeCrystal = 3`; 3 na sessão seguinte | ✔ |
| Skills de teste | `GrantTestSkills` → `ok`; seis `Test<Raridade>` com rolagem em `abilities.testRolls` (não em `rolls`/`unlocked`) | ✔ |
| Sorteio | contagens 1/2/2/3/4/5 (C/U/R/E/L/M), tipos distintos, qualidade 9547–10456; salvo só `{stat, q}` e `v = 1` | ✔ |
| Equipar / desequipar | TestMythic no slot 2: Dano 1,17% → 5,87% (Mythic Damage q 9789 = 5,87%); desequipada volta exatamente ao valor de 20%; reequipada igual | ✔ |
| Nova sessão | sem `DATA_MIGRATED`, sem novo sorteio; `testRolls` idênticas byte a byte; atributos idênticos; loadout mantido | ✔ |
| Sessão liberada | `session` ausente após cada Stop; nenhum erro de persistência no console | ✔ |

Ao final o slot 2 voltou para EnergyBlast (estado original). Ficam no perfil de teste: V3, 3 Reforge Crystals e as seis
rolagens de teste (só valem com DevMode).

## Não testado aqui
Multiplayer, session lock entre servidores, recuperação de dados corrompidos, mobile, migração com skills de produção
possuídas (o perfil não tinha nenhuma: nenhuma rolagem de produção foi gerada). O console mostrou só os
`VFX_ASSET_PRELOAD_RETRY` já conhecidos (pendência de texturas, não tratada).
