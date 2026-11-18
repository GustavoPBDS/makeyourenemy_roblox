# Validação de gameplay pelo MCP do Studio — 2026-11-18

Primeira rodada autônoma pelo MCP oficial do Roblox Studio (sessão Gameplay). Base `main@ce69f79`; correções desta
rodada na branch `gameplay` (seção 4).

Ambiente: place **testar2** (PlaceId 127686309169904, UniverseId 10777523582, universo de teste confirmado pelo dono),
`rojo serve` da worktree `MakeYourEnemy-Gameplay`. Os 154 scripts do Studio foram conferidos byte a byte com a worktree.
Sem acesso a API: toda sessão foi `DATA_SESSION_ONLY` (nada salvo), então **persistência real, multiplayer e aparência
dos VFX não foram validados aqui**.

Origem de cada resultado:
- **[R] interação real**: mouse, teclado e navegação do personagem pelo MCP, na interface e nos controles do jogo;
- **[D] diagnóstico Luau**: código executado pelo MCP no Server ou no Client (ver a limitação 1 na seção 3);
- **[S] inspeção estática** do código;
- **[H] harness**: `tests/specs`, sem Studio.

## 1. Resultados

| Área | Teste | Resultado | Origem |
|---|---|---|---|
| Atributos | 7 valores iniciais no servidor, nos atributos do jogador, no Humanoid (MaxHealth 100, WalkSpeed 16) e no painel | PASS | D, R |
| | Dano normal e crítico com rolagem controlada (10 / 20; 0,05 não é crítico; `canCrit=false`); +50% de Damage = 15 / 30 | PASS | D |
| | Taxa de crítico em 200 mil rolagens: 4,93% | PASS | D |
| | Redução de dano 25%: 20 → 15 | PASS | D |
| | Regeneração própria: +0,101 HP em 10,2 s; 62,16 → 62,53 após o combate | PASS | D, R |
| | Script `Health` padrão do Roblox ausente (também após 4 respawns) | PASS | D |
| Skills | M1 (dano 10 dentro de 6 studs do `PrimaryPart` do boss), Q (Dash), E (portão) | PASS | R |
| | Janela Skills; equipar, mover (nunca em dois slots), desequipar; slot travado avisa "unlocks at level 30" | PASS | R |
| | Z e X disparam Fireball e Energy Blast; tecla de slot vazio ou travado não faz nada | PASS | R |
| | Cooldown no servidor mesmo contornando o cliente; segue a skill ao mudar de slot | PASS | D, R |
| | `EquipSkill` recusa `UnknownSkill`, `SlotLocked`, `InvalidSlot`, `TooFast`; `InCombat` durante a luta | PASS | D |
| | Owner Panel abre com F4 | PASS | R |
| Progressão | Nível 1, 0/100 XP; +130 XP → nível 2 com 30/120 (excedente preservado) | PASS | R |
| | C no nível 30, V no 60; de volta ao 1, C e V travam e somem do loadout (também pelo remote) | PASS | R, D |
| | Teto 100 (+1.000.000 XP no 99 → 100, 0 XP, "MAX"); nível acima de 100 recusado (`InvalidValue`) | PASS | R |
| | Nenhum atributo muda com o nível | PASS | R |
| | +50 XP por boss Standard | PASS | R |
| | Subir de nível pelo XP de boss | NOT TESTED | (coberto por Add XP e [H]) |
| Combate | Portão → E → Ember Core → Create → arena → Fireball/Energy Blast → dano recebido → vitória → XP → Voltar ao HUB | PASS | R |
| | Dano no boss 220 → 147 = 40 + 25 + 2 ticks de Burn de 4; FireBurst de 19 no jogador | PASS | R |
| | Recompensa 24 moedas (10 + 0,05 × 220 + 3 do item Common); `Victory rewarded=1` | PASS | R |
| | Derrota por morte (3 encontros): `Wipe`, `rewarded=0`, respawn com 100 HP | PASS | R |
| Coleção | Fireball (inicial) e Energy Blast (teste) fora da coleção ("Unlocked (0)"), atributos na base | PASS | R |
| | Skill inicial não concedida de novo | PASS | R |
| | Bônus de coleção | BLOCKED: nenhuma skill real tem `bonuses` (não foram criadas skills de teste) | H |

