# Impostor probe — ASSETS PROVISÓRIOS DE TESTE (não são arte)

Folhas numeradas para validar **a técnica** do impostor (`src/client/Vfx/Impostor.luau`) no VFX Lab antes de existirem
as folhas reais da Fireball V2. Não representam fogo, não passam por avaliação artística, nunca entram em
`Config/VfxAssets` nem no jogo. Publicar só num place de teste.

| Arquivo | Layout | Preset do lab |
|---|---|---|
| `out/PROBE_5angles_atlas_128.png` | 1 atlas 1024 px, 8×8 células de 128 px; 5 linhas (0, 45, 90, 135, 180) × 12 desenhos em sequência (células 0–59) | `"5"` |
| `out/PROBE_7angles_a<ângulo>_256.png` | 7 folhas 1024 px, 4×4 células de 256 px, uma por linha (0, 15, 32, 55, 90, 135, 165): células 0–2 lançamento (`L0`–`L2`), 3–14 voo (`F00`–`F11`) | `"7"` |

Cada célula: `A<ângulo>` (linha), `L`/`F` + número (desenho), cor por linha, rastro apontando **para cima**, ponto
que gira 30° por desenho, cruz no pixel-âncora (128, 171 de 256) e a borda da célula. Regerar:
`python -I -X utf8 tools/vfxlab/impostor_probe/make_probe_sheets.py`.

## O que conferir no Studio (lab na visão Client)

```lua
_G.MYEVfxLab.impostorProbe("5", { "rbxassetid://<atlas>" })
-- ou: _G.MYEVfxLab.impostorProbe("7", { "<a0>", "<a15>", "<a32>", "<a55>", "<a90>", "<a135>", "<a165>" })
_G.MYEVfxLab.set({ targetMode = "None", camera = "Gameplay" }); _G.MYEVfxLab.play()
```

1. **Linha certa**: câmera `Gameplay` (de trás) mostra `A0`; `Side` mostra `A90`; `Front` (de frente) mostra
   `A180` (preset 5) / `A165` (preset 7).
2. **Âncora e giro**: a cruz fica no centro da bola do voo; o rastro aponta para trás do movimento em qualquer
   câmera; olhando ao longo do voo o giro não pula; nada é cortado nos cantos.
3. **Animação**: os números `F00`→`F11` avançam a 12 por segundo; no preset 7 aparecem `L0`–`L2` uma vez antes.
4. **Troca só com o desenho**: com `camera = "Free"`, girar a câmera devagar em volta: o número da linha (`A…`) só
   muda junto com o número do desenho; sobre uma fronteira, oscilar um pouco não faz piscar (histerese).
5. **Sem quadro em branco** ao trocar de linha (no preset 7 a troca é de folha).
6. **Oclusão**: `set({ scenario = "Closed" })` e um alvo (`targetMode = "Static"`): o sprite some atrás do alvo e
   das paredes; com `impostorProbe("5", {...}, { alwaysOnTop = true })` passa a aparecer por cima (comparação).
7. **Limpeza e custo**: `preset(20)` + `loop()` por 30 s, `stop()`, `report()`: `impostor (measured)` com
   `still active 0`, `leftover 0`, e o custo de atualização por frame.
