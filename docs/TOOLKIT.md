# Toolkit de desenvolvimento e manutenção

Tudo aqui roda fora do jogo: nada do toolkit entra no place (o Rojo só sincroniza `src/`).
Comandos a partir da raiz do projeto. `lune` = `.tools\lune\lune.exe` (Lune 0.11.1, runtime Luau).

## 1. Comandos

| Comando | O que faz | Quando |
|---|---|---|
| `lune run tools/dev/check` | Testes + scanner + `rojo build`. Sai com código 1 se algo falhar | Depois de qualquer mudança em `src/` ou `default.project.json` |
| `lune run tests/run [filtro] [-v]` | Só os testes (filtro por nome de spec ou de teste) | Durante o trabalho |
| `lune run tools/dev/scan [map\|remotes\|patterns] [--quiet]` | Índice de módulos, remotes declarados × usados, loops/conexões/tarefas/logs | Antes de ler código; em auditorias |
| `tools/diagnostics/MYEDiagnostics.lua` | Diagnóstico em execução, colado na Command Bar do Studio | Investigação no Studio (seção 4) |
| `tools/diagnostics/QuestTestObjects.lua` | Cria (e remove, se rodado de novo) um objeto e uma região de teste durante o Play, na visão do servidor | Testes manuais do Quest System V1 |
| `tools/vfxlab/MYEVfxLab.lua` | MYE VFX Lab: palco isolado para reproduzir, comparar, medir e diagnosticar efeitos visuais, colado na Command Bar na visão do **cliente** durante o Play (`docs/VFX_LAB.md`) | Build, review e refine de VFX |

Se o Lune não estiver em `.tools/lune`: baixar `lune-<versão>-windows-x86_64.zip` de github.com/lune-org/lune/releases e extrair lá (pedir permissão ao usuário antes de baixar).

## 2. Rotinas

Cada rotina é um procedimento em `.claude/skills/<nome>/SKILL.md` (Markdown puro; no Claude Code vira `/nome`, outros modelos leem o arquivo).

| Rotina | Para quê |
|---|---|
| `/audit` | Estrutura: dependências, responsabilidades, duplicação, docs × código |
| `/find-bugs` | Corridas, estados inválidos, nil, timers, tarefas e conexões órfãs |
| `/optimize` | Custo de CPU, memória, rede e renderização; separa comprovado de suspeita |
| `/security` | Remotes, autoridade do servidor, recompensas, dados, exploits de entrada/saída |
| `/regression` | Confirma que uma mudança não quebrou o que existia |
| `/release-check` | Checklist técnico antes de publicar |
| `/update-docs` | Atualiza a documentação depois de uma mudança |
| `/mye-art-production <modo>` | Produção artística de skills (VFX, animação, áudio): `audit`, `plan`, `build`, `review`, `refine`, `record`. Invocação explícita; usa a ArtLibrary V7 e o índice Yoshida fora do Git. Regras em `docs/ART_PIPELINE.md` seção 11 |
| `/mye-vfx-lab` | Registrar efeitos e versões no runtime `client/Vfx`, testar o ciclo de vida e orientar captura, comparação e leitura do relatório do VFX Lab |

Regras comuns a todas:
- Nenhuma rotina corrige código sozinha. Ela relata; a correção só acontece com autorização explícita do usuário.
- Ler primeiro `docs/ARCHITECTURE.md` e a saída do scanner; abrir só os arquivos do escopo.
- Todo achado diz se foi **confirmado** (teste, harness ou leitura sem ambiguidade) ou é **suspeita** (precisa de Studio ou de medição).
- Antes de relatar, conferir `docs/audits/` para não repetir achado já registrado; atualizar o estado do achado existente.

## 3. Testes automatizados

- Specs em `tests/specs/*.spec.luau`. Cada arquivo devolve `function(T)` e registra testes com `T.test(nome, função)`.
- Os testes carregam os módulos **reais** de `src/` dentro de um Roblox falso (`tests/harness`): árvore de instâncias montada a partir de `default.project.json`, sinais, Humanoid, remotes gravados, DataStore em memória e **relógio virtual** (`env.advance(60)` não espera 60 s). Nenhum módulo de produção sabe que está sendo testado.
- Um teste falha também se qualquer thread do servidor gerar erro não tratado.

API mínima (`tests/harness/Env.luau` tem a lista completa, com comentários):

