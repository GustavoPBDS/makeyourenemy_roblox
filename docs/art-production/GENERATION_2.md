# Geração 2: por que a primeira falhou e o método novo (protótipo de fogo)

**Status em 2026-11-16**: a infraestrutura (kit, gerador, checagens, fluxo de publicação) foi aprovada pelo dono; a **direção artística dos 14 assets da primeira geração não foi**. Eles ficam em `assets/VfxLibrary/` como experimentos, sem aprovação, e não devem servir de modelo. Este documento registra o diagnóstico, o método da segunda geração e o que o protótipo de fogo mostrou. Nada aqui foi visto no Roblox Studio; a Fireball V1 e o gameplay não mudaram.

Arquivos: `assets/VfxLibrary/prototypes/fire/` (`lobes.py`, `make_fire.py`, `perspective.py`, `out/`).

## 1. O veredito do dono sobre a geração 1
Sprites vetoriais de jogo casual, ícones de habilidade, emoji: contornos grossos e uniformes; formas geométricas e redondas demais; silhuetas pouco expressivas; simetria; núcleos circulares repetidos; partículas em gota e bolinha; pouco volume, força e fluxo; pouca transformação entre quadros. E a ressalva: não resolver com glow, bloom, partículas ou detalhe aleatório.

## 2. Causa, no próprio gerador
Cada defeito vem de uma decisão de construção de `lib/mye_draw.py` e `styles/*.py`, não de parâmetro:

| Defeito | Causa na geração 1 |
|---|---|
| Contorno grosso e uniforme | os tons são **a mesma forma recuada** (`inset(forma, 0.035)`): um anel de largura constante em toda a volta |
| Tons em "cebola", núcleo circular | região interna e miolo também são recuos ou elipses centradas na cabeça: sempre concêntricos à silhueta |
| Formas redondas e geométricas | a massa é união suave de círculos e de traços de raio linear (cápsulas afiladas): só produz arcos de curvatura constante e pontas iguais |
| Gotas e bolinhas | pedaço solto = o mesmo traço afilado curto; grão = círculo |
| Simetria | cabeça centrada, línguas distribuídas em leque em torno do eixo vertical |
| Pouca transformação | a topologia nunca muda: os mesmos elementos, nos mesmos lugares, oscilando em seno; o "boil" é um tremor de 3% |
| Sem volume, sem fluxo | não existe profundidade nem campo de movimento: é um desenho plano parametrizado, e nada é transportado |
| Sem espaço negativo | nada recorta a massa por dentro; os vãos são só o que sobra entre línguas |

Em resumo: a geração 1 desenha **um símbolo de fogo** e o faz tremer. A referência mostra **uma massa em movimento** vista de algum lugar.

## 3. O que a referência realmente mostra
Medido em quadros consecutivos do clipe FS-12 (`clip_frames.py`, trechos a 5,7 s e 6,4 s, um quadro a cada 1/20 s) e na folha FS-13. `[CLIPE FS-12 @5.7, @6.4]` `[FOLHA FS-13]`

- **Não há contorno.** A borda da massa amarela tem só uma queda estreita para laranja escuro (uns 5% do tamanho).
- **Poucos lobos grandes** (3 a 5) sobrepostos, como um cúmulo. Entre eles, vincos claros.
- **Manchas internas suaves**, vermelho-alaranjadas, alongadas como pétalas, uma por lobo grande, **convergindo para um foco** com um miolo vermelho escuro pequeno. Não são paralelas à silhueta.
- **Reorganização total a cada desenho**: num quadro a massa é um aglomerado compacto, no seguinte é um arco comprido com uma baía grande de fundo embaixo, depois volta. Compressão e alongamento da massa inteira.
- **Espaço negativo grande**: baías arredondadas de fundo entrando na massa, não furinhos.
- **Fragmentos**: poucas lascas finas e curtas junto à borda, nunca bolinhas.
- No lançamento em close: fitas compridas em S, de largura variável, afinando em ponta.

