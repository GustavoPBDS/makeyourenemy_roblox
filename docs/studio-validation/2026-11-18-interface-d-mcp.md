# Etapa D (interface provisória) — validação pelo MCP (testar2)

- Data: 2026-11-18. Branch `gameplay`, commits `d4b1516`, `a617581`, `db652cc`.
- Instância: testar2 (universo 10777523582), sessão **sem salvamento** (`DATA_SESSION_ONLY`; DataStore não habilitado). Place não salvo.
- Fontes no Studio conferidas com o disco (SkillsWindow, Interface, SkillDetailsService, RerollService, Main: mesmo tamanho sem CR). `Remotes.GetSkillDetails` criado à mão no Edit, igual ao `default.project.json` (o plugin Rojo conectado não cria remote novo).
- Interação real: cliques do mouse (`user_mouse_input`) no botão Skills, nas linhas da lista e nos slots; rolagem; E no portão; capturas de tela.

| Caso | Resultado |
|---|---|
| Janela aberta pelo botão Skills: lista (★ marcos + catálogo), detalhes e 4 + 20 slots em áreas separadas; lista e detalhes terminam acima dos slots (sem sobreposição) | OK (captura) |
| Slots fechados mostram o nível: C nível 30, V nível 60, P6–P10 L10, P11–P15 L30, P16–P20 L60 | OK |
| Cabeçalho: moedas e Reforge Crystals do servidor (0 → 3000 / 2 depois das ações do painel) | OK |
| Test Mythic → clique em P1: papel "Passive 20% (slot 1)", tag `[P1]`, aplicado = 1/5 do valor a 100% em todas as linhas (ex.: +0.059% × +0.296% Crit Chance) | OK |
| Clique em Z: sai de P1 e entra em Z na mesma ação, papel "Active 100%", aplicado = valor a 100% | OK |
| Clique em P6 (nível 1): mensagem "This slot unlocks at level 10." | OK |
| Marcos: Common 2 (Fireball + Test Common), demais 1, "next in", bônus atual "none" | OK |
| Reroll em sessão sem salvamento: custo e saldo mostrados, botão desabilitado com "Rerolls need a saved session (nothing was spent)." | OK |
| Encontro ativo: clique em X com Test Rare escolhido → "You can't change skills during a battle." | OK |
| Restauração: `EndEncounter`, Z esvaziado, `TakeReforgeCrystal` 2, `SetCoins` 0 | OK |
| Console: sem erro de cliente; um `SKILL_DETAILS_REFUSED TooFast` (debug), que a janela repete após o intervalo | OK |
| Linha escolhida com cor de raridade ilegível sobre o destaque → corrigido (`db652cc`, texto branco) | corrigido, não recapturado |

Não coberto aqui (exige salvamento): confirmação do gasto, comparação atuais × novos, aceitar, manter, `NotConfirmed`, `StaleRequest` na janela, descartar pendência inutilizável e reabertura após reconexão. A lógica do servidor está no harness (`Reroll.spec`, 24 testes); o fluxo na janela fica como TESTE MANUAL no universo com DataStore.
