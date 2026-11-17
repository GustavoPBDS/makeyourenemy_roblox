# Fogo Azul — kit visual, estudo V1 (VFX Lab)

Branch `gameplay`, base `main@ce2576a`, depois dos commits de Luz (2026-11-17). Kit experimental
`src/client/Vfx/BlueFire/`; demonstrador `BlueFireStudy/A|B|C`. **Variação visual do Fire**: não é elemento novo
nem skill; nenhum dano, queimadura, alcance ou recarga. Uma rodada de estudo e de prévias. É a última produção
da biblioteca elemental V1.

- **A, tiro concentrado**: a massa se comprime na mão, sai pequena e rápida com rastros em hélice, impacto direcional.
- **B, corrente**: massas lançadas sem parar, sobrepostas e crescendo, camada interna quente, combustão na ponta.
- **C, erupção**: concentração acima do chão, três massas que se expandem numa só, línguas subindo, combustão residual.

## 1. O que foi aberto de fato
- `knowledge/Fire.md` e, da Fireball V2, `V2_ASSET_CONTRACT.md` (convenções, rastro, fragmentos) e
  `V2_STUDIO_RECORD.md` (técnica reutilizável).
- Fire Force, folhas abertas:
  - **FS-10**: o azul aparece como lascas finas e angulosas, núcleo branco e borda ciano, em volta de um contato
    claro. Depois vêm massas escuras com contorno luminoso que se quebram em pedaços;
  - **FS-05**: línguas longas, chicoteadas, de borda serrilhada, saindo de um ponto, com fios finos convergindo.
- Yoshida **p.52** (Y-F09, sopro de fogo de perfil): a chama começa como uma língua curta com lascas e vira uma
  corrente fina, estreita na origem, com a frente rasgada e bifurcada, mais pedaços soltos.
- Não há folha de chama azul na ArtLibrary; nenhum outro clipe foi aberto.

## 2. Decisões (`[INF]`; prévias `[RENDER]` em `assets/BlueFire/preview/`)
- **Reuso da Fireball V2 sem recolorir**: as massas são desenhadas pelo mesmo kit (`mye_mass` + `fire_c`/`fire_c2`:
  lobos 3D fundidos, vistas por ângulo, calor em cel, faixas), sob um **perfil azul** próprio:
  - lobos mais finos (0,27 contra 0,37);
  - entalhes rasgados mais fundos (0,085 contra 0,032);
  - línguas frias mordendo a face quente;
  - compressão mais forte entre "comprimir" e "esticar".
- **Ordem de valores invertida**: na V2 o núcleo é escuro; aqui o **núcleo é branco-azulado** (o mais quente
  dentro). O corpo é azul-celeste, a face quente ciano-pálido e a borda azul profundo por fora, que segura o
  piso claro. Sem amarelo, sem preto.
- **Ritmo**: o voo é desenhado "no 1" (24/s); a V2 é "no 2". A concentração pulsa (comprime e solta) com as
  batidas acelerando, e as línguas lambem a massa por fora.
- **Dissipação**: a massa esfria para um corpo azul-marinho com contorno ciano e se abre em buracos, uma
  silhueta escura de borda luminosa `[FOLHA FS-10]`. Nunca fumaça cinza; a fuligem fina (`EarthDust`) é só um
  toque em C.
- **Corrente (B)**: estreita na mão e crescendo para a frente, onde rebenta `[LIVRO p.52]`.
- **Texturas**: só 4 novas, cada uma para um comportamento próprio do Fogo Azul.
  - **Novas**: atlas de voo 8×8 de 128 (5 vistas × 12 desenhos), língua `OneShot`, erupção `OneShot` (3 massas
    fundidas) e rastro.
  - **Fireball V2, nenhuma reutilizável**: as 18 imagens têm amarelo, vermelho e preto assados, e tingir de azul
    escurece e suja.
  - **Reaproveitadas, tingidas**: `EarthChips` (fragmentos incandescentes) e `EarthDust` (fuligem), que são
    máscaras brancas e cinza.
- **Leitura** `[RENDER]`:
  - o azul profundo da borda segura a forma no piso claro, e à noite o ciano lê forte;
  - as camadas jovens (nascimento das línguas) puxam para branco-ciano; em B a parte central pode ler pálida demais;
  - o contorno do rastro saiu ondulado em bolhas, e não rasgado.

