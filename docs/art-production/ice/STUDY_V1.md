# Ice V1: estudo direcionado e kit experimental (branch `content`, base `main@278c401`, 2026-11-17)

Gelo é vertente visual de Water, não elemento. Modo: `/mye-art-production build`, com o plano aprovado pelo dono no pedido
("sem aprovação intermediária"). Estudos visuais, não skills: nada de dano, congelamento, alcance ou cooldown.

## 1. Referências realmente abertas (4 folhas, além da KA-05 já registrada)
| ID | Observado | Uso no kit |
|---|---|---|
| ES-12 `[FOLHA]` | Primeiro uma linha clara e fina sobe do chão (2,05 s). Em 0,5 s, um leque de 7–9 lâminas largas (largura ~1/4 da altura) com miolo ciano manchado e metade de cima quase branca; as de fora inclinam para fora, a mais alta fora do centro. Depois fica parado (2,78–3,47 s), com névoa e faíscas na base. | B: leque sob o alvo, crescimento em degraus, depois imóvel |
| ES-02 `[FOLHA]` | Massa enorme com linhas de fratura brancas finas por dentro e contorno branco. Na ruptura: um quadro de clarão, depois placas grandes e angulosas (3–5 lados, uma face clara) voando para fora, mais pontinhos. | trincas internas em 2 desenhos; quebra = as próprias faces viram placas que voam |
| ES-05 `[FOLHA]` | Um ponto de luz na palma, depois a haste se forma ao longo de uma linha, com brilhos. Riscos finos paralelos à direção e estrelas de 4 pontas. | A: lança que nasce da ponta, rastro de riscos, estrela curta |
| KA-08 `[FOLHA]` | O gelo cobre a superfície em ~0,7 s, translúcido, com uma rede de trincas brancas em células irregulares, mais densa nas bordas. | C: geada no chão com células e trincas; chão trincado antes da quebra |

Livro: não aberto (não há capítulo de gelo; ver `knowledge/Ice.md`). Áudio: fora do escopo.

## 2. Direção (conceito único)
Gelo é o único estilo rígido: **nasce em degraus, fica imóvel, trinca em 2 desenhos e quebra**. A leitura vem de:
- facetas chapadas em claro e escuro;
- uma faceta estreita quase branca;
- opacidade diferente por face: miolo e lado escuro opacos, faces claras um pouco translúcidas.

Não usar:
- neon ou `LightEmission` alto no corpo;
- transparência exagerada;
- brilho constante (só estrelas curtas e um clarão breve na quebra);
- simetria (seção irregular de 5 pontos, ponta deslocada);
- ondulação ou flipbook em loop no corpo.

| Etapa | A lança | B cristais erguidos | C área congelando |
|---|---|---|---|
| Antecipação / formação | estrela na mão, a lança cresce das duas pontas (0,42 s, 5 desenhos) | névoa rasteira e a linha de pontas saindo do lançador | geada em degraus a partir do centro (0,6 s) |
| Ação | voo a 95 studs/s, girando devagar (as faces piscam claro/escuro), rastro de riscos | pontas em sequência até o alvo (0,42 s), leque de 7 lâminas, estrelas nas 3 mais altas | 3 anéis de espinhos atrás da frente de geada, inclinados para fora, mais altos no centro |
| Contato / ápice | crava (28% do comprimento), coroa de 5 espinhos, geada, clarão breve | imóvel por 0,9 s | imóvel por 1 s; estrelas uma de cada vez |
| Ruptura | trincas em 2 desenhos e quebra | trincas e quebra da linha até o leque | chão trincado, trincas, quebra em onda do centro para fora (0,35 s) |
| Dissipação | placas caem girando e somem; estilhaços e névoa | idem | idem; a geada some |

Tempos e tamanhos: `src/client/Vfx/Ice/IcePresets.luau` (provisórios; ajustáveis com `Ice.tune`).

## 3. Técnicas novas (reutilizáveis)
1. **Cristal por placas triangulares** (`IceCrystal`).
   - Cada triângulo = 2 `WedgePart`s. Agulha = 5 faces = 10 peças; lança de duas pontas = 20.
   - Volume real de qualquer câmera, sem mesh importada e sem textura no corpo.
2. **Tom por face, não pelo sol.** Cada face recebe um tom pela direção a uma luz fixa desenhada (`lightDir`):
   claro, médio, sombra, fundo, e a faceta estreita em quase branco. A divisão claro/escuro fica igual de dia e de noite.
