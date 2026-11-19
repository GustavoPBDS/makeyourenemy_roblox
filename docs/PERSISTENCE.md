# Persistência de dados

Como os dados do jogador são carregados, protegidos e salvos. Código: `src/server/PlayerDataService.luau` (ciclo de vida, API, agendamento), `src/server/Data/SessionStore.luau` (protocolo do lock), `src/server/Data/ProfileSchema.luau` (documento, migração, validação).

## 1. Decisão: implementação própria, no padrão oficial do Roblox

Comparadas em 2026-11: ProfileStore (loleris), o guia oficial "Implement player data and purchasing systems" e a implementação própria.

| Critério | ProfileStore | Implementação própria |
|---|---|---|
| Uso em produção | Amplo, anos de uso real | Nenhum ainda: só o harness |
| Valor salvo fora do formato esperado | **Sobrescreve com perfil vazio** (comentário no código: "Silently override with empty profile") e só avisa depois (`OnOverwrite`) | Recusa a carga, não escreve nada, registra erro e remove o jogador |
| Dado de versão futura do jogo | Não conhece a versão do nosso documento; a recusa só seria possível depois de a sessão já ter escrito na chave | Recusado dentro do mesmo `UpdateAsync`, sem escrita |
| Dados V1 existentes | Formato próprio do envelope: exigiria outro DataStore e importação em duas requisições | Migração no mesmo `UpdateAsync` que pega o lock, na mesma chave |
| Conflito de sessão | Rouba a sessão após 40 s (`SESSION_STEAL`) | Respeita o lock até expirar (`LockExpiry`) |
| Troca rápida de servidor | Avisa o servidor antigo por MessagingService | Espera o save de saída do servidor antigo (novas tentativas a cada 5 s) |
| Dependências | Módulo de terceiros (~1.250 linhas), MessagingService, HttpService | Nenhuma além do DataStore e HttpService (GUID) |
| Save prioritário, agrupamento, orçamento | `Save()` imediato; o resto ficaria no nosso wrapper | Incluídos |

Os dois primeiros pontos contrariam requisitos do projeto (não substituir dado existente por perfil padrão; não descartar perfil inválido em silêncio) e não podem ser desligados sem alterar a biblioteca, o que anularia a vantagem de ela ser consolidada. Por isso a implementação é própria e segue o desenho do guia oficial: lock gravado com `UpdateAsync`, id do lock em memória, renovação no autosave, expiração, liberação na última escrita, uma operação por vez por chave, backoff com jitter, compra confirmada só depois do save.
O custo dessa escolha é não ter histórico em produção: os itens da seção 6 precisam ser validados com DataStore real antes de abrir o jogo ao público.

## 2. Session lock

- O lock fica no próprio documento: `session = { id, at }`. `id` é um GUID gerado **a cada carga** (não por servidor); `at` é `os.time()` da última escrita do dono.
- **Aquisição** (`SessionStore.acquire`): um `UpdateAsync` que lê, valida, migra e grava o lock. Se outro `id` tem o lock e ele foi renovado há menos de `LockExpiry`, nada é escrito e a carga tenta de novo a cada `LockRetryDelay`, até `LoadTimeout`.
- **Renovação**: todo save regrava `at`. O autosave roda mesmo sem alteração, então ficar online por horas nunca deixa o lock expirar.
- **Liberação**: o último save grava os dados e remove o lock na mesma escrita.
- **Lock abandonado** (servidor caiu): só pode ser assumido depois de `LockExpiry` sem renovação. A tomada é registrada (`DATA_LOCK_TAKEN_OVER`).
- **Perda do lock**: toda escrita confere antes se o lock ainda é da sessão. Se não for, a sessão é encerrada (`DATA_LOCK_LOST`): não aceita mais alterações, não escreve mais nada e o jogador é removido. Uma sessão antiga não tem como sobrescrever a nova.
- **Reexecução e falha incerta**: os callbacks não fazem yield, dependem só do valor recebido e podem rodar várias vezes. Como uma requisição que falha pode ter escrito, a aquisição reconhece o próprio `id` e cada save leva um `saveToken` que identifica uma escrita que já chegou. Um lock que pode ter ficado para trás numa carga abandonada é liberado em segundo plano.
- **Uma operação por perfil por vez**: saves são serializados; o que muda durante um save em andamento é detectado por número de revisão e vai no save seguinte.

## 3. Carga

