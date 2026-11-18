# Validação MCP: V2 Fase 1, etapa B (substats e marcos), testar2, 2026-11-18

- Instância: `testar2` (universo 10777523582, place 127686309169904), Rojo da worktree `MakeYourEnemy-Gameplay`
  (branch `gameplay`, commits f0ffa96 e 9e90b92). O contrato (seção 6) prevê o MCP no universo 10776742534 depois da
  integração; esta rodada foi antes da integração, no testar2, por instrução do dono.
- Sessão **sem salvamento** (`DATA_SESSION_ONLY`: o testar2 não tem acesso à API de DataStore). Nada foi gravado, o place
  não foi salvo, nenhum DataStore foi lido ou escrito.
- Método: chamadas pelos remotes reais a partir do cliente (`AdminRequest`, `EquipSkill`, `UseAbility`), uma tecla Z real,
  leitura dos atributos `Stat*`, `Skills` e `Loadout` e do log. Sem `require` de serviços (cópias separadas no MCP).

## Resultados

| # | Verificação | Resultado |
|---|---|---|
| 1 | Entrar: atributos base (100 / 0,0001 / 0 / 0 / 16 / 0,05 / 1); `Skills = EnergyBlast;Fireball`; Fireball inicial sem rolagem | PASS |
| 2 | Owner Panel `GrantTestSkills` (remote real): `ok`, `saved = SessionOnly`; log `SUBSTATS_TEST_SKILLS_GRANTED` com as seis; `Skills` passa a listar `TestCommon..TestMythic` | PASS |
| 3 | Segunda concessão: `AlreadyUnlocked`; `GrantSkill TestMythic`: `InvalidValue` (não é skill oficial concedível) | PASS |
| 4 | Seis skills desequipadas mudam os atributos (20%), ex. MaxHealth 108,70 | PASS |
| 5 | Equipar `TestMythic` no Z: exatamente 5 atributos mudam; a qualidade implícita de cada um, (equipada − desequipada) / (base × 3 × 0,8), fica entre 9620 e 10285 (faixa 9500–10500) | PASS |
| 6 | Equipar / desequipar 3 vezes: volta exatamente ao valor desequipado; equipada sempre 121,0427 de MaxHealth (sem soma 100% + 20%) | PASS |
| 7 | Humanoide acompanha os atributos (MaxHealth 121,04; WalkSpeed 16,75) | PASS |
| 8 | Slot C (nível 1): `SlotLocked` | PASS |
| 9 | Cast da skill de teste pelo slot (`UseAbility` 1): servidor envia `CombatFx Projectile` (comportamento e VFX do Energy Blast) | PASS |

## Não testado aqui (e por quê)
- Marcos de coleção: o catálogo real tem 2 Common (Fireball + TestCommon) e 1 de cada outra raridade; nenhum marco é
  alcançável. TESTADO só no harness (catálogos sintéticos de 30 por raridade).
- Reconexão sem novo sorteio e geração ao carregar: exigem perfil persistente. TESTADO no harness; MCP depende do perfil
  V3 integrado e de um place com DataStore (pendente).
- Aparência dos números na interface: a janela Skills ainda não mostra substats (etapa D).

## Ocorrência técnica
O Rojo do testar2 ficou com uma versão intermediária do `ProgressionService` (sem `grantTestSkillsAsAdmin`) depois de
várias edições seguidas no arquivo; o primeiro pedido falhou com "attempt to call a nil value". Uma alteração real no
arquivo (desfeita em seguida) forçou a ressincronização; tamanhos conferidos com o disco antes de repetir. Recomendação:
conferir o tamanho do `Source` no Studio antes de validar depois de edições rápidas.