```lua
local env = T.env()                 -- jogo novo e isolado
env.boot({ ai = false })            -- mapa de teste + Main.server (ai = false: boss não ataca)
local p = env.addPlayer(1)          -- entra no servidor, com personagem
env.pressGate(p)                    -- anda até o portão e aciona o prompt
env.invoke("CreateBoss", p, "HumanoidAgile", { "TideOrb" })   -- RemoteFunction
env.fire("BasicAttack", p)          -- RemoteEvent do cliente
env.sent("Reward", p)               -- o que o servidor enviou a esse cliente
env.arenaBoss(p)                    -- objeto Boss que p pode atacar (nil se não participa)
env.equip(p, 1, "EnergyBlast")      -- põe uma skill num slot pelo remote real (nil esvazia)
env.questObject("Altar", pos)       -- objeto interativo de teste (Part com tag e id), como o mapa faria
env.questRegion("Peak", pos, size)  -- região de teste
env.interact(p, object)             -- vai até o objeto e aciona o prompt (E)
env.enterRegion(p, region)          -- entra na região e a toca
env.advance(5)                      -- passa 5 s de relógio virtual
env.kill(p); env.respawn(p); env.removePlayer(p); env.place(p, posição)
env.logs("ARENA_STATE")             -- linhas de Log com esse código
env.dataStore()                     -- store falso: .data, .writes, .calls, .failing, .failures, .ghostFailures, .latency, .beforeWrite
env.kickMessage(p)                  -- mensagem do Player:Kick (nil se não foi removido)
local cloud = T.cloud()             -- relógio e DataStores compartilhados...
T.env({ cloud = cloud })            -- ...por dois ou mais servidores falsos do mesmo jogo
env.world.config                    -- streamDelay, rigDelay, rigFails, isStudio, raycast, dataBudget, dataOutage (só este servidor)
T.eq(a, b, rótulo)  T.ok(v, rótulo)  T.no(v, rótulo)  T.near(a, b, tolerância)  T.raises(f)
```

Como escrever um teste que vale alguma coisa:
- Verificar o que o jogador ou o DataStore observam (eventos, atributos, modelo do boss, dados salvos), não variáveis internas.
- Um teste novo só é confiável depois de falhar: quebrar a regra numa cópia do projeto (`src/`, `tests/`, `default.project.json` copiados para uma pasta temporária), rodar lá e ver o teste acusar. Não quebrar o `src/` real.
- Remote novo: classificar em `tests/specs/Remotes.spec.luau` (o primeiro teste falha até isso ser feito) e cobrir argumentos hostis.
- Campo persistente novo: cobrir carga, migração e formato salvo em `PlayerData.spec.luau`; o que envolve dois servidores vai em `SessionLock.spec.luau`.

O que os testes **não** provam (o Roblox falso não simula): física e movimento, replicação e streaming, animação, renderização, UI, throttling, latência e consistência reais do DataStore, MessagingService, ordem de eventos do motor no respawn, propriedades com nome errado (ler propriedade inexistente devolve `nil` em vez de erro). O cliente (`src/client`) não é testado. Tudo isso continua TESTE MANUAL no Studio.

Cliente falso: `env.makeLocalPlayer(id)` cria `Players.LocalPlayer`, `PlayerGui` e `PlayerScripts.Client` (cópia de `StarterPlayerScripts`), e faz `RunService` responder como cliente; `env.client("Vfx")` requer um módulo do cliente; `env.tick(segundos)` avança o relógio disparando `RenderStepped` e `Heartbeat` a cada frame; conexões falsas respondem `typeof = "RBXScriptConnection"`; versões experimentais de look entram nos testes por `tests/fixtures/LookVersionProbe.luau`. O fake tem `TweenService` (pula ao valor final no fim do tempo), `Debris`, `Stats`, `ContentProvider` (`world.config.failAssets`), `Lighting`, `Workspace.CurrentCamera` e eventos de GUI.

Cobertura atual: `Config` (referências cruzadas e campos obrigatórios), `Formulas` (Geometry, BossBuilder, EncounterScaling), `Boss` (stats, dano, escala, limpeza, IA, habilidades em área), `Combat` (ataque básico, habilidades, cooldowns), `Arena` (portão, reserva, fila, participantes, escala, contribuição de 5%, morte, derrota, limpeza), `Reward` (moedas, drops, pity, concessão única), `PlayerData` (documento V2, migração, falhas de carga, API central, salvamento híbrido, recibos, shutdown), `SessionLock` (dois e três servidores sobre o mesmo DataStore), `Progression` (atributos, fórmulas de dano, nível e XP, coleção, poder na escala), `Skills` (concessão, slots por nível, loadout, execução por slot), `Quests` (progresso por eventos, etapas, segredos, objetos e regiões do mundo, resgate, persistência, catálogo), `Admin` (autorização do dono, validação dos pedidos, cada ação administrativa, registro), `Remotes` (classificação, fuzz de argumentos, sessão aleatória com invariantes), `Diagnostics` (o script de diagnóstico contra o jogo falso), `Vfx` (contrato do registro e ciclo de vida de cada efeito num cliente falso, incluindo o adaptador da Fireball), `VfxLooks` (versões dos looks: catálogo, ativa, experimental, reversão), `Impostor` (sprite multidirecional: layouts, linhas, histerese, giro, limpeza), `VfxLab` (o laboratório sem interface: palco isolado, reprodução, loop, stress, avisos, captura, A/B de versões, sonda do impostor, `stopLab`).

