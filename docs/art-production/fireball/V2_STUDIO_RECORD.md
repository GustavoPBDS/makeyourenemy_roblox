# Fireball V2 (C2): registro de validação no Studio

| Campo | Valor |
|---|---|
| Skill / versão | Fireball: `src/client/Vfx/Looks/Fireball/v2.luau` + `src/client/Vfx/Looks/Burn/v2.luau` |
| Data | 2026-11-16 |
| Branch / worktree | `integration`, `C:\Users\ovats\Desktop\MakeYourEnemy-Integration` (código em `6aa9ad4`) |
| Fonte artística | `V2_ASSET_CONTRACT.md`, `ITERATION_C2.md`, `assets/Fireball/v2/publish/manifest.json` |
| **Estado** | **Direção artística aprovada pelo dono** (Studio, 2026-11-16). **Validação técnica aprovada** nos tiers High/Medium (seção 4.2) e Low (seção 4.4). **Ativa na `integration`** desde `234af73` (autorização do dono, 2026-11-16): `Config/VfxLooks` com Fireball e Burn em `v2`, `v1` aprovada para comparação e reversão. Confirmada pelo dono no combate normal com `DevMode` desligado (seção 4.5, Z1–Z9). `main` ainda com a V1 até o merge |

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
| R0 | Carregamento: colar `tools/vfx/ReportVfxAssets.lua` | linhas das 18 `FireballV2*` | 18/18 LOADED |
| R1 | V1 ×20: `set({ selected = "Fireball/v1" })`, `preset(20)`, `loop()` por 30 s, `stop()`, esperar 3 s, `report()` | relatório inteiro | run #11: 420 conjurações, ≈ 22 s |
| R2 | V2 ×20: igual a R1 com `selected = "Fireball/v2"` | relatório inteiro | run #7: 600 conjurações, ≈ 31 s |
| R3 | V1 ×50: R1 com `preset(50)` | relatório inteiro | run #12: 1500 conjurações |
| R4 | V2 ×50: R2 com `preset(50)` (opcional: View → Stats → Render, anotar draw calls e triângulos no pico) | relatório inteiro | run #13: 1500 conjurações (sem Stats → Render) |
| R5 | V2, 7 linhas: `lookOptions("Fireball/v2", { rows = "7" })`, `preset(20)`, como R2 (opcional) | relatório | não realizado |
| R6 | V2 compacta (= qualidade Low): `lookOptions("Fireball/v2", { compact = true })`, `preset(20)`, como R2 (opcional); depois `lookOptions("Fireball/v2", nil)` | relatório | Low real, run #6: 400 conjurações, aprovado (4.4) |
| R7 | Limpeza: `stop()` (F8) no meio da queimadura; `stopLab()`; no Explorer (Client), nada em `Workspace.Runtime.Effects`, nenhum `FireballV2*` no personagem nem no alvo | sim / não | limpo (dono) |
| R8 | Regressão da V1 no jogo (sem lab): F1 e F2 do handoff, Output sem `VFX_LOOK_*` | sim / não | ok (dono) |

**Critérios** (regras que o projeto já usa; nenhum limite novo):
- Limpeza: nenhum `EFFECT_LEFTOVER`, `EFFECT_LEFTOVER_ATTACHED` ou `EFFECT_NOT_FINISHED`; `impostor (measured)` com
  `still active 0`; R7 sem sobras.
- Assets: R0 sem `Failure`; nenhum `ASSET_LOAD_FAILED`, `LOOK_NOT_READY` ou `IMPOSTOR_TEXTURE_MISSING`.
- Desempenho: comparar com o mesmo número de cópias (R2 × R1, R4 × R3). V2 passa se o p95 do frame time não piorar
  mais que o limite do próprio lab (`PERF_DEGRADATION`: +30 % **e** +2 ms). O aviso `PERF_DEGRADATION` só vale entre
  runs do mesmo tamanho (R3 e R4 têm mais cópias que R1, então o aviso nelas não indica vazamento).
- V1: R8 igual ao comportamento de antes.
- Decisão de ativar: do dono, com essas medidas na mão.

### 4.1 Resultados medidos (Studio, 2026-11-16, PC do dono, Play na visão Client)

Fonte: relatórios originais enviados pelo dono (`r0.txt` a `r4.txt`, fora do repositório). R1 a R4 saíram de **uma
única sessão do lab com 13 runs**, nesta ordem: #1–#8 V2 (disparos avulsos e loops com 20 e 50 cópias), #9–#12 V1
e #13 V2. Cada arquivo é o relatório acumulado num momento: `r2` depois do run #7 (16:05), `r1` depois do #11
(16:08), `r3` depois do #12 e `r4` depois do #13. Condições iguais em todos: 20 studs, ângulo 0, alvo estático,
cenário aberto, dia, câmera Gameplay, intervalo 1 s, opções padrão da V2 (`rows=5`, sem `compact`).

