# Lightning — estudo artístico e técnico (primeiro demonstrador)

> **Iteração 1.** O dono não aprovou a direção: lia como cabo ou mangueira. A iteração atual está em `ITERATION_2.md`. Este documento fica como registro do estudo e da primeira tentativa.

**Status (2026-11-16)**: estudo isolado, **não é uma habilidade**. A skill Fire de Lightning ainda não foi definida pelo dono: nada foi tocado em `Config/Abilities`, `Config/VfxAssets`, `Config/VfxLooks`, no kit `src/client/Vfx`, nas Fireball V1/V2 nem na Burn V1/V2.
- **Nada foi visto no Roblox.** Base de trabalho: `main@5e9d584`.
- Marcas de evidência como em `knowledge/README.md`:
  - `[LIVRO]`, `[CLIPE]`, `[FOLHA]` = observado;
  - `[NOTA]` = pista de texto;
  - `[INF]` = inferência;
  - `[RENDER]` = conferido em render;
  - `[RBX]` = validado no Roblox (nenhum ainda).

Arquivos:
- gerador: `assets/Lightning/prototype/lightning.py`;
- demonstrador: `assets/Lightning/prototype/demo.py`;
- prévias: `assets/Lightning/prototype/out/`;
- texturas do estudo: `assets/Lightning/study/`.

## 1. O que foi estudado

| Fonte | O quê | Como |
|---|---|---|
| Yoshida, Parte 4 (Luz) | p. 186 (fundamentos da luz), p. 187–193 (relâmpago: texto, quatro folhas de timing, desenhos B, C-1..C-3, D-1..D-3, E-1..E-3) | páginas abertas |
| Yoshida, Parte 5 | já estudada para a Fireball | via `methods/IMPACTS_AND_EXPLOSIONS.md` |
| ArtLibrary V7, guia Lightning | `elements/lightning/GUIDE.md`; `lightning_collection/REVIEW.md` | texto |
| LT-06 (clip_03) | @0,9 s e @4,4 s, 24 quadros consecutivos cada | quadros |
| LT-03 (clip_01) | @23,4 s: arcos sobre o corpo | quadros |
| LT-02 (clip_01) | @19,4 s: feixes retos cruzados | quadros |
| LT-07 (clip_04) | @6,4 s: descarga no corredor | quadros |
| LD-13 (light_darkness_mixed, clip_06) | @5,9 s, 24 quadros a cada 2 (≈ todos os desenhos a 24/s): raio que cai e arcos no chão | quadros |
| Folhas | LT-02, LT-03, LT-06, LT-07, LD-13 | folhas de contato, para escolher os trechos |

Os clipes estão gravados a 60 quadros/s; as marcas de mudança de `clip_frames.py` mostram os desenhos reais. Os quadros e páginas ficaram fora do Git. A prancha "referência × estudo" está em `C:\Users\ovats\Desktop\MakeYourEnemy-ArtReview\lightning-study\reference_vs_study.png`.

**Não aberto**:
- LT-01, LT-04, LT-05, LT-08, LD-07 e LD-09 em quadros: só as notas, e LT-04 em folha (estudo anterior);
- as referências externas do guia (E01–E05).

## 2. Observações

**Forma**
- A luz anda em linha reta e rápido. **Partes finas não podem se cruzar**: no cruzamento a cor some, a luz parece interrompida e o movimento enfraquece. `[LIVRO p.186]`
- O raio é linear e serrilhado. Nunca desce reto: muda de direção. Alguns se ramificam como raízes e outros não, e a espessura muda no caminho. `[LIVRO p.187]`
- Uma curva leve é aceitável; curva demais estranha. `[LIVRO p.188, B-1]`
- Duas escalas: **trechos longos e retos** com poucas quebras grandes e, ao longo deles, **dentes pequenos e irregulares**. `[LIVRO p.188–192]`, `[CLIPE LD-13 @5.9]`
- O estilo mangá é **uma faixa** (contorno duplo), não uma linha: incha e afina, e perto do alvo se divide em "pernas". `[LIVRO p.191–192, E-1..E-3]`
- **Hierarquia**: canal principal e poucos ramos. O estilo antigo tem mais ramos (D-3). `[LIVRO p.190–191]`
- **Elétrico sobre superfície ou corpo**: no chão, faixas **grossas, onduladas e arredondadas** (não angulosas) que correm rente à superfície e mudam a cada quadro. No corpo, linhas serrilhadas que seguem o contorno, com **contas brilhantes** ao longo. `[CLIPE LD-13 @5.9]`, `[CLIPE LT-03 @23.4]`
- O raio que cai é **fino**; o que espalha no chão é **grosso**. `[CLIPE LD-13 @5.9]`
- O núcleo é branco e a borda colorida; o raio sobre fundo claro precisa de contorno. `[FOLHA LT-04]`, `[CLIPE LT-06]`

