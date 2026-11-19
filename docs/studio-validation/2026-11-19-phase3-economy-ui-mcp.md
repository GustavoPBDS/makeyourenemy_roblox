# Fase 3, Desktop (B-A, S-A, U-A): consumíveis, mercadores e interfaces — validação

- **Data:** 2026-11-19. Branch `gameplay`, sobre a `main` integrada `b593131` (F-CLI + D-A).
- **Instância:** testar2 (universo 10777523582, id MCP `a17a12e2…`).
  - Sessão **sem salvamento** (`DATA_SESSION_ONLY`); API Services não habilitado.
  - Place não salvo nem publicado.
- **Rojo:** o `serve` da porta 34872 foi reiniciado (os 5 remotes da Fase 3 ainda não existiam no Studio) e o plugin foi
  reconectado pelo dono.
- **Sonda:** Script temporário, só durante o Play.
  - Reinstalava os handlers de `GetDaily`, `UseConsumable` e `ShopAction` chamando os mesmos serviços
    (`DailyService.request`, `BoostService.use`, `ShopService.handle`).
  - Contava chamadas, `TooFast` e o intervalo mínimo.
  - Sumiu ao parar o Play (conferido no Edit).

## Limite da política de dados
Com a sessão sem salvamento, a economia fica desligada por regra do contrato (`NotPersistent`, seção 8.2):
- nenhuma compra ou uso de poção acontece no testar2;
- as diárias também ficam desligadas.

A política **não** foi enfraquecida. Ficam cobertos pelo harness (relógio virtual, DataStore falso, dois servidores):
compra, uso, extensão, substituição, recusa, teto, expiração, reconexão, encerramento e troca de período.

O viajante só abria 2,6 h depois do Play: a janela dele foi vista no sintético e testada no harness.

## Harness (TESTADO)
`Boosts.spec` (13), `Shop.spec` (13) e uma asserção do `PlayerData.spec`, autorizada pelo dono:
- a poção gravada direto na seção perde exatamente 6 s em 6 s virtuais (1794);
- o valor salvo na saída é igual ao da memória naquele instante.

| Caso | Spec |
|---|---|
| Config: 12 poções de `Config/Resources`, bônus, dose 1800 s, teto 7200 s, preços e estoques do contrato | ambos |
| Regra pura: início, extensão, conversão por valor (todas as categorias e tempos; nunca cria valor, perde < 1 s, nunca passa de 7200), `StrongerActive`, `DurationCap` | Boosts |
| Uso: 1 unidade paga, seção salva, fonte `Potion` no `GainModifiers`, `EconomyEvent Boosts`, espelho `Resource_*` | Boosts |
| Inventário vazio (`NoItem`), argumentos hostis (`UnknownItem`), limite de taxa (`TooFast`), nada gasto na recusa | Boosts |
| Extensão, substituição (Básica → Avançada = `floor(r × 10/20) + 1800`), recusa da mais fraca sem consumir | Boosts |
| Teto de 120 min: a 5ª dose recusada e mantida; aceita de novo com ≤ 90 min | Boosts |
| Quatro tipos simultâneos, cada um com seu multiplicador | Boosts |
| Nenhum atributo `Stat*` muda | Boosts |
| Tempo só online; expiração aos 1800 s com a fonte limpa e o `Boosts` enviado | Boosts |
| Saída salva o restante; offline não conta; reconexão traz o mesmo tempo e o bônus de volta | Boosts |
| Encerramento do servidor salva o restante; seção corrompida reparada ao carregar | Boosts |
| Sessão sem salvamento: `NotPersistent`, nada gasto | Boosts, Shop |
| Ofertas do viajante: 3 distintas, determinísticas por slot, iguais em outro servidor, rodam entre slots | Shop |
| `Get`: preços, estoque, viajante fechado fora da janela, `daily.endsAt`, `nextOpensAt`, NPC permanente posto | Shop |
| Básicas ilimitadas; saldo insuficiente; compra paga e entregue junto | Shop |
| Avançadas 2/tipo/dia; por tipo; o dia seguinte renova; relógio atrasado mantém o estoque salvo | Shop |
| Reconexão e **outro servidor** não renovam o estoque diário nem o do viajante | Shop |
| Pedidos hostis (ação, oferta, quantidade), duplo clique no mesmo quadro (`TooFast`), entrega única | Shop |
| Viajante: abre no slot, `MerchantOpened { closesAt }` sem local, 30 min, `MerchantClosed`, NPC removido | Shop |
| Compra do viajante: `TooFar`, `NotOffered`, `SoldOut` (1 por oferta), `Closed` depois da janela; slot novo = estoque novo, registros antigos descartados; mesmo ponto em outro servidor | Shop |

