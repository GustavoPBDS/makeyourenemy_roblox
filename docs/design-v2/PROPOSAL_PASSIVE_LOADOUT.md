# Proposta de contrato — Passive Loadout (V2 Fase 1, extensão)

**Situação: PROPOSTA (2026-11-18), não congelada.** Entra em `PHASE1_CONTRACT.md` só depois da aprovação do dono e da
decisão sobre os marcos (`SIMULATION_MILESTONES_2026-11-18.md`). Nada disto está implementado.

## 1. Regras aprovadas pelo dono (2026-11-18)
- Slots passivos por nível: 1 → 5, 10 → 10, 30 → 15, 60 → 20.
- Ativas dão 100% dos substats; passivas escolhidas dão 20%; as demais, 0%.
- O jogador escolhe as passivas manualmente. Uma skill nunca ocupa um slot ativo e um passivo ao mesmo tempo.
- Toda skill elegível continua contando para os marcos de coleção.
- Mudar o Passive Loadout é proibido durante um encontro ativo.
- Speed continua limitado a 32; DR base Common continua em 0,2 p.p.; `EncounterScaling` não muda nesta fase.

## 2. Dados (perfil)
- Campo novo `abilities.passives = { p1 = abilityId, ..., p20 = abilityId }`: mapa slot → id, como `abilities.loadout`
  (`s1..s4`). Só ids são salvos, nunca valores nem parcelas.
- **`VERSION` continua 3**: o campo é aditivo, e o `ProfileSchema` atual já preserva campos desconhecidos de `abilities`;
  um runtime V3 anterior lê o perfil sem erro e só ignora as passivas. Um teste de `PlayerData.spec` deve provar isso.
- Leitura defensiva em `ProfileSchema.normalize` (repair, nunca Corrupt): remove chaves fora de `p1..p20` e ids
  inválidos; num id repetido, fica o slot de menor número; se o id também estiver em `loadout`, a ativa vence.
- Skills de teste (`Test<Raridade>`) podem estar em `passives`, mas só valem com DevMode e posse em `testRolls`. Sem
  DevMode ficam guardadas e não dão nada (D5: dado de teste nunca dá benefício em produção).

## 3. Configuração
- `GameConfig.Skills.PassiveSlotLevels = { 1, 1, 1, 1, 1, 10, 10, 10, 10, 10, 30, 30, 30, 30, 30, 60, 60, 60, 60, 60 }`
  (nível que abre cada slot, no mesmo formato de `SlotLevels`).
- `Config/Substats.PassiveShare = 0.2` substitui `UnequippedShare`. Uma skill possuída fora dos dois loadouts dá 0.
- Marcos: segue a variante escolhida (P3). Se for a decrescente, entra
  `Config/Substats.MilestoneReturns = { { upTo = 5, factor = 1 }, { upTo = 10, factor = 0.5 }, { factor = 0.25 } }`,
  aplicada por raridade em `SubstatMath.milestoneWeight`. Cada marco novo vale a sua faixa; os anteriores não mudam.

## 4. Servidor
- **`SkillService`** (dono dos dois loadouts):
  - `getPassives(player)` e `getAvailablePassiveSlots(player)`.
  - `setPassive(player, slot, abilityId | nil) → (ok, reason?)`. Motivos de recusa:
    - `TooFast`, `NotReady`, `SystemOff`;
    - `InvalidSlot`, `SlotLocked`;
    - `InCombat` (participa de encontro ativo, pela mesma regra de `equip`);
    - `NotOwned`;
    - `NotEligible`: inicial, Energy Blast ou sem rolagem (sem substats, a passiva daria 0).
  - Mover uma passiva para outro slot passivo a tira do slot anterior, como `equip` faz entre slots ativos.
  - Conflito entre ativa e passiva: ver P1.
- **Fonte `Substats`**: ativa em slot aberto ×1; passiva em slot aberto × `PassiveShare`; o resto não entra. É recalculada
  ao carregar, ao equipar, ao mudar passiva, ao mudar de nível, ao mudar a coleção e ao aceitar um reroll. Um slot que o
  nível ainda não abriu guarda a skill sem bônus, como já acontece com as ativas.
