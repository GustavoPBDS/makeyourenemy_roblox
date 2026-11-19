# Conclusão da Fase 3: economia básica, consumíveis, mercadores, diárias e calendário (2026-11-19)

Contrato: `PHASE3_CONTRACT.md` (congelado). Decisões: `GAME_DESIGN_V2.md` §24 e §25. Simulação:
`SIMULATION_ECONOMY_2026-11-19.md`. Validações no Studio:
- `docs/studio-validation/2026-11-19-phase3-fcli-da-xa-mcp.md`;
- `docs/studio-validation/2026-11-19-phase3-economy-ui-mcp.md` (Desktop);
- `docs/studio-validation/2026-11-19-phase3-final-mcp.md`.

## 1. Decisões aprovadas
- **B1, moedas:** metade da fórmula original × categoria (Standard 1, Enhanced 10, Ascended 30, Guardião avançado 45).
  - Sem +15–20%.
  - XP, Mastery XP, `EncounterScaling` e chances de drop não mudaram.
  - Guardiões Early e Mid usarão o multiplicador da sua dificuldade quando existirem.
- **B2, diárias:**
  - 4 missões por dia; 3 contam o dia.
  - Concessão automática, sem duplicação.
  - Ciclo de 7 dias, com até 2 faltas; a 3ª reinicia. A regra não foi flexibilizada.
  - Recompensas por estágio (contrato §7.3); dia 7 dá 1 Reforge Crystal.
- **B3, catálogo:** configurável, só sobre fatos de combate existentes.
  - Pelo menos 3 de 4 missões possíveis.
  - Geração estável no dia.
  - **Catálogo oficial vazio:** só o provisório funciona, em DevMode.
- **B4, poções:** **sem teto de ganho**.
  - 30 min por dose; 120 min por tipo.
  - Mesma potência estende; a mais forte substitui por valor; a mais fraca é recusada sem consumir.
  - Tipos diferentes rodam juntos.
  - O tempo corre só online (HUB incluído) e nunca é restaurado.
  - Nenhum atributo de combate.
- **B5, preços e estoques:**
  - Reroll: 100 / 250 / 500 / 1250 / 5000 / 15000 moedas + 1 cristal.
  - Poções (**provisórios**): Experiência e Riqueza 10/110/710, Fortuna 5/70/350, Mastery 10/90/490.
  - Estoques: básicas sem limite; avançadas 2 por tipo por dia por jogador; viajante com 3 ofertas × 1 por jogador, a cada 4 h por 30 min.
- **B6, onde os bônus valem:** Experiência em XP de combate, Riqueza em moedas de combate, Fortuna na chance relativa de drops aleatórios elegíveis, Mastery no MXP natural.
  - Nunca em missões, diárias, ciclos, contratos, códigos ou concessões administrativas.
- **Esclarecimentos (2026-11-19):**
  - O permanente vende básicas e avançadas; superiores só no viajante e, no futuro, em recompensas.
  - NPCs e locais provisórios bastam; o local definitivo depende do mapa.
- **Calendário:** Brasília (UTC−3). Perfil continua **V4**, sem V5.

## 2. Implementado
- **CLI, fundação (F-CLI):**
  - `TimeService` e `Config/Calendar`;
  - seções `daily` / `boosts` / `shop` e `PlayerDataService.exchange`;
  - `Economy/GainModifiers`, aplicado em `RewardService` e `MasteryService`;
  - fórmula de moedas e preços do reroll;
  - 12 poções em `Config/Resources`;
  - 5 remotes.
- **CLI, diárias (D-A):** `Config/Daily`, `Daily/DailyCycle`, `Daily/DailyGenerator`, `Daily/DailyService`.
- **CLI, painel (X-A):**
  - `Admin/DailyActions`: no perfil real, mostrar, completar missão e sondagem de duplicação; e um sandbox com relógio próprio.
  - `Admin/EconomyActions`:
    - visão econômica e calendário;
    - `ShowShop` (+ minutos), `PreviewPotions` (+ minutos online): prévias isoladas;
    - `EndPotions`: destrutiva, exige confirmação.
  - Poções de teste vêm do `ResourceActions`.
- **Desktop, consumíveis (B-A):** `Economy/BoostService` e `Config/Consumables`.
- **Desktop, mercadores (S-A):** `Economy/ShopService` e `Config/Shop`, com NPCs provisórios em `Workspace.Runtime`.
- **Desktop, interfaces (U-A):** janelas provisórias de poções, loja e diárias, cronômetros na HUD (`client/UI/*`).
- **Revisão da integração:** o tique de 1 s das poções só escreve quando há poção ativa. Sem poção, apenas lê a seção. Nunca grava no DataStore nem envia remote a cada tique.

