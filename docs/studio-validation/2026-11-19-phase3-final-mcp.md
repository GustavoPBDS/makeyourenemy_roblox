# Validação MCP — Fase 3 integrada (2026-11-19)

Universo **10776742534** (place 130503403836135), perfil V4 persistente, DevMode `true`.
- Runtime: `content` em `16b9040`, igual à integração `1716516` mais a revisão final; Rojo na porta 34873. A sincronização foi conferida no Edit antes do Play.
- Nada salvo nem publicado. testar2 não foi tocado.

## Método
- **Sonda:** Script temporário só no Play, com operações fixas (estado e painel como dono), sem execução de código. Ausente no Edit depois de cada Play.
- **Tipos de evidência:**
  - **[C] combate real:** portão, `CreateBoss`, Fireball e M1 pelo cliente, com `Heal` do painel.
  - **[P] persistente pelo cliente:** remotes `ShopAction` e `UseConsumable`, E no NPC, clique na janela.
  - **[A] administrativo:** `AddCoins`, `ShowEconomy`, `EndPotions`.
  - **[S] sandbox:** `ShowShop` e `PreviewPotions`.

## Resultados

| Caso | Evidência | Tipo | Resultado |
|---|---|---|---|
| Linha de base | V4; 96 moedas; cristal 1; `rerollRev` 10; loadout Fireball/EnergyBlast; rolagens; Mastery de teste Fire 19; quest resgatada; ciclo dia 1 | — | OK |
| Mercador permanente | NPC provisório; E a 4 studs abriu a `ShopWindow`: básica 10, avançada 110, "restam 2/2" | P | OK |
| Moedas de teste | `AddCoins 300`: 96 → 396 | A | OK |
| Compras | WealthBasic ×3 = −30; WealthAdvanced ×2 = −220; 3ª `SoldOut`; ExperienceBasic ×5 = −50; MasteryBasic −10; superior `Closed`; quantidade 0 `InvalidQuantity`. Itens entregues | P | OK |
| Interface após compra | clique em "Comprar" (FortuneBasic): saldo 💰 81 e "Riqueza Avançada restam 0/2" | P | OK |
| Poções | Wealth t1 1800 → extensão 3596 → avançada substitui: floor(3595 × 0,10 / 0,25) + 1800 = 3238. Básica depois disso: `StrongerActive` (não consumiu). 4 doses de Experiência = 7198; a 5ª `DurationCap` (não consumiu). Mastery e Fortune juntos | P | OK |
| Consumo | WealthBasic 1, WealthAdvanced 0, ExperienceBasic 1: uma unidade por uso aceito | P | OK |
| Multiplicadores | Coins ×1,25, Xp ×1,1, DropChance ×1,05, Mastery ×1,1 | P | OK |
| Admin sem bônus | `AddCoins 10` com Riqueza ativa: 81 → 91 | A | OK |
| Bônus em combate | vitória sobre boss de vida 240 com ShadowFang: **17 moedas** (14 × 1,25, arredondado para baixo) e **55 XP** (50 × 1,1) | C | OK |
| Contagem regressiva | HUD: os 4 cronômetros −3 s em 3 s | P | OK |
| Remotes | 10 `EconomyEvent` para 10 usos; 0 em 10 s ociosos | P | OK |
| Reconexão | Fortuna 1704 → 1694 com 21 s de relógio entre as leituras (só o tempo online contou; nada restaurado). Estoque `WealthAdvanced 2`, recursos e multiplicadores mantidos. Depois de reconectar, avançada `SoldOut` (com saldo) | P | OK |
| Viajante (sandbox) | +140 min (20h08): aberto 20h–20h30, ofertas ExperienceSuperior 710, FortuneSuperior 350, WealthSuperior 710 (1/1 cada). +175 min: fechado. +1440 min: estoque das avançadas renovado no dia 20777. Seção `shop` inalterada, nenhum NPC criado | S | OK |
| Expiração | `PreviewPotions 29`: Fortuna e Mastery acabam. `EndPotions` sem confirmação: `NeedsConfirmation`. Com confirmação: "none active", Coins ×1 e Xp ×1 na hora | S/A | OK |
| Regressões | V4, rolagens, `rerollRev`, loadout, coleção, Mastery de teste, quest e progressão iguais depois de reconectar | P | OK |

## Coberto no harness
- Fortuna: determinística.
- Mastery: natural ×bônus, painel sem bônus.
- Diárias sem bônus.
- Viradas reais e faltas offline.
- Troca de servidor.
- Proximidade e compra do viajante.
- Sessão sem salvamento.
- Tique sem escrita.

Specs: `Boosts`, `Shop`, `Daily`, `Reward`, `MasteryLive`, `PlayerData`, `Time`.
