# Yoshida — índice de consulta seletiva
Fonte: 吉田流！アニメエフェクト作画, Toru Yoshida (prefácio datado de dezembro de 2016). PDF fornecido pelo dono: 322 páginas físicas, digitalizado sem texto pesquisável útil. Capa p. 1, sumário p. 5–6, colofão p. 321, contracapa p. 322. Numeração física (base 1) = número impresso + 1 nas páginas verificadas; confira no leitor. O prefácio possui uma área obscurecida. Índice baseado no sumário, inspeção visual das seções e folhas de contato de todas as páginas; não é tradução integral das anotações japonesas.

## Localização e uso
- Preferência: variável `MYE_YOSHIDA_PDF` apontando para o arquivo local; alternativa: `Books/Yoshida-Drawing-Anime-Effects.pdf` dentro da ArtLibrary. Não copiar o PDF ao Git nem redistribuir páginas ou desenhos. O PDF original fica separado do pacote e é consultado sob autorização do dono.
- PDF fornecido: SHA-256 `ba44f069d2fcae95283bfad3670c69a77e26e32cbb91c1be06cd5d52222a9bc0`. Número de páginas e hash servem para identificar a edição, não autenticar direitos ou completude editorial. Se a edição divergir, revalidar o mapa antes de confiar nas páginas.
- Consultar [adaptações](YOSHIDA_APPLICATION.md) primeiro; selecionar apenas páginas para resolver dúvidas concretas. Use ferramentas visuais existentes, não dependa de extração de texto. Sem acesso à página, registrar `índice/guia apenas`, nunca afirmar leitura da fonte.
- Na consulta inicial, selecione 2–4 páginas físicas (idealmente cabeçalho/timing + formas sucessivas). Se precisar verificar outra fase, abra mais 2–4 com justificativa. Não carregue toda a obra por habilidade. Para tabelas, confirmar escala e unidade na p. 4 antes de converter; não interpretar colunas como minutos de gameplay.

## Como ler as folhas de timing (Y-TIME, p. 4 — aberta e conferida em 2026-11-15)
Legenda da própria página, em resumo: a tabela mostra quando cada desenho-chave e cada intermediário entra.
- **Unidade**: 1 segundo = 24 quadros (`コマ`). A linha `秒` conta segundos; os rótulos impressos "1min" e "2min" significam **1º e 2º segundo** (a legenda diz "1秒目、2秒目"), não minutos. Cada bloco tem 24 colunas.
- Linhas `原画 A`, `B`…: camadas de desenho-chave. O número numa célula é o desenho-chave que entra naquele quadro (o mesmo número aparece no canto inferior esquerdo do desenho, ex.: "A-2").
- `—` o desenho anterior continua (hold). `●` intermediário (`中割`) entre dois desenhos-chave. `×` fim do desenho / nada desenhado. Área cinza: fora do exercício.
- "No 1 / no 2 / no 3" (`1コマ / 2コマ / 3コマ`): cada desenho fica 1, 2 ou 3 quadros = **24, 12 ou 8 desenhos por segundo**. O autor trata "no 2" (12 por segundo) como o básico e escolhe 1 ou 3 pela intenção da cena (texto de Y-F04, p. 21).
- Conversão para o jogo (adaptação nossa, não está no livro): `FlipbookFramerate` 12 = "no 2", 8 = "no 3", 24 = "no 1"; um ciclo de 3 desenhos dura 0,375 s / 0,25 s / 0,125 s. Isso é ritmo de **desenho**, nunca tempo de gameplay: `castTime`, voo e dano continuam vindo do servidor.

## Mapa de capítulos (páginas físicas do PDF)
| Capítulo | Páginas | Temas |
|---|---:|---|
| Flame | 7–85 | Chamas e magia de fogo |
| Water | 86–138 | Água e magia aquática |
| Wind | 139–184 | Correntes de ar e magia |
| Light | 185–259 | Relâmpago, brilho de espada, feixes e magia |
| Smoke & Others | 260–320 | Fumaça, explosão, propulsão e fragmentação |

