# Yoshida — princípios visuais e aplicação original MYE
Leia com YOSHIDA_INDEX.md. As observações abaixo são sínteses da inspeção dos desenhos e sequências, não tradução completa nem regras universais do autor. As propostas Roblox são adaptações do projeto, não instruções do livro. Nenhum desenho do livro deve ser usado diretamente como textura.

## Princípios de produção
- Silhueta primeiro: avaliar forma principal sem glow e sem partículas; volumes secundários devem reforçar a direção. Em Y-F01 (PDF 9–11) a chama muda de massa, estreita e separa partes. Não resolver movimento apenas com escala da mesma esfera.
- Continuidade: sequência tem formas relacionadas; restos desprendidos continuam sua trajetória. Y-F06 (27–36) mostra crescimento, variação e desaparecimento. Em Roblox, usar texturas originais em flipbook, meshes de poses distintas, ou combinação justificada; tween de transparência sozinho não recria deformação.
- Ritmo: use poses-chave e espaçamento variável; Y-TIME (4) e as tabelas dos exercícios vinculam desenho e tempo. Mapear para eventos reais da habilidade, sem importar duração de animação do papel. Não alterar markers/tempo de dano para acomodar VFX.
- Profundidade: comparar vistas lateral/frontal (Y-F09/Y-F10, Y-L06/Y-L07), testar câmera real de gameplay e vista lateral; perspectiva pode exigir soluções diferentes de uma ilustração 2D.
- Camadas: separar massa principal, detalhes desprendidos e resíduo quando adequados. Variar fase e escala; Y-F07 (37–40) mostra grupos de chama com fases permutadas. Não tornar todo efeito uma coleção de anéis, orbes e faíscas.

## Aplicações por estilo (heurísticas originais)
| Estilo | Observação de fonte / vínculo | Tradução Roblox a testar | Rejeitar |
|---|---|---|---|
| Fire | Y-F01, Y-F04, Y-F06: massa irregular, regiões internas que mudam, partes desprendidas | núcleo/volume legível, flipbook original de silhuetas e bordas, brasas coerentes com fluxo; reduzir massa ao terminar | esfera neon estática com emitters aleatórios |
| Lightning | Y-L01–02: trajetória angulada/ramificada, mudança entre desenhos | poucos segmentos e ramificações hierárquicas, descarga curta, contraste local; Beam ou mesh segmentada após teste | ruído de zig-zag uniforme permanente e flash excessivo |
| Water | Y-W02, Y-W04, Y-W08: fluxo conectado, massa de respingo e gotas separadas | mesh/ribbon/flipbook de fluxo, gotas direcionadas e reação de superfície; manter leitura de líquido | fumaça azul ou polvilhado de partículas sem massa |
| Ice | Y-S08 e Y-A04 são analogias de fragmentação e neve; identidade vem da V7 | crescimento de massa cristalina, fratura e estilhaços originais; respeitar comportamento aprovado | copiar fratura de vidro como se fosse regra de gelo |
| Earth | Y-S03/Y-S08: expansão e fragmentação como analogias; usar V7 para rocha | geometrias angulares, distribuição de massa, fragmentos maiores com peso aparente e poeira subordinada | chuva de cubos idênticos, explosão de fogo sem justificativa |
| Lava | Y-F08: ejeção vertical e fluxo pelo relevo | separar jato, fluxo viscoso e crosta/resíduo, respeitar terreno | água recolorida de laranja |
| Wind | Y-A01, Y-A05–06: linhas curvas/direcionais, rotação e deslocamento | arcos finos com largura variável e detalhes seguindo força; preserve espaço negativo | esfera opaca que esconde o jogador |
| Light | Y-L03–08: brilho de lâmina, feixe com perfil e sequência de expansão | núcleo claro, contorno preciso, envelope direcional e dissipação; limitar bloom | tela branca prolongada, luz sem forma |
| Darkness | Sem capítulo específico; usar V7 e aplicar ritmo/contraste como adaptação transversal | bordas, ausência de luz aparente, pressão, distorção simulada somente se suportada; contraste legível | simples esfera preta ou pós-processamento global indiscriminado |

## Exemplo de planejamento: Fireball (não é autorização de build)
1. Abrir Y-F04 (21–22) para forma e variação interna; Y-F06 (29–30, 33–34 se necessário) para nascimento/dissipação. Anotar qual desenho foi visto e o que se observou, não copiar o desenho.
2. Escolher 2–3 folhas V7 de fogo relevantes ao lançamento e impacto. Comparar com Fireball V1 real, não com memória do efeito.
3. Definir massa dominante irregular, regiões quentes internas e fragmentação dirigida. Propor sequência original de silhuetas e rastro direcional apenas se o jogo pediu projétil. Determinar timing com eventos reais.
4. Escolher meios disponíveis no projeto (flipbook original, mesh, trail, partículas de apoio). Se não houver asset, especificar e marcar bloqueio; não inventar ID nem aceitar esfera genérica como final.
5. Teste: silhueta sem pós-processamento, frame de contato, percurso, resíduo, múltiplos casts, distâncias reais e qualidade reduzida. Comparar antes/depois. Não afirmar melhoria sem captura ou teste.

## Evidência no brief
`Y-ID | página física | desenho/fase | observação | adaptação proposta | status: aberto / índice apenas`. Abertura de página não prova leitura de todos os textos nem fluidez; timing deve ser verificado por sequência ou vídeo. O livro não substitui referências V7 nem aprovação do dono. Todos os tempos, budgets e escolhas de runtime são decisões de engenharia a validar no projeto.
