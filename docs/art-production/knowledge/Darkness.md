# Darkness

Elemento do jogo: Darkness (debuffs, ataques dimensionais e espaciais).
**Aberto de fato em 2026-11-16**: folha LD-08. **Só texto**: guia Darkness, notas de LD-15, LD-17, DK-01, DK-03, DK-04. **Livro**: não há capítulo de escuridão. **Não aberto**: folhas DK.

## O que só a escuridão faz
É o único estilo que se desenha **tirando luz**. Massas pretas de borda rasgada que só existem por contraste: precisam de uma orla ou de um fundo que as recorte. Move-se devagar, com pausa, e puxa em vez de empurrar.

## Observado
- Manchas e silhuetas pretas irregulares, como tinta, sobre um campo de uma única cor saturada; muitas partículas pretas pequenas suspensas. `[FOLHA LD-08]`
- Bordas rasgadas, com filamentos e respingos; nenhuma forma geométrica. `[FOLHA LD-08]`
- Alternância de quadros quase totalmente escuros com quadros de alto contraste. `[FOLHA LD-08]`
- Massa escura difusa que reduz a visibilidade num corredor; pontos escuros cercados por traços claros. `[NOTA DK-01, LD-17]`
- Evoluções do guia: Black Mist = pulso → expansão turbulenta → zona persistente. Abyssal Gaze = trinca no céu → olho → sucção vertical → colapso → explosão → resíduos. `[NOTA guia]`

## Decisões para o jogo (`[INF]`)
- **Silhueta**: mancha orgânica de contorno rasgado: lóbulos gordos que terminam em filamentos finos e gotas soltas; assimétrica, sempre.
- **Tons**: preto azulado no corpo, violeta escuro como segundo tom interno (pouco), e uma **orla fina violeta claro** por fora. A orla é obrigatória: sem ela o preto some em mapa escuro; em mapa claro o próprio preto recorta.
- **Movimento**: lento e pesado, com pausa antes de agir; partículas **convergem** para a massa (o contrário de fogo e terra, que jogam para fora).
- **Ritmo**: 8 por segundo ("no 3") no estado; o colapso e a explosão em 24.
- **Antecipação / impacto / dissipação**: a luz local cai → trinca ou mancha abre → massa cresce por lóbulos → suga → colapsa num ponto → solta resíduos que caem para dentro, não para fora.
- **Partículas**: grãos pretos pequenos flutuando e sendo puxados; nada brilha, exceto a orla.
- **Massa**: densa no centro, rasgada na borda; nunca um degradê liso.

## Implementação no Roblox
- Massa: flipbook em `Loop` (`dark_blot`) com `LightEmission` 0 (preto de verdade só existe sem aditivo) e `ZOffset` à frente; ou mesh preta com orla em segunda camada.
- Zona persistente (Black Mist): 4 a 8 partículas grandes de `dark_blot` girando devagar + grãos convergindo; a cegueira e a lentidão são estado do servidor, com efeito de tela **só no cliente afetado**.
- Fenda no céu (Abyssal Gaze): mesh ou plano com textura de trinca irregular, acima do alvo; sucção por partículas com velocidade para cima e `Beam`s finas verticais.
- Limites: não há distorção de espaço em shader; simular com linhas convergentes e escala. Escurecer a tela de todos os jogadores é proibido pelo design; qualquer `ColorCorrection` é local e curta.

## Erros comuns
Esfera roxa gigante; véu que cega aliados; fumaça cinza (isso é poeira); preto sem orla em mapa escuro; brilho neon roxo (vira Light roxa); puxar só na horizontal ou cegar em Abyssal Gaze.

## Combinações
- Black Mist: pulso curto de orla violeta → `dark_blot` expandindo em lóbulos → zona de manchas lentas + grãos convergindo.
- Abyssal Gaze: trinca irregular no céu → olho original → `Beam`s e grãos subindo (sucção vertical, inclusive bosses) → colapso num ponto → explosão com `shock_burst` escuro e resíduos caindo para dentro. Sem cegueira.

Asset: `assets/VfxLibrary` → `dark_blot`.