## MCP no testar2

| Caso | Tipo | Evidência | Resultado |
|---|---|---|---|
| Mercador permanente | real | parte provisória com o prompt "Loja", em (24, 4, 104) | OK |
| Abrir a loja pelo prompt do mercador | real | andar até o NPC e apertar E abriu a loja | OK |
| Loja | real | 8 ofertas com preços do contrato e "sem limite" / "restam 2/2"; selo PROVISÓRIO; botões desligados com "Sessão sem salvamento: compras desligadas" | OK |
| Calendário | real | "renova em 6:34:01" (meia-noite de Brasília); "Próxima visita em 2:34:01", certo para o slot de 4 h | OK |
| Diárias | real | selo "PROVISÓRIO (DevMode)"; "Sessão sem salvamento: diárias desligadas aqui." (`GetDaily` → `NotPersistent`) | OK |
| Poções | real | 4 tipos, 12 linhas, "Nenhuma ativa", ×0 com "Usar" desligado | OK |
| Remotes pelo cliente real | real | resultados abaixo da tabela | OK |
| Uma janela de economia por vez | real | Loja → Diárias → Poções deixou só Poções aberta | OK (corrigido nesta sessão) |
| Loja com ofertas e estoques variados | sintética | esgotado, 1/2, sem limite; viajante aberto com contagem andando (21:48 → 21:41), oferta esgotada, "compre perto dele" | OK |
| Diárias com missões e ciclo | sintética | contagem, %, concluídas com borda verde, nome longo quebrando a linha, ciclo 3/7, faltas 2/2 em destaque, bônus do dia 4 com a poção | OK |
| Poções ativas | sintética | "Ativa: Experiência Avançada (+25%) · resta 23:33"; quantidades decidem o "Usar" | OK |
| Atualização por `Boosts` | sintética | troca para Superior e Riqueza nova: janela e cronômetros refeitos | OK |
| Expiração | sintética | cronômetros somem quando tudo termina | OK |
| Resoluções | sintética | 3 janelas em quadros de 1920×1080 a 360×640 (escala até 0,61); 27–37 textos cada, nenhum cortado, sem estouro, sempre dentro do quadro | OK |
| Spam de remotes | real | ver lista abaixo | OK |
| Console | — | só os avisos conhecidos (DataStore no Studio, preload de VFX) e as rejeições esperadas em debug | OK |

**Remotes pelo cliente real:**
- `UseConsumable`:
  - poção válida → `NotPersistent`;
  - `nil`, tabela ou texto de 5.000 caracteres → `UnknownItem`;
  - duas chamadas seguidas → `TooFast`.
- `ShopAction`:
  - `Buy` → `NotPersistent`;
  - quantidade 1,5 ou −3 → `InvalidQuantity`;
  - `ReforgeCrystal` → `UnknownOffer`;
  - ação `Sell` → `InvalidAction`;
  - dois `Get` seguidos → `TooFast`.
- `GetDaily` → `NotPersistent`.

**Spam de remotes:**
- 5 cliques rápidos na Loja → 3 `Get`, com no mínimo 0,40 s entre eles;
- Loja aberta parada por 8 s → 0 chamadas;
- 3 cliques em Diárias → 2 chamadas (1,03 s);
- tudo fechado → 0 chamadas;
- `TooFast` nas interfaces: 0.

## Ajustes feitos durante a validação
- **Pontos provisórios:**
  - o NPC a 18 studs do spawn ficava dentro de um pilar do `SpawnPlaza`;
  - testei 12 pontos com consulta de sobreposição e raio para o chão;
  - as diagonais a 24 studs estão livres sobre o `PlazaPaving`;
  - permanente em (24, 0, 24) a partir do spawn, viajante nas outras três diagonais.
- **Janelas da economia:** abrir uma fecha as outras duas.
- **Texto das faltas:** "a próxima falta reinicia o ciclo" só aparece com 2/2 faltas.

## Não coberto
- **Compras, usos e diárias com perfil persistente no Studio:** exigem DataStore real (política do dono). Cobertos só no
  harness.
- **Abertura real do viajante e aviso `MerchantOpened` ao vivo:** fora do horário durante a sessão. Cobertos no
  harness; aparência só no sintético.
- **`DailyUpdate` ao vivo:** diárias desligadas na sessão.
- **Celular, toque e aparelhos reais:** as resoluções foram emuladas por quadros. A barra da HUD encolhe até 0,4 em
  telas estreitas, sem teste visual.
- **Toast no topo:** pode cobrir parte da barra de botões em telas de cerca de 1.100 px de largura. A disposição
  provisória já existia; a HUD definitiva fica adiada.
