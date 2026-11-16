# Fireball V2 (C2): registro de validação no Studio

| Campo | Valor |
|---|---|
| Skill / versão | Fireball: `src/client/Vfx/Looks/Fireball/v2.luau` + `src/client/Vfx/Looks/Burn/v2.luau` |
| Data | 2026-11-16 |
| Branch / worktree | `integration`, `C:\Users\ovats\Desktop\MakeYourEnemy-Integration` (código em `6aa9ad4`) |
| Fonte artística | `V2_ASSET_CONTRACT.md`, `ITERATION_C2.md`, `assets/Fireball/v2/publish/manifest.json` |
| **Estado** | **Direção artística aprovada pelo dono** (Studio, 2026-11-16). **Ainda não ativa**: `Config/VfxLooks` mantém a V1 ativa até a autorização. Validações técnicas no Studio: **pendentes** (seção 4) |

## 1. Aprovação artística

Palavras do dono: "Testei a Fireball V2 no Roblox Studio e gostei do resultado. A direção artística está aprovada."

- Vale para o efeito inteiro, como o lab e o jogo o desenham, com as configurações padrão (5 linhas, folhas de 256 px,
  histerese do contrato, todas as camadas). O dono não citou outras configurações. `[RBX]`
- Os itens W3–W9 do handoff não foram confirmados um a um. 7 linhas, atlas compacto, qualidade Low, impacto no chão
  e oclusão continuam **não vistos**.
- Capturas: nenhuma veio para o repositório (mídia não entra no Git). Caminho privado: a informar pelo dono.
- Ver o efeito rodando indica que as texturas obrigatórias carregaram. Isso é inferência, não conferência: o
  carregamento é confirmado pelo `tools/vfx/ReportVfxAssets.lua` (seção 4, R0).

## 2. Assets publicados (ids reais, publicados pelo dono)

Arquivo: `assets/Fireball/v2/publish/<Chave>.png`. Gravados em `Config/VfxAssets.Textures` a partir de
`tools/vfx/ids/FireballV2.txt` (`check_assets.py --set-file`; `--look Fireball/v2 Burn/v2` = ready).

| Chave | Id | Uso |
|---|---|---|
| `FireballV2FlightA0` | 91932482599995 | obrigatória: voo, 0° (de trás) |
| `FireballV2FlightA45` | 114772693704776 | obrigatória: voo, 45° |
| `FireballV2FlightA90` | 133733449198283 | obrigatória: voo, 90° (de lado) |
| `FireballV2FlightA135` | 81608160982740 | obrigatória: voo, 135° |
| `FireballV2FlightA180` | 131877790728027 | obrigatória: voo, 180° (de frente) |
| `FireballV2Hand` | 99163936328357 | obrigatória: carga (0–7) e resíduo (8–13) |
| `FireballV2ImpactA0` | 130316153220142 | obrigatória: impacto de frente para a superfície |
| `FireballV2ImpactA45` | 112593607532766 | obrigatória: impacto a 45° |
| `FireballV2ImpactA90` | 137854804678599 | obrigatória: impacto de lado |
| `FireballV2Trail` | 78042040786192 | obrigatória: fita das duas `Trail`s |
| `FireballV2Fragment` | 129423824376446 | obrigatória: fragmento (partícula) |
| `FireballV2BurnLoop` | 78055451696214 | obrigatória: fogo preso (laço 0–11, fim 12–15) |
| `FireballV2BurnLick` | 119406175081952 | obrigatória: língua solta (partícula) |
| `FireballV2FlightA15` | 87917588732851 | opcional: 7 linhas |
| `FireballV2FlightA32` | 128856967488064 | opcional: 7 linhas |
| `FireballV2FlightA55` | 114649376440990 | opcional: 7 linhas |
| `FireballV2FlightA165` | 99555382867859 | opcional: 7 linhas |
| `FireballV2FlightAtlas5` | 79812708457777 | opcional no lab; **usada sempre na qualidade Low** |

`publish/reference/FireballV2TrailReversed.png` não foi publicada. Só é necessária se a fita aparecer invertida.

## 3. Parâmetros definitivos (congelados)

