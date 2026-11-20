# Game Design V2: divergências, dependências, divisão e plano da Fase 1

Data: 2026-11-18. Base: `main@16bc0f9`. Fonte normativa: `docs/GAME_DESIGN_V2.md` (citado como "V2 §n").
Ele é um plano; cada fase precisa de autorização do dono. **Fase 1 concluída em 2026-11-18**
(`PHASE1_COMPLETION.md`); o resto continua não implementado.

Marcas usadas aqui:
- **REGRA**: decisão do dono no V2.
- **PROVISÓRIO**: valor de partida, ajustável sem migração.
- **ABERTO**: decisão do dono pendente; não codificar como definitiva.
- **PROPOSTA**: sugestão técnica desta sessão, a aprovar.

## 1. Divergências entre o V2 e o código/documentos (verificadas no código em 16bc0f9)

| # | V2 diz | Código/doc hoje | Tratamento |
|---|---|---|---|
| 1 | §3: limite de HealthRegen "conferir" | `Config/PlayerStats.Limits.HealthRegen` = 0 a 0,05 (5% do MaxHP/s) | Informação; o limite segue até a revisão por dados |
| 2 | §5: a coleção V1 soma `bonuses` "todos como se possuídos" | `ProgressionService.refreshCollection` soma só as skills **desbloqueadas** (salvas), nunca a inicial, e nenhuma skill tem `bonuses` | Corrige a leitura; a substituição segue o V2 (Fase 1) |
| 3 | §4 e §6: substats aleatórios por jogador, 100%/20%, marcos de coleção | Bônus fixo por definição (`bonuses`), igual equipada ou não | Substituído na Fase 1. `GAME_DESIGN.md` marca a regra V1 com **→ V2** |
| 4 | §6: iniciais contam nos marcos | Inicial "não entra na coleção" (`getCollection`, `starter`) | A contagem dos marcos inclui as iniciais sem salvá-las na coleção |
| 5 | §5, §13, §14, §15: cristais e consumíveis empilháveis | `items` = mapa de itens de poder únicos (`true`); não há quantidade | Seção nova de recursos (Fase 1), separada de `items` |
| 6 | §5, §13, §14: recompensas com cristal | Recompensa de missão = `abilities`, `coins`, `xp` | Novo campo de recompensa (Fase 1, só o contrato; as fontes diárias/semanais vêm na Fase 4/8) |
| 7 | §9, §13, §14, §17: dia, semana, edições, fuso | Não existe serviço de calendário; missões não expiram | Fase 4 (serviço temporal comum, relógio falso no harness) |
| 8 | §7: Mastery por objetivos elementais, retroatividade aberta | `GAME_DESIGN` V1 dizia "maestria baseada em coleção"; Quest V1 não credita nada retroativo | Direção V1 movida para histórico; regra decidida antes da Fase 3 |
| 9 | §8: relíquias sem níveis | V1 planejava "evoluir a relíquia" | Movido para histórico |
| 10 | §11: 5% de contribuição não serve para suporte | `GameConfig.Arena` exige 5% de dano | Mantido em V1; modelo de contribuição antes de conteúdo multiplayer novo |
| 11 | §16: seis iniciais | Só a Fireball existe (Common) | Os marcos funcionam com qualquer catálogo; o catálogo é conteúdo do dono |
| 12 | §2: "nível por boss confirmado no Studio" | Confirmado em 2026-11-18 (1 → 2, `docs/studio-validation/2026-11-18-quests-persistence-mcp.md`) | Conferido |
| 13 | §17: seções de perfil para relíquias, Mastery, Awakening | `ProfileSchema.RESERVED_SECTIONS` já tem `relics`, `mastery`, `awakening` (vazias) | Reaproveitar nas fases 3, 6, 9 |

Nenhuma divergência exige mudar runtime nesta rodada.

## 2. Dependências técnicas entre os sistemas V2

Fundações (cada uma destrava várias fases):

