---
name: release-check
description: Checklist técnico de publicação do Make Your Enemy! - segurança, dados, desempenho, multiplayer, interface, erros conhecidos e funcionalidades incompletas. Use quando pedirem /release-check ou antes de publicar ou abrir o jogo ao público. Só relata.
---

# /release-check — checklist de publicação

Resultado: `docs/audits/AAAA-MM-DD-release-check.md`, cada item como **OK / FALHA / NÃO VERIFICADO (precisa de Studio)** com a evidência. Item sem evidência é NÃO VERIFICADO, nunca OK.
Bloqueia a publicação: qualquer FALHA em Automático, Dados ou Segurança, e qualquer achado crítico ou alto aberto em `docs/audits/`.

**Automático (rodar aqui)**
- [ ] `.tools\lune\lune.exe run tools/dev/check` passa por inteiro.
- [ ] `GameConfig.DevMode = false` (o scanner mostra o valor).
- [ ] Nenhum achado crítico ou alto aberto em `docs/audits/`.
- [ ] `/security` rodado depois da última mudança em remotes, recompensas ou dados.

**Dados**
- [ ] `Data.StoreName` é o de produção; `ProfileSchema.VERSION` subiu, com migração, se o formato mudou de forma incompatível.
- [ ] Roteiro de `docs/PERSISTENCE.md` seção 6 executado com DataStore e dois servidores reais, em place de teste.
- [ ] Publicação planejada para encerrar servidores antigos (versões anteriores não leem o documento novo).
- [ ] Nenhum teste de persistência usou dados reais de jogadores (place e contas de teste).

**Configuração do place (Studio; daqui não é visível — pedir ao usuário)**
- [ ] `Workspace.GameWorld.Arena` tem `Center`, `PlayerSpawn`, `BossSpawn`; `FrozenForest.BossGate` existe (sem `ARENA_MISSING` / `ARENA_GATE_MISSING` no Output).
- [ ] `ServerStorage.Rigs` tem rig válido para cada família desbloqueada (sem `BOSS_RIG_MISSING` / `BOSS_RIG_INVALID`).
- [ ] `Workspace.PlayerCharacterDestroyBehavior = Enabled`.
- [ ] `StreamingEnabled` decidido, e teleporte para a arena testado com ele.
- [ ] Nenhum script de `tools/`, `tests/` ou de diagnóstico dentro do place.
- [ ] Máximo de jogadores por servidor decidido (com mais de 20 contribuintes iguais ninguém atinge 5%).

**Multiplayer (Studio, 2+ clientes)** — os casos de `PROJECT_HANDOFF.md` (testes manuais).

**Desempenho (Studio)** — `/optimize` com medições: `MYEDiagnostics` no servidor e no cliente por 5+ batalhas seguidas, sem anomalia nem crescimento; MicroProfiler sem picos recorrentes; memória estável.

**Interface** — textos em um só idioma; layout em celular; nenhuma mensagem de erro crua para o jogador.

**Incompleto ou conhecido** — conferir `docs/DEV_STATUS.md` (Provisório, Pendente) e decidir item a item se bloqueia.