| Situação | Servidor público | Studio |
|---|---|---|
| Sem dados (chave inexistente) | Perfil novo | Perfil novo |
| V1 ou V2 | Migrado para V3 (V1 → V2 → V3) na mesma escrita | idem |
| Valor de folha inválido (saldo negativo, contador quebrado) | Corrigido e registrado (`DATA_REPAIRED`) | idem |
| DataStore falhando por `LoadTimeout` | Jogador removido: "We couldn't load your data..." | Sessão sem salvamento (`DATA_SESSION_ONLY`) |
| Lock de outra sessão ativa | Removido: "Your data is still being saved by another server..." | Sessão sem salvamento |
| Estrutura danificada ou não escrita pelo jogo | Removido: "There is a problem with your saved data..." | Sessão sem salvamento |
| Versão mais nova que a do servidor | Removido: "This server is running an older version..." | Sessão sem salvamento |

Em nenhuma linha um dado existente é trocado por um perfil padrão, e nada é escrito quando a carga não é concluída. Se o acquire falhou de forma incerta, uma liberação em segundo plano limpa o lock que ele possa ter gravado (só se for desta sessão; os dados não são tocados). Uma recusa definitiva (`403`, Studio sem acesso a API: `SessionStore.wasRejected`) não chegou ao dado, então nada mais é enviado. A sessão sem salvamento existe só quando `RunService:IsStudio()` é verdadeiro. Enquanto o perfil não existe, o portão responde `DataLoading` e o jogador não participa de encontros.

## 4. Salvamento híbrido

- **Autosave** a cada `AutosaveInterval`: rede de segurança e renovação do lock. O primeiro de cada jogador é defasado para não haver rajadas.
- **Save prioritário**: desbloqueio de item, gasto, recibo e `requestSave(player)`. Alterações próximas (até `PrioritySaveDelay`) saem juntas, e dois saves do mesmo perfil ficam separados por `MinSaveInterval`. Moedas e contadores de pity ganhos em luta não pedem save próprio.
- **`flush(player)`**: espera a confirmação do DataStore; só devolve `true` depois dela.
- **Falha**: até `Retries` tentativas por save, depois backoff exponencial com jitter até `MaxRetryDelay`. Antes de cada requisição o orçamento do DataStore é consultado (espera até `BudgetMaxWait`).
- **Saída do jogador**: último save com liberação do lock, repetido com backoff por até `FinalSaveWindow`. **Shutdown** (`BindToClose`): todos os perfis em paralelo, por até `ShutdownSaveTimeout`.
- Se o último save não for confirmado, isso é registrado (`DATA_FINAL_SAVE_ABANDONED`) e o lock fica até expirar.

Parâmetros em `GameConfig.Data`:

| Parâmetro | Valor | Função |
|---|---|---|
| `AutosaveInterval` | 120 s | Autosave e renovação do lock |
| `LockExpiry` | 900 s | Tempo sem renovação para o lock ser considerado abandonado |
| `LoadTimeout` | 60 s | Tempo máximo tentando carregar |
| `LockRetryDelay` | 5 s | Intervalo entre tentativas com lock alheio |
| `Retries` / `RetryDelay` / `MaxRetryDelay` | 3 / 2 s / 30 s | Tentativas por save e backoff |
| `PrioritySaveDelay` / `MinSaveInterval` | 2 s / 7 s | Agrupamento e espaçamento dos saves prioritários |
| `FlushTimeout` | 30 s | Espera máxima de `flush` / `applyReceipt` |
| `FinalSaveWindow` | 600 s | Insistência no último save (abaixo de `LockExpiry`) |
| `ShutdownSaveTimeout` | 25 s | Idem no shutdown (o Roblox dá 30 s) |
| `BudgetMaxWait` | 30 s | Espera máxima por orçamento |

As relações entre eles são verificadas em `tests/specs/Config.spec.luau`.

## 5. Documento V3 e API

V3 (2026-11-18, Game Design V2 Fase 1, contrato `docs/design-v2/PHASE1_CONTRACT.md` seção 2): seção `resources` (recursos empilháveis, separados dos itens únicos) e, dentro de `abilities`, `rolls` / `testRolls` / `pendingReroll` / `testPendingReroll` dos substats, salvos como tipo + qualidade (nunca o valor final). Rolagens são lidas de forma defensiva (entrada inválida descartada ou limitada e registrada, nunca `Corrupt`); pendências de reroll já foram pagas e **nunca** são descartadas nem corrigidas na leitura: a inválida fica salva como está, é registrada e o runtime só a usa se `ProfileSchema.validatePending` a aceitar (contrato seção 9.1). A de teste fica em campo próprio, como `testRolls`. `abilities.rerollRev` (inteiro ≥ 0, ausente = 0) é a revisão do estado de reroll contra `Start` antigo (S2): na leitura nunca desce (valor ilegível arredondado para cima ou ausente). `ProfileSchema.pendingIdentity` lê `abilityId`/`txn` de uma pendência inutilizável para o jogador poder recusá-la (C2). A migração V2 → V3 só acrescenta `resources` vazio; nenhuma rolagem é criada nela. Subir a versão faz um servidor antigo recusar o documento V3 (`NewerVersion`) em vez de escrevê-lo.

