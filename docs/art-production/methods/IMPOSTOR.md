# Impostor multidirecional — método e testes

Um efeito que tem volume e direção (um projétil, uma massa que se move) é desenhado **em 3D** e mostrado no jogo como **um sprite por faixa de ângulo de visão**. O sprite é escolhido pelo ângulo entre a câmera e a direção do movimento e girado na tela para alinhar com o rastro. A técnica nasceu na iteração B da Fireball (`GENERATION_2.md`, seção 9) e foi testada a fundo na iteração C.

**Nada disto foi visto no Roblox.** Os números são do harness de imagem (`prototypes/fire/impostor_c.py`). A troca de sprite precisa ser vista no VFX Lab.

## 1. Convenções

**Ângulo de visão**: graus entre "na direção do observador" e o `+y` da massa, que é o rastro (o oposto do movimento).
- 0 = visto de trás (a câmera de quem lança);
- 90 = de lado;
- 180 = de frente (a câmera do alvo).

`mye_mass.view(angle)` dá a base da tela. O "para cima" da célula é sempre o rastro projetado.

**No jogo** (proposta `[INF]`):
- `BillboardGui` com um `ImageLabel`, usando `ImageRectOffset` e `ImageRectSize` (a célula) e `Rotation` (o giro na tela);
- linha = ângulo entre `(câmera − bola)` e `−direção`;
- `Rotation` = ângulo do rastro projetado na tela;
- olhando ao longo do voo, o rastro projetado some: guardar o último giro em vez de girar à toa (`scene_c.wake_rotation`).

**Âncora**: a origem da massa (a cabeça) cai sempre no mesmo pixel da célula, `mye_mass.anchor_pixel(size)`. Para a janela da Fireball C, (128, 171) numa célula de 256. O jogo põe esse pixel na posição do projétil.

**Mesmo instante em todas as linhas**: todas as linhas vêm do mesmo desenho 3D. Massas, comprimento das línguas, regiões internas, fase do ciclo e escala são os mesmos. Muda só o ponto de vista.
- O ruído das bordas é ancorado na matéria (`frame` do desenho), então os entalhes também coincidem entre ângulos.
- Garantia de escala: uma janela única para todos os ângulos. Nenhum desenho é encolhido sozinho.

## 2. Quantas linhas: erro de forma da linha mais próxima

Erro = 1 − sobreposição da silhueta entre a vista exata e a linha mais próxima. A medida é a mesma da "mudança" de `form_metrics`, para comparar com o que o olho já aceita a cada desenho.

Medido em 6 desenhos × 25 ângulos (a cada 7,5°), 160 px. `[RENDER]`

| Linhas | Ângulos | Erro médio | Erro máximo | Erro perto do eixo (0–30°) |
|---|---|---|---|---|
| 5 | 0, 45, 90, 135, 180 | 0,135 | 0,39 | 0,19 |
| 7 uniformes | a cada 30° | 0,097 | 0,33 | 0,11 |
| 9 | a cada 22,5° | 0,070 | 0,21 | 0,09 |
| 6 densas no eixo | 0, 20, 45, 90, 135, 180 | 0,117 | 0,30 | 0,10 |
| **7 densas no eixo** | **0, 15, 32, 55, 90, 135, 165** | **0,100** | **0,29** | **0,07** |

Referência: mudança média entre desenhos consecutivos = **0,37**.

Leitura:
- **O erro se concentra perto do eixo do voo** (0–30°), justamente na câmera de quem lança. Ali a cauda entra e sai de vista depressa. Linhas uniformes desperdiçam resolução onde a forma muda devagar (90–135°).
- Com 5 linhas, a troca muda a forma em média 0,13, um terço da mudança de um desenho. Como a troca só acontece **junto** com a mudança de desenho, ela se esconde nela. No pior caso (0,39, a 22,5°), a troca equivale a um desenho inteiro.
- **Recomendação para testar no VFX Lab**: 7 linhas densas no eixo, contra 5 linhas.
- Custo: 7 × 12 = 84 células. Não cabem num atlas 8×8 de 128 px (64 células): seriam 7 folhas de 1024 px (células de 256) ou dois atlas.

## 3. Quando trocar: histerese

Simulação de quem escolhe a linha, com uma câmera em três trajetórias de 6 s (`fire4_impostor_switching.json`). `[RENDER]`

| Trajetória | Política | Trocas/s | Pior erro de ângulo |
|---|---|---|---|
| varredura lenta 0→180 | mais próxima, a todo quadro | 0,67 | 22,5° |
| | mais próxima, só na troca de desenho | 0,67 | 23,8° |
| | histerese 8°, só na troca de desenho | 0,67 | 31,2° |
| | 7 densas, histerese 6° | 1,00 | 28,8° |
| oscilação ±5° em 22,5°, 1,5 Hz | mais próxima | **3,00** | 22,5° |
| | histerese 8° | **0** | 27,5° |
| | 7 densas, histerese 6° | **0** | 12,5° |
| oscilação ±12° em 67,5°, 0,7 Hz | mais próxima | 1,50 | 22,5° |
| | histerese 8° | 1,50 | 31,6° |
| | 7 uniformes, histerese 8° | 0 | 19,5° |