Leitura: isso é um **volume** (uma nuvem de lobos) sombreado por como cada trecho da superfície está voltado para quem olha: de frente fica escuro, de lado fica claro. O desenho de Yoshida (p. 22) diz o mesmo com outra técnica: as regiões internas acompanham a curvatura e cruzam a borda que vira para trás.

## 4. O método da geração 2
Separar **movimento** de **aparência**, e construir o efeito como volume.

**Movimento** (`lobes(frame)`): lista de esferoides em 3D, periódica em 16 desenhos.
- cabeça: um lobo grande que respira + três ombros que giram fora de fase;
- braços: 4 linhas de fluxo saindo da cabeça; os lobos **viajam** por elas, grandes perto da cabeça e afinando até virar fio, esticados na direção da linha. Cada braço tem comprimento e chicote próprios, fora de fase com os outros: a massa alterna entre aglomerado e arcos longos, e os vãos entre braços são as baías;
- lascas: 3 fatias finas arremessadas.

**Aparência** (`render(lobes, view)`): campo de altura ortográfico dos lobos fundidos (máximo suave); a inclinação dá o quanto a superfície encara a luz; uma rampa suave vira tons.
- sem contorno; só a queda estreita de borda;
- mancha escura só onde a massa é **espessa** (braço fino e pedaço solto ficam claros) e só perto do **foco**: nenhum lobo ganha alvo no centro;
- a luz é inclinada em relação a quem olha, para a mancha ficar fora do centro do lobo;
- o mesmo movimento pode ser visto de lado, por trás (quem lança) ou pela frente (o alvo).

O que cada pedido do dono vira no método:

| Pedido | Onde está |
|---|---|
| Splines com deformação orgânica, espessura e curvatura variáveis | os braços: curva com chicote, raio que varia ao longo dela, lobos esticados na tangente |
| Silhueta assimétrica | braços de comprimento, fase e curvatura diferentes; nada é espelhado |
| Formas internas independentes da silhueta | as manchas saem da inclinação da superfície e do foco, não da borda |
| Transformação coerente entre quadros | é o mesmo volume andando: os lobos se deslocam pelos braços, não são redesenhados ao acaso |
| Alongar, comprimir, romper, fragmentar | rajada por braço (comprimento ×0,55 a ×1,45); o lobo encolhe no fim do braço e se solta; lascas |
| Espaço negativo | os vãos entre braços; aumentam quando os braços abrem |
| Movimento direcional e turbulência | fluxo ao longo do eixo do voo + chicote lateral + tremor por desenho |

## 5. Comparação das abordagens (protótipo)
Imagens em `assets/VfxLibrary/prototypes/fire/out/`. `[RENDER]`

- `compare_gen1_gen2.png`: oito desenhos consecutivos da geração 1 (linha 1), da geração 2 de lado (linha 2) e por trás (linha 3), no piso claro e no escuro.
- `perspective_compare.png` (tamanho real na tela, campo de visão de 70° como o Roblox) e `perspective_compare_zoom.png` (mesmas câmeras com lente longa). Colunas: câmera de quem lança, espectador de lado, alvo. Linhas: quatro maneiras de pôr o mesmo fogo na cena.

| Abordagem | Quem lança | De lado | Alvo | Custo no Roblox | Veredito |
|---|---|---|---|---|---|
| 1. Geração 1 num plano alinhado ao voo (o que `VelocityParallel` faz) | **some: vira uma lasca** | lê, com cara de ícone | lasca | 1 partícula | reprovada. O plano da Fireball V2 dependia disto |
| 2. Geração 2 em dois flipbooks: o de lado num plano alinhado ao voo, o de trás num plano voltado para a câmera | bola de fogo com lobos | **a melhor imagem do teste**: massa com braços, manchas e foco | bola com lobos | 2 imagens + script | a mais promissora. Falta a transição entre as duas vistas |
| 3. Geração 2 como **uma malha fundida por desenho** ("flipbook de malhas") com tom por ângulo | volume correto | volume correto, mas vira nuvem lisa: perde o desenho interno | volume correto | 16 meshes; o tom por ângulo não existe no Roblox | boa para efeitos grandes e próximos; precisa de teste de material |
| 4. Geração 2 como lobos soltos (uma esfera por lobo + casca) | cacho de bolas | **bolinhas** enfileiradas | bolas | muitas instâncias | reprovada: sem fusão não há massa |

