# Prompt para o Desktop: UI provisória da Mastery (Fase 2)

Data: 2026-11-19. Depende de M-B (CLI) estar na `main`. Contrato: `PHASE2_CONTRACT.md` seções 4 a 6.

## Pedido
Fazer uma janela **provisória** da Maestria Elemental no cliente, só de leitura. O servidor já calcula tudo; a UI só desenha
o que o remote devolve. Nada de arte final, VFX ou HUD definitiva.

- Abrir e fechar por um botão na interface existente. Não usar tecla de skill nem `E` (regras de controle do `CLAUDE.md`).
- Ao abrir, chamar `Remotes.GetMastery:InvokeServer()` sem argumentos. Atualizar ao reabrir e no máximo a cada 0,5 s (o servidor tem
  rate limit e responde `TooFast`).
- Uma linha ou cartão por elemento, na ordem de `Config/Mastery.Elements`: Fire, Water, Wind, Earth, Light e Darkness.

## Contrato de leitura: `GetMastery`
Resposta:
- `{ ok = false, reason }`, com `reason`:
  - `"TooFast"`: manter o último quadro;
  - `"NotReady"`: dados carregando;
  - `"MasteryOff"`: nenhuma trilha ativa (produção com `Enabled = false`). Mostrar "Maestria ainda não disponível".
- `{ ok = true, mastery }`, com `mastery`:

| Campo | Significado |
|---|---|
| `track` | `"test"` (DevMode) ou `"official"`. Com `"test"`, mostrar um selo "TESTE" bem visível |
| `maxLevel`, `step` | 100 e 5 |
| `activatedAt` | os.time em que a trilha começou (retroatividade parcial); pode faltar |
| `elements[elemento]` | ver abaixo |

`elements[elemento]`:

| Campo | Significado |
|---|---|
| `level` | 0–100 |
| `xp`, `need` | barra do nível atual (`need = 0` no 100) |
| `reserve` | MXP guardada enquanto a prova bloqueia; mostrar como "reserva" quando > 0 |
| `reserveCap` | limite da reserva: MXP de B a B + 5 (`MasteryMath.reserveCap`; 0 sem marco bloqueante ou no 100). Adicionado na UI (2026-11-19, autorizado pelo dono) |
| `stage` | estágio do nível (`Config/Mastery.Stages`: Apprentice…Grandmaster). Adicionado na UI (2026-11-19, autorizado pelo dono) |
| `gate` | último marco com prova concluída |
| `milestones` | marcos alcançados (`level // 5`) |
| `buff` | `{ stat, kind, perMilestone, total }`; ex. Fire: `Damage`, `flat`, 0,02, total atual. Texto: "+2% Dano por marco (atual +6%)" |
| `open` | prova aberta, ou `nil` se nenhuma bloqueia agora |

`open`:

| Campo | Significado |
|---|---|
| `milestone` | marco da prova (5, 10, …, 100) |
| `id`, `name`, `description` | podem faltar quando a prova não existe |
| `available` | `false` = indisponível: nunca será concluída até a causa mudar |
| `reason` | motivo, quando indisponível (ver abaixo) |
| `progress[objetivo]` | `{ value, target, format }`. `format = "percent"` (dano normalizado; 1 = 100%) ou `"count"`. A UI usa `format` e nunca deduz a unidade pelo valor (correção de 2026-11-19: um 0 inteiro aparecia como "0 / 1") |
| `requirements` | lista `{ text, met }` de condições do jogador (ex.: "Reach Water Mastery 10"); a prova só conclui com todas cumpridas |

Textos de `reason`:
- `NotDefined`: "Prova ainda não definida";
- `Content:<tag>`: "Exige conteúdo ainda não lançado (<tag>)";
- `Capability:<nome>`: "Exige mecânica ainda não existente (<nome>)";
- `Event:<nome>`: o mesmo texto de `Capability`.

## Regras
- Só leitura: nenhum botão de concluir, aceitar ou resgatar. Progresso e conclusão são automáticos no servidor.
- Não calcular nada no cliente além de formatação (porcentagem e barra).
- Elemento bloqueado (`open` com `available = false`): mostrar o nível parado, a reserva e o motivo. É estado esperado, não erro.
- Sem asset id inventado: ícones de elemento só se já existirem em `Config/VfxAssets`; senão, texto e cor.
- Limpar conexões e instâncias ao fechar (padrão das outras janelas).
- Depois de ligar o cliente ao `GetMastery`, remover a entrada `GetMastery` de `AWAITING_CLIENT` em `tools/dev/scan.luau`. O
  scanner avisa se ela ficar esquecida.

## Arquivos
- Do Desktop: `src/client/Interface` (ou o módulo de janelas que já usa).
- Não tocar: `MasteryService`, `Config/Mastery`, `Main.server`, `default.project.json` (o remote já existe).

## Testes
- TESTE MANUAL (Studio), com DevMode: trilha `test`, selo TESTE, Fire avançando com Fireball, motivo `Content:Enhanced` no marco 20
  (prova de teste `TestFire20`), demais elementos em "Prova ainda não definida" no marco 5.
- Harness: nada novo (a resposta do remote já é testada em `tests/specs/MasteryLive.spec.luau`).

## Pendente para a revisão da interface (não resolver agora)
- A janela de inventário e a da Mastery se sobrepõem quando as duas estão abertas (achado do Desktop em 2026-11-19).
  Entra na revisão geral das janelas provisórias.
