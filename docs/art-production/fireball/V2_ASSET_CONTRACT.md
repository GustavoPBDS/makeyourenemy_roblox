# Fireball V2 (experimental, iteração C2) — contrato técnico dos assets

Para a sessão de integração (CLI): o que publicar, as chaves esperadas e como cada arquivo deve ser tocado. A direção artística e a produção dos assets ficam na branch `gameplay`. A integração fica com a sessão CLI, na worktree dela:
- versionamento de looks;
- VFX Lab;
- A/B;
- runtime do impostor.

Este documento **não implementa nada** e não cria sistema paralelo. A V2 entra como `Looks/Fireball/v2` na arquitetura de `docs/VFX_LAB_INTEGRATION.md` §10 (branch `content`). A V1 continua ativa e intacta.

Fonte de verdade, legível por máquina: `assets/Fireball/v2/publish/manifest.json`. Os arquivos estão em `assets/Fireball/v2/publish/`. Gerador: `assets/VfxLibrary/prototypes/fire/make_fire_c2.py`.

**Estado**: 0 de 18 publicados. Nada foi visto no Roblox Studio. Tempos e escalas vêm de `Config/Abilities.Fireball`, sem alteração:
- `castTime` 0,45;
- `speed` 70;
- `spawnOffset` 2;
- `range` 70;
- `blastRadius` 6;
- queimadura de 3 s.

## 1. Lista exata para publicar (18 imagens)

Publicar pelo mesmo criador do jogo (`docs/ART_PIPELINE.md` §12, passo 3). O nome do arquivo é a chave esperada em `Config/VfxAssets.Textures`.

| # | Arquivo / chave | Pixels | Grade (célula) | Conteúdo |
|---|---|---|---|---|
| 1 | `FireballV2FlightA0` | 1024² | 4×4 (256) | voo visto de 0° (de trás, câmera de quem lança) |
| 2 | `FireballV2FlightA15` | 1024² | 4×4 (256) | 15° (só no conjunto de 7) |
| 3 | `FireballV2FlightA32` | 1024² | 4×4 (256) | 32° (só no de 7) |
| 4 | `FireballV2FlightA45` | 1024² | 4×4 (256) | 45° (só no de 5) |
| 5 | `FireballV2FlightA55` | 1024² | 4×4 (256) | 55° (só no de 7) |
| 6 | `FireballV2FlightA90` | 1024² | 4×4 (256) | 90° (de lado) |
| 7 | `FireballV2FlightA135` | 1024² | 4×4 (256) | 135° |
| 8 | `FireballV2FlightA165` | 1024² | 4×4 (256) | 165° (só no de 7) |
| 9 | `FireballV2FlightA180` | 1024² | 4×4 (256) | 180° (de frente; só no de 5) |
| 10 | `FireballV2FlightAtlas5` | 1024² | 8×8 (128) | impostor compacto de 5 linhas (qualidade baixa) |
| 11 | `FireballV2Hand` | 1024² | 4×4 (256) | carga (0–7) e resíduo na mão (8–13) |
| 12 | `FireballV2ImpactA0` | 1024² | 4×4 (256) | impacto visto de frente da superfície |
| 13 | `FireballV2ImpactA45` | 1024² | 4×4 (256) | impacto a 45° |
| 14 | `FireballV2ImpactA90` | 1024² | 4×4 (256) | impacto de lado |
| 15 | `FireballV2BurnLoop` | 1024² | 4×4 (256) | fogo preso ao alvo: laço (0–11) e fim (12–15) |
| 16 | `FireballV2BurnLick` | 1024² | 4×4 (256) | língua solta perto do fogo preso (partícula OneShot) |
| 17 | `FireballV2Trail` | 512×128 | — | textura das duas `Trail`s (modo Stretch) |
| 18 | `FireballV2Fragment` | 256² | 2×2 (128) | fragmento rasgado (partícula) |

**Conjuntos do impostor**:
- 5 ângulos = 1, 4, 6, 7, 9;
- 7 ângulos = 1, 2, 3, 5, 6, 7, 8.

Para comparar só o de 5, os itens 2, 3, 5 e 8 podem esperar.

