# Fase 2, E-A (fatos de combate) — validação pelo MCP (testar2)

- Data: 2026-11-19. Branch `gameplay`, commit `3dd9b49`.
- Instância: testar2 (universo 10777523582, id MCP `a17a12e2…`), sessão **sem salvamento** (`DATA_SESSION_ONLY`; DataStore não habilitado). Place não salvo.
- As fontes no Studio foram conferidas com o disco: mesmo tamanho, sem CR, em CombatService, GameEvents, ArenaService, BossAbilityService, StatusEffects, AbilityService, EncounterScaling, Combat/CombatFacts, Combat/EncounterLedger e StatFormulas. O plugin Rojo foi reconectado pelo dono à porta 34872.
- **Observação.** Um Script temporário foi criado só durante o Play pelo MCP. Ele ouvia `GameEvents` (`DamageDealt`, `PlayerDamaged`, `StatusApplied`, `Dodged`, `EncounterEnded`, `BossDefeated`) e gravava cada fato em `ServerStorage.MYE_FactProbe`. Nada foi adicionado ao `src/` nem ao Edit, e tudo sumiu ao parar o Play.
- **Ações reais.**
  - E no portão, depois `CreateBoss("HumanoidTitan", {"EmberCore"})`: boss Standard com 220 de vida.
  - Fireball equipada em Z antes do encontro.
  - `UseAbility(1, direção)` arremessou a Fireball, e `UseAbility("Dash", lado)` foi o Dash.
  - Para o Dash, um handler no cliente reagiu ao telegraph do Fire Burst: disparou o Dash e moveu o personagem 16 studs para o lado. O cliente controla o próprio personagem, como no jogo.
- **Manipulação controlada.** Antes do segundo arremesso, a vida do boss foi posta em 30 pelo servidor, para que o golpe final fosse da Fireball.

| Caso | Fato observado | Resultado |
|---|---|---|
| `encounterKey` no Studio (JobId vazio) | `6b3b1bcb-…:1` (GUID da execução + id do encontro), igual em todos os fatos; `factId` crescente de 1 a 15 | OK |
| Esquiva real do Fire Burst (dentro da área no telegraph, Dash no windup, fora na resolução) | `Dodged`: `bossAbilityId = FireBurst`, `windup = 0.9`, `viaAbilityId = Dash`, sem elemento; uma vez só | OK |
| Dano recebido | `PlayerDamaged`: 16 do ataque básico do boss (`bossAbilityId` nil) e 19 do Fire Burst não esquivado; `prevented = 0` (sem redução); `normalized = amount / 100` | OK |
| Explosão da Fireball | `DamageDealt`: `amount = 40`, `delivery = Area`, `abilityId = Fireball`, `element = Fire`, `critical = false`, `killing = false`, `soloHealth = 220`, `normalized = 0.1818`, `attributed` vazio | OK |
| Burn | um `StatusApplied` (`statusId = Burn`, `kind = DoT`, `duration = 3`, `encounterKind = Public`) e seis `DamageDealt` de 4 com `delivery = Status`, `statusId = Burn`, um a cada ~0,5 s | OK |
| Golpe final (boss com 30, explosão de 40) | um único `DamageDealt` com `amount = 30` (sem overkill) e `killing = true`. Não houve `StatusApplied` nem Burn no boss morto | OK |
| Recompensa inalterada | `BossDefeated` e log `ARENA_ENCOUNTER_ENDED defeated=true rewarded=1` | OK |
| Fim do encontro | um `EncounterEnded`: `result = Victory`, `duration ≈ 40.1`. Resumo: `damage = 0.4273` (= 94/220), `damageByElement.Fire = 0.4273`, `taken = 0.73` (= 73/100, igual ao `damageTaken` do boss), `dodges = 1`, `killingBlow = true`, `deaths = 0`, `facts = 14` e `snapshot = { power 1, level 1, totalPower 1, Standard }` | OK |
| Console | sem erro de combate. Aparecem só os avisos conhecidos: DataStore desligado no Studio e o preload de assets VFX não liberados neste universo | OK |

Não coberto aqui:
- `Wipe` e `Ended`;
- vários jogadores (um `EncounterEnded` por participante);
- redução de dano diferente de 0;
- esquivas inválidas;
- Barrage;
- atribuição de buff e debuff.

Esses casos estão cobertos no harness (`CombatEvents.spec`, 14 testes).

Atribuição de buff e debuff, cura, absorção e interrupção só existem com fatos ou modificadores sintéticos, porque não há mecânica (contrato 9).
