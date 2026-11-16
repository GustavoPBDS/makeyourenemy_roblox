# Integrar vários componentes visuais numa habilidade — método

Como as partes da Fireball (sprites, fitas, partículas e luzes) somam uma leitura só. Aprendido em C e C2 (2026-11-16), `[RENDER]` em mock-up, nada visto no Roblox. Contrato concreto: `fireball/V2_ASSET_CONTRACT.md`.

## 1. Cada componente com um papel

| Componente | Papel | Onde vive | Cadência |
|---|---|---|---|
| Sprite do corpo (impostor) | forma, massa, transformação, calor | célula, uma linha por ângulo | 12 desenhos/s |
| `Trail`s em hélice | direção, velocidade, o S que envolve a massa | mundo | contínuo |
| Fragmentos | ruptura, o que foi deixado para trás | mundo (`VelocityInheritance` 0) | contínuo, vida curta |
| `PointLight` | calor no ambiente, peso do clarão | mundo | própria (7,3 e 13,1 Hz) |
| Resíduo na mão | separa a mão do projétil | célula | "no 2" → "no 3" |
| Impacto (fogo + fumaça) | força, assimetria, dissipação | célula na frente da superfície | "no 2" → "no 3" |
| Fogo preso + línguas | queimadura como **uma** massa | célula presa ao alvo + partículas | laço + OneShot |

Um papel por componente. Se dois componentes fazem a mesma coisa, um sobra (C: fitas na célula **e** no mundo).

## 2. Regras
1. **Cadências diferentes de propósito.** O corpo no 2, as fitas contínuas, a luz noutra frequência. O olho lê vida; nada pisca junto. `[INF]`
2. **O sprite não precisa fazer tudo.** Visto de trás, o corpo é compacto por natureza. A direção nessa vista vem das fitas e dos fragmentos.
3. **Separar no tempo**:
   - contato (clarão de 3 quadros);
   - fogo;
   - fumaça;
   - queima, 3 quadros depois.

   Cada coisa no seu momento. `[LIVRO p.266-275]`
4. **Colocar cada parte onde ela está fisicamente**:
   - o impacto ancorado no centro da explosão, na frente da parede, sem atravessar paredes;
   - o fogo preso no ponto atingido;
   - as línguas em volta dele.
5. **Uma massa, satélites poucos.** Queimadura = um fogo preso que encolhe + poucas línguas, cada vez mais raras. Nunca muitas chamas pequenas iguais.
6. **Ordem de desenho** (a testar no Roblox):
   - fitas atrás da bola quando estão mais longe da câmera;
   - fumaça sobre o fogo a partir do desenho 3 (já na célula).
7. **Mesmo vocabulário em tudo**: as mesmas paletas, a mesma borda nítida, o mesmo halo mínimo. Um componente com outra linguagem (um glow macio) quebra o conjunto.

## 3. Como avaliar o conjunto
- Habilidade inteira, na escala do jogo, nas câmeras de quem lança, lateral e do alvo, dia e noite (`scene_c2.py`).
- A versão anterior ao lado, nas mesmas condições (`fire5_c_vs_c2_<câmera>.mp4`).
- Quadros consecutivos (`fire5_scene_frames_<câmera>.png`), para ver o que segue o quê.
- Só então o Roblox: o mock-up não tem bloom, `LightInfluence` nem regras de ordem.