**Fora da lista**:
- `publish/reference/FireballV2TrailReversed.png`: só se o Lab mostrar a cabeça da fita na ponta velha.
- Todos os experimentos (geração 1, iterações A, B e C, `fire2_*` a `fire5_*`).

**Chaves**: hoje não existem em `Config/VfxAssets.Textures`. A sessão de integração as acrescenta, todas `""` até a publicação, com um comentário de uma linha cada, seguindo o padrão do arquivo. Depois, quem publica roda:

```
python -I -X utf8 tools/vfx/check_assets.py --set FireballV2FlightA0=<id> FireballV2FlightA15=<id> ...
```

`Config.spec` já exige `""` ou `rbxassetid://<n>`.

## 2. Convenções comuns
- **Tempo**: quadros de 24 por segundo. "No 2" = cada desenho dura 2 quadros (12 desenhos por segundo).
- **Célula** `c` numa grade N×N de lado `L` pixels: `ImageRectOffset = ((c % N)·L, floor(c / N)·L)`, `ImageRectSize = (L, L)`.
- **Billboard**: `BillboardGui.Size = UDim2.new(S, 0, S, 0)`, com S em studs (coluna `sizeStuds` do manifesto). Dentro, um `ImageLabel` com `Size = (1, 0, 1, 0)`, `Position = (0.5, 0, 0.5, 0)` e `AnchorPoint` = o `anchor` do manifesto. Assim o pixel-âncora cai no `Adornee`/posição.
- **Pivô**:
  - só o voo gira, e a âncora dele é o **centro** da célula: o `Rotation` do `ImageLabel` já gira em torno dela;
  - os demais não giram: o "para cima" é o do mundo.
- **Cor**: as cores estão no arquivo (não tingir; `ImageColor3` branco). Sugestão a testar: `LightInfluence = 0`. **Não** somar glow ou bloom para "consertar" a leitura.

## 3. Voo: impostor multidirecional (itens 1–10)

**Células de cada folha por ângulo**:
- 0, 1, 2: lançamento (comprimir, liberar, assentar), um quadro cada;
- 3 a 14: o laço de 12 desenhos;
- 15: vazia.

**Reprodução**:
1. No `SkillProjectile`, tocar 0, 1, 2 (3 quadros).
2. Em seguida, o laço a partir da célula 7 (o desenho 4, onde o lançamento termina): célula `3 + ((4 + k) mod 12)`, `k` = desenho desde o fim do lançamento, cada um por 2 quadros.

O ciclo de papéis (comprimir → esticar → romper → recuperar, 3 vezes) e o giro de 30° por desenho estão desenhados nas células; o jogo não gira a bola em volta do próprio eixo.

**Tamanho**: 8,8 studs; a bola tem ~3 studs. **Âncora**: (0,5; 0,5) = a cabeça, na posição do projétil.

**Escolha da linha**:
- `ângulo = deg(acos(unit(câmera − bola) · unit(−direção)))`: 0 = de trás, 180 = de frente.
- Linha mais próxima do conjunto (5: 0, 45, 90, 135, 180; 7: 0, 15, 32, 55, 90, 135, 165).
- **Trocar só quando o desenho muda** (a cada 2 quadros).
- **Histerese**: manter a linha atual até o ângulo passar do meio do caminho até a vizinha por **8°** (conjunto de 5) ou **6°** (conjunto de 7).
- **Nunca cross-fade.**

Números e vídeo: `docs/art-production/methods/IMPOSTOR.md`, `fire5_turntable.mp4`, `fire5_impostor_error.json`.

**Rotação**:
- `Rotation` = ângulo do rastro (`−direção`) projetado na tela, para que o "para cima" da célula aponte para ele.
- Quando o rastro projetado for menor que ¼ do sprite (olhando ao longo do voo), manter o último `Rotation`.

**Atlas5** (item 10, queda para qualidade baixa):
- 8×8 de 128 px;
- célula = `linha × 12 + desenho`, linhas 0–4 = 0, 45, 90, 135, 180;
- 60–63 vazias;
- sem células de lançamento: começar no desenho 0.

## 4. Carga e resíduo na mão (item 11)

