# Fase 2, migração V4 e Mastery M-B: validação pelo MCP

- **Data:** 2026-11-19.
- **Código:** branch `content`, com E-A, X-A, M-A e M-B integrados.
- **Rojo:** `serve` na porta 34873, plugin reconectado pelo dono.
- **Instância:** universo 10776742534, place 130503403836135, id MCP `4f54b25e…`.
  - O testar2 não foi tocado.
  - O place não foi salvo nem publicado.
- **Perfil:** `PlayerData_v1/u_1055963329` (dono). Nenhum perfil foi sobrescrito ou corrompido para fabricar cenário.
- **Sincronia conferida antes do Play:**
  - `ProfileSchema VERSION = 4`;
  - `MasteryService` ligado no `Main`;
  - `Remotes.GetMastery` presente;
  - `Admin/MasteryActions`, `Combat/CombatFacts` e `Progression/StepCurve` presentes;
  - DevMode `true`.

## Método
- **Sonda de observação:** um Script temporário em `ServerScriptService`, criado só durante o Play, com um `BindableFunction` em
  `ServerStorage`.
  - Lia o estado real (`getSnapshot`, `MasteryService.describe`, atributos) e registrava os `GameEvents`.
  - Sumiu ao parar o Play (conferido no Edit).
- **Por que a sonda:** um `require` feito direto pelo contexto do MCP cria **outra** instância dos módulos. Essa instância
  tentou carregar o mesmo perfil, achou a trava do servidor real e ficou em `DATA_SESSION_ONLY`. Ela não grava, então o
  erro `DATA_LOAD_FAILED status=Locked` do console veio dela, não do jogo. Daí em diante só a sonda foi usada.
- **Combate real:**
  - portão (`TeleportToGate` do painel e E segurado por 1,5 s);
  - `CreateBoss("HumanoidAgile", {"ShadowFang"})`;
  - Fireball pelo `UseAbility(1, direção)` do cliente.
- **Assistência administrativa no combate:** `Heal` do painel entre arremessos, para o personagem sobreviver. Não altera
  nenhum fato de dano ao boss.
- **Manipulação controlada (lutas 4 e 5):** a vida do boss foi posta em 30 pelo servidor, para o golpe final ser da Fireball.
- **Cenários administrativos:** `AddMasteryXpFire` e `CompleteMasteryProofFire`/`Water` do Owner Panel.

## Migração V3 → V4 (real)

| Caso | Evidência | Resultado |
|---|---|---|
| Linha de base V3 (leitura antes do Play) | nível 2 / 0 XP, 102 moedas, 3 `ReforgeCrystal`, `rerollRev` 6, seis `testRolls` (TestMythic 9618/10035/9650/10272/10116), quest TestTrial concluída e resgatada, item ShadowFang, `mastery` vazia | — |
| Migração | log `DATA_MIGRATED from=3 to=4`; documento salvo com `version 4`, `meta.migratedFrom 3` | OK |
| Nível e XP | nível 2, XP 0 → 0 (`toNext` 111 na curva nova). O arredondamento de XP ≠ 0 não ocorreu neste perfil: coberto no harness (`PlayerData.spec`) | OK |
| Dados da Fase 1 | substats de teste, `rerollRev`, loadout, recursos, moedas, quest e item idênticos à linha de base | OK |
| Uma vez só | o segundo Play carregou o V4 sem `DATA_MIGRATED` | OK |
| Trava | liberada ao parar o Play (`session` ausente no documento) | OK |

## Mastery com fatos reais (combate)

| Luta | Fato observado | Mastery | Resultado |
|---|---|---|---|
| 1 (derrota) | 3 Fireballs. Cada uma: `DamageDealt Area` de 40 (`normalized` 0,1667, `soloHealth` 240, Fire) e seis `Status/Burn` de 4 (0,0167); `StatusApplied kind=DoT`, `encounterKind=Public` | Fire 39 MXP (esperado 40,0; a fração fica guardada); TestFire05 em 0,8/1 | OK |
| 0 (morte antes de atacar) | 5 `PlayerDamaged` de 18 (`normalized` 0,18); `EncounterEnded result=Wipe` | nada | OK |
| 3 (vitória) | golpe final `DamageDealt Area` de 48 com `killing=true`, sem overkill. Ordem: `BossDefeated`, golpe final, `EncounterEnded Victory` | +55 MXP (= 50 × normalizado + 5), exatamente o esperado; **TestFire05 concluída** antes do nível 5 (`gate` 5) | OK |
| 4 e 5 (vida em 30) | golpe final da Fireball (30). `soloHealth` 246: o buff de +2% subiu o poder e a escala | golpes finais 1/2 e depois 2/2: **TestFire10 concluída** (`gate` 10) | OK |
| 6 (vitória) | 4 Fireballs; Burn normalizado 0,334 no mesmo encontro; golpe final por **tick de Burn** (`Status`, 0,4) | +55 MXP, exatamente o esperado; **TestFire15 concluída** (`gate` 15) | OK |

A recompensa de vitória seguiu igual (moedas e XP do jogador). A regra dos 5% foi preservada (testada no harness, inclusive
com golpe final abaixo de 5%).

## Cenários administrativos

| Caso | Evidência | Resultado |
|---|---|---|
| Buff a cada 5 níveis | nível 5 → Damage +0,02; nível 10 → +0,04; nível 15 → +0,06 (fonte `MasteryTest`) | OK |
| Prova indisponível | TestFire20 com `available=false`, `reason=Content:Enhanced`; `CompleteMasteryProofFire` recusada com o mesmo motivo; Water: `NotDefined` | OK |
| Reserva limitada | +320.000 MXP: nível 19, reserva 3.500 (total guardado 3.800 = `cum(25)` − `cum(19)`), o resto descartado | OK |
| `GetMastery` | `ok`, trilha `test`, motivos visíveis, argumentos hostis ignorados, `TooFast` na segunda chamada imediata | OK |
| Persistência | `SaveNow` → `Confirmed`. DataStore: `mastery.test.elements.Fire` = nível 19, XP 3.800, `gate` 15, contador de TestFire05; nível 3 / 89 XP; 214 moedas | OK |
| Reconexão | novo Play: perfil persistente, Fire 19 / `gate` 15 / reserva 3.500, buff +0,06 reaplicado, sem migrar de novo | OK |
| Separação oficial × teste | documento salvo só com `mastery.test`; a trilha oficial nunca recebeu dados. Sem DevMode: coberto no harness (`Mastery.spec`, trilha de teste invisível e sem buff) | OK |

## Achado corrigido
Um fato que nada credita e que nenhuma prova escuta (por exemplo `PlayerDamaged`) gravava `elements = {}` vazio e marcava o
perfil como alterado. Agora o perfil não é tocado. Teste novo em `MasteryLive.spec`. O comportamento validado acima não muda.

## Não validado no Studio (só harness)
- Wind e esquiva com crédito: não existe skill de Wind.
- Ciclos do validador e requisitos do jogador.
- Trilha oficial ligada (`Enabled = true`).
- XP ≠ 0 na conversão e servidor antigo recusando V4.

Esses casos estão em `MasteryLive.spec`, `Mastery.spec` e `PlayerData.spec`.

## Atenção
O universo 10776742534 tem agora um perfil **V4 salvo**. Não rodar ali runtime anterior à integração (V3); ele recusaria o
perfil (`NewerVersion`).