Conclusões:
1. **Um flipbook lateral sozinho não serve para projétil.** A câmera mais importante, a de quem lança, olha ao longo do voo. Todo efeito direcional precisa de pelo menos duas vistas, ou de volume real.
2. **A fusão é o que faz a massa.** Lobos soltos, por mais bem sombreados, voltam a ser bolinhas.
3. **A geração 2 em 2D já entrega volume, assimetria e transformação** sem contorno, sem partículas e sem glow. O que ainda falta para chegar na referência: braços que parecem galhos em alguns desenhos (falta massa e arco), manchas ainda arredondadas demais, pouca baía grande.

## 6. O que é hipótese e precisa do Studio
Tudo abaixo é `[INF]`:
- **Flipbook guiado por script**: a abordagem 2 pede trocar de vista conforme o ângulo da câmera e esmaecer uma na outra. `ParticleEmitter` não deixa mudar a transparência de uma partícula viva. Caminho provável: `ImageLabel` com `ImageRectOffset` num `BillboardGui` (vista de trás) e num `SurfaceGui` sobre uma peça fina que o cliente gira em torno do eixo do voo (vista de lado), com o quadro e a transparência definidos a cada desenho. A conferir: ordenação com partículas, brilho, distância máxima, custo.
- **Malha fundida**: sem shader próprio, o tom por ângulo teria de vir do material `ForceField` (borda acesa, centro transparente) sobre uma malha interna, ou de cores por vértice assadas. Nenhuma das duas foi testada.
- O tamanho real na tela (`perspective_compare.png`) é pequeno: confirmar se a leitura sobrevive a 20 px.

## 7. Procedimento para reproduzir e para o próximo efeito
1. Estudar a referência em **quadros consecutivos**, não só em folhas: `clip_frames.py --id <ID> --start <s> --frames 6 --step 3 --crop ...`. Anotar: quantos lobos, onde ficam as manchas, o que muda de um desenho para o outro, onde está o vazio.
2. Escrever o **movimento** como lobos em 3D (cabeça, braços, lascas, ou o que o efeito pedir), periódico, com cada parte fora de fase. Perguntar: o que transporta a massa? o que a comprime e estica?
3. Reutilizar `render` para a aparência; ajustar só `palette`, `blend` (vincos), `patch` e `focus`.
4. `D:\Apps\blender.exe --background --python assets/VfxLibrary/prototypes/fire/make_fire.py` → folhas, PNG animados e a comparação com a geração anterior.
5. `... perspective.py` e `... perspective.py -- --zoom` → as três câmeras. **Não aprovar nada que só funcione de lado.**
6. Avaliar contra a referência com a lista do item 3 deste documento, não contra a geração anterior.
7. Só depois de o dono aprovar a qualidade do fogo: levar o método para o kit da biblioteca e para os outros estilos. Cada estilo precisa do seu próprio modelo de movimento (o do gelo não é o do fogo); o renderizador de volume serve aos que têm massa (fogo, água, lava, fumaça, escuridão), não aos que são linha (vento, raio, luz).

## 8. Fora do protótipo
- Os outros oito estilos **não** foram refeitos: a ordem do dono é resolver a qualidade do primeiro antes.
- A Fireball V2 continua sem implementação; `docs/art-production/fireball/PLAN-V2.md` descreve a proposta anterior, cujo corpo em voo (abordagem 1) este teste reprovou.
- Lightning: a identidade do raio é forma, movimento e comportamento; **cor não faz parte dela** e varia por habilidade.
