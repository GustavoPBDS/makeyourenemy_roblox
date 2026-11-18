# Game Design V2: divergências, dependências, divisão e plano da Fase 1

Data: 2026-11-18. Base: `main@16bc0f9`. Fonte normativa: `docs/GAME_DESIGN_V2.md` (citado como "V2 §n").
**Nada deste documento está implementado.** Ele é um plano; cada fase precisa de autorização do dono.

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
2. **Fase 2** (roadmap 3): F6 → Mastery e curva de XP.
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

### 4.1 Decisões do dono antes de codar (gate)
| # | Decisão | Estado | Bloqueia |
|---|---|---|---|
| D1 | DR base Common: 0,2 ou 0,5 p.p. | ABERTO | Valor final (pode entrar provisório em DevMode) |
| D2 | Multiplicadores e probabilidades intermediárias da raridade | PROVISÓRIO | Ativação fora de DevMode |
| D3 | Preço em moedas do reroll por raridade | ABERTO | Reroll fora de DevMode |
| D4 | Nome do cristal (Reforge Crystal) | PROVISÓRIO | Texto da UI |
| D5 | Conteúdo para validar no Studio: não existe skill oficial não inicial. Opções: (a) o dono define a primeira; (b) skills de teste marcadas como elegíveis só em DevMode (o V2 exclui o Energy Blast) | ABERTO | Teste MCP |
| D6 | Aposentar o campo `bonuses` (nenhuma skill o usa) e trocar a fonte `Collection` por `Substats` + `CollectionMilestones` | PROPOSTA | Etapa B |
| D7 | Sessão sem salvamento (Studio): gerar rolagens só em memória e recusar reroll | PROPOSTA | Etapas A e C |
| D8 | Ativação: tudo atrás de `GameConfig` (ligado só em DevMode) até D1–D3 | PROPOSTA | Publicação |
| D9 | Uma pendência de reroll por jogador | PROPOSTA (V2 §5) | Etapa C |
| D10 | Fontes do cristal na Fase 1: só Owner Panel e o novo campo de recompensa de missão (sem drop; diárias e contratos ficam para as fases deles) | PROPOSTA | Etapa A |

### 4.2 Contrato de dados (PROPOSTA; dono: CLI)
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

### 4.3 Configuração (PROPOSTA; dono: Desktop)
- `Config/Substats`:
  - vetor base Common no formato de modificador de `Config/PlayerStats`: MaxHealth `percent` 0,05; HealthRegen
    `flat` 0,0002; Damage `flat` 0,02; DamageReduction `flat` 0,005 (D1); Speed `flat` 0,25; CritChance `flat`
    0,001; CritDamage `flat` 0,02;
  - multiplicador e tabela de quantidade por raridade (V2 §4.2, PROVISÓRIO);
  - faixa de qualidade [0,95, 1,05];
  - parcela desequipada 0,2;
  - passo do marco 10.
- `Config/Resources`: `ReforgeCrystal` (D4).
- Custo do reroll por raridade: campo vazio até D3. Sem valor, o reroll fica indisponível fora de DevMode.

### 4.4 Etapas e dono
| Etapa | Dono | Conteúdo | Arquivos principais |
|---|---|---|---|
| A. Persistência e recursos | CLI | Schema v3, migração, API de recursos e de custo atômico, `ResourceService`, `Config/Resources`, campo `resources` na recompensa de missão, ação do Owner Panel para dar e tirar recursos | `server/Data/ProfileSchema`, `server/PlayerDataService`, `server/ResourceService` (novo), `server/QuestService`, `server/Admin/ResourceActions` (novo), `PlayerData.spec`, `Resources.spec` (novo) |
| B. Substats e marcos | Desktop | Sorteador puro (`server/Progression/SubstatRoller`: `roll(rng, rarity, cfg)`), agregador das fontes `Substats` (100%/20% conforme o loadout) e `CollectionMilestones` (`peso = Σ floor(n[r]/10) × mult[r]`, iniciais contam, teste não), recálculo idempotente ao carregar, conceder, equipar/desequipar, reroll e ação de administração | `server/Progression/*`, `server/ProgressionService`, `server/SkillService` (aviso de mudança de loadout), `Config/Substats`, `Substats.spec` (novo) |
| C. Reroll | Desktop | Remote único com ações `Roll`/`Accept`/`Reject` e leitura do estado; validação de posse, elegibilidade, pendência, saldo e sessão; `txn` idempotente; mesmo candidato ao reabrir; rate limit | `server/Skills/Reroll` ou `server/RerollService` (novo), `default.project.json`, `Main.server`, `Remotes.spec`, `Reroll.spec` (novo) |
| D. Interface provisória | Desktop | Na janela Skills: substats (valor equipada/desequipada, qualidade), marcos por raridade, saldo de cristal, comparação antigo × novo. Sem redesign da HUD | `client/UI/SkillsWindow` |
| E. Simulação | CLI | Script Lune fora de `src/`: coleções de 10/25/50/100/300 skills, 2/3/4 slots, distribuição de raridade, qualidade média e extremos, eficiência marginal de crítico (V2 §3) | `tools/sim/substats.luau` (novo), relatório em `docs/design-v2/` |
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