## 2. Achados e situação

| Achado | Causa | Situação |
|---|---|---|
| `UpdateAsync` depois de `DATA_SESSION_ONLY` | A carga falhou com erro, então `load` agendava `releaseQuietly` (3 tentativas), pensando que o acquire poderia ter gravado o lock. O `403` do Studio sem API recusa o pedido antes de chegar ao dado. Nunca houve risco de sobrescrita: a liberação só limpa um lock com o próprio `sessionId` e não toca nos dados; uma sessão sem salvamento não salva nem renova (`save` devolve `Skipped`). | **Corrigido**: `SessionStore.wasRejected` reconhece o 403 e a liberação não é agendada. Erros incertos continuam liberando. Testes em `PlayerData.spec` [H]; no Studio, só o acquire aparece no log [D]. |
| "Official skills in the catalog: 0" × "Grant all" → `AlreadyUnlocked` | "Grant all" contava a skill inicial; a lista do painel não. | **Corrigido**: "Grant all", "Grant skill" e "Remove skill" aceitam só skills que não são iniciais nem de teste. Teste em `Admin.spec` [H]; no Studio, `NoOfficialSkills` [R]. |
| 13 texturas da Fireball V2 / Burn com `VFX_ASSET_PRELOAD_FAILED` | **Configuração da pré-carga**, não permissão. As 13 são Images do dono do place, sem moderação. `client/Vfx/Preload` passa strings `rbxassetid://` ao `PreloadAsync`: no testar2 uma Image fora do cache volta `Failure` como string e `Success` num `Decal`, e depois a string também passa (cache). 8 outras texturas do `Config/VfxAssets` repetiram o padrão. | Só registrado. Não visto: se a textura aparece ao desenhar sem a pré-carga. |
| Dash de ~23 studs com `distance = 18` | O cliente aplica `LinearVelocity` de 18 / 0,2 = 90 studs/s e o remove com `Debris` após 0,2 s. Medido por frame: 18,00 studs no fim da força; o embalo freia em 3–4 frames e soma 2,48 (total 20,48). Cada frame a mais de `Debris` soma 1,5 stud, o que explica os 23,5 sob carga. | Só registrado; comportamento e balanceamento intactos. |
| HP não é restaurado ao entrar na arena nem ao voltar ao HUB | Decisão de design pendente (o dono discute à parte). | Sem mudança. |

## 3. Particularidades do MCP

1. `require` no contexto **Server** devolve **cópias separadas** dos módulos: o `ArenaService` aparecia `IDLE` com um encontro `ACTIVE` no log. Funções puras (fórmulas) e efeitos em instâncias (Humanoid) são confiáveis; o estado vivo dos serviços se lê por atributos, pelo Workspace e pelo `LogService`. No Client, um módulo exigido também não é o do jogo (o `Cooldowns` lido marcava 0 durante o cooldown).
2. `user_mouse_input` usa coordenadas no espaço da GUI (`AbsolutePosition`, sem o inset de 58 px). Clicar logo após o `moveTo` perde o clique: esperar ~300 ms (a GUI precisa de um frame de hover).
3. Latência de 5 a 18 s entre chamadas: em combate, usar uma sequência longa de teclas numa só chamada; a mira (câmera) foi acompanhada por um laço Luau em segundo plano.
4. `screen_capture` mostra só a GUI até o 3D carregar; `character_navigation` às vezes não acha rota.
5. Cliques do MCP chegam como `MouseButton1` normal (`gameProcessed=false`); campos de texto do Owner Panel não se limpam ao focar (apagar com Backspace).

## 4. Ainda exige pessoa ou outro ambiente
Aparência dos VFX e animações; sensação do Dash e da mira com mouse real; equipar durante a luta pela janela (validado pelo remote que ela usa); subir de nível por XP de boss; botões de toque; persistência real e multiplayer (sessão do CLI, `docs/PERSISTENCE.md` seção 6).
