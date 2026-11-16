# Light

Elemento do jogo: Light (ataques rápidos, buffs para o jogador e aliados).
**Aberto de fato em 2026-11-16**: folha LD-01; Yoshida p. 212 (Y-L05, feixe). **Só texto**: guia Light, notas de LD-03, LD-06, LD-11, LD-16. **Não aberto**: Y-L03, Y-L04 (brilho e golpe de lâmina), resto de Y-L05–08.

## O que só a luz faz
**Geometria exata**: retas finas, anéis, cruzes de quatro pontas. É o estilo mais rápido e mais limpo: acende, marca, apaga. Não tem massa, não ferve, não suja.

## Observado
- Foco de conjuração: anel claro concêntrico, nítido. `[FOLHA LD-01]`
- Feixe: reta estreita com núcleo branco e queda azul para as bordas, atravessando o quadro; mais grosso perto da origem. `[FOLHA LD-01]`
- Impacto: cruzes de quatro pontas com raios longos e finos; depois uma cúpula clara com espinhos de luz saindo do chão. `[FOLHA LD-01]`
- Um quadro inteiro branco aparece na referência (não reproduzir). `[FOLHA LD-01]`
- O feixe começa como um ponto e, em seguida, como uma bola em voo rápido de lado: cabeça com cauda riscada, que estica até virar o feixe. `[LIVRO p.212]`
- Evolução do guia: traçar foco → pulso curto → impacto definido; buff com entrada, estado e saída legíveis. `[NOTA guia]`

## Decisões para o jogo (`[INF]`)
- **Silhueta**: figuras simples e simétricas (a luz é o único estilo em que simetria é identidade): anel fino, cruz de 4 pontas com um eixo maior que o outro, reta afilada.
- **Tons**: núcleo branco, fio dourado claro em volta, contorno âmbar estreito por fora (segura contra o piso claro). Sem azul por padrão: o jogo usa amarelo para Light (`Config/Elements`).
- **Movimento**: abre em 1 a 2 desenhos, segura 1, fecha afinando os raios (não esmaecendo): a luz "se recolhe" para o centro.
- **Ritmo**: 24 por segundo; evento inteiro de 0,2 a 0,3 s. Buff: entrada de 0,2 s, estado calmo e lento, saída de 0,2 s.
- **Antecipação / impacto / dissipação**: ponto → anel que fecha no ponto → pulso / feixe → cruz no alvo → raios encolhem.
- **Partículas**: poucos pontos nítidos subindo devagar (buff), cintilações de 4 pontas pequenas; nada de brasa nem de fumaça.
- **Massa**: nenhuma; brilho local e curto.

## Implementação no Roblox
- Feixe: `Beam` com `Width0 > Width1`, textura de núcleo + borda, `LightEmission` 1, vida de 0,15 a 0,25 s com `Transparency` fechando; começa por uma partícula-cometa que percorre o trajeto no primeiro desenho.
- Clarão de impacto: flipbook `OneShot` (`light_flash`), voltado para a câmera, sem rotação aleatória (a cruz fica de pé).
- Buff: anel fino no chão (plano com textura) + 4 a 6 pontos subindo + `Highlight` dourado fraco no aliado; entrada e saída animadas.
- Limites: sobre piso claro o aditivo some: usar a textura assada com contorno âmbar e `LightEmission` ≤ 0,5 de dia. Nada de `ColorCorrection`/bloom de tela para um efeito.

## Erros comuns
Tela branca; halo constante em volta do personagem; luz sem forma (mancha de glow); buff parecido com aviso de ataque inimigo (o buff sobe e é fino; o aviso é chão cheio e vermelho); estrela de muitas pontas girando.

## Combinações
- Radiant Flash: ponto + anel fechando na mão (0,1 s) → `Beam` curta → `light_flash` no alvo → nos aliados, anel fino no chão + pontos subindo (buff de velocidade).
- Marca de luz: `light_flash` pequeno + anel que persiste e encolhe até o fim do efeito.

Asset: `assets/VfxLibrary` → `light_flash`.