Preso à mão do personagem (o mesmo `RightHand` da V1). Tamanho 6,6 studs, âncora (0,5; 0,667) = a palma. Sem rotação.

**Carga** (células 0–7), no `SkillCast`:
- pausas 2, 2, 2, 1, 1, 1, 1, 1 quadros = 11 quadros (0,46 s), igual a `castTime`;
- a cadência acelera de propósito: a instabilidade cresce;
- no `SkillCancel`, parar.

**Resíduo** (células 8–13), na liberação, enquanto a bola voa:
- pausas 2, 2, 2, 3, 3, 3 = 15 quadros (0,63 s);
- depois, nada.

## 5. Rastro: duas `Trail`s (item 17)

Duas `Trail`s presas ao projétil. Cada uma usa **dois anexos**: a largura da fita é a distância entre eles.

Os anexos giram em volta do eixo de voo a **2,5 voltas por segundo**, e o raio da órbita "respira" ±25% a 1,7 Hz. Com isso, cabe meia volta numa fita de 0,22 s: a fita faz um S de verdade e o S não é regular.
- A 1 volta/s (o giro da bola), as fitas saíam quase retas, com cara de laser.

| | Principal | Secundária |
|---|---|---|
| `Lifetime` | 0,22 s (~15 studs a 70 studs/s) | 0,16 s |
| Largura (distância entre os anexos) | 1,25 studs | 0,85 studs |
| Raio da órbita | 0,9 studs (±25%) | 0,65 studs (±25%) |
| Voltas por segundo | 2,5 | 2,5 |
| Atrás da cabeça | 0,8 studs | 0,7 studs |
| Fase | 0° | 160° |

Comum às duas:
- `TextureMode = Stretch` (U = 0 na ponta nova);
- `FaceCamera = true`;
- `WidthScale` (0: 0,8; 0,15: 1,0; 1: 0,3);
- `Color` (0: branco; 0,6: (1; 0,8; 0,68); 1: (0,62; 0,34; 0,3));
- `Transparency` (0: 0; 0,55: 0,12; 1: 1);
- `LightEmission = 0`, `LightInfluence = 0`.

A textura é uma fita contínua: raiz arredondada, núcleo amarelo que termina em ponta na metade, afinamento longo e uma única quebra perto da ponta velha. Ela se dissipa; não vira tracejado.

No impacto: `Enabled = false` e deixar a fita apagar no próprio `Lifetime`, em vez de destruir na hora.

## 6. Fragmentos (item 18)

`ParticleEmitter` 1,3 studs atrás da cabeça (as pontas que se rasgam):
- `FlipbookLayout = Grid2x2`, `FlipbookMode = Loop`, `FlipbookFramerate = 12`;
- `Rate = 18`;
- `Lifetime = 0,25–0,45`;
- `Size` 0,55 → 0,15;
- `Speed = 1,5–4`, `Drag = 3`, `Acceleration = (0, 0, 1)` em studs (sobe de leve);
- **`VelocityInheritance = 0`**: os pedaços ficam onde se soltaram (o rastro deixado para trás);
- `Color` branco → (1; 0,35; 0,2);
- `LightInfluence = 0`.

## 7. Impacto (itens 12–14)

No `SkillImpact` com `outcome` `Hit` ou `Surface`; nada em `Expired`.

**Posição**: ponto de contato + normal × **2,13 studs**. A âncora (0,5; 0,6875) é o **centro** da explosão, que fica de verdade na frente da superfície.
- Não é um efeito visto através da parede: o sprite está onde o fogo está.
- De lado, o que o alvo esconde é o que está atrás dele.

**Tamanho**: 21,33 studs. O fogo no seu maior desenho tem o raio do golpe (6 studs).

**Linha**:
- ângulo **horizontal** entre `(câmera − impacto)` e a normal: 0, 45 ou 90 (acima de 90, usar 90);
- do outro lado da normal, espelhar a imagem: `ImageRectSize` negativo em X, **a confirmar no Lab**.
- "Para cima" = mundo; sem rotação.