3. **Crescimento em degraus.**
   - `draw(escala)` só escreve quando a escala muda: 5 desenhos por crescimento e zero escritas enquanto o cristal está parado.
   - Cada cristal só é criado quando começa a crescer, então a criação se espalha pela jogada.
4. **Trincas internas = `Decal`** com o desenho da trinca nas duas faces claras mais largas, trocado por um segundo desenho.
5. **Quebra sem instâncias novas.** As placas do próprio cristal voam como estilhaços 3D (balística, giro, fade) e voltam à reserva. Em Low somem na hora e ficam só as partículas.
6. **Reserva e driver compartilhados**: um `Heartbeat` para todas as jogadas de gelo; a reserva de placas fica fora do palco, com teto, e é esvaziada quando a última jogada termina.
7. **Detalhe dinâmico.** A qualidade define a quantidade de cristais, trincas, placas que voam, partículas e estrelas. Uma jogada longe da câmera (`lod.far`), ou iniciada com placas demais vivas (`lod.budget`), já começa em Low.
8. **`Vfx/KitTuning`**: presets com `tune`, `reset` e `forceTier` para qualquer kit de elemento. O Water não foi alterado. É a base para Vento e Escuridão.

Reaproveitado do Water:
- as etapas (formação → ação → contato → dissipação);
- decalque deitado no chão;
- trajetórias balísticas dos estilhaços;
- sem substitutos de textura;
- `assets` do registro para a pré-carga (`Vfx.preload`).

Impostor: não usado, porque a geometria já resolve todos os ângulos.

## 4. Assets (só o que precisa de publicação)
São 7 imagens em `assets/Ice/v1/publish/`; o uso de cada uma está em `manifest.json`. Os ids vão em `tools/vfx/ids/IceV1.txt`.
- `IceShard`
- `IceMist`
- `IceFrost`
- `IceCrack1` e `IceCrack2`
- `IceGlint`
- `IceStreak`

Os cristais não usam imagem. Gerador: `assets/VfxLibrary/prototypes/ice/export_ice_v1.py`, que é desenho original
e também gera as prévias `assets/Ice/v1/preview_textures.png` e `preview_scenes.png` (mock-up `[RENDER]` da construção, não o Roblox).

## 5. Estado e riscos
- **TESTADO (harness)**: `tests/specs/IceVfx.spec.luau`, 6 testes:
  - registro (vertente de Water, não skill);
  - tons chapados;
  - crescimento;
  - trincas antes da quebra;
  - quebra sem instâncias novas;
  - Low com menos;
  - interrupção em qualquer fase;
  - jogadas simultâneas com um driver só;
  - sem substitutos;
  - limpeza total e reserva esvaziada.
- **RENDER**: só as prévias acima.
- **NÃO TESTADO / TESTE MANUAL (Studio)**: aparência, orientação dos `Decal`s nas faces, custo real, leitura nas câmeras. Roteiro em `docs/VFX_LAB.md` seção 15.
- Riscos a conferir no Studio:
  - emenda visível entre as duas cunhas de um triângulo;
  - `SmoothPlastic` com brilho especular parecendo plástico (alternativa: `Ice.tune("B", { material = "Glass" })`);
  - `Decal` cobrindo o retângulo da cunha em vez do triângulo;
  - custo de C ×10.

## 6. Studio (dono, 2026-11-17, `integration`): aprovado como kit visual V1 reutilizável
Ids das 7 texturas publicados.

`IceStudy/C` ×10 (`MYEVfxLab`):

| Casts | Quadro médio / p95 | FPS mín. | Observação |
|---|---|---|---|
| 150 | 18,3 / 30,9 ms | 17 | aviso `PERF_DEGRADATION` |

**Limites destes números:**
- uma execução, num computador só (o do dono), no Studio;
- os trechos enviados **não comprovam a limpeza residual** (não trazem a linha de sobras do relatório);
- nada medido em celular nem no cliente publicado.
- O trecho não traz Lua, instâncias nem a contagem de placas: a causa do p95 não foi isolada.
- A hipótese é a quantidade de placas (10 por cristal, 18 cristais por C).

**Pendências para refinamento futuro (não resolvidas):**
1. Menos placas geométricas sob carga alta (orçamento ou detalhe por cópia).
2. Refinar facetas, fragmentação e brilhos.
