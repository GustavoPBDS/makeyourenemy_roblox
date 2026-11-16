# Impostor probe — ASSETS PROVISÓRIOS DE TESTE (não são arte)

Folhas numeradas para validar **a técnica** do impostor (`src/client/Vfx/Impostor.luau`) no VFX Lab com o mesmo layout
das folhas reais da Fireball V2 (`assets/Fireball/v2/publish/manifest.json`, iteração C2). Não representam fogo, não
passam por avaliação artística, nunca entram em `Config/VfxAssets` nem no jogo. Publicar só num place de teste.

| Arquivo | Layout (igual a) | Preset do lab |
|---|---|---|
| `out/PROBE_flight_atlas5_128.png` | 1 atlas 1024 px, 8×8 células de 128 px; 5 linhas (0, 45, 90, 135, 180) × 12 desenhos do voo em sequência (células 0–59) — `FireballV2FlightAtlas5` | `"5"` |
| `out/PROBE_flight_a<ângulo>_256.png` | 1 folha 1024 px por ângulo (0, 15, 32, 45, 55, 90, 135, 165, 180), 4×4 células de 256 px: 0–2 lançamento (`L0`–`L2`), 3–14 voo (`F00`–`F11`), 15 vazia — `FireballV2FlightA<ângulo>` | `"5x256"` (0, 45, 90, 135, 180) e `"7"` (0, 15, 32, 55, 90, 135, 165) |

Tempo dos presets (manifest): base 24 fps, lançamento 1 quadro por desenho, voo 2 quadros por desenho (12 por
segundo), voo entra no desenho 4 (`F04`, célula 7) depois do `L2`; histerese 8° (5 linhas) / 6° (7 linhas); âncora
no centro da célula; 8,8 studs por célula; giro mantido quando o rastro projetado é menor que 1/4 do sprite.

Cada célula: `A<ângulo>` (linha), `L`/`F` + número (desenho), cor por linha, rastro apontando **para cima**, ponto que
gira 30° por desenho, cruz na âncora (centro) e a borda da célula. Regerar:
`python -I -X utf8 tools/vfxlab/impostor_probe/make_probe_sheets.py`.

## O que conferir no Studio (lab na visão Client)

```lua
_G.MYEVfxLab.impostorProbe("5", { "rbxassetid://<atlas5>" })
-- ou: _G.MYEVfxLab.impostorProbe("7", { "<a0>", "<a15>", "<a32>", "<a55>", "<a90>", "<a135>", "<a165>" })
-- ou: _G.MYEVfxLab.impostorProbe("5x256", { "<a0>", "<a45>", "<a90>", "<a135>", "<a180>" })
_G.MYEVfxLab.set({ targetMode = "None", camera = "Gameplay" }); _G.MYEVfxLab.play()
```

1. **Linha certa**: câmera `Gameplay` (de trás) mostra `A0`; `Side` mostra `A90`; `Front` (de frente) mostra
   `A180` (5 linhas) / `A165` (7 linhas).
2. **Âncora e giro**: a cruz fica sobre o caminho do voo; o rastro aponta para trás do movimento em qualquer câmera;
   olhando ao longo do voo o giro não pula; nada é cortado nos cantos.
3. **Animação**: `L0`, `L1`, `L2` uma vez (presets de 256 px), depois `F04`, `F05`… `F11`, `F00`… a 12 por segundo.
4. **Troca só com o desenho**: com `camera = "Free"`, girar a câmera devagar em volta: o `A…` só muda junto com o
   número do desenho; sobre uma fronteira, oscilar um pouco não faz piscar (histerese).
5. **Sem quadro em branco** ao trocar de linha (nos presets de 256 px a troca é de folha).
6. **Oclusão**: `set({ scenario = "Closed" })` e um alvo (`targetMode = "Static"`): o sprite some atrás do alvo e das
   paredes; com `impostorProbe("5", {...}, { alwaysOnTop = true })` passa a aparecer por cima (comparação).
7. **Limpeza e custo**: `preset(20)` + `loop()` por 30 s, `stop()`, `report()`: `impostor (measured)` com
   `still active 0`, `leftover 0`, e o custo de atualização por frame.

As folhas reais (`assets/Fireball/v2/publish/FireballV2Flight*.png`) entram nos mesmos presets, ainda como teste
técnico, antes de existir a `Looks/Fireball/v2.luau`.
