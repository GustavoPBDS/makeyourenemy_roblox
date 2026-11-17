# Light

Elemento do jogo: Light (ataques rápidos, buffs para o jogador e aliados).
**Aberto de fato**: 2026-11-16, folha LD-01 e Yoshida p. 212 (Y-L05, feixe); 2026-11-17, folhas LD-03 e LD-05 (Fern) e Yoshida p. 196 (Y-L03), p. 215 (Y-L05, A-9/A-10) e p. 250 (Y-L08). **Só texto**: guia Light, notas de LD-06, LD-11, LD-16. **Não aberto**: Y-L04, resto de Y-L05–08; Re:Zero (L03) sem folha.

## O que só a luz faz
**Geometria exata**: retas finas, anéis, cruzes de quatro pontas. É o estilo mais rápido e mais limpo: acende, marca, apaga. Não tem massa, não ferve, não suja.

## Observado
- Foco de conjuração: anel claro concêntrico, nítido. `[FOLHA LD-01]`
- Feixe: reta estreita com núcleo branco e queda azul para as bordas, atravessando o quadro; mais grosso perto da origem. `[FOLHA LD-01]`
- Impacto: cruzes de quatro pontas com raios longos e finos; depois uma cúpula clara com espinhos de luz saindo do chão. `[FOLHA LD-01]`
- Um quadro inteiro branco aparece na referência (não reproduzir). `[FOLHA LD-01]`
- O feixe começa como um ponto e, em seguida, como uma bola em voo rápido de lado: cabeça com cauda riscada, que estica até virar o feixe. `[LIVRO p.212]`
- Linhas finas e curvas convergindo para o ponto de conjuração; feixes largos, chapados, de borda nítida; anel de pontos no impacto; dissipação em formas pálidas grandes com pontos. `[FOLHA LD-03]` `[FOLHA LD-05]`
- O brilho de lâmina é desenhado na diagonal, como fita enrolada. `[LIVRO p.196]`
- O feixe acaba em traços curtos e esparsos, depois vazio (não esmaece inteiro). `[LIVRO p.215]`
- Luz como zonas amarelas chapadas limitadas por linha. `[LIVRO p.250]`
- Com emissão 0,4, o contorno âmbar some sobre piso claro e tudo lava para branco; à noite o dourado lê bem. `[RENDER assets/Light/preview]`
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
- Feixe: `Beam` com `Width0 > Width1`, textura de núcleo + borda (`LightEmission` ≤ 0,2 no kit, ver limites), vida de 0,15 a 0,25 s com `Transparency` fechando; começa por uma partícula-cometa que percorre o trajeto no primeiro desenho.
- Clarão de impacto: flipbook `OneShot` (`light_flash`), voltado para a câmera, sem rotação aleatória (a cruz fica de pé).
- Buff: anel fino no chão (plano com textura) + 4 a 6 pontos subindo + `Highlight` dourado fraco no aliado; entrada e saída animadas.
- Limites: sobre piso claro o aditivo some: usar a textura assada com contorno âmbar e `LightEmission` ≤ 0,5 de dia. Nada de `ColorCorrection`/bloom de tela para um efeito.

- Kit (`Vfx/Light`, estudo V1, `[INF]`, não visto no Studio):
  - raios = fitas afiladas do `Wind/WindRibbon` com `LightRay`;
  - feixe = a mesma fita com `LightBeam`, com os nós viajando por `TextureSpeed`, mais 2 hélices curtas e pulsos de anel;
  - anel desenhado = arco com 50° abertos;
  - luz residual = uma `PointLight` por play (4 vivas no máximo, nenhuma em Low), descendo em degraus, nunca uma textura de glow;
  - centelhas = `IceGlint` amarelo-pálido, sem rotação.

## Erros comuns
Tela branca; halo constante em volta do personagem; luz sem forma (mancha de glow); buff parecido com aviso de ataque inimigo (o buff sobe e é fino; o aviso é chão cheio e vermelho); estrela de muitas pontas girando.

## Combinações
- Radiant Flash: ponto + anel fechando na mão (0,1 s) → `Beam` curta → `light_flash` no alvo → nos aliados, anel fino no chão + pontos subindo (buff de velocidade).
- Marca de luz: `light_flash` pequeno + anel que persiste e encolhe até o fim do efeito.

Assets: `assets/VfxLibrary` → `light_flash`; estudo V1 → `assets/Light/publish` (`docs/art-production/light/STUDY_V1.md`).