## Índice por situação (intervalos físicos inclusivos)
| ID local | Páginas | Assunto | Estilos MYE sugeridos |
|---|---:|---|---|
| Y-TIME | 4 | Leitura de folha de timing | todos |
| Y-F01 | 8–11 | Fundamentos da chama, deformação e separação | Fire |
| Y-F02 | 12–15 | Chama de vela e extinção | Fire |
| Y-F03 | 16–20 | Ignição de fósforo | Fire |
| Y-F04 | 21–22 | Bola de fogo, ciclos | Fire |
| Y-F05 | 23–26 | Fogueira | Fire |
| Y-F06 | 27–36 | Ignição até extinção | Fire |
| Y-F07 | 37–40 | Mar de fogo, grupos em fases distintas | Fire |
| Y-F08 | 41–50 | Erupção, ejeção e fluxo | Lava (analogia Earth) |
| Y-F09 | 51–60 | Dragão cuspindo fogo, perfil | Fire |
| Y-F10 | 61–72 | Dragão cuspindo fogo, frente | Fire |
| Y-F11 | 73–85 | Magia de fogo | Fire |
| Y-W01 | 87 | Fundamentos da água | Water |
| Y-W02 | 88–93 | Água derramada em copo | Water |
| Y-W03 | 94–97 | Cascata | Water |
| Y-W04 | 98–109 | Entrada de corpo na água, respingos | Water |
| Y-W05 | 110–114 | Pedra quicando na superfície | Water |
| Y-W06 | 115–119 | Corrida em poça | Water |
| Y-W07 | 120–124 | Saída da água | Water |
| Y-W08 | 125–138 | Magia aquática | Water |
| Y-A01 | 140–142 | Fundamentos do vento | Wind |
| Y-A02 | 143–148 | Folha ao vento | Wind |
| Y-A03 | 149–153 | Vento de helicóptero | Wind |
| Y-A04 | 154–165 | Nevasca (movimento de vento) | Wind, Ice (analogia) |
| Y-A05 | 166–173 | Redemoinho | Wind |
| Y-A06 | 174–184 | Magia de vento | Wind |
| Y-L01 | 186 | Fundamentos de luz | Light, Lightning |
| Y-L02 | 187–193 | Relâmpago | Lightning |
| Y-L03 | 194–203 | Brilho de lâmina | Light, cortes transversais |
| Y-L04 | 204–210 | Efeito de golpe de espada | Light, Wind, cortes transversais |
| Y-L05 | 211–225 | Feixes | Light |
| Y-L06 | 226–230 | Disparo de feixe lateral | Light |
| Y-L07 | 231–247 | Disparo de feixe frontal | Light |
| Y-L08 | 248–259 | Magia de luz | Light |
| Y-S01 | 261 | Fundamentos de fumaça | transversal |
| Y-S02 | 262–264 | Vapor de copo | transversal |
| Y-S03 | 265–275 | Fumaça de explosão | Fire, Earth, outros quando justificável |
| Y-S04 | 276–281 | Ejeção/propulsão | transversal |
| Y-S05 | 282–287 | Gases de escape | transversal |
| Y-S06 | 288–290 | Disparo de bazuca | transversal |
| Y-S07 | 291–302 | Disparo de míssil | transversal |
| Y-S08 | 303–311 | Fragmentação de vidro | Ice/Earth (analogia, não técnica específica de gelo/rocha) |
| Y-S09 | 312–320 | Ruptura de balão | transversal |

Os IDs Y-* são índices locais desta skill e não IDs do INDEX.json V7. Não confundir capítulos do autor com taxonomia MYE: Lightning continua Fire, Lava continua Earth. Não existe capítulo dedicado a gelo, terra ou escuridão; nesses estilos a ArtLibrary V7 é a fonte visual principal. O livro não estabelece implementação Roblox, som ou valores de performance.
