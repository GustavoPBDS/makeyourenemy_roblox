# Fase 2, UI provisória da Mastery — validação pelo MCP (testar2)

- **Data:** 2026-11-19. Branch `gameplay`, sobre a `main` `a3af05f`.
- **Instância:** testar2 (universo 10777523582, id MCP `a17a12e2…`), sessão **sem salvamento** (`DATA_SESSION_ONLY`; API Services não habilitado). Place não salvo nem publicado.
- **Rojo:**
  - o `serve` da porta 34872 foi reiniciado, porque o remote `GetMastery` (vindo da integração) ainda não existia no Studio;
  - na primeira tentativa de Play, o `Main` falhou na linha 101 por falta do remote;
  - o plugin foi reconectado pelo dono, e as fontes do Studio foram conferidas com o disco (bytes iguais).
- **Sonda de observação:** um Script temporário, só durante o Play.
  - Envolvia `Remotes.GetMastery.OnServerInvoke` com um contador: chamadas, `TooFast` e intervalo mínimo. Chamava o mesmo `MasteryService.request`.
  - Lia `MasteryService.describe` e os `GameEvents` de dano.
  - Sumiu ao parar o Play (conferido no Edit).
- **Tipos de evidência:**
  - **combate real:** Fireball, Burn e golpe final;
  - **administrativa:** ações do Owner Panel (`AddMasteryXpFire`, `CompleteMasteryProofFire`, `Heal`, `TeleportToGate`), pelas mesmas regras do jogo;
  - **sintética:** uma segunda janela no cliente com um payload falso, sem servidor nem dados, para a Mastery máxima, estados que o catálogo de teste não alcança e resoluções;
  - **harness:** `MasteryLive.spec`, com os campos `reserveCap` e `stage`.

## Backend (autorizado pelo dono)
`GetMastery` não trazia o limite da reserva nem o estágio. Foram adicionados dois campos só de leitura em `elements[elemento]`:
- `reserveCap`: `MasteryMath.reserveCap(gate)` = MXP de B a B + 5; 0 sem marco bloqueante ou no 100;
- `stage`: `MasteryMath.stage(level)`, pela tabela `Config/Mastery.Stages`.

Nenhuma regra, XP ou multiplicador mudou.

## Resultados

| Caso | Tipo | Evidência | Resultado |
|---|---|---|---|
| Seis elementos | real | Fire, Water, Wind, Earth, Light e Darkness, na ordem. Fire em TestFire05; os outros cinco em "Prova indisponível — Prova ainda não definida" (marco 5). Selo "TESTE (DevMode): trilha de teste, progresso não oficial" | OK |
| Progresso de Fire pela Fireball e Burn | combate real | Boss HumanoidTitan + EmberCore e 12 arremessos: `DamageDealt Area` de 40 (0,1818) e tiques `Status` de 4. O golpe final foi um tique de Burn (`killing = true`). Fire ficou com 55 MXP, a TestFire05 foi concluída (`gate` 5), e a janela mostrou "Prova concluída — aguardando XP", 55/100 | OK |
| Buff automático | administrativa | +900 MXP: nível 0 → 6, `StatDamage` 0 → 0,02. A janela mudou para "+2% Dano" **0,11 s** depois, pelo atributo `Stat*` | OK |
| XP suficiente aguardando prova | administrativa | +1.100 MXP: nível 9 com 300/300, "Reserva: 55 / 1.500 MXP", TestFire10 "blows 0/2" | OK |
| Atualização após conclusão de prova | administrativa | `CompleteMasteryProofFire`: `gate` 10, nível 10 com a reserva aplicada (55/300), buff +4%, TestFire15 aberta ("burn 0% / 10%"). Na segunda conclusão, `gate` 15 → "Prova concluída — aguardando XP" | OK |
| Gate e reserva limitada | administrativa | +320.000 MXP: nível 19, 300/300, "Reserva: 3.500 / 3.500 MXP (reserva cheia: o excedente é descartado)". Log `discarded=313555` | OK |
| Prova indisponível | administrativa | TestFire20: "Prova indisponível", "Motivo: Exige conteúdo ainda não lançado (Enhanced)" | OK |
| Mastery máxima | sintética | Fire 100/100 Grandmaster: "Maestria máxima", "MXP máxima", "+40% Dano", "Próximo buff: todos obtidos", "Todas as provas de domínio concluídas" | OK |
| Outros estados | sintética | Water "XP suficiente" com requisitos ✔/✖ e nome longo; Wind em andamento; Earth "concluída aguardando XP"; Light `Capability:Buff`; Darkness `Event:DebuffApplied`. Trilha `official` sem selo TESTE | OK |
| Resoluções | sintética | Janela num quadro de 1920×1080, 1280×720, 1024×768, 800×600, 667×375 (UIScale 0,76) e 360×640 (0,57). Em todas: 40 textos com `TextFits`, nenhum estouro horizontal, nenhuma sobreposição vertical e a janela inteira no quadro. Viewport real do Studio: 1146×544 | OK |
| Fechar e reabrir | real | Fechada: cartões apagados e **0 leituras em 8 s**, mesmo com um atributo `Stat*` mudando. Reaberta: nova leitura e os seis cartões de volta | OK |
| Spam de remote | real | 5 cliques seguidos no botão viraram 2 leituras (0,73 s entre elas). Aberta parada: uma leitura a cada ~3,07 s. **`TooFast` = 0** em toda a sessão (48 leituras) | OK |
| Console | — | Sem erro de UI ou cliente. Só os avisos conhecidos: DataStore no Studio e preload VFX neste universo | OK |

## Observações
- A janela de inventário (Create Your Enemy) abre sozinha ao voltar ao portão e fica por cima da Mastery: são janelas independentes, comportamento que já existia.
- Logo depois de uma conclusão de prova, `AddMasteryXpFire` foi recusada pelo rate limit do painel e funcionou ao repetir 1,5 s depois.
- `open.progress` não diz se o objetivo é dano normalizado. A UI mostra em % quando o valor ou o alvo é fracionário. Um normalizado com alvo 1 e valor inteiro aparece como "0 / 1" (TestFire05).

## Não coberto aqui
- A trilha oficial ligada (`Enabled = true`): coberta só no harness. O cartão sintético "official" testou apenas a aparência.
- Os motivos `NotReady` e `MasteryOff` vindos do servidor.
- Toque ou controle e dispositivos reais: as resoluções foram emuladas por um quadro, não por um aparelho.