| Fundação | Existe? | Destrava |
|---|---|---|
| F1. Contrato de persistência (schema com versão, migração, operações atômicas de custo) | Base V2 sim; custo multi-recurso não | Reroll, recursos, Mastery, relíquias, Awakening, diárias, contratos, bênção, pistas |
| F2. Recursos empilháveis (cristal, consumíveis, modificadores, materiais) | Não | Reroll, diárias (cristal), contratos (cristal), modificadores, consumíveis, mercador, rituais |
| F3. Fonte central de atributos (`PlayerStatsService.setSource`) | Sim | Substats, marcos, Mastery, bênção, consumíveis, efeitos temporários |
| F4. RNG no servidor com semente injetável no harness | Parcial (`Random.new()` por serviço) | Substats, reroll, drops, pistas e desafios por jogador |
| F5. Serviço temporal comum (fuso, dia, semana, edição, exceções) | Não | Diárias, contratos, bênção, Awakening, validade de pistas, consumíveis com duração |
| F6. Eventos de gameplay confiáveis com autoria (dano/cura efetiva, proteção, debuff, elemento pai) | Parcial (`GameEvents`: dano, boss, interação, descoberta) | Mastery, desafios de Awakening, diárias, contribuição de suporte |
| F7. Quest System (objetivos, etapas, resgate único) | Sim | Diárias, objetivos de Mastery, etapas de Awakening, contratos |
| F8. Tipos de encontro (vários inimigos, arena própria, participantes) | Parcial (`encounter.kind`, `getTargets`) | Enhanced/Ascended, contratos (Rush e simultâneo), Guardiões, tutorial |
| F9. Modelo de contribuição (dano + suporte, anti-exploit) | Não (5% de dano) | Guardiões, contratos, recompensas multiplayer, modificadores pagos pelo host |
| F10. Resolvedor de variante de skill no cast (normal / relíquia / despertada / ambas) | Não (campos reservados `upgrades`, `awakening`) | Relíquias, Awakening, combos |
| F11. Parâmetros de desafio por jogador (semente e versão persistidas) | Não | Mercador de pistas, Awakening, rituais de Guardião |
| F12. Catálogo de skills com raridade (conteúdo do dono) | Só Fireball | Marcos significativos, elegibilidade de substats, requisitos do Awakening |

Ordem que respeita as dependências (igual ao roadmap do V2 §18):
1. **Fase 1** (roadmap 2): F1 + F2 + F4 → substats, marcos, reroll.
2. **Fase 2** (roadmap 3): F6 → Mastery e curva de XP. Decisões do dono em `GAME_DESIGN_V2.md` §22; contrato (rascunho) em `PHASE2_CONTRACT.md`.
3. **Fase 3** (roadmap 4): F5 → economia básica e diárias.
4. **Fase 4** (roadmap 5): F8 + F9 → Enhanced/Ascended e modificadores.
5. **Fases 5 a 9** (roadmap 6 a 10): F10 + F11 → relíquias, Guardiões, contratos e bênção, Awakening e mercador, conteúdo.

## 3. Divisão de responsabilidades Desktop × CLI

Regra geral (V2 §18): um único dono por arquivo compartilhado em cada fase; a outra sessão pede a mudança, não edita.

| Área | Desktop (`gameplay`) | CLI (`content`) |
|---|---|---|
| Atributos, substats, marcos, reroll, coleção | dono | simulação de valores (só leitura do config) |
| Combate, Dash, relíquia/Awakening mecânico, bosses e modificadores | dono | — |
| Persistência (`Data/ProfileSchema`, `PlayerDataService`) | pede mudanças | **dono na Fase 1** (contrato e migração) |
| Recursos empilháveis (config, serviço, recompensa de missão) | consome a API | dono |
| Missões, Mastery (objetivos), diárias, contratos, mercador, evento Awakening, tutorial | — | dono |
| Guardiões | combate e IA | território, rituais, missões |
| `default.project.json`, `Main.server`, `Remotes.spec` | dono na Fase 1 (remote do reroll) | não toca na Fase 1 |
| Owner Panel | `Admin/SkillActions` (rolagens) | `Admin/` de recursos (arquivo novo) |
| Integração na `main` | — | CLI Integration, só com autorização |

Arquivos de alto risco de conflito na Fase 1: `ProfileSchema`, `PlayerDataService`, `ProgressionService`, `Main.server`,
`default.project.json`, `tests/harness/Fake.luau`, `Remotes.spec`, `PlayerData.spec`, `DEV_STATUS.md`. Cada um tem um dono
só (tabela acima); docs de estado são atualizados por quem integra.

## 4. Plano da Fase 1: substats, RNG, reroll, recursos consumíveis e marcos de coleção