**Células**: 0–11. Pausas 2, 2, 2, 2, 2, 2, 3, 3, 3, 3, 3, 3 = 30 quadros (1,25 s), "no 2" e depois "no 3". O fogo e a fumaça estão nas mesmas células (a fumaça passa por cima a partir da 3). OneShot; células 12–15 vazias.

**Limitação**: o conjunto supõe uma superfície mais ou menos vertical, como a face do boss. Um impacto no chão (normal para cima) precisa de outro jogo de vistas.

## 8. Queimadura (itens 15 e 16)

No `BossStatus("Burn", 3)`. É **um** fogo preso ao alvo, mais poucas línguas soltas; não uma nuvem de partículas.

**Fogo preso** (`BurnLoop`):
- um billboard no ponto do impacto sobre o alvo, 0,6 stud abaixo, preso ao modelo;
- tamanho 6,6 studs × (1,0 → 0,6 ao longo dos 3 s); âncora (0,5; 0,8) = a base;
- laço nas células 0–11, cada uma por 2 quadros, durante o status;
- no fim, as células 12–15 (pausas 2, 2, 3, 3 = 0,42 s).

**Línguas** (`BurnLick`), `ParticleEmitter` a até ~2 studs do fogo preso:
- `FlipbookLayout = Grid4x4`, `FlipbookMode = OneShot` (as pausas já estão nas 16 células: crescer em 3, morrer em 13);
- `Lifetime = 0,7–1,0`;
- `Size = 2,4–3,6`;
- `Rotation = −12..12`;
- `Speed = 0,8–1,6` para cima;
- `Rate` ~6/s no começo, caindo para 1/s no fim;
- `LightInfluence = 0`.

## 9. Luzes (`PointLight`)

| Luz | Cor | `Range` | `Brightness` |
|---|---|---|---|
| Bola | (1; 0,5; 0,15) | 12 | 0,55 × (1 + 0,15 sen(2π·7,3t) + 0,08 sen(2π·13,1t)): uma cadência própria, não a do desenho |
| Carga | (1; 0,6; 0,2) | 8 | 0,12 → 0,52 ao longo do `castTime` |
| Impacto | (1; 0,9; 0,6) nos 3 primeiros quadros, depois (1; 0,55; 0,2) | 16 | 1,5 → 1,15 → 0,9, depois 0,8·e^(−(q−3)/6) até o quadro 26 |
| Queima | (1; 0,5; 0,15) | 9 | 0,25 com tremor lento, caindo a 0 ao longo do status |

A luz do impacto fica no contato + normal × 1,5 studs. O clarão é curto de propósito: um contraste, não um ofuscamento.

## 10. Linha do tempo da habilidade (24 quadros/s)

| Quadro | Evento do servidor | O que toca |
|---|---|---|
| 0 | `SkillCast` | carga na mão (11 quadros) + luz da carga |
| 11 (0,45 s) | `SkillProjectile` | lançamento (3) → laço; `Trail`s a partir do quadro 2 do voo; fragmentos; luz da bola; resíduo na mão (15) |
| contato | `SkillImpact` | `Trail`s desligadas (apagam sozinhas); impacto (30 quadros); luz do impacto |
| contato + 3 | `BossStatus` | fogo preso (laço por 3 s, depois o fim) + línguas + luz da queima |

## 11. Para validar no VFX Lab (só o Roblox responde)

Riscos completos em `ITERATION_C2.md` §6. Em resumo:
1. Troca de célula do impostor sem quadro em branco.
2. `Rotation` nítida; histerese de 5 contra 7 linhas.
3. Ordem de desenho entre o billboard, as `Trail`s e as partículas.
4. Orientação da textura do `Trail` (U = 0 na ponta nova?) e a hélice dos anexos.
5. Brilho e contraste das cores chapadas sob o `Lighting` de dia e de noite (com e sem `LightInfluence`).
6. O impacto ancorado à frente do boss: legível de lado, sem atravessar paredes.
7. Espelhamento do impacto com `ImageRectSize` negativo.
8. Fogo preso e línguas acompanhando o boss em movimento.
9. Desempenho com vários lançadores; memória de 5 ou 7 folhas contra o Atlas5.
10. Nenhuma textura com id vazio durante a avaliação (`VFX_TEXTURE_FALLBACK`).