V4 (2026-11-19, Game Design V2 Fase 2, contrato `docs/design-v2/PHASE2_CONTRACT.md` seções 5 e 7.3): nova curva de XP do jogador. A migração V3 → V4 mantém o nível e a fração do caminho até o próximo nível, arredondada para baixo (`xp' = floor(xp × novo / antigo)`, abaixo do novo custo; nível 100 → 0). A curva antiga fica congelada como constantes no `ProfileSchema` e nunca é lida do `Config`. Valores que não formam um (nível, XP) usável ficam como estão, para a leitura normal (`LevelMath.sanitize`). Nada mais muda: os campos da Fase 1 ficam idênticos. Roda uma vez, porque o documento sai como V4 na mesma gravação; ler um V4 de novo não converte. A seção `mastery` (já reservada) ganha formato: trilha oficial `{ activatedAt?, elements = { [elemento] = { level, xp, gate, trial?, counters? } } }` e a de teste `mastery.test` com o mesmo formato. Leitura defensiva pelo `MasteryMath`: nível limitado; gate abaixo do nível é elevado (o nível prova as provas anteriores) e o impossível é rebaixado; XP cortada à barra + reserva; elemento desconhecido mantido. **Publicação:** um servidor antigo recusa o V4 (`NewerVersion`) e não salva o perfil, então todos os servidores precisam ser trocados juntos. Validado no Studio em 2026-11-19 (universo de teste 10776742534, `docs/studio-validation/2026-11-19-mastery-mb-v4-mcp.md`): migração real única, dados da Fase 1 idênticos, Mastery salva e recarregada. Esse universo já tem perfil V4: não rodar ali runtime V3. Suavização 50–70 da curva (2026-11-19): só muda o custo dos níveis 50–69, nenhum perfil salvo está nessa faixa e a fórmula congelada V3→V4 não mudou, então não há migração. O plano de revisão de curva (campo `progression.curve` e conversão idempotente), para quando uma mudança atingir perfis salvos, está em `docs/design-v2/PHASE2_APPROVED_TUNING_2026-11-19.md` seção 4 e não foi implementado.

Fase 3 (2026-11-19, sem mudar a versão, contrato `docs/design-v2/PHASE3_CONTRACT.md` seção 8): seções reservadas `daily` (missões do dia, ciclo de 7 dias, flags de recompensa), `boosts` (poções ativas, Desktop) e `shop` (estoque diário e do mercador, Desktop). Um documento sem elas ganha a seção vazia na carga; nada mais muda e campos desconhecidos continuam preservados (`PlayerData.spec`). `exchange(player, custo, ganho, seção, função, important)` é a transação de troca: cobra, concede moedas/recursos e altera a seção juntos ou nada; a função pode vetar devolvendo `false, motivo` (idempotência por flags na própria seção). Recusada na sessão sem salvamento (`NotPersistent`).

Passive Loadout (contrato seção 8, sem mudança de versão): `abilities.passives = { p1..p20 = abilityId }`, só ids, lido de forma estrutural (chave fora de `p1..p20`, id inválido, id repetido — fica o menor slot — ou id também ativo — a ativa vence — são descartados e registrados; nunca `Corrupt`). Posse, elegibilidade, DevMode e slots abertos são regras do `SkillService`, aplicadas no uso, nunca na leitura. Um runtime sem Passive Loadout preserva o campo (`PlayerData.spec`).

Formato no cabeçalho de `ProfileSchema.luau`. Seções: `currencies`, `items`, `resources`, `dropMisses`, `progression`, `abilities`, `relics`, `mastery`, `awakening`, `quests`, `daily`, `boosts`, `shop`, `receipts`, `meta` (mais `session`, só no DataStore). `relics`, `mastery` e `awakening` estão reservadas vazias. `quests` foi acrescentada depois da V2 sem mudar a versão: um documento salvo sem ela ganha a seção vazia na carga, e nada mais é alterado. Campos desconhecidos são preservados. Store e chave não mudaram (`PlayerData_v1`, `u_<UserId>`); a versão é o campo `version` do documento.