**Tempo e comportamento**
- **Formação**: nada por 6 quadros, depois o raio **inteiro** de uma vez (não cresce). As quatro folhas de timing: `[LIVRO p.187–188]`

  | Estilo | Desenhos | Depois |
  |---|---|---|
  | Realista | 1 desenho | segurado, com fade-out |
  | Realista com movimento | 1, 2, 3, um quadro cada | o 1 de novo, segurado, com fade |
  | Antigo | 1, 2 em 2s, um ● | o 3 segurado, com fade |
  | Mangá | 1, 2, 3 em 2s | o 3 segurado, com fade de 6 quadros (0,5 s no total) |
- **Cada desenho tem outro percurso**, com a mesma origem; o fim e os detalhes mudam. Um desenho seguinte pode ganhar ramos (D-1 → D-2). `[LIVRO p.188–191]`
- **Intermitência**: o cenário alterna entre "aceso pelo raio" (ciano) e a luz normal mais ou menos a cada 2 quadros. É o pulso que se lê, e ele é local, não um flash de tela inteira. `[CLIPE LT-06 @0.9, @4.4]`
- **Arcos sobre o corpo** redesenhados a cada 1 ou 2 quadros. `[CLIPE LT-03 @23.4]`
- **Arcos no chão e o raio que cai** mudam a cada desenho (no 1). `[CLIPE LD-13 @5.9]`
- **Preparação**: arcos curtos alternando em volta do emissor; pontos de carga. `[NOTA LT-01, LT-07]`
- **Evolução**: cargas locais → ramos preliminares → descarga curta → arcos residuais. `[NOTA guia]`
- **Feixes de energia retos**, longos e cruzados (LT-02 @19,4) são outra linguagem, de feixe, não de raio. `[CLIPE LT-02 @19.4]`

## 3. Linguagem visual do raio (decisões; `[INF]` + `[RENDER]`)
1. **Canal**:
   - 5 a 7 trechos retos de comprimentos desiguais;
   - curvas pequenas na maioria e uma quebra brusca por golpe;
   - deslocamentos correlacionados, nunca vai-e-vem regular;
   - por cima, dentes pequenos (`jag`, ~2% do comprimento).
2. **Família de desenhos**: o golpe fixa o percurso grande e a quebra brusca; cada desenho muda os detalhes.
   - Desenho 1: só o canal, mais fino.
   - Desenho 2: o canal com ramos.
   - Desenho 3: o mais grosso, com mais ramos.
   - Re-golpe: mais fino, no mesmo percurso.
3. **Espessura**:
   - faixa que incha e afina;
   - grossa onde chega, **fina onde sai do emissor** (`start_scale` 0,55): atrás de quem lança, um começo grosso vira um tubo branco na cara da câmera `[RENDER]`;
   - desvio lateral limitado a 1,3 stud (`max_offset`): visto de trás, o desvio não encurta e virava um gancho `[RENDER]`.
4. **Ramos**:
   - de 1 a 3, só nas quebras, do lado de fora, apontando para a frente (28–50°);
   - 70% da espessura no ponto de saída, afinando até a ponta;
   - um galho raro;
   - **nunca cruzam** (testado na geração).
5. **Três tons**:
   - núcleo branco (48% da largura), borda colorida (82%), contorno escuro (100%);
   - o contorno segura o raio no piso claro;
   - **a cor é parâmetro**: o mesmo golpe em ciano e em âmbar está nas prévias.
6. **Tempo**:
   - preparação de 9 quadros (arcos redesenhados a cada 2, e mais arcos à medida que carrega; dois "ramos preliminares" nos 3 últimos);
   - o raio inteiro no quadro 9;
   - 3 desenhos em 2s, o último segurado e afinando por 6 quadros;
   - re-golpe nos quadros 22–23;
   - arcos residuais piscando até o 36.