**R0: carregamento.** As 18 `FireballV2*` com `LOADED` (15:56:40), nenhuma falha.

| Medida | R1 V1 ×20 (run #11) | R2 V2 ×20 (run #7) | R3 V1 ×50 (run #12) | R4 V2 ×50 (run #13) |
|---|---|---|---|---|
| Conjurações | **420** | **600** | 1500 | 1500 |
| Frames medidos (≈ duração) | **1334 (≈ 22 s)** | **1863 (≈ 31 s)** | 1863 (≈ 31 s) | 1862 (≈ 31 s) |
| Frame time médio / p50 | 16,7 / 16,9 ms | 16,7 / 16,9 ms | 16,7 / 16,9 ms | 16,7 / 16,9 ms |
| p95 / p99 / máximo | 18,1 / 19,0 / 38,2 ms | 18,1 / 19,1 / 23,2 ms | 18,8 / 26,1 / 29,2 ms | 18,8 / 24,9 / 30,1 ms |
| FPS mínimo (um frame) | 26 | 43 | 34 | 33 |
| Criação por conjuração | 0,03 ms | 0,03 ms | 0,02 ms | 0,02 ms |
| Limpeza depois do fim declarado | 28 ms | 1 ms | 320 ms | 3 ms |
| Pico de instâncias na pasta de efeitos | 942 | 402 | **2352** | **1002** (−57,4 %) |
| `ParticleEmitter`: instâncias / ativos no pico | 441 / 100 | 21 / 1 | **1101** / 250 | **51** / 1 |
| `Attachment` / `Part` / `PointLight` / `Trail` | 260 / 101 / 100 / 40 | 140 / 61 / 60 / 40 | 650 / 251 / 250 / 100 | 350 / 151 / 150 / 100 |
| `BillboardGui` + `ImageLabel` (impostores) | 0 | 40 + 40 | 0 | 100 + 100 |
| Sobras: pasta / personagem e alvo | 0 / 0 | 0 / 0 | 0 / 0 | 0 / 0 |
| Impostores criados = destruídos / ainda ativos | — | 1241 = 1241 / 0 | — | **3011 = 3011 / 0** |
| Atualização dos impostores (Lua, medida) | — | 0,237 ms/frame | — | 0,530 ms/frame |
| Memória do processo (início → fim) | −10,5 MB | −13,3 MB | +27,5 MB | +2,0 MB |

- **R1 e R2 não têm a mesma duração**: 420 × 600 conjurações, ≈ 22 × 31 s (21 e 30 disparos do loop). Só as medidas
  por frame (p50, p95) e os picos se comparam. Totais e memória, não. A comparação decisiva é R3 × R4: mesmas 1500
  conjurações e a mesma duração.
- Repetição dentro da sessão: o run #5 (V2 ×50, 700 conjurações) deu p95 18,9 ms, pico de 1002 instâncias e
  atualização de 0,523 ms/frame, coerente com o R4.
- Sessão inteira (13 runs): memória 3081 → 3139 MB; instâncias do motor 56966 → 56966; descendentes do Workspace
  1246 → 1246; sobras 0 → 0. Avisos: só os esperados da V1 (`ASSET_KEY_EMPTY` e `DEFAULT_PARTICLE_TEXTURE`, porque os
  ids da V1 estão vazios). Nenhum `EFFECT_*`, `PERF_DEGRADATION`, `LOOK_NOT_READY`, `ASSET_LOAD_FAILED` ou
  `IMPOSTOR_TEXTURE_MISSING`.
- **R7 (dono):** depois de interromper a queimadura e sair do lab, não sobrou nenhum efeito.
- **R8 (dono):** a Fireball V1 continua funcionando normalmente no combate.
- **R5 (7 linhas) e R6 (compacta / Low): não realizados.**

### 4.2 Veredito técnico

**Aprovada para ativação na configuração padrão** (tiers High e Medium: PC e celular com gráficos automáticos).

| Critério (seção 4) | Resultado |
|---|---|
| Assets | 18/18 carregadas; nenhuma falha de carga ou folha ausente |
| Limpeza | 0 sobras em 13 runs; 3011 impostores destruídos no R4, nenhum ativo; R7 limpo |
| Desempenho | R4 × R3: p95 18,8 × 18,8 ms (variação 0, limite +30 % e +2 ms). R2 × R1: 18,1 × 18,1 ms, com a ressalva de duração |
| Regressão da V1 | R8 ok |

Fora do veredito: **qualidade Low** (gráficos manuais de 1 a 3: `Atlas5` de 128 px em layout empacotado, sem
fragmentos e sem luzes). Esse caminho vai para o jogo junto com a ativação e só foi coberto pelo harness. 7 linhas é
opção só do lab e não vai para o jogo.

**Antes da ativação:**
- **Repetir o R1: não é necessário.** O critério usa medidas por frame, que não dependem da duração, e a comparação
  decisiva (R3 × R4) tem a mesma carga e a mesma duração. Repetir só deixaria o registro de 20 cópias mais limpo.
- **Testar o Low (R6): recomendado.** É um caminho que vai para o jogo com a ativação e nunca foi visto. Ele usa outra
  folha (`Atlas5` empacotada, 128 px, sem lançamento) e tira fragmentos e luzes. Gráficos no automático nunca caem
  nele (PC = High, celular = Medium); só quem escolhe gráficos manuais de 1 a 3 (`GameConfig.Vfx.LowUpTo = 3`).
  Procedimento:
  1. Play, depois Esc → Configurações → modo de gráficos manual, nível 1 a 3.
  2. No lab, V2 com `preset(20)`, `loop()` por 30 s, `stop()` e `report()`.
  3. Esperar no relatório: `PointLight 0` (prova que o tier é Low), `ParticleEmitter` só das línguas (sem
     fragmentos), impostores criados = destruídos, 0 sobras e nenhum `IMPOSTOR_TEXTURE_MISSING`.
  4. Olhar o voo: sem célula errada nem quadro em branco.

  `lookOptions("Fireball/v2", { compact = true })` troca só a folha; o tier Low de verdade é o que vale aqui.

### 4.3 Limitações das medições

1. **O frame time está preso no teto de 60 FPS.** Média de 16,7 ms e p50 de 16,9 ms em todos os 13 runs, de 1 a 1500
   conjurações. O lab mede o intervalo entre frames (`Heartbeat`), não o trabalho de CPU e GPU dentro do frame. Com o
   teto, qualquer custo abaixo de ≈ 16,7 ms fica invisível. "p95 igual" quer dizer "as duas cabem no orçamento do frame
   nesta máquina", **não** "custam o mesmo". p99, máximo e FPS mínimo são picos de poucos frames e não se atribuem a um
   efeito.
2. **Menos instâncias não é menos custo.** A queda de 2352 → 1002 instâncias e de 1101 → 51 emissores é uma medida de
   contagem. Ela reduz criação, destruição e simulação de partículas, mas a V2 troca partículas por:
   - `BillboardGui` + `ImageLabel` com folhas de 256 px, trocando de célula a cada desenho (caminho de renderização de
     GUI);
   - impostores grandes e translúcidos (o impacto tem 21,33 studs), cujo custo de GPU depende da área de tela coberta
     (overdraw), não do número de instâncias;
   - **0,53 ms/frame de Lua** para atualizar 100 impostores, um custo de CPU que a V1 não tem. O custo de script
     equivalente da V1 não é medido.

   O efeito líquido em CPU e GPU **não foi medido**: faltam draw calls, triângulos (View → Stats → Render) e
   MicroProfiler, que eram opcionais e não foram usados.
3. **A V1 medida é a V1 sem texturas publicadas.** Os 7 ids da V1 estão vazios: ela desenha a partícula padrão do
   Roblox e pula 3 camadas (`ShockRing`, `FlameTrail`, `FireBurst`). É a V1 que o jogo mostra hoje, mas não a V1 como
   foi desenhada. Uma V1 publicada criaria mais instâncias, então a redução medida é um limite inferior. O custo por
   partícula com textura real também é outro.
4. **Memória** é a do processo do Studio inteiro (≈ 3,1 GB), com variações de ±27 MB nos dois sentidos. A deriva de
   +58 MB na sessão aconteceu com 0 sobras e instâncias estáveis, então não pode ser atribuída aos efeitos e não indica
   vazamento. A memória de textura das 18 folhas não foi medida.
5. **Instâncias do motor** (56966) e descendentes do Workspace são lidos no início e no fim de cada run, já sem efeitos.
   Eles confirmam que a limpeza voltou ao ponto de partida, mas não medem o pico.
6. **Um PC, no Studio, sem rede.** Nada em celular nem em servidor publicado. O nível de gráficos não aparece no
   relatório: pelo comportamento (luzes e fragmentos presentes), o tier era High ou Medium.
7. **Estresse acima do real.** 50 Fireballs simultâneas por segundo excedem uma luta (um lançamento por jogador a cada
   6 s). Serve de teto, não de previsão.
8. Uma única sessão, sem repetir a ordem (V1 rodou depois de 8 runs da V2). R1 e R2 com durações diferentes (acima).

### 4.4 R6: qualidade Low (Studio, 2026-11-16, relatório `r6.txt`)

Sessão nova do lab com 6 runs da V2. Condições do run #6 diferentes das de R1–R4: 40 studs, noite, câmera **Free**
(girando), intervalo 1,5 s, 20 cópias. Não se compara número a número com o R2.

| Medida | R6 (run #6) |
|---|---|
| Conjurações / frames | 400 / 1859 (≈ 31 s) |
| Frame time médio / p50 / p95 / p99 | 16,7 / 16,9 / 18,1 / 19,0 ms |
| Máximo / FPS mínimo | 56,2 ms / 18 (um pico isolado: o p99 é 19,0 ms) |
| Pico de instâncias | 242 (R2, Medium/High e câmera fixa: 402) |
| Pico por classe | `Attachment` 80, `BillboardGui` 40, `ImageLabel` 40, `Part` 41, `ParticleEmitter` 1, `Trail` 40, **nenhum `PointLight`** |
| Impostores | 841 criados = 841 destruídos, 0 ativos, 0 não desenhados; 240 trocas de linha (câmera girando) |
| Atualização dos impostores (Lua) | 0,200 ms/frame (R2: 0,237) |
| Limpeza | 1 ms depois do fim declarado; 0 sobras na pasta, 0 no personagem e no alvo |
| Sessão (6 runs) | instâncias do motor 57600 → 57527, Workspace 1246 → 1246, sobras 0 → 0; avisos: nenhum |

- **O tier era Low de fato**: nenhum `PointLight` (luzes só a partir de Medium) e 1 `ParticleEmitter` (as línguas;
  sem os 20 emissores de fragmentos). O run #1 ainda tinha luzes e 2 emissores: a troca de gráficos aconteceu entre o
  run #1 e o #2.
- O relatório não diz qual folha o voo usou. Com o tier Low, o código escolhe o `Atlas5` (coberto pelo harness), e
  nenhuma folha faltou ("not drawn 0").
- **Veredito: aprovado no Low.** Limpeza perfeita, nenhum aviso, frame dentro do teto, impostores destruídos.
- **Limite da ferramenta, achado aqui:** o "peak" da linha `impostor (measured)` não é por run. Ele guarda o máximo
  desde o início da sessão de Play: o run #1 do R6, com 5 impostores, mostra 102, e os runs ×20 do R2 depois do ×50
  também. Nesses relatórios, o pico de um run se lê em `BillboardGui` ("peak by class"). **Corrigido depois, a pedido
  do dono:** o lab zera o pico no início de cada run (`peak N (this run)`) e passa a imprimir o tier e o nível de
  gráficos usados (`quality (measured)`) e os desenhos por folha com o formato (`impostor sheets drawn`), que diz se
  o voo usou o `Atlas5` ou as folhas de 256 px. Testes: `Impostor.spec` e `VfxLab.spec`.

### 4.5 Validação no combate normal com `DevMode` desligado (dono)

Roteiro em `PROJECT_HANDOFF.md` seção 8. Feito pelo dono no Studio em 2026-11-16, com a V2 ativa na `integration`
(`234af73`/`fa5adf8`), `DevMode = false` só localmente (restaurado para `true` depois; nada commitado).

| Item | Resultado (dono) |
|---|---|
| Z1 Iniciar o jogo | Aprovado |
| Z2 Fireball fora do combate | Aprovado |
| Z3 Luta contra o boss | Aprovado |
| Z4 Girar a câmera durante o voo | Aprovado |
| Z5 Morrer durante a conjuração | Aprovado |
| Z6 Limpeza depois do combate | Aprovado |
| Z7 Gráficos no nível 1 | Aprovado |
| Z8 Dois jogadores (opcional) | Aprovado |
| Z9 VFX Lab (rótulos e `compare` V1 × V2) | Aprovado |

**Fireball V2 concluída na `integration`**: arte, validação técnica e combate normal aprovados. V1 preservada como
aprovada para comparação e reversão. Próximo: merge na `main` (`docs/VFX_LAB_INTEGRATION.md` 11.10, passo B).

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
