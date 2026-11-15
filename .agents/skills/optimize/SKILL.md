---
name: optimize
description: Diagnóstico de desempenho do Make Your Enemy! - loops, conexões, memory leaks, instâncias acumuladas, replicação, frequência de remotes, BossAI, VFX, modelos, renderização e streaming. Use quando pedirem /optimize ou houver queda de desempenho. Separa problema comprovado de suspeita; não aplica otimização sem autorização.
---

# /optimize — diagnóstico de desempenho

Regras comuns e formato de relatório: `docs/TOOLKIT.md` (seções 2, 4 e 5).
Princípio: **não otimizar sem medida.** Fora do Studio só se prova custo algorítmico e vazamento lógico; custo real de frame, memória, rede e renderização é "suspeita" até haver número do Studio.

1. `.tools\lune\lune.exe run tools/dev/scan patterns` — candidatos: loops sem fim, `Heartbeat`/`RenderStepped`, `Connect` × `Disconnect`, `task.*`, `FireAllClients`, `Instance.new`.
2. O que dá para comprovar aqui:
   - **Vazamento lógico**: os testes "leaves no connection, task or instance behind" e a sessão aleatória (`Arena.spec`, `Remotes.spec`) comparam conexões, tarefas e instâncias com a linha de base. Sistema novo com ciclo de vida entra no mesmo tipo de teste.
   - **Crescimento sem limite**: tabelas de módulo que só crescem (chave por jogador, por encontro, por texto).
   - **Trabalho por tick / por frame**: o que roda em `ArenaService.update` (1 s), `BossAI._run` (0,2 s por boss) e nos loops do cliente; custo em função de jogadores × contribuintes.
   - **Replicação**: frequência e destinatários de cada `FireClient` / `FireAllClients` / `SetAttribute` (atributo replica para todos os clientes).
3. O que só o Studio responde (pedir a medição ao usuário, com o procedimento exato):
   - `tools/diagnostics/MYEDiagnostics.lua`: `mark` → N batalhas → `report` (instâncias por classe, sobras em `Workspace.Runtime`, remotes por segundo, tempo de frame), no servidor e no cliente.
   - MicroProfiler para picos de frame e custo por função; Script Performance para CPU por script; Developer Console → Memory antes/depois; Stats → Render para draw calls e triângulos (números dos modelos em `assets/*/*_stats.json`); StreamingEnabled e raios de streaming.
4. Classificar cada item: **comprovado** (teste, harness ou leitura inequívoca) ou **suspeita — medir** (qual ferramenta, qual número decide).
5. Recomendar a menor mudança e o ganho esperado. Não mexer em modelos, mapa, Terrain nem balanceamento.
6. Gravar `docs/audits/AAAA-MM-DD-optimize.md` no formato padrão.