7. **Impacto**:
   - explosão elétrica angulosa: núcleo de contato + arcos de comprimentos desiguais, mais ao longo da superfície do que para fora dela; não uma estrela regular;
   - 6 desenhos em 2s;
   - **arcos correndo pela face do alvo** (redesenhados a cada quadro, depois a cada 2), diminuindo;
   - faíscas retas e rápidas;
   - luz em pulsos no alvo e na mão.

   Princípios da Parte 5 (`methods/IMPACTS_AND_EXPLOSIONS.md`) que valem aqui: separação no tempo, assimetria, fragmentos direcionais, luz breve.
8. **Dissipação**: o canal afina e some. Ficam 2 ou 3 arcos curtos no alvo e um na mão, piscando, e somem.

## 4. Técnicas experimentadas (`lt_techniques.png`; vista lateral em cima, de quem lança embaixo)

| Técnica | Resultado | Veredito |
|---|---|---|
| **A. `Beam`s encadeadas**: uma por trecho, `Width0`/`Width1` por vértice, `FaceCamera`, textura da faixa em V, vértices sorteados de novo a cada desenho | quebras bruscas, espessura variável e ramos; fica certo de qualquer câmera, sem impostor | **escolhida** `[RENDER]` |
| B. Uma `Beam` reta com textura de zigue-zague | tubo de neon com zigue-zague uniforme dentro; de trás, um bastão | rejeitada `[RENDER]` |
| C. `Trail` puxado da mão ao alvo | o raio **cresce**, e o raio nunca cresce `[LIVRO p.187]` | rejeitada para o canal |
| D. Um sprite/flipbook plano esticado entre os dois pontos | de lado serve; de trás o plano colapsa numa linha | rejeitado para o canal; serve para efeitos locais vistos de frente (explosão do impacto) |
| E. Malha / `Part` Neon | brilho de neon, não fica de frente para a câmera, não afina | não usada (o guia também desaconselha neon) |
| **F. `Beam` curva** (`CurveSize0/1`) para arcos em superfície | as faixas onduladas e redondas das referências | **escolhida** para os arcos que correm pelo alvo `[INF]` (no mock-up, curva amostrada) |
| **G. Flipbook OneShot** num billboard para a explosão elétrica | angulosa, assimétrica, legível de frente e de lado | **escolhida** `[RENDER]` |
| **H. `ParticleEmitter` de faísca reta** (`VelocityParallel`) | traços curtos e rápidos | **escolhida** `[INF]` |
| **I. Pulsos de `PointLight`** | a intermitência, sem flash de tela | **escolhida** `[RENDER]` |

**O impostor da Fireball não é necessário**: o raio é geometria de `Beam`s, e cada `Beam` encara a câmera sozinha.

## 5. O demonstrador (`demo.py`)
- Descarga direcional da mão (1,3; 0,9; 3,3) até a face de um alvo a 26 studs. Escala do jogo: personagem de 5,2 studs, faixa de 0,85 stud onde chega.
- Câmeras: de quem lança (sobre o ombro), lateral, do alvo (ao lado dele, na frente da face) e de quem lança com lente fechada; dia e noite. Mais uma versão âmbar.
- Linha do tempo no cabeçalho do arquivo.

**Prévias** (`assets/Lightning/prototype/out/`):

| Arquivo | Conteúdo |
|---|---|
| `lt_demo_{caster,side,target}_{day,night}.mp4` | o golpe 3 vezes seguidas |
| `lt_demo_caster_zoom_{day,night}.mp4` | de quem lança, com lente fechada |
| `lt_demo_caster_amber_{day,night}.mp4` | o mesmo golpe em âmbar |
| `lt_demo_frames_{caster,side,target}.png` | quadros consecutivos |
| `lt_techniques.png` | as técnicas lado a lado |
| `lt_textures.png` | as texturas nas três paletas, claro e escuro |

**Texturas do estudo** (`assets/Lightning/study/`; não são para publicar, porque não há habilidade):

| Arquivo | Tamanho | Uso |
|---|---|---|
| `LightningBand.png` | 256×64 | faixa do canal e dos ramos; U ao longo do trecho |
| `LightningArc.png` | 256×64 | faixa com contas, para arcos em superfície |
| `LightningBurst.png` | 4×4 de 256 | 6 desenhos × 2 células + 4 vazias: uma partícula toca 16 células por igual, então são 0,67 s "no 2" |
| `LightningSpark.png` | 128² | faísca reta |

## 6. Recomendações para o Roblox (caminho curto para o VFX Lab)