## 3. Testes e evidências
- **Harness:** **535 testes** (check, scanner e `rojo build` PASS). Specs da fase:
  - `Time`, `Daily`, `Boosts`, `Shop`;
  - `PlayerData` (seções, preservação, `exchange`; 1794 s após 6 s online);
  - `Reward` (fórmula, categoria, Fortuna determinística), `MasteryLive` (Mastery ×1,35 só no natural);
  - `Reroll`, `Remotes`, `Admin`.
- **Casos acrescentados na integração final:**
  - compra na virada da meia-noite;
  - compra e uso durante salvamento em andamento;
  - tique sem escrita, sem salvamento e sem remote;
  - ações do painel da economia.
- **Studio, universo 10776742534, perfil V4 persistente:**
  - **Combate real:**
    - moedas 14 sem poção e 17 com Riqueza Avançada (×1,25);
    - XP 55 com Experiência Básica (×1,1);
    - missão diária paga automaticamente uma vez.
  - **Persistente pelo cliente:**
    - E no NPC abre a loja, com os preços certos;
    - compras de básicas e avançadas: moedas descontadas e itens entregues;
    - 3ª avançada `SoldOut`; quantidade 0 recusada; superior recusada fora da janela (`Closed`);
    - interface atualizada após compra pelo botão.
  - **Poções pelo cliente:**
    - ativação, extensão, substituição por valor (3238), `StrongerActive`, `DurationCap`;
    - 4 tipos simultâneos; contagem regressiva certa na HUD;
    - 10 `EconomyEvent` para 10 usos e 0 em 10 s ociosos.
  - **Reconexão:**
    - tempo não restaurado; só o tempo online foi descontado;
    - estoque mantido (`SoldOut` após reconectar);
    - V4 e dados das Fases 1 e 2 iguais.
  - **Administrativo:**
    - +10 moedas com Riqueza ativa = +10 (sem bônus);
    - sondagem de duplicação paga 0;
    - `EndPotions` exige confirmação e zera os multiplicadores na hora.
  - **Sandbox:**
    - viajante aberto às 20h com 3 ofertas e fechado às 20h43;
    - estoque renovado no dia seguinte;
    - nada salvo, NPC não criado.
  - **Reroll:** 100 moedas + 1 cristal; recusar manteve a rolagem.

## 4. Limitações e testes pendentes
- **Só no harness** (não reproduzíveis legitimamente no Studio):
  - Fortuna: probabilidade, testada só de forma determinística; poucos drops não provam nada;
  - Mastery: no Studio a barra de teste Fire estava cheia;
  - recompensa diária com bônus ativo;
  - virada real de dia, semana e slot;
  - faltas offline; troca de servidor;
  - proximidade e compra do viajante numa janela real;
  - sessão sem salvamento.
- **TESTE MANUAL pendente:**
  - viajante numa janela real com dois servidores;
  - leitura visual das janelas por jogadores;
  - teste com vários jogadores.
- **Interfaces e NPCs são provisórios.** Local definitivo dos mercadores depende do mapa (tags `Merchant` / `MerchantSpot`).

## 5. Conteúdo do dono ainda pendente
- **Catálogo oficial das diárias** (`Config/Daily.Pool`): vazio, desativado fora do DevMode.
- **Preços das poções:** provisórios.
- **Recompensas das diárias e do ciclo:** provisórias, configuráveis, valem só para os testes em DevMode.

## 6. Futuro registrado (nada implementado)
- **Economia:** End acumula cerca de 36k moedas líquidas por dia. Revisar depois de modificadores, rituais, informações e outros gastos de moedas. Não subir preços para compensar conteúdo inexistente.
- **Códigos promocionais:** futuros; não multiplicados por bônus.
- **Trading:** nenhum no lançamento.
- **Automação:** resistência futura à automação e à monopolização das arenas por bots.
- **Moedas:** hipótese de redução por dificuldade relativa, não aprovada.
- **F3-a:** adiada para a revisão do poder no `EncounterScaling`.

## 7. Dependências para a Fase 4 (Enhanced/Ascended e modificadores)
- **Prontos:**
  - `RewardConfig.Coins/Xp.CategoryMult` para Enhanced/Ascended;
  - `GainModifiers` para bônus temporários;
  - `TimeService` para rotações;
  - `exchange` e seções reservadas.
- **Falta:**
  - decisões do dono da Fase 4 (modificadores, custos, rituais);
  - conteúdo de bosses Enhanced/Ascended;
  - revisão de poder do `EncounterScaling` (inclui F3-a);
  - catálogo oficial de skills e diárias;
  - mapa.