Regras:
1. **Trocar a linha só quando o desenho muda** (12 vezes por segundo). O olho já espera uma mudança ali; uma troca entre desenhos aparece como salto.
2. **Histerese**: manter a linha atual até o ângulo passar do meio do caminho até a vizinha **mais** uma margem (6–8°).
   - Sem ela, uma câmera que oscila sobre a fronteira (jogador andando de lado) troca de linha 3 vezes por segundo.
   - Com ela, nenhuma vez.
   - Custo: o pior erro de ângulo sobe uns 8°.
3. **Não usar cross-fade**. A mistura de duas linhas mostra as duas silhuetas (bordas fantasmas, `fire3_turntable_crossfade*`).
4. A histerese não resolve uma oscilação maior que o intervalo entre linhas. Linhas mais densas, sim.

Vídeo: `fire4_turntable.mp4`. Ângulo 0→180→0 em 8 s, com o ciclo tocando. Painéis, da esquerda para a direita:
1. a vista exata;
2. 5 linhas, troca no desenho;
3. 5 linhas com histerese;
4. 7 densas com histerese.

Em cima, piso claro; embaixo, escuro.

## 4. O que é do impostor e o que não é
- **Depende do impostor**:
  - desenhar em 3D e projetar;
  - janela única e âncora fixa;
  - ruído ancorado na matéria;
  - o giro pelo rastro projetado;
  - a escolha de linhas e a histerese.
- **Não depende** (vale para qualquer sprite):
  - o ritmo de poses-chave;
  - o corte de calor por lobo;
  - a fumaça que abre buracos;
  - a leitura nas duas cores de piso.
- **Fora do impostor, no mundo**: `Trail`s, fragmentos (partículas), luz. Eles carregam a direção e a velocidade na câmera de quem lança, onde o sprite visto de trás é compacto (`ITERATION_C.md`).

## 4a. C2 (massas maiores)
Erro de troca: 5 linhas = 0,11 (C: 0,135), perto do eixo 0,15 (C: 0,19); 7 densas = 0,08. A mudança entre desenhos é 0,35 (`fire5_impostor_error.json`, amostra a cada 15°).

Formas maiores e mais simples tornam a troca menos visível. É mais um motivo para simplificar.

## 4b. Produção (o que a C2 consolidou, para qualquer habilidade)
1. **Janela centrada na âncora** (`(-2, 2, -2, 2)` na Fireball C2):
   - o pivô do `Rotation` de um `ImageLabel` é o centro, então a âncora tem de ser o centro;
   - na C, a cabeça ficava a 2/3 da altura e girar a imagem tirava a cabeça do lugar;
   - custo: a bola ocupa ~70 px de 256. Basta na escala do jogo; para close, usar células maiores.
2. **Uma folha por ângulo**, 4×4 de 256 px, com o mesmo layout em todas: lançamento 0–2, laço 3–14, 15 vazia. Os conjuntos de 5 e de 7 linhas compartilham 0, 90 e 135; publicar a união (9 folhas) permite o A/B sem gerar de novo.
3. **Atlas compacto** (8×8 de 128 px, 5 linhas × 12 desenhos) como queda de qualidade.
4. **Manifesto legível por máquina** ao lado dos arquivos (`assets/Fireball/v2/publish/manifest.json`):
   - grade e células;
   - pausas e sequência;
   - âncora e pivô;
   - tamanho em studs;
   - regra de escolha da linha e histerese.

   A integração lê os números dali, não de um documento.
5. Conferir:
   - nenhuma célula encostando na borda;
   - o vídeo de rotação contínua (`fire5_turntable.mp4`);
   - o erro de troca por número de linhas (`fire5_impostor_error.json`).

## 5. Riscos para o VFX Lab (só o Roblox responde)
- **Troca de célula**: um `ImageRectOffset` novo aparece no mesmo quadro? Há quadro em branco ao trocar?
- **Rotação do `ImageLabel`** dentro de um `BillboardGui` quadrado: corte nos cantos, nitidez.
- **Ordem de desenho e oclusão**: o billboard contra os `Trail`s e as partículas (o mock-up ordena pela profundidade média do rastro); `AlwaysOnTop`.
- **`LightInfluence` e brilho**: as cores chapadas sob o `Lighting` do mapa de dia e de noite.
- **Distância**: `MaxDistance`, tamanho mínimo na tela, `Size` em studs contra em escala.
- **Memória e download**: 5 folhas de 1024 px, ou 7 folhas, ou um atlas de 128 px. O atlas basta na escala do jogo; o close na mão pede 256.
- **Vários lançadores** ao mesmo tempo: um `BillboardGui` por bola, atualizado no `RenderStepped` do cliente.
- **Qualidade baixa**: cair para o atlas de 128 px e para 5 linhas.
