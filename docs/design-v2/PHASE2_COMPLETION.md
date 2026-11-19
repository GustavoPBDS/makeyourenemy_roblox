# Conclusão da Fase 2: Mastery elemental, fatos de combate e curva de XP (2026-11-19)

Contrato: `PHASE2_CONTRACT.md`. Decisões: `GAME_DESIGN_V2.md` §22 e §23. Ajustes aprovados:
`PHASE2_APPROVED_TUNING_2026-11-19.md`.

## 1. Decisões aprovadas
- **Mastery:**
  - progressão híbrida: Mastery XP e uma prova obrigatória a cada 5 níveis;
  - buff automático por marco;
  - sem teto pelo nível do personagem;
  - elementos derivados creditam o principal.
- **A1:** curva de XP calibrada pelo conteúdo planejado:
  - Early: Standard;
  - Mid: Standard + Enhanced;
  - End: Enhanced, Ascended e Guardiões.
- **A2:** o Dash sozinho não dá Wind. Uma esquiva só credita Wind se vier de skill de Wind ou se for seguida de acerto de
  Wind em até 3 s, e conta uma vez só.
- **A3:** provas de teste só em DevMode, em trilha isolada.
- **A4 / F2:** Mastery XP por categoria:

  | Categoria | Mastery XP | XP do personagem |
  |---|---|---|
  | Standard | 1× | 1× |
  | Enhanced | 2× | 3× |
  | Ascended | 3,5× | 7× |
  | Guardian | 5× | 10× |

- **F3-a:** escolhida e **adiada** (seção 7).
- **Curva de XP:**
  - âncoras e metas acumuladas de duração preservadas;
  - rampa de −51 XP por nível entre os níveis 50 e 69;
  - degraus nos níveis 50 e 70 aceitos provisoriamente.
- **Perfil V4:**
  - a XP é convertida uma única vez, por fórmula congelada;
  - a suavização da curva não exigiu migração nem V5.
- **Contribuição:** impacto efetivo, com autoria e contexto do encontro. A regra dos 5% para drops não mudou.

## 2. Implementado
- **Fatos de combate (E-A, Desktop):**
  - `Combat/CombatFacts` e `Combat/EncounterLedger`;
  - `DamageDealt` (entrega, status, golpe final, normalizado), `PlayerDamaged`, `StatusApplied`, `Dodged` e
    `EncounterEnded`;
  - `EncounterScaling.soloHealth` e capacidades declaradas.
- **Curva e persistência (X-A, CLI):**
  - curva de XP por âncoras, com rampa opcional (`StepCurve`);
  - perfil V4 com conversão única;
  - multiplicadores de XP por categoria.
- **Núcleo da Mastery (M-A, CLI):**
  - matemática de níveis, portão a cada 5 e reserva limitada;
  - fontes de Mastery XP;
  - provas reutilizando os objetivos das missões, com escopos acumulado, aberto e encontro;
  - disponibilidade honesta;
  - duas trilhas.
- **Ligação ao jogo (M-B, CLI):**
  - Mastery ligada aos fatos reais e memória de encontro zerada no `EncounterEnded`;
  - remote `GetMastery` (só leitura, com rate limit);
  - ações do Owner Panel;
  - requisitos do jogador e a chave `mastery`;
  - validador de ciclos;
  - capacidades nas provas;
  - `format` em cada objetivo.
- **Interface provisória (M-C, Desktop):**
  - janela da Mastery na HUD, com seis elementos, estágio, buff atual e próximo, reserva e limite, prova aberta, motivo e
    progresso;
  - selo de teste;
  - nenhum resgate manual;
  - `reserveCap` e `stage` no `GetMastery`.
- **Simulações (`tools/sim`):**
  - `progression` e `progression_focus` (F2/F3);
  - `curve_compare`.

## 3. Testes e evidências
- **Harness:** 476 testes (`tools/dev/check`, com scanner e `rojo build`). Os principais:
  - `CombatEvents.spec`, `Mastery.spec`, `MasteryLive.spec` (fatos reais de Fireball, Burn e esquiva);
  - `PlayerData.spec` (V4) e `Config.spec` (curva e rampa);
  - `Admin.spec`, `Remotes.spec` e `Simulation.spec`.
- **Studio via MCP:**
  - `docs/studio-validation/2026-11-19-combat-facts-ea-mcp.md` (testar2, Desktop);
  - `2026-11-19-mastery-mb-v4-mcp.md`: migração real V3 → V4, combate real com Fireball, provas de teste 5/10/15, buffs,
    portão indisponível, reserva, persistência e reconexão;
  - `2026-11-19-mastery-ui-mcp.md` (Desktop);
  - `2026-11-19-phase2-final-mcp.md`: integração final.
- **Simulações:**
  - `SIMULATION_PROGRESSION_2026-11-19.md`;
  - `SIMULATION_F2_F3_2026-11-19.md`;
  - `PHASE2_APPROVED_TUNING_2026-11-19.md`.