### 4.1 Decisões D1–D10: APROVADAS pelo dono em 2026-11-18
Texto integral em `docs/GAME_DESIGN_V2.md` §20. Resumo: D1 DR base Common 0,2 p.p.; D2 valores base, multiplicadores,
quantidades e qualidade 95–105% (PROVISÓRIOS), equipada 100% / desequipada 20%; D3 reroll 100/200/350/600/1.000/1.500
moedas + 1 cristal (PROVISÓRIO); D4 `ReforgeCrystal` / "Reforge Crystal"; D5 skills de teste só em DevMode para as seis
raridades e catálogos sintéticos no harness; D6 aposentar `bonuses` e `Collection`; D7 substats em memória e reroll
recusado na sessão sem salvamento; D8 chave do sistema, só DevMode por enquanto; D9 uma pendência por jogador, sem
expiração; D10 cristal só pelo Owner Panel e pela recompensa de missão. Persistência V3 aprovada.
**O contrato técnico congelado entre as etapas A e B está em `docs/design-v2/PHASE1_CONTRACT.md` e prevalece sobre
as seções 4.2 e 4.3 abaixo** (que ficam como o rascunho que o originou).

### 4.2 Contrato de dados (rascunho; versão congelada em `PHASE1_CONTRACT.md`)
- `ProfileSchema.VERSION` 2 → 3, com migração v2→v3. A versão nova faz um servidor antigo recusar o documento novo em
  vez de descartar campos desconhecidos durante a troca de versão.
- Seção nova `resources = { [resourceId] = quantidade inteira ≥ 0 }`, separada de `items`. `normalize` repara
  valores inválidos, como já faz com moedas.
- Em `abilities`:
  - `rolls = { [abilityId] = { stats = { { stat, q } } , v = versãoDaRegra } }`. Grava o tipo e a qualidade
    (`q` inteiro em décimos de milésimo, 9500–10500), **não o valor final**. Assim mudar a base ou o multiplicador
    provisório não exige migração, e a quantidade é o tamanho da lista.
  - `pendingReroll = { abilityId, txn, stats, at }`, no máximo uma (D9).
- API nova no `PlayerDataService`, sem expor a tabela do perfil:
  - recursos: `getResource`, `addResource`, `spendResource`;
  - custo atômico: `spendBundle(player, { coins, resources }, seção, mutate, important)`, que confere todos os saldos,
    debita e aplica a mutação juntos ou não faz nada;
  - recusa quando `isPersistent` é falso (D7).
- Rolagem de skill possuída sem `rolls` (perfil antigo ou recém-concedida): gerada uma vez no servidor, gravada com
  `important`; reaproveitada sempre depois. Ao entrar de novo nunca se sorteia outra vez.
- Testes em `PlayerData.spec`: migração, reparo, gasto atômico (saldo insuficiente não altera nada), sessão sem
  salvamento, reconexão.

### 4.3 Configuração (rascunho; versão congelada em `PHASE1_CONTRACT.md`)
- `Config/Substats`:
  - vetor base Common no formato de modificador de `Config/PlayerStats`: MaxHealth `percent` 0,05; HealthRegen
    `flat` 0,0002; Damage `flat` 0,02; DamageReduction `flat` 0,002 (D1); Speed `flat` 0,25; CritChance `flat`
    0,001; CritDamage `flat` 0,02;
  - multiplicador e tabela de quantidade por raridade (V2 §4.2, PROVISÓRIO);
  - faixa de qualidade [0,95, 1,05];
  - parcela desequipada 0,2;
  - passo do marco 10.
- `Config/Resources`: `ReforgeCrystal` (D4).
- Custo do reroll por raridade (D3, PROVISÓRIO): 100 / 200 / 350 / 600 / 1.000 / 1.500 moedas + 1 cristal.