A fonte da verdade é o código (`Looks/Fireball/v2.luau`, `Looks/Burn/v2.luau`), que transcreve o contrato. A
tabela resume os números aprovados. **Mudança visual daqui em diante = `v3`**, nunca edição da v2 aprovada.
Tempo: 24 quadros por segundo.

| Etapa | Parâmetros |
|---|---|
| Carga (`SkillCast`) | `Hand` células 0–7, holds 2,2,2,1,1,1,1,1 (11 quadros = `castTime`), uma vez; 6,6 studs, âncora (0,5; 2/3) na palma, sem giro. Luz (1; 0,6; 0,2), range 8, 0,12 → 0,52 |
| Resíduo (só na saída do projétil) | `Hand` células 8–13, holds 2,2,2,3,3,3 (15 quadros); nunca no cancelamento |
| Voo | impostor por ângulo, 5 linhas (0/45/90/135/180), folhas 4×4 de 256, 8,8 studs, âncora central; lançamento 0–2 (1 quadro cada), laço 3–14 em 2s com entrada no desenho 4; histerese 8° (6° com 7 linhas); giro só com rastro ≥ 0,25 do sprite. Low: `Atlas5` 8×8 de 128, sem lançamento, histerese 8° |
| Fitas | 2 `Trail`s `Stretch` + `FaceCamera`, a partir do quadro 2: vida 0,22 / 0,16 s, largura 1,25 / 0,85, raio 0,9 / 0,65, 2,5 voltas/s, atrás 0,8 / 0,7 stud, fase 0° / 160°, raio respirando ±25 % a 1,7 Hz |
| Fragmentos | Medium ou acima, a partir do quadro 2: Rate 18, `Grid2x2` em laço a 12 fps, `SpreadAngle` 180, Drag 3, `Acceleration` (0, 1, 0), `VelocityInheritance` 0, 1,3 stud atrás da bola |
| Luz da bola | (1; 0,5; 0,15), range 12, brilho 0,55, tremor 7,3 / 13,1 Hz |
| Impacto (`Hit` / `Surface`) | 3 vistas (A0/A45/A90) pelo ângulo horizontal com a superfície, espelhadas do outro lado; 21,33 studs, âncora (0,5; 0,6875), contato + normal × 2,13; 12 células, holds 2×6 e 3×6, uma vez (30 quadros). `Expired`: nada |
| Luz do impacto | clarão (1; 0,9; 0,6) 1,5 / 1,15 / 0,9 nos quadros 0–2, depois (1; 0,55; 0,2) 0,8·e^(−(q−3)/6) até o quadro 26; range 16, 1,5 stud pela normal |
| Queima (`BossStatus`) | começa 3 quadros depois do impacto, 0,6 stud abaixo do ponto atingido. Fogo preso: impostor de 6,6 studs, âncora (0,5; 0,8), laço 0–11 em 2s, tamanho 1,0 → 0,6; no fim, clipe 12–15 (holds 2,2,3,3) |
| Línguas | `BurnLick` `Grid4x4` OneShot (sempre da 1ª célula): vida 0,7–1,0 s, tamanho 3 ± 0,6, rotação −12..12, velocidade 0,8–1,6, spread 10, Rate 6 → 1/s, esfera de raio 2 |
| Luz da queima | (1; 0,5; 0,15), range 9, 0,25 × (1 + 0,2 sen(1,7 rad/quadro)) × fade |
| Fim | `settle`: Fireball 1,4 s depois do impacto, Burn 1,3 s depois do status |
| Qualidade | luzes só a partir de Medium; Low = `Atlas5` e sem fragmentos |
| Sem substitutos | `strictTextures`: textura obrigatória vazia = etapa não desenhada + `VFX_LOOK_NOT_READY` |

Limitação conhecida: no chão (normal para cima) o impacto mostra a vista frontal em pé (`docs/VFX_LAB.md` seção 11).

## 4. Validação técnica antes da ativação (preencher com o que o dono medir)

Tudo no Studio, worktree `MakeYourEnemy-Integration` servida pelo `rojo serve`, Play, visão **Client**. Os números
vêm do relatório do lab (`report()`, linhas `[VFXLAB-REPORT]`); nada aqui é estimado.