**Canal e ramos**:
- **Um conjunto de `Beam`s reaproveitado**: criar uma vez as `Beam`s e `Attachment`s do golpe (canal ~6 trechos × 2–3 dentes + 2–3 ramos de 3 trechos ≈ 25–30 `Beam`s) e, a cada desenho, só mover os `Attachment`s e trocar `Width0`/`Width1` e `Enabled`.
- `Segments = 1`, `CurveSize = 0`, `FaceCamera = true`.
- `TextureMode = Stretch` com `LightningBand`, `LightEmission = 0`, `LightInfluence = 0`.
- **Juntas**: duas `Beam`s em ângulo deixam uma cunha vazia por fora da quebra. Remédio provável: estender cada trecho meia largura além do vértice, ou uma pinta na junta. A testar.

**Gerador**: portar `lightning.channel/jag/widths_along/bolt` para Luau, com os mesmos parâmetros e semente por golpe. É determinístico, então o lab compara as duas implementações.

**Arcos em superfície**: 2–4 `Beam`s com `CurveSize` e `LightningArc` (`Wrap` com `TextureLength` ~2 studs, para as contas não esticarem). Pontos na superfície atingida: a normal do `Raycast` do servidor, que o efeito recebe. Redesenhar a cada quadro nos primeiros 6, depois a cada 2.

**Explosão**: billboard virado para a câmera com `LightningBurst`, ~6 studs, no contato + normal × 0,3. Ou partícula única OneShot. Sem impostor: a explosão é quase igual de todos os lados.

**Faíscas**: `ParticleEmitter` de 12 faíscas em rajada:
- `Orientation = VelocityParallel`, `Speed` 14–26;
- `Lifetime` 0,12–0,25;
- `LightInfluence = 0`.

**Luz**: `PointLight` na mão e no alvo, com o padrão aceso/aceso/fraco a cada 3 quadros durante o golpe e um pulso no re-golpe. **Nada de flash de tela inteira.** Escurecer o fundo por jogador não é possível sem pós-processamento global.

**Custo a medir no lab**: dezenas de `Beam`s por golpe, redesenhadas a 12–24 Hz; vários lançadores; qualidade Low (menos dentes e ramos, sem faíscas).

**Integração**: quando a skill existir, look `v1` em `Looks/<SkillId>/`, com `strictTextures` e o adaptador do lab (`Effects/<Skill>Skill.luau`), como a Fireball V2. **Nada disso foi feito agora.**

## 7. O que é só do raio e o que serve a outras habilidades

**Só de Lightning**:
- o raio aparece inteiro (não cresce);
- 3 desenhos diferentes e o último segurado com fade;
- duas escalas de serrilhado;
- ramos só nas quebras e sem cruzar;
- canal fino saindo, grosso chegando;
- re-golpe no mesmo percurso;
- intermitência por pulsos de luz.

**Serve a outras habilidades**:
- **Geometria procedural em `Beam`s encadeadas**: correntes, laços de energia, linhas de vento cortante, raízes de terra, fios de escuridão.
- **Família de desenhos** (percurso grande fixo por evento, detalhes por desenho): qualquer efeito redesenhado.
- **Desvio lateral limitado pela câmera dominante** e **ponta fina perto da câmera**: qualquer efeito longo que sai de quem lança.
- **Arcos em superfície com `Beam` curva + textura com contas**: água escorrendo, gelo se espalhando, rachaduras de terra.
- **Faixa de três tons com contorno escuro**: qualquer efeito luminoso no piso claro.
- **Luz em pulsos no lugar do flash de tela**: qualquer impacto.

**Depende do Roblox**:
- juntas das `Beam`s;
- custo de dezenas de `Beam`s redesenhadas;
- ordem de desenho `Beam` × billboard × partícula;
- `LightInfluence` 0 de dia e de noite;
- legibilidade do traço fino a 30+ studs.

## 8. Limitações do estudo
- **Mock-up**: as `Beam`s são simuladas como faixas com juntas arredondadas. O Roblox não arredonda as juntas.
- As contas de `LightningArc` não aparecem nas prévias: a faixa é desenhada em cor sólida.
- Não há bloom. O brilho das referências (glow azul largo) não foi imitado, de propósito.
- No começo do canal, perto da mão, às vezes um dente forma um pequeno laço. É defeito do gerador (`jag` com espessura pequena) e fica para a próxima rodada.
- Um golpe só (semente 7), um alvo (face vertical), uma distância (26 studs).
- A habilidade, a cor e o tempo de jogo dependem do dono.