### 4.4 Etapas e dono
| Etapa | Dono | Conteúdo | Arquivos principais |
|---|---|---|---|
| A. Persistência e recursos | CLI | Schema v3, migração, API de recursos e de custo atômico, `ResourceService`, `Config/Resources`, campo `resources` na recompensa de missão, ação do Owner Panel para dar e tirar recursos | `server/Data/ProfileSchema`, `server/PlayerDataService`, `server/ResourceService` (novo), `server/QuestService`, `server/Admin/ResourceActions` (novo), `PlayerData.spec`, `Resources.spec` (novo) |
| B. Substats e marcos | Desktop | Sorteador puro (`server/Progression/SubstatRoller`: `roll(rng, rarity, cfg)`), agregador das fontes `Substats` (100%/20% conforme o loadout) e `CollectionMilestones` (`peso = Σ floor(n[r]/10) × mult[r]`, iniciais contam, teste não), recálculo idempotente ao carregar, conceder, equipar/desequipar, reroll e ação de administração | `server/Progression/*`, `server/ProgressionService`, `server/SkillService` (aviso de mudança de loadout), `Config/Substats`, `Substats.spec` (novo) |
| C. Reroll | Desktop | Remote único com ações `Roll`/`Accept`/`Reject` e leitura do estado; validação de posse, elegibilidade, pendência, saldo e sessão; `txn` idempotente; mesmo candidato ao reabrir; rate limit | `server/Skills/Reroll` ou `server/RerollService` (novo), `default.project.json`, `Main.server`, `Remotes.spec`, `Reroll.spec` (novo) |
| D. Interface provisória | Desktop | Na janela Skills: substats (valor equipada/desequipada, qualidade), marcos por raridade, saldo de cristal, comparação antigo × novo. Sem redesign da HUD | `client/UI/SkillsWindow` |
| E. Simulação | CLI | Script Lune fora de `src/` (plano na seção 4.7) | `tools/sim/substats.luau` (novo), relatório em `docs/design-v2/` |
| F. Integração e aceite | CLI Integration | Merge com autorização, check, MCP no universo de teste | — |

Sequência: A (CLI) e B (Desktop) em paralelo. B só usa a API de dados, que é congelada antes no texto desta seção. C
depende de A e B integrados. D depende de C. E começa assim que B fixar `Config/Substats`, lendo os valores sem
editá-los. F vem por último.

### 4.5 Critérios de aceitação
- **Harness:**
  - quantidade por raridade dentro da tabela, sem atributo repetido, qualidade dentro da faixa, Mythic com 5
    diferentes, Common com 1 (semente fixa);
  - nenhuma dupla contagem ao alternar equipada/desequipada;
  - marcos em 10/20 por raridade, iniciais contadas, Energy Blast excluído;
  - recálculo idempotente;
  - reroll: entradas inválidas não mudam saldo; o custo é consumido mesmo recusando; a pendência sobrevive à
    reconexão; aceitar e recusar são idempotentes; `txn` repetida não cobra duas vezes; sessão sem salvamento é
    recusada; não contorna por duplicata;
  - migração v2→v3;
  - remote classificado e hostil;
  - o `check` continua verde.
- **MCP** (universo de teste, depende de D5): ver os substats na janela; equipar e desequipar muda o painel de
  atributos (100% ↔ 20%); dar cristal pelo Owner Panel; rolar, sair antes de escolher, entrar de novo e ver o mesmo
  candidato; aceitar e recusar; DataStore lido só com `GetAsync`.
- **Fora da Fase 1:** valores finais (D1–D3), fontes diárias e semanais de cristal, drops, Mastery, mobile, multiplayer.

### 4.6 Riscos
- Mudança de schema com dois servidores em versões diferentes. Mitigado pela VERSION 3 (o servidor antigo recusa).
- Arredondamento precoce na UI ou no armazenamento. Mitigado por gravar a qualidade inteira e calcular o valor na hora.
- Poder acumulado com 100–300 skills (Speed e DR já têm limite). Simular antes de ligar fora de DevMode.
- A escala do boss lê só Damage e crítico (`EncounterScaling.getPlayerPower`). Reavaliar com dados da simulação, sem
  mudar o balanceamento na Fase 1.

### 4.7 Plano da etapa E (simulação; não altera balanceamento)
- **Ferramenta:** script Lune em `tools/sim/` (fora de `src/` e do Rojo). Lê `Config/PlayerStats`, `Config/Substats` e
  `Config/Resources` sem editá-los e usa as fórmulas reais de `server/Progression/StatFormulas` e do agregador da etapa B
  (mesmas funções puras, nenhuma cópia de regra). Semente fixa e relatório em `docs/design-v2/SIMULATION_<data>.md`.
- **Coleções:** 10, 25, 50, 100, 200, 300, 500 e 1.000 skills.
- **Distribuições de raridade:** realista (mais Common que Mythic; pesos parametrizados, a confirmar com o catálogo),
  uniforme (comparação) e extremos (só Common; só Mythic).
- **Builds:** 2, 3 e 4 slots equipados; escolha ingênua (aleatória) e otimizada (melhores skills para Damage, para
  crítico e para sobrevivência).
- **Reroll:** sem reroll; reroll otimizado com N tentativas por skill equipada (custos D3 e cristais contados), mostrando o
  ganho marginal por tentativa e o teto teórico (qualidade 105%, atributos ideais).