Preparação no lab: colar `tools/vfxlab/MYEVfxLab.lua` e rodar
`set({ distance = 20, camera = "Gameplay", targetMode = "Static", lighting = "Day", interval = 1 })`.

| # | Passo | Colar aqui | Resultado |
|---|---|---|---|
| R0 | Carregamento: colar `tools/vfx/ReportVfxAssets.lua` | linhas das 18 `FireballV2*` | PENDENTE |
| R1 | V1 ×20: `set({ selected = "Fireball/v1" })`, `preset(20)`, `loop()` por 30 s, `stop()`, esperar 3 s, `report()` | relatório inteiro | PENDENTE |
| R2 | V2 ×20: igual a R1 com `selected = "Fireball/v2"` | relatório inteiro | PENDENTE |
| R3 | V1 ×50: R1 com `preset(50)` | relatório inteiro | PENDENTE |
| R4 | V2 ×50: R2 com `preset(50)` (opcional: View → Stats → Render, anotar draw calls e triângulos no pico) | relatório inteiro | PENDENTE |
| R5 | V2, 7 linhas: `lookOptions("Fireball/v2", { rows = "7" })`, `preset(20)`, como R2 (opcional) | relatório | PENDENTE |
| R6 | V2 compacta (= qualidade Low): `lookOptions("Fireball/v2", { compact = true })`, `preset(20)`, como R2 (opcional); depois `lookOptions("Fireball/v2", nil)` | relatório | PENDENTE |
| R7 | Limpeza: `stop()` (F8) no meio da queimadura; `stopLab()`; no Explorer (Client), nada em `Workspace.Runtime.Effects`, nenhum `FireballV2*` no personagem nem no alvo | sim / não | PENDENTE |
| R8 | Regressão da V1 no jogo (sem lab): F1 e F2 do handoff, Output sem `VFX_LOOK_*` | sim / não | PENDENTE |

**Critérios** (regras que o projeto já usa; nenhum limite novo):
- Limpeza: nenhum `EFFECT_LEFTOVER`, `EFFECT_LEFTOVER_ATTACHED` ou `EFFECT_NOT_FINISHED`; `impostor (measured)` com
  `still active 0`; R7 sem sobras.
- Assets: R0 sem `Failure`; nenhum `ASSET_LOAD_FAILED`, `LOOK_NOT_READY` ou `IMPOSTOR_TEXTURE_MISSING`.
- Desempenho: comparar com o mesmo número de cópias (R2 × R1, R4 × R3). V2 passa se o p95 do frame time não piorar
  mais que o limite do próprio lab (`PERF_DEGRADATION`: +30 % **e** +2 ms). O aviso `PERF_DEGRADATION` só vale entre
  runs do mesmo tamanho (R3 e R4 têm mais cópias que R1, então o aviso nelas não indica vazamento).
- V1: R8 igual ao comportamento de antes.
- Decisão de ativar: do dono, com essas medidas na mão.

**Resultados medidos:** nenhum ainda. Esta seção recebe os números quando o dono colar os relatórios.

## 5. Defeitos restantes e pontos abertos

- Nenhum defeito artístico apontado pelo dono.
- Não vistos: 7 linhas, `Atlas5` / qualidade Low, histerese diferente da padrão, oclusão atrás de paredes, ordem de
  desenho fita × sprite × partícula vista de lado, espelho do impacto na parede, quadro em branco na troca de folha,
  celular.
- Impacto no chão: limitação conhecida, sem vistas próprias (decisão da sessão de arte, se um dia for preciso).

## 6. Técnica reutilizável e quando não usar

Resumida em `docs/art-production/knowledge/Fire.md` ("Fireball V2 no Studio"). Do lado do runtime:
- Impostor por ângulo (`Vfx/Impostor`) para massas desenhadas que voam. **Não usar** em efeito que a câmera vê de cima,
  sem vistas próprias para isso (é a limitação do chão).
- Carga e resíduo numa só folha presa à palma, com o resíduo só no `release`.
- Fitas em hélice: textura contínua em `Stretch`. **Não usar** `Wrap` (vira pontilhado) nem hélice lenta (vira laser).
- Versão de look sem substitutos (`strictTextures`) + lista literal de texturas + `tools/vfx/ids/<Look>.txt`: a
  avaliação só começa com tudo publicado.