## 4. Limitações atuais
- Todos os números de duração vêm de hipóteses de simulação; não há telemetria.
- O "poder" do jogador mede só atributos: não inclui o DPS das skills nem a defesa (seção 7).
- **Wind:** a esquiva com crédito só foi testada no harness, porque não existe skill de Wind.
- **Exibição em % de objetivos normalizados no Studio:** pendente de teste manual (coberta no harness).
- **X da janela da Mastery:** pendente de teste manual (o clique automatizado não registrou).
- **Janelas provisórias:** a do inventário e a da Mastery se sobrepõem. Fica para a revisão da interface.
- **Mastery como requisito de skill:** o formato e o validador existem, mas o desbloqueio ainda não exige o requisito.
  Entra com a primeira skill que o usar.

## 5. Estado das trilhas
- **Oficial:** `Config/Mastery.Enabled = false`, sem provas oficiais (`Proofs = {}`). Ela **não é ativada** até existirem
  as habilidades e as provas definitivas do dono. Sem catálogo, toda Mastery pararia no nível 4 com a reserva cheia, como
  esperado.
- **Teste:** só com DevMode. Usa `mastery.test`, as provas `TestProofs` de Fire (5, 10, 15 e 20, esta indisponível) e a
  fonte `MasteryTest`. Não vaza para a oficial.

## 6. Conteúdo ainda indisponível
- O catálogo de 120 provas por elemento (conteúdo do dono), incluindo as **provas avançadas e as provas supremas** do marco
  100 (Trials, que exigem a tag `SupremeTrial`).
- Bosses Enhanced e Ascended, Guardiões, relíquias, encontros simultâneos e modificadores: todas as tags de conteúdo estão
  `false`.
- Mecânicas de cura, absorção, buff, debuff e interrupção (capacidades `false`).
- Skills de Water, Wind, Earth, Light e Darkness.

## 7. Pendências futuras (registradas, nada implementado)
- **F3-a e revisão da avaliação de poder:** vida teórica do boss sem o teto de escala, depois da revisão do
  `EncounterScaling`. Requisitos em `PHASE2_APPROVED_TUNING_2026-11-19.md` seção 3:
  - DPS e tipos de dano;
  - cooldowns;
  - ataque e defesa;
  - vida efetiva, regeneração, cura e proteção;
  - buffs e debuffs;
  - relíquias e Awakening;
  - suporte;
  - prevenção de manipulação;
  - justiça entre solo e grupo.

  O nível nunca entra isolado, e as chances de drop não sofrem penalidade.
- **Elegibilidade para drops por contribuição efetiva, incluindo suporte (A5):** fórmula híbrida futura sobre o ledger
  (contrato 3.5). Um buff conta pelo impacto real, não pela aplicação.
- **Iniciantes carregados por jogadores avançados:** sem crédito desproporcional. A Mastery XP já é por contribuição
  própria; a fórmula de drops (A5) e a F3-a devem respeitar isso, sem punir quem contribui legitimamente.
- **Mastery como requisito seletivo de skills:** referências 10–30, 30–60, 60–90 e 100, nunca pela raridade (§23).
- **Guardiões por dificuldade:**
  - Lesser (Standard);
  - Guardian (Enhanced);
  - Greater (Ascended);
  - Ancient (acima).

  Cada um com território, invocação e drops próprios, e multiplicadores de XP e Mastery XP pela dificuldade (§23).
- **Customização de bosses desde o Early Game:** modelos, cores e peças básicas no Early; peças de corpo no Mid;
  exclusivas, asas, auréolas e animadas no End (§23).
- **Peças cosméticas separadas dos itens de poder:** peças não dão atributo; itens de poder definem atributos e
  habilidades do boss.
- **Curva de XP:** revisão com dados de gameplay (degraus nos níveis 50 e 70, eficiência real por estágio). Se uma mudança
  atingir perfis salvos, usar o plano de revisão de curva (`PHASE2_APPROVED_TUNING` seção 4).
- **Substats:** hipótese de ampliar a margem de ±5% para ±10%. Fica só registrada, sem implementação
  (`PHASE1_COMPLETION.md`).
- **Provas avançadas e supremas de Mastery:** conteúdo do dono, ativação por tags.
- **Janelas provisórias:** sobreposição entre inventário e Mastery; X da Mastery a confirmar manualmente.

## 8. Dependências das próximas fases
- **Fase 3** (roadmap 4: economia básica, calendário e diárias) depende de:
  - F5, o serviço temporal comum, que ainda não existe;
  - decisões do dono sobre custos, recompensas e diárias (§13, §15 e §19).

  Pode aproveitar:
  - F6 (fatos de combate, já existe);
  - F7 (missões, já existe);
  - F2 (recursos, já existe).
- **Fase 4** (Enhanced/Ascended e modificadores) depende de:
  - F8 (tipos de encontro);
  - F9 (modelo de contribuição, A5);
  - revisão do poder e do `EncounterScaling` (pré-requisito também da F3-a).

  Ao existirem, as tags `Enhanced`/`Ascended` ligam as provas que dependem delas.
- **Ativar a trilha oficial da Mastery** depende das skills de cada elemento e do catálogo de provas do dono. Não depende
  de fase técnica nova.