- **Métricas:** os sete atributos finais (antes e depois do limite), fatia de cada fonte (substats equipados, desequipados,
  marcos), dano esperado `base*(1+Damage)*(1+CritChance*CritDamage)`, HP efetivo `MaxHP/(1-DR)`, regeneração por
  segundo, Speed, e **saturação** dos limites atuais (DR 75%, Speed 32, Regen 5%/s): em que tamanho de coleção cada um
  encosta.
- **Projeção de Mastery (sem implementar):** cenários com a tabela do V2 §7 em níveis 0, 25, 50, 75 e 100 de cada
  elemento, somados como outra fonte, para ver a saturação combinada.
- **Saída:** tabelas e conclusões; recomendações marcadas como PROPOSTA. Nenhum valor é alterado automaticamente: qualquer
  ajuste volta ao dono.

**Infraestrutura (2026-11-18, sobre A + B integradas):** `.tools\lune\lune.exe run tools/sim/substats [semente] [--quick] [--out arquivo.md]`
(`--quick` = 40 jogadores, ~1,5 min; completo = 200 jogadores, ~11 min). Sem cópia de valores nem de fórmulas: sorteio por
`Progression/SubstatRoller`, valores por `Config/Substats`, modificadores por `Progression/SubstatMath`, atributos finais por
`Progression/StatFormulas` + `Config/PlayerStats`, slots por nível por `GameConfig.Skills.SlotLevels`. `tools/sim/params.luau`
guarda só o que o runtime não tem (distribuições, iniciais, cenários e variantes de configuração = HIPÓTESE; Mastery = PROJEÇÃO;
custo de reroll D3 = PROVISÓRIO até a etapa C). `tests/specs/Simulation.spec.luau` (no `check`) confere que o modelo dá os
atributos do jogo rodando e que `params` não copia valores do runtime.
Relatório definitivo: `docs/design-v2/SIMULATION_RUNTIME_2026-11-18.md` (semente 20261118). O preliminar
(`SIMULATION_PRELIMINARY_2026-11-18.md`, modelo próprio) fica só como histórico; os números coincidem.

Leitura (sob as hipóteses; nada foi alterado; detalhes no relatório):
- Sistema atual: desequipadas (20%) + marcos são ~90–99% do bônus a partir de ~100 skills; build otimizada +7–11% de dano
  esperado sobre a aleatória; 100 rerolls nas 4 ativas +1,7% (pequena/média) e +0,3% (1.000 skills).
- Cenários A–E (menos parcela e/ou marcos): reduzem o poder (dano esperado com 1.000 skills: 1.584 atual → 596 em E), mas
  build e reroll quase não mudam (otimizada +6–13%; 100 rerolls ≤ +2,1%): os marcos passam a dominar.
- Passive Loadout: dobra a especialização (build no objetivo +14–32% sobre a aleatória com 100–1.000 skills, contra +6–16%)
  e corta o poder (~25% com 300 skills, ~45–52% com 1.000); marcos viram 55–88% do bônus a partir de 300. Reroll só pesa se valer também para as passivas
  (até +9% com 100 tentativas em 34 skills, 2.400–3.400 cristais).
- Speed satura primeiro (300–500 skills na H1); DR e Regen não saturam na H1 até 1.000.

**Realinhamento ao runtime do Passive Loadout (2026-11-18, P-B integrada):** o simulador usa `PassiveShare`,
`PassiveSlotLevels`/`SlotLevels` (`Model.slotsAt`) e `MilestoneReturns` reais; skill sem papel ativo/passivo dá 0%.
Hipóteses são cópias da configuração real com chaves trocadas (`Model.withConfig`: marcos lineares, qualidade ±10%) ou a
regra anterior ao §21 (`system = "unequipped"`, `LegacyUnequippedShare`), sempre sobre o sorteio e as fórmulas reais.
`Simulation.spec` confere slots por nível, papéis 100/20/0, slots fechados, movimentação ativa↔passiva, marcos
decrescentes e as cópias de configuração contra o jogo rodando. As tabelas dos relatórios anteriores não foram refeitas.
Depois da etapa C, o custo do reroll vem de `Config/Substats.Reroll` (`Model.rerollCosts`); `params` não guarda mais custo,
e `Simulation.spec` confere que o simulador cobra o mesmo que `RerollService` numa tentativa real.

