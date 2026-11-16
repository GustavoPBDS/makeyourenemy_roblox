# VfxLibrary — assets originais de VFX, desenhados por código

Texturas e flipbooks para as skills do jogo. Tudo aqui é original (gerado pelos scripts desta pasta), nada vem de anime, livro ou pacote de terceiros.

**Estado em 2026-11-16: os 14 assets abaixo são experimentos da primeira geração. O dono aprovou a infraestrutura (kit, gerador, checagens) e NÃO aprovou a direção artística**: ficaram com cara de sprite vetorial e ícone. Não usar como modelo nem publicar como arte final. O diagnóstico e o método que os substitui estão em `docs/art-production/GENERATION_2.md`; o protótipo, em `prototypes/fire/`. Nenhum asset foi visto no Studio.

Por que desenhar com código em vez de ruído ou simulação: `docs/art-production/knowledge/README.md` (formas chapadas, borda nítida, poucos tons, 8 a 24 desenhos por segundo).

## O que há

| Asset | Estilo | Formato | Para quê |
|---|---|---|---|
| `fire_comet` | Fire | 4×4 loop, 12/s, colorido | corpo de bola de fogo em voo (cabeça embaixo no desenho: alinhar ao movimento) |
| `fire_kindle` | Fire | 4×4 uma vez (0,45 s), colorido | fogo nascendo na palma |
| `fire_burst` | Fire | 4×4 uma vez (0,5 s), colorido | explosão pequena em lobos desiguais |
| `flame_lick` | Fire | 4×4 loop, 12/s, colorido | língua solta: queimadura, chamas secundárias |
| `bolt_strike` | Lightning | 2×2 uma vez (0,33 s), colorido | descarga curta: 3 raios diferentes + resíduo |
| `splash_crown` | Water | 4×4 uma vez (0,55 s), colorido | respingo visto de lado |
| `ice_spikes` | Ice | 4×4 uma vez (0,6 s), colorido | agulhas que disparam em leque e estilhaçam |
| `lava_splat` | Lava | 4×4 uma vez (1 s), colorido | magma grudando numa superfície e criando crosta |
| `wind_crescent` | Wind | 4×4 uma vez (0,3 s), branco | corte de vento; serve a qualquer corte de energia |
| `light_flash` | Light | 4×4 uma vez (0,25 s), colorido | cruz de quatro pontas + anel |
| `dark_blot` | Darkness | 4×4 loop, 8/s, colorido | massa preta viva com orla |
| `dust_puff` | Earth / geral | 4×4 uma vez (0,8 s), branco | poeira, fumaça ou névoa fria em gomos de dois tons |
| `shock_burst` | geral | 4×4 uma vez (0,35 s), branco | onda de choque como linha que se parte em arcos |
| `spark_streak` | geral | 2×2 variantes, branco | brasas, faíscas, gotas, grãos |

"Colorido" = as cores estão no arquivo (no jogo, tingir de branco). "Branco" = máscara branca, tingida pelo efeito. Dados exatos (chave em `Config/VfxAssets`, layout, modo, ritmo): `MANIFEST.json`.
Ver: `preview/_overview.png` (tudo de uma vez), `preview/<nome>.png` (todos os desenhos, piso claro e fundo escuro), `preview/<nome>_anim.png` (tocando na velocidade real; abrir num navegador).

## Gerar
```
D:\Apps\blender.exe --background --python assets/VfxLibrary/generate.py              tudo + _overview.png
D:\Apps\blender.exe --background --python assets/VfxLibrary/generate.py -- fire_comet  só os citados
```
O Blender só empresta o numpy. O gerador **falha** se um desenho encostar na borda do quadro (seria cortado e vazaria no quadro vizinho do flipbook). Publicar e conferir ids: `docs/ART_PIPELINE.md` seção 12.

## Como criar um asset novo (procedimento da geração 1: vale para linhas e marcas; para massas, ver `GENERATION_2.md`)

