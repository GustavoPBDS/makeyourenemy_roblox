# Fase 2, validação final da integração pelo MCP

- **Data:** 2026-11-19.
- **Código:** `content` em `e43f078`, que reúne:
  - a Integration `ca1df47`: `content` `052be76` e `b5e50ec` + `gameplay` `1db29d4` e `18a1f77`;
  - a correção do formato dos objetivos.
- **Instância:** universo 10776742534, place 130503403836135, id MCP `4f54b25e…`.
  - Rojo 34873, plugin reconectado pelo dono.
  - O testar2 não foi tocado. O place não foi salvo nem publicado.
- **Método:** igual ao de `2026-11-19-mastery-mb-v4-mcp.md`.
  - Sonda temporária no Play, que também contou as chamadas a `MasteryService.request`, e sumiu ao parar.
  - Cliques reais na HUD.
  - Prioridade: regressões e mudanças da integração. Os testes extensos já registrados pelo CLI e pelo Desktop não foram
    repetidos.
- **Tipos de validação:**
  - **real:** interação de jogo;
  - **adm:** Owner Panel;
  - **leitura:** inspeção, sem alterar nada.

## Resultados

| Caso | Tipo | Evidência | Resultado |
|---|---|---|---|
| Runtime integrado | leitura | no Edit: `Config/Mastery` com Proposta A e `Stages`; `RewardConfig` 1/3/7/10; `slope = -51`; `format` no `MasteryProofs` e na `MasteryWindow`; `reserveCap`; DevMode `true`, `Enabled = false` | OK |
| Perfil V4 e dados anteriores | leitura | persistente, V4, nível 3 / 89; moedas, cristais, `rerollRev` 6, seis `testRolls`, quest, item, loadout idênticos; Mastery de teste (Fire 19 / `gate` 15) preservada | OK |
| Curva integrada | leitura | `xpToNext`: 3125 (49), 5230 (50), 4770 (59), 4720 (60), 4260 (69), 6285 (70) | OK |
| `GetMastery` usado pelo cliente | real | clique no botão Mastery da HUD: a janela abre e as chamadas chegam ao servidor | OK |
| Seis elementos, estágio, buff atual e próximo | real | seis cartões; "Apprentice"; Fire "+6% Dano (+2% por marco)" e "Próximo buff: +2% Dano no nível 20"; os demais com o buff do marco 5 | OK |
| Limite da reserva | real | Fire "Reserva: 3.500 / 3.500 MXP (reserva cheia: o excedente é descartado)" | OK |
| Provas indisponíveis | real | Fire 20: "Exige conteúdo ainda não lançado (Enhanced)"; os outros: "Prova ainda não definida" | OK |
| Objetivo de contagem | real | "enhanced: 0 / 1" (`format = count`) | OK |
| Objetivo normalizado em % | **harness** | a única prova normalizada é TestFire05 (marco 5, já passado). Recolocar Fire no 5 exigiria `ResetMastery`, que foi bloqueado pela política de permissões da sessão. Zero, fração e completo estão cobertos em `MasteryLive.spec` | **TESTE MANUAL pendente** |
| Atualização após ação adm | adm | `AddMasteryXpWater 50`: o cartão Water passou de 0 para "50 / 100 MXP" sem reabrir | OK |
| Atualização após combate | real | Fireball com golpe final (vida posta em 30, manipulação controlada): `DamageDealt Area 30`, `killing`, `normalized` 30/255; Fire com reserva cheia: `MASTERY_RESERVE_FULL discarded=10`, cartão estável; vitória: nível 3 → 4 (28 XP), moedas 214 → 242 | OK |
| Sem resgate manual | real | único botão da janela: fechar (X) | OK |
| Sem spam de remote | real | aberta: uma chamada a cada ~3,07 s (25 em ~77 s); fechada: 0 em 9 s | OK |
| Separação oficial × teste | leitura | documento salvo só com `mastery.test` (Fire e Water); a trilha oficial está vazia | OK |
| Persistência na saída | leitura | depois de parar o Play: V4, nível 4 / 28, 242 moedas, Water 50, Fire intacto, trava liberada | OK |
| Compatibilidade com inventário, passivas, substats, reroll e missões | leitura | dados intactos; a integração não mexeu nesses caminhos; harness com 476 testes. Não foram exercitados de novo no Studio | OK (sem regressão) |
| Console | leitura | sem erro; só os avisos conhecidos de preload de VFX | OK |

## Observações
- **O X da janela não respondeu ao clique automatizado do MCP.** O teste de posição mostra o `Close` como objeto mais acima,
  sem sobreposição, e a janela fechou pelo botão da HUD. Provável limitação do clique automatizado. **TESTE MANUAL:**
  fechar pelo X.
- A sobreposição entre a janela de inventário e a da Mastery está registrada para a revisão das janelas
  (`PROMPT_DESKTOP_MASTERY_UI.md`).
- **Condição de persistência reconfirmada:** o único perfil V4 continua abaixo do nível 50 (nível 4), e o runtime V4 não
  foi publicado. A suavização não exige migração.
