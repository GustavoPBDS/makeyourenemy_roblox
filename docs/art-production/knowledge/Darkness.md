# Darkness

Elemento do jogo: Darkness (debuffs, ataques dimensionais e espaciais).
**Aberto de fato**: folha LD-08 (2026-11-16); folhas DK-01, DK-02, DK-03 e Yoshida p.261 (2026-11-17, `darkness/STUDY_V1.md`). **Só texto**: guia Darkness, notas de LD-15, LD-17, DK-04. **Livro**: não há capítulo de escuridão (p.261 é o ciclo lento genérico). **Não aberto**: DK-04.

## O que só a escuridão faz
É o único estilo que se desenha **tirando luz**. Massas pretas de borda rasgada que só existem por contraste: precisam de uma orla ou de um fundo que as recorte. Move-se devagar, com pausa, e puxa em vez de empurrar.

## Observado
- Manchas e silhuetas pretas irregulares, como tinta, sobre um campo de uma única cor saturada; muitas partículas pretas pequenas suspensas. `[FOLHA LD-08]`
- Bordas rasgadas, com filamentos e respingos; nenhuma forma geométrica. `[FOLHA LD-08]`
- Alternância de quadros quase totalmente escuros com quadros de alto contraste. `[FOLHA LD-08]`
- Massa escura difusa que reduz a visibilidade num corredor; pontos escuros cercados por traços claros. `[NOTA DK-01, LD-17]`
- O escuro das cenas é tom baixo azul-petróleo dessaturado, não roxo: a cena inteira chega a cair para quase preto e as figuras somem nele. `[FOLHA DK-01, DK-03]`
- Silhuetas escuras lidas só por serem mais escuras que um fundo um pouco mais claro; o único brilho é um ponto pequeno e isolado. `[FOLHA DK-01]`
- Fragmentos claros soltos contra o escuro, depois espalhados pelo chão. `[FOLHA DK-02]`
- Planos gerais escuros alternados com closes iluminados; uma moldura escura irregular se fecha em volta do rosto. `[FOLHA DK-03]`
- Ciclo lento: 4 desenhos segurados 3 quadros cada (8 por segundo). `[LIVRO p.261]`
- Evoluções do guia: Black Mist = pulso → expansão turbulenta → zona persistente. Abyssal Gaze = trinca no céu → olho → sucção vertical → colapso → explosão → resíduos. `[NOTA guia]`

## Decisões para o jogo (`[INF]`)
- **Silhueta**: mancha orgânica de contorno rasgado: lóbulos gordos que terminam em filamentos finos e gotas soltas; assimétrica, sempre.
- **Tons**: preto azulado no corpo, violeta escuro como segundo tom interno (pouco), e uma **orla fina violeta claro** por fora. A orla é obrigatória: sem ela o preto some em mapa escuro; em mapa claro o próprio preto recorta.
- **Movimento**: lento e pesado, com pausa antes de agir; partículas **convergem** para a massa (o contrário de fogo e terra, que jogam para fora).
- **Ritmo**: 8 por segundo ("no 3") no estado; o colapso e a explosão em 24.
- **Antecipação / impacto / dissipação**: a luz local cai → trinca ou mancha abre → massa cresce por lóbulos → suga → colapsa num ponto → solta resíduos que caem para dentro, não para fora.
- **Partículas**: grãos pretos pequenos flutuando e sendo puxados; nada brilha, exceto a orla.
- **Massa**: densa no centro, rasgada na borda; nunca um degradê liso.
- **Violeta**: pedido do dono para o kit V1, não evidência das folhas DK (que são azul-petróleo); por isso violeta escuro e pouco saturado, com o brilho só na orla.
- **Pressão**: o escuro se fecha para dentro (juntar, absorver, retrair, partir em lóbulos que somem um a um); nada termina numa explosão que fica.

## Implementação no Roblox
- Massa (kit V1, Studio pendente): lóbulos num único canvas GUI em três camadas por `ZIndex` (células dilatadas = orla, corpo = faixa, erodidas = núcleo); a união lê como uma silhueta com orla só por fora. `BillboardGui` no ar, `SurfaceGui` numa peça fina alinhada à normal em superfície; `LightInfluence` 0. Como o canvas está sempre de frente, o arrasto dos lóbulos de trás se calcula no plano da tela. `[INF]`
- Tendão (kit V1): fita de Beams (`Wind/WindRibbon`) com textura de perfil só na largura (sem costura nas juntas); borda rasgada por largura por vértice segurada por desenho; onda percorrendo a espinha, nula na raiz. `[INF]`
- Absorção (kit V1): emissor em esfera com `ShapeInOut = Inward` e velocidade = raio/tempo: tudo chega ao centro junto. `[INF]`
- Alternativa sem GUI: flipbook em `Loop` (`dark_blot`) com `LightEmission` 0 (preto de verdade só existe sem aditivo) e `ZOffset` à frente; ou mesh preta com orla em segunda camada.
- Zona persistente (Black Mist): 4 a 8 partículas grandes de `dark_blot` girando devagar + grãos convergindo; a cegueira e a lentidão são estado do servidor, com efeito de tela **só no cliente afetado**.
- Fenda no céu (Abyssal Gaze): mesh ou plano com textura de trinca irregular, acima do alvo; sucção por partículas com velocidade para cima e `Beam`s finas verticais.
- Limites: não há distorção de espaço em shader; simular com linhas convergentes e escala. Escurecer a tela de todos os jogadores é proibido pelo design; qualquer `ColorCorrection` é local e curta.

## Erros comuns
Esfera roxa gigante; véu que cega aliados; fumaça cinza (isso é poeira); preto sem orla em mapa escuro; brilho neon roxo (vira Light roxa); puxar só na horizontal ou cegar em Abyssal Gaze.

## Combinações
- Black Mist: pulso curto de orla violeta → `dark_blot` expandindo em lóbulos → zona de manchas lentas + grãos convergindo.
- Abyssal Gaze: trinca irregular no céu → olho original → `Beam`s e grãos subindo (sucção vertical, inclusive bosses) → colapso num ponto → explosão com `shock_burst` escuro e resíduos caindo para dentro. Sem cegueira.

Asset: `assets/VfxLibrary` → `dark_blot`.