- **Marcos**: `ProgressionService.getOwnedByRarity` continua igual; a posse conta, o papel da skill não.
- **Remote `SetPassive`** (RemoteFunction: `slot`, `abilityId | nil`):
  - declarado em `default.project.json`, ligado só em `Main.server` e classificado em `Remotes.spec`;
  - mesma validação e mesmo rate limit de `EquipSkill`. O cliente nunca define valor nem parcela.
- **Persistência**: `PlayerDataService.update("abilities")` com save importante, como o loadout. Em sessão sem salvamento
  (D7), fica só na memória.
- **Remoção de skill** (painel): sai também de `passives`, como já sai do loadout.
- **Estado para o cliente**: o que `SkillService` publica hoje do loadout passa a incluir `passives` e os slots abertos.
  A interface é da etapa D.

## 5. Reroll (etapa C)
- O reroll vale para qualquer skill possuída elegível, seja qual for o papel (ativa, passiva ou nenhum). O papel não
  muda com o reroll.
- Cada tentativa custa exatamente 1 Reforge Crystal mais as moedas da raridade (D3), numa única `transact` com
  `abilities`. Os "2.400–3.400 cristais" do relatório anterior eram **totais**: 100 tentativas em cada uma de 24 (4 + 20)
  ou 34 (4 + 30) skills, não 24–34 cristais por tentativa. O relatório novo diz isso por extenso.
- Aceitar uma rolagem nova recalcula a fonte `Substats` na hora. Reroll durante encontro ativo: ver P2.

## 6. Owner Panel
- `info.passives` no retrato do jogador.
- Ação `ClearPassives` (destrutiva, com confirmação) em `Admin/SkillActions`, chamando um ponto ADMINISTRATION ONLY do
  `SkillService`.

## 7. Implantação
O sistema continua atrás da chave `GameConfig.Substats` (só DevMode). Perfis existentes começam com `passives` vazio:
as desequipadas passam de 20% para 0% até o jogador escolher. Não há migração de dados.

## 8. Testes de harness exigidos
- Normalização: chaves inválidas, ids repetidos, id também ativo, teste sem DevMode.
- Um runtime V3 anterior preserva o campo.
- `setPassive`, cada motivo de recusa: slot travado pelo nível, em combate, não possuída, não elegível, ativa↔passiva
  (P1), mover entre slots.
- Parcelas 100% / 20% / 0% sem dupla contagem, conferidas pela simulação (`Simulation.spec` passa a usar `PassiveShare`).
- Slots abrindo com o nível.
- Persistência e reconexão sem novo sorteio.
- Sessão sem salvamento.
- Remote com argumentos hostis e rate limit.
- Painel: `ClearPassives` exige confirmação.
- Reroll de uma passiva recalcula a fonte (quando C existir).
- Marcos com a variante escolhida.

## 9. Divisão sugerida
- **Desktop**: `SkillService`, `Config/Substats`, `GameConfig` (slots passivos), `SubstatMath` (se houver curva),
  `Admin/SkillActions`, `Substats.spec` / `Skills.spec`, interface (D).
- **CLI**: `ProfileSchema` + `PlayerData.spec`; `default.project.json`, `Main.server` e `Remotes.spec` (remote
  `SetPassive`); `tools/sim` e `Simulation.spec`; `PERSISTENCE.md`.
- O remote novo exige reiniciar o `rojo serve`.

## 10. Decisões pendentes do dono
- **P1 — ativa ↔ passiva.**
  - (a) Mover automaticamente: equipar como ativa tira a skill das passivas, e vice-versa. Recomendado, coerente com a
    troca entre slots ativos.
  - (b) Recusar com `IsActive` / `IsPassive`.
- **P2 — reroll em encontro ativo.** Recomendo proibir, pela mesma regra do loadout.
- **P3 — variante dos marcos:** 100%, 50% ou decrescente (relatório focado).
- **P4 — elegibilidade.** Recomendo deixar iniciais e Energy Blast fora das passivas, porque não têm substats.