Nenhum módulo recebe a tabela interna do perfil. Leitura: `getCoins`, `hasItem`, `getItemIds`, `getDropMisses`, `hasReceipt`, `getSection` e `getSnapshot` (cópias). Recursos: `getResource`, `getResources`, `addResource`, `spendResource`, `onResourceChanged` (regras em `ResourceService`). Transação atômica: `transact(player, custo, seção, função)` paga moedas e recursos e altera uma seção reservada juntos ou nada; recusada na sessão sem salvamento (`NotPersistent`); quem precisa confirmar chama `flush` antes de anunciar sucesso. Troca atômica com ganho e veto: `exchange` (Fase 3). Alteração: `addCoins`, `spendCoins`, `unlockItem`, `setDropMisses`, `update(player, seção, função)` para as seções reservadas (desfeito se a função falhar ou deixar algo que o DataStore não aceita), `applyReceipt(player, id, concessão)`. Salvamento: `requestSave`, `flush`.

Para os sistemas futuros:
- Atributos derivados (HP, dano, etc.) são calculados no servidor a partir do que está salvo; não são gravados.
- Evento importante (habilidade desbloqueada, relíquia evoluída, despertar): alterar com `important = true` em `update`, ou chamar `requestSave`.
- Compra com Robux: `applyReceipt` dentro do futuro `ProcessReceipt`, devolvendo `PurchaseGranted` só quando ela devolver `true`. Monetização não está implementada.
- Campo ou seção nova: acrescentar em `ProfileSchema` (`newDocument`, `normalize`). Mudança incompatível de formato: subir `VERSION` e escrever a migração em `MIGRATIONS`.

## 6. O que ainda precisa de DataStore e servidores reais (TESTE MANUAL)

Usar um place de teste com DataStore próprio e contas de teste. Nunca dados reais de jogadores.

Já feito pelo usuário: item obtido por drop, jogo fechado com Alt+F4 em seguida, item presente ao entrar de novo (parte do passo 1). Todo o resto desta lista está pendente e é requisito da validação pré-lançamento; suficiente para seguir o desenvolvimento, não para produção.

1. Studio com "Enable Studio Access to API Services": entrar, ganhar moedas e item, sair, entrar de novo. Conferir o documento V2 e que `session` some ao sair.
2. Studio sem acesso a API: aparece "Progress won't be saved this session" e nada é escrito.
3. Perfil V1 de teste: gravar um valor V1 à mão, entrar, conferir a migração e o log `DATA_MIGRATED`.
4. Jogo publicado, dois servidores: trocar de servidor rapidamente; o segundo carrega os dados mais recentes, sem remover o jogador.
5. Entrar com a mesma conta em dois dispositivos: a sessão antiga cai e nenhuma moeda é perdida ou duplicada.
6. Fechar o servidor (Shutdown All) com jogadores dentro: tudo salvo, locks liberados.
7. Lock abandonado: gravar à mão um `session` com `at` recente e conferir a mensagem de remoção; depois com `at` antigo e conferir a recuperação.
8. Valor inválido gravado à mão: jogador removido com mensagem, valor intacto.
9. Observar no Output, em sessão longa com vários jogadores, a ausência de `DATA_SAVE_FAILED`, `DATA_LOCK_LOST` e de avisos de throttling do DataStore.

## 7. Riscos restantes

- **Sem uso em produção.** A lógica passou por 43 testes próprios e 46 mutações no harness, mas o harness é um modelo do DataStore, não o DataStore.
- **Servidor que cai sem liberar o lock**: os jogadores que estavam nele não conseguem entrar por até `LockExpiry` (15 min) e perdem o que mudou desde o último save confirmado (até `AutosaveInterval`, menos para eventos prioritários). Reduzir `LockExpiry` diminui a espera e aumenta o risco de assumir o lock de um servidor apenas lento.
- **DataStore fora do ar por mais de `FinalSaveWindow`** depois que o jogador sai: o progresso não salvo daquela sessão se perde (registrado).
- **Atualização do jogo**: servidores com código antigo não leem documentos de versão mais nova (V2 → V3 desde 2026-11-18) e removem o jogador (sessão sem salvamento no Studio). Publicar com "Migrate To Latest Update" / encerrando os servidores antigos.
- **Relógios**: a expiração compara `os.time()` de servidores diferentes; um desvio de segundos é irrelevante frente a 15 min.
- **Recibos** crescem sem poda; decidir um limite quando a monetização for implementada.