**Passive Loadout adotado (dono, 2026-11-18) — marcos em decisão.** Relatório focado: `.tools\lune\lune.exe run
tools/sim/milestones` → `docs/design-v2/SIMULATION_MILESTONES_2026-11-18.md` (4 ativas + 20 passivas; marcos 100%, 50% e
decrescente por raridade 1–5 a 100% / 6–10 a 50% / 11+ a 25%, todos HIPÓTESE).
**Decidido (dono, P1–P4):** Passive Loadout e marcos decrescentes (`GAME_DESIGN_V2.md` §21); contrato congelado em
`PHASE1_CONTRACT.md` seção 8. P-A (persistência estrutural, CLI) entregue; P-B com o Desktop
(`docs/design-v2/PROMPT_DESKTOP_PASSIVE_LOADOUT.md`). Pendência futura: baixa eficiência marginal do reroll em coleções grandes (regras e
custos sem mudança).

## 5. Fase 2: Mastery elemental, fatos de combate e curva de XP (2026-11-19)

**Concluída e integrada em 2026-11-19:** `PHASE2_COMPLETION.md` (decisões, entregas, evidências, limitações, pendências e
dependências das próximas fases). Decisões do dono: `GAME_DESIGN_V2.md` §22 e §23. Contrato técnico (congelado com A1–A4):
`docs/design-v2/PHASE2_CONTRACT.md`. Ele traz o inventário do que existe, os donos de arquivos por etapa, os fatos de
combate, o ledger, a Mastery (curva, reserva, fontes, buffs), o perfil V4, as provas, a curva de XP com conversão única,
o plano de simulação, o que pode ser testado e as decisões abertas A1–A5.

Etapas:
- E-A (Desktop): fatos de combate; prompt em `PROMPT_DESKTOP_COMBAT_EVENTS.md`.
- X-A (CLI): curva de XP e V4.
- M-A (CLI): núcleo da Mastery.

As três rodam em paralelo sem arquivo comum. Depois vêm M-B (CLI: ligação aos fatos reais, remote de leitura, painel,
MCP) e M-C (Desktop: aba provisória). O catálogo das 120 provas é conteúdo do dono.

Próxima pela ordem do §2: Fase 3 (F5 serviço temporal, economia básica e diárias), em planejamento (seção 6).

## 6. Fase 3: economia básica, consumíveis, mercadores, diárias e calendário (2026-11-19)

Decisões do dono: `GAME_DESIGN_V2.md` §24 e §25 (B1–B6 aprovadas; teto de ganho de poção rejeitado). Contrato
**congelado**: `docs/design-v2/PHASE3_CONTRACT.md`. Simulação: `SIMULATION_ECONOMY_2026-11-19.md` (`tools/sim/economy`).

Etapas (contrato seção 2):
- **F-CLI** (CLI): fundação.
  - TimeService;
  - seções `daily` / `boosts` / `shop` sem V5 e `exchange`;
  - `GainModifiers` e as chamadas em `RewardService` / `MasteryService`;
  - moedas por categoria e preços do reroll;
  - 12 poções em `Config/Resources`;
  - todos os remotes;
  - esqueletos `BoostService` / `ShopService`.
- **D-A** (CLI): diárias e ciclo.
- **X-A** (CLI): Owner Panel e MCP.
- **Desktop** (`PROMPT_DESKTOP_PHASE3.md`):
  - B-A, consumíveis;
  - S-A, mercadores;
  - U-A, interfaces provisórias.

  O Desktop começa pelos configs e pelo cliente; o servidor vem depois da integração da F-CLI.

**Fase 3 concluída e integrada em 2026-11-19:** `PHASE3_COMPLETION.md` (validação final em
`docs/studio-validation/2026-11-19-phase3-final-mcp.md`). Próxima pela ordem do §2: Fase 4 (Enhanced/Ascended e
modificadores), que depende das decisões do dono (`PHASE3_COMPLETION.md` seção 7).

**Fase 4, planejamento integrado em 2026-11-20:** contrato técnico único `PHASE4_CONTRACT.md` (prevalece sobre
`PHASE4_ARCHITECTURE.md` do Desktop e `PHASE4_TECHNICAL_PROPOSAL_2026-11-20.md` do CLI). Etapas paralelas e dependências na
seção 11 do contrato (CLI C0–C7, Desktop 4.A–4.F, 4.X); decisões pendentes N10–N13 na seção 13.3. Implementado só a C0:
correção de segurança da tolerância de cooldown e guarda do `damageMult`. Nenhum outro sistema da Fase 4 iniciado.
