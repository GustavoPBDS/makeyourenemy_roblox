# Texturas e parâmetros de `Trail` — método

Aprendido na Fireball C → C2 (2026-11-16). `[RENDER]` em mock-up (`lib/mye_scene.py`); **nada foi visto no Roblox**. Gerador da textura: `prototypes/fire/make_fire_c2.py` (`trail_texture`). Parâmetros: `assets/Fireball/v2/publish/manifest.json`.

## 1. O que deu errado em C
- Textura em `Wrap` (presa ao mundo, repetindo a cada 6 studs), com três segmentos e vãos entre eles.
- Na escala do jogo, os segmentos curtos e finos viraram **pontilhado**.
- O rastro interrompido funcionava como ideia, mas não comunicava **fluxo de fogo**.

## 2. A fita de C2
- **`TextureMode = Stretch`**: a textura ocupa a fita inteira, com U = 0 na ponta nova (a bola). A forma é sempre a mesma: raiz, corpo, ponta.
  - A 70 studs/s, com `Lifetime` fixo, o comprimento é constante, então a textura não se deforma.
- **Contínua**:
  - raiz arredondada que engrossa até 12% do comprimento, depois afina devagar até 20% da largura;
  - curva suave em S (1¼ período), borda com duas ondas lentas;
  - **uma** quebra só, perto da ponta velha (80–83%), onde a fita já está transparente: ela se rasga ao dissipar, não é tracejada.
- **Direcional, dentro da fita**: núcleo amarelo de 48% da largura na raiz, terminando **em ponta** na metade, como uma língua apontando para a bola. As bordas são vermelhas, e o fim é vermelho mais frio.
- **Dissipação**: pelo próprio `Trail`.
  - `Transparency`: 0 → 0,12 em 55% → 1.
  - `WidthScale`: 0,8 → 1,0 → 0,3.
  - `Color`: branco → (1; 0,8; 0,68) → (0,62; 0,34; 0,3).
- **Duas fitas em hélice**:
  - anexos girando a 2,5 voltas/s;
  - raios 0,9 e 0,65 studs, "respirando" ±25% a 1,7 Hz;
  - larguras 1,25 e 0,85; vidas 0,22 e 0,16 s; defasadas 160°.
  - Primeiro teste a 1 volta/s, o giro da bola: numa fita de 0,22 s cabe só 1/5 de volta, e as fitas saíram quase retas, com cara de laser. **Regra**: a fita deve conter ao menos meia volta, ou seja, voltas/s ≥ 0,5 / `Lifetime`. `[RENDER]`

  Vista de trás (quem lança), a hélice faz as faixas em S que envolvem a massa na referência `[CLIPE FS-12 @10.9]`. De lado, são duas fitas onduladas, de comprimentos diferentes.

## 3. Regras gerais (qualquer elemento)
1. **Comprimento = velocidade × `Lifetime`.** Escolha a vida pelo comprimento que a direção pede: ~5 corpos do projétil para fogo rápido. Não pela beleza da fita parada.
2. **Nunca um único traço reto no centro da trajetória**: vira laser ou cometa genérico. Use duas ou mais fitas fora do eixo, com hélice ou ondulação, larguras e vidas diferentes.
3. **Textura em Stretch para forma; Wrap só para padrão que deve ficar parado no mundo** (fumaça baixa, rachaduras no chão).
4. **Quebras só onde a fita já está morrendo**, e longas. Vãos regulares ao longo da fita = pontilhado.
5. **Núcleo mais quente que aponta para a fonte**: dá direção sem seta.
6. **A fita apaga, não some**: no impacto, `Enabled = false` e deixa a vida terminar.
7. **Cor no arquivo, envelhecimento no `Color`/`Transparency`** do `Trail`. Sem `LightEmission`, sem glow.

## 4. No mock-up
`scene_c.trail_points(..., mode="stretch")` reproduz o Stretch.
- U = idade relativa; `WidthScale`, `Color` e `Transparency` por idade.
- A largura sai da cobertura da textura em cada coluna.
- Duas camadas: a fita vermelha e, por cima, o núcleo amarelo na largura em que ele existe na textura.

O Roblox desenha a textura inteira na fita: o mock-up aproxima, não reproduz.

## 5. Validar no Lab
- Qual ponta de U o Roblox põe no anexo? Se for a velha, use `publish/reference/FireballV2TrailReversed.png`.
- `FaceCamera` com anexos girando: a largura gira junto?
- Ordem de desenho contra o billboard da bola.
- Leitura de dia e de noite, com `LightInfluence` 0.
