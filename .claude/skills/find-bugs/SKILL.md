---
name: find-bugs
description: Caça a bugs no Make Your Enemy! - condições de corrida, estados inválidos, nil, timers conflitantes, tarefas e conexões órfãs, erros de ciclo de vida. Use quando pedirem /find-bugs ou ao investigar um comportamento estranho. Só relata; não corrige.
---

# /find-bugs — investigação de bugs

Regras comuns e formato de relatório: `docs/TOOLKIT.md` (seções 2, 3 e 5). Não alterar `src/`.

1. Delimitar o escopo (módulo, fluxo ou sintoma). Ler a parte correspondente de `docs/ARCHITECTURE.md` e só os arquivos do escopo.
2. Rodar `.tools\lune\lune.exe run tools/dev/check`. Falha = bug já reproduzido; começar por ela.
3. Para cada função que **faz yield** (`task.wait`, `WaitForChild`, `*Async`, `InvokeServer`, `RequestStreamAroundAsync`, `CreateHumanoidModelFromDescription`): listar o que pode mudar durante a espera (jogador saiu ou morreu, estado da arena mudou, boss destruído, encontro trocado) e conferir se o código revalida depois. Padrões do projeto: token (`reserveToken`), comparação de identidade (`encounter == current`), flag (`_destroyed`).
4. Para cada `task.delay` / `task.spawn` / `:Connect`: quem cancela ou desconecta, e o que acontece se disparar depois que o dono morreu (`scan patterns` lista onde estão).
5. Para cada tabela indexada por `Player` ou `UserId`: onde a entrada é removida (saída do jogador, fim do encontro).
6. Valores opcionais: `player.Character`, `model.PrimaryPart`, os getters do `PlayerDataService`, `getMarkers`, `FindFirstChild` — todo uso trata `nil`?
7. Máquina de estados da arena: cada transição tem um único autor; `finishEncounter` continua idempotente.
8. **Reproduzir no harness antes de afirmar.** Escrever um spec temporário em `tests/specs` com o cenário (`env.world.config.streamDelay` / `rigDelay` e `store.latency` abrem as janelas de corrida; `env.removePlayer`, `env.kill`, `env.advance` montam a sequência). Reproduziu = "confirmado". Não dá para reproduzir fora do Studio = "suspeita", dizendo o que observar no Studio (`tools/diagnostics/MYEDiagnostics.lua`).
9. Apagar o spec temporário, ou propor mantê-lo como teste de regressão (ele falha até a correção ser autorizada: avisar).
10. Gravar `docs/audits/AAAA-MM-DD-find-bugs.md` no formato padrão.