1. **Ler o estilo**: `docs/art-production/knowledge/<Estilo>.md`. Ele diz a silhueta, os tons, o ritmo e o que rejeitar. Se o que você precisa não está lá, estudar antes (skill `/mye-art-production plan`) e acrescentar ao arquivo com a marca de evidência.
2. **Decidir o que é**: massa principal (flipbook colorido) ou coisa miúda (máscara branca)? Loop ou uma vez? Quantos desenhos? Regra: 8 desenhos segurados 2 vezes num 4×4 para eventos; 2 ciclos de 8 para loops; 4 desenhos num 2×2 quando cada um precisa de 512 px.
3. **Escrever em `styles/<estilo>.py`**, uma função com `@asset(...)` que devolve a lista de quadros. Modelo mínimo:
   ```python
   @asset("nome", style="Wind", grid=4, mode="OneShot", seconds=0.3, kind="mask", tint=(205, 255, 226),
          config_key="NomeNoConfig", purpose="uma linha: o que é e como orientar")
   def nome():
       X, Y = d.grid(frame_size(ASSETS["nome"]), zoom=0.9)
       desenhos = []
       for i in range(8):
           p = (i + 0.5) / 8                       # progresso do evento, 0..1
           forma = ...                             # campos de distância: d.stroke, d.circle, d.melt, d.subtract...
           desenhos.append(d.border_fade(X, Y, d.paint(X, [(forma, TOM_DE_FORA), (d.inset(forma, 0.035), TOM_DE_DENTRO)])))
       return d.hold(desenhos, 2)
   ```
4. **Construir a forma com o vocabulário do estilo** (não reaproveitar o de outro):

   | Estilo | Primitiva principal em `lib/mye_draw.py` |
   |---|---|
   | Fire | `stroke` curvo de ponta aguda, fundido (`melt`) numa cabeça redonda; `crescent` para as regiões internas |
   | Lightning | `polyline` de segmentos retos; tons por expansão (`inset` negativo) |
   | Water | `stroke` de ponta **redonda** (`end_radius` > 0) + contas (`circle`); `melt` largo |
   | Ice | `stroke` reto de dois pontos (agulha) + `side` para partir em duas faces |
   | Earth | polígonos / gomos: `circle` fundidos com `melt` pequeno, dois tons de borda dura |
   | Lava | `stroke` gordo com `belly` + `melt` bem largo; placas escuras (`ellipse` + `wobble`) por cima |
   | Wind | `subtract` de dois círculos (crescente) + dentes (`stroke` curtos); calor só na borda de fora |
   | Light | `stroke` retos em cruz + `ring`; tons por expansão |
   | Darkness | `melt` de lóbulos + `wobble`; orla clara por expansão; grãos entrando |

5. **Movimento**: escrever `progresso` (eventos) ou `fase` (loops, com `d.wave` / `d.saw` para fechar o ciclo). Cada parte com o seu atraso (nada cresce junto). Sorteios só por `d.rng_for(nome, ...)`, para o asset sair igual toda vez.
6. **Gerar e olhar** `preview/<nome>.png` no claro **e** no escuro. Perguntas: lê a 40 px? o contorno segura no piso claro? os desenhos vizinhos são bem diferentes entre si? parece outro estilo com outra cor? Ajustar e repetir (duas voltas costumam bastar).
7. **Registrar**: chave nova em `src/shared/Config/VfxAssets.luau` (vazia), linha na tabela acima, e no arquivo do estilo em `knowledge/`. `python -I -X utf8 tools/vfx/check_assets.py` tem de terminar sem `PROBLEM`.

## Regras da biblioteca
- Nada encosta na borda do quadro; `zoom` e `shift` de `d.grid` existem para isso.
- Borda de 1 a 2 px de suavização, nunca degradê; 2 a 4 tons; contorno escuro por fora quando o estilo tem tinta (o vento não tem).
- Tons de matizes diferentes → asset colorido. Um tom só → máscara branca.
- Um asset = uma função curta. Se duas skills precisam da mesma construção, extrair a função (como `fire_mass`), não copiar.
- Qualidade antes de quantidade: um asset só entra se tiver papel claro em pelo menos uma skill planejada.

## O que **não** está aqui e por quê
- **Meshes**: gelo, rocha, onda e lâmina de vento que ficam no mundo pedem mesh (ver os arquivos de estilo). Só existe `assets/Fireball/FireballVfx.glb`, da V1. Próximas a produzir, quando houver skill que as use: fragmentos de rocha (3 variantes), estilhaço de gelo, crista de onda, crescente fino.
- **Texturas de `Beam`/`Trail`** (fluxo de água, fios de vento, núcleo de feixe): precisam repetir no comprimento; ainda não há gerador de faixa repetível no kit.
- **Distorção e dissolução por shader**: o Roblox não oferece; dissolução é feita nos próprios desenhos finais de cada folha, distorção é simulada com linhas convergentes.
- **Gradientes**: são `ColorSequence` em `src/client/Vfx/Palettes.luau`, não textura.