## 3. Implementação (`src/client/Vfx/BlueFire/`, `Effects/BlueFireStudy.luau`)
- `init`: `play`, `KitTuning` (`preset/tune/reset/forceTier`), `missing/published`, `stats`.
  - **LOD**: Low a mais de 140 studs da câmera ou com 4 plays já rodando.
  - **Low**: sem luz, sem camada interna da corrente nem massas laterais; um rastro só; 40% das partículas.
- `BlueFirePresets`: todos os números.
- `BlueFireFx`:
  - corpo por `Vfx/Impostor` (atlas `Packed` 8×8, 24 fps, histerese 8°);
  - línguas, erupção, fragmentos e fuligem com emissores compartilhados por play;
  - rastro `Stretch` + `FaceCamera`;
  - `PointLight` com orçamento: 1 por play e 4 vivas no total.
- `BlueFireScenes`: as 3 cenas numa timeline sobre o `KitDriver` compartilhado.
  - **A**: o mesmo impostor é a carga (escala pulsando) e o corpo em voo. Leva duas `Trail`s em hélice
    (técnica da V2, 3,5 voltas/s), e o impacto é jogado entre a normal e o reflexo do tiro.
  - **C**: o impostor é a massa concentrada, olhando para baixo para que o "para cima" da célula seja o do mundo.
- **Pré-carga**: `assets = BlueFire.published()`.
- **Fonte das imagens**: `assets/BlueFire/generate.py`. Manifesto em `assets/BlueFire/publish/manifest.json`.
- **Nada alterado** na Fireball V2, no Burn, no kit de Luz nem no kit de massas.

## 4. Publicar e testar (dono, Studio)
1. Publicar os 4 PNG de `assets/BlueFire/publish/`. Colar os ids em `tools/vfx/ids/BlueFireStudy.txt`.
2. Rodar `python -I -X utf8 tools/vfx/check_assets.py --set-file tools/vfx/ids/BlueFireStudy.txt`, depois o
   `check`, depois reiniciar o `rojo serve`.
3. Seguir o roteiro em `docs/VFX_LAB.md` seção 20 (F1–F8).

Sem ids, corpo, línguas, erupção e rastros não aparecem (`VFX_BLUEFIRE_NOT_READY`): não avaliar a arte assim.

## 5. Limites
- **Não visto no Studio**: nada disto. O harness prova limpeza, orçamento de luzes, tier e ausência de
  substitutos; não prova aparência nem custo.
- **Partículas `VelocityParallel`**: as línguas e a erupção de A dependem de o topo da célula seguir a velocidade
  (é o que a V2 registrou); vistas exatamente ao longo da velocidade, elas encolhem.
- **Atlas em 128 px**: suficiente para um tiro pequeno, sem margem para ampliar A.
- **Corrente**: densidade e sobreposição das massas não foram vistas. O `Rate` (34 + 22/s em High) é a
  primeira estimativa de custo.
- **Prévias**: são montagens com as células reais, não capturas.
  - Em B, os sprites foram girados à mão; o jogo os alinha pela velocidade.
  - Em A, a erupção do impacto ficou cortada na borda da imagem.

## 6. Studio (dono, 2026-11-17, `integration`): kit experimental V1, resultado artístico abaixo do esperado
Ids das 4 texturas publicados (`assets/Publish/LightDarknessBlueFireV1/`, 76 ids no total).

`BlueFireStudy/B` ×10 (`MYEVfxLab`):

| Casts | Quadro médio / p95 | FPS mín. |
|---|---|---|
| 150 | 16,7 / 18,1 ms | 37 |

**Limites destes números:**
- uma execução, num computador só (o do dono), no Studio;
- os trechos enviados **não comprovam a limpeza residual**: não trazem a linha de sobras do relatório;
- nada medido em celular nem no cliente publicado;
- o trecho não traz Lua, Beams nem instâncias.

**Pendências (não resolvidas):**
1. Algumas chamas parecem placas sobrepostas e massas desconectadas.
2. Em certos momentos lembra água ou gelo.
3. Continuidade, agressividade, combustão e silhuetas.
4. Rastro: eliminar a aparência de sequência de bolinhas.
5. Preservar a identidade cromática azul.

Backlog central: `docs/art-production/BACKLOG.md`.