## 4. Diagnóstico no Studio

`tools/diagnostics/MYEDiagnostics.lua` — só lê e escuta; não cria instância, não altera propriedade, recusa rodar fora do Studio e nunca fica salvo no place.

1. Iniciar um Play (ou servidor local com 2+ jogadores).
2. Na Command Bar, com a visão em **Server**, colar o arquivo inteiro e dar Enter. Para VFX e eventos recebidos, repetir com a visão em **Client**.
3. `_G.MYEDiag.mark("antes")` → jogar o cenário (ex.: 5 batalhas seguidas) → `_G.MYEDiag.report()`.
4. `_G.MYEDiag.stop()` ao terminar. Colar a saída `[MYE-DIAG]` do Output no relatório.

O relatório mostra: instâncias por classe e crescimento desde o `mark`; conteúdo de `Workspace.Runtime` (agora, pico, em repouso); encontros iniciados/encerrados e último estado da arena (pelos logs `ARENA_*`, precisa de `DevMode = true`); eventos por remote (total, média/s, pico/s por jogador); contagem por código de log; erros de script repetidos; tempo de frame; memória.
Anomalias detectadas sozinhas: `MULTIPLE_BOSSES`, `BOSS_CORPSE_STUCK`, `ENCOUNTER_NOT_CANCELLED`, `RUNTIME_LEFTOVER` (servidor), `VFX_LEFTOVER` (cliente), `QUEUE_POSITIONS`, `ILLEGAL_TRANSITION`.

Não enxerga: conexões e tarefas dentro dos módulos, estado privado do `ArenaService`, RemoteFunctions, tempo por função. Para isso, ferramentas nativas:

| Pergunta | Ferramenta do Studio |
|---|---|
| Qual função gasta o frame? Há picos? | MicroProfiler (Ctrl+Alt+F6, ou Ctrl+F6 em versões antigas; Ctrl+P pausa). Servidor: Developer Console (F9) → MicroProfiler |
| Qual script consome CPU ao longo do tempo? | View → Script Performance |
| Memória por categoria; cresce a cada batalha? | Developer Console (F9) → Memory, abas Client e Server; comparar antes/depois de N batalhas |
| Quanto tráfego de rede? | Developer Console → Network; View → Stats → Network |
| Custo de renderização (draw calls, triângulos) | View → Stats → Render |
| Física, contagem de partes, streaming | View → Stats → Physics / Summary; propriedades de `Workspace` (StreamingEnabled) |
| Lógica com vários jogadores | Test → Clients and Servers (2+ jogadores locais) |

Os atalhos e nomes de menu mudam entre versões do Studio; se não baterem, procurar pelo nome da ferramenta.

Regra: instância/log/remote/estado observável ⇒ `MYEDiagnostics`; tempo e memória por função ⇒ ferramenta nativa. Não tentar reimplementar o MicroProfiler.

### MCP do Studio (sessões automatizadas)
Cada sessão usa só a sua instância (`list_roblox_studios`; Gameplay = testar2) e nunca salva nem publica o place. No relatório, marcar cada resultado como interação real, diagnóstico Luau, inspeção estática ou harness. Particularidades vistas em 2026-11-18 (detalhes em `docs/studio-validation/2026-11-18-gameplay-mcp.md` seção 3):
- `require` pelo `execute_luau` devolve cópias dos módulos, não as do jogo: o estado vivo dos serviços se lê por atributos, Workspace e `LogService`.
- Mouse em coordenadas da GUI (`AbsolutePosition`); esperar ~300 ms entre `moveTo` e o clique.
- 5 a 18 s entre chamadas: em combate, enviar uma sequência longa de teclas numa só chamada.
- Sem API de DataStore no place de teste, toda sessão é `DATA_SESSION_ONLY`: persistência real não se valida assim.

## 5. Formato de relatório

Relatórios ficam em `docs/audits/AAAA-MM-DD-<rotina>.md`. Um achado por bloco:

```markdown
### MYE-NNN — título curto
- Gravidade: crítico | alto | médio | baixo
- Estado: confirmado (como) | suspeita (o que falta medir/testar)
- Onde: `arquivo:linha` — função
- Evidência: o que foi visto (teste, saída do harness, trecho, medição)
- Reprodução: condições necessárias
- Impacto: o que o jogador, os dados ou o servidor sofrem
- Solução recomendada: mudança mínima
- Risco da alteração: baixo | médio | alto — por quê
- Situação: aberto | autorizado | corrigido em <data> | aceito
```

Gravidade: **crítico** = perda ou corrupção de dados persistentes, ou ganho indevido de moeda/item trivial de explorar; **alto** = sistema central quebrado, servidor travado ou vantagem relevante por exploit; **médio** = defeito real com impacto limitado ou contorno; **baixo** = higiene, cosmético, desperdício pequeno.
A numeração `MYE-NNN` é única no projeto e continua de um relatório para o outro.
