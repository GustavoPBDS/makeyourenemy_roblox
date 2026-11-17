# Conhecimento artístico por estilo

O que as referências ensinam, já traduzido em decisões para o jogo. Uma sessão nova lê **só** o arquivo do estilo da tarefa (e o do elemento pai, para vertentes). Processo: `/mye-art-production` (`.claude/skills/mye-art-production/`). Regras do projeto e kit de VFX: `docs/ART_PIPELINE.md`.

| Estilo | Elemento do jogo | Arquivo | Estudo visual feito |
|---|---|---|---|
| Fire | Fire | `Fire.md` | livro p. 4, 21, 22; folhas FS-12, FS-13; clipe FS-12; gravação da V1 |
| Lightning | Fire (vertente) | `Lightning.md` | livro p. 186–193, 249–255; quadros consecutivos de LT-01, LT-02, LT-03, LT-04, LT-05, LT-06, LT-07, LT-08, LD-13; folhas LT-01..08, LD-13; demonstradores em `../lightning/` (iteração 2 atual) |
| Water | Water | `Water.md` | livro cap. 2 inteiro (p. 86–138) e p. 312–320; folhas KA-07, 09, 10, 11, 13, 15; clipes KA-13 e KA-11 em quadros consecutivos; demonstrador em `water/STUDY_V1.md` |
| Ice | Water (vertente) | `Ice.md` | folha KA-05 (o livro não trata de gelo) |
| Earth | Earth | `Earth.md` | livro p. 266; folha EL-02 |
| Lava | Earth (vertente) | `Lava.md` | folha EL-15 |
| Wind | Wind | `Wind.md` | livro p. 175; folha W-RAM-05 |
| Light | Light | `Light.md` | livro p. 212; folha LD-01 |
| Darkness | Darkness | `Darkness.md` | folha LD-08 (o livro não trata de escuridão) |

Fire foi estudado a fundo (é a prova de conceito). Os outros oito têm um primeiro estudo: uma folha e, quando existe, uma página do livro, mais os textos dos guias. O cabeçalho de cada arquivo lista o que foi aberto e o que **não** foi; quem for produzir uma skill do estilo deve abrir primeiro o que está em "Não aberto" e completar o arquivo.

Os elementos do jogo são seis. Lightning, Ice e Lava são linguagem visual de Fire, Water e Earth: nunca um sétimo elemento em config, dados ou interface.

## Marcas de evidência (obrigatórias em tudo que for escrito aqui)

Cada afirmação diz de onde vem. Sem marca, não entra.

| Marca | Significa | Vale como |
|---|---|---|
| `[LIVRO p.N]` | visto numa página do Yoshida realmente aberta (página física) | fato da referência |
| `[FOLHA ID]` | visto numa folha de frames da ArtLibrary realmente aberta | fato da referência: forma e encenação, **não** ritmo |
| `[CLIPE ID @t]` | medido em quadros consecutivos de um clipe (`scripts/clip_frames.py`) | fato da referência: ritmo |
| `[NOTA ID]` | texto de guia, índice ou REVIEW da biblioteca, não conferido visualmente | pista |
| `[INF]` | inferência ou adaptação nossa para o Roblox | hipótese a testar |
| `[RENDER]` | conferido num render ou mock-up gerado aqui | forma do asset, não aparência no jogo |
| `[HARNESS]` | coberto por teste automático | lógica do servidor |
| `[RBX]` | visto rodando no Roblox Studio, com os assets publicados carregados | validado |

Até 2026-11-15 **nada** tem `[RBX]`. A única gravação da Fireball V1 foi feita, ao que tudo indica, com as partículas padrão do Roblox (ids vazios em `Config/VfxAssets`): serve para escala na tela, enquadramento e tempo, não para julgar texturas.

## Como as referências devem ser lidas (conferido)

- **Folhas de frames da ArtLibrary**: 12 quadros espalhados por 3 a 7 s de clipe, ou seja, um quadro a cada 0,2 a 0,6 s. Células vizinhas **não** são desenhos consecutivos e muitas folhas atravessam cortes de câmera. Servem para vocabulário de formas, tons e encenação. Não provam ritmo, easing nem fluidez.
- **Ritmo**: medir em quadros consecutivos com `clip_frames.py`.
  - Os clipes são gravações de tela a 60 quadros por segundo de animação feita a 24: um desenho ocupa 2 a 3 quadros do clipe.
  - O marcador automático de "mudou / não mudou" é enganado pela compressão; contar olhando.
  - Primeiro mapear os planos (`--start 0 --frames 24 --step 60`, um quadro por segundo), depois extrair o trecho em que o efeito cabe inteiro.
- **Atenção**: até 2026-11-16 `clip_frames.py` mostrava só o **miolo** do vídeo, em resolução nativa (defeito corrigido). Estudos de clipe anteriores a essa data viam recortes centrais, não o quadro inteiro.
- **Forma em números**: `form_metrics.py` mede solidez, simetria, mudança entre desenhos, manchas internas e alongamento, igualmente na referência e nos nossos desenhos. Explicação e valores da referência do fogo: `GENERATION_2.md`, seção 7.
- **Livro**: 1 s = 24 quadros; "no 2" = 12 desenhos por segundo é o básico. Legenda completa em `references/YOSHIDA_INDEX.md` da skill (seção Y-TIME).
- As cores dos desenhos do livro são esquemáticas (rosa = massa, amarelo = região interna). Elas ensinam **onde** os tons ficam, não que cores usar.

## Ferramentas de estudo (todas em `.claude/skills/mye-art-production/scripts/`)

| Para | Comando |
|---|---|
| Achar referências (respeita as prioridades dos guias) | `python -I -X utf8 select_refs.py --style Fire --topic Fireball` |
| Notas de ids conhecidos | `python -I -X utf8 select_refs.py --ids FS-11,FS-12` |
| Abrir páginas do livro, uma imagem por página | `blender --background --python yoshida_pages.py -- --id Y-F04 --out <pasta temporária>` |
| Quadros consecutivos de um clipe | `blender --background --python clip_frames.py -- --id FS-12 --start 6.0 --frames 12 --step 4 --crop 0.2,0,0.62,0.62 --save-frames --out <pasta temporária>` |
| Medir a forma (referência × nossos desenhos) | `blender --background --python form_metrics.py -- --set ref <pasta dos quadros> --key notblue --set nosso <folha.png> --grid 4 --out <pasta temporária>` |

Saídas sempre numa pasta temporária da sessão (as ferramentas recusam gravar dentro do Git) e apagadas ao fim. Orçamento por rodada: guia do estilo + até 6 candidatos em texto + 2 a 4 folhas ou páginas abertas.

## Decisões que valem para todos os estilos

> As decisões 1 e 2 abaixo, do jeito que foram aplicadas na primeira geração de assets (formas chapadas com contorno, tons por recuo da mesma forma), deram em sprite vetorial e foram reprovadas pelo dono. Ler `docs/art-production/GENERATION_2.md` antes de desenhar qualquer massa: a referência é volume sem contorno, e um efeito direcional precisa funcionar na câmera de quem lança, não só de lado.

1. **Massa desenhada, não nuvem de partículas.** As referências são formas chapadas de 2 a 4 tons com borda nítida, poucas e grandes, que mudam muito de um desenho para o outro. O corpo principal de um efeito é um flipbook de desenhos (ou uma mesh), e as partículas ficam com o que é de fato miúdo: brasas, gotas, poeira. `[LIVRO p.22]` `[FOLHA FS-12]` `[INF]`
2. **Tons com matiz diferente são assados na textura.** Um `ParticleEmitter` tem um matiz só; amarelo dentro de vermelho não sai de textura branca tingida. Massas principais usam flipbook colorido (paleta aplicada na exportação); partículas secundárias continuam brancas, tingidas pelo efeito. `[INF]`
3. **Ritmo de desenho de 8 a 24 por segundo**, nunca interpolação lisa a 60. `FlipbookFramerate` 12 é o padrão; 24 para violência; 8 para peso. `[LIVRO p.4, p.21]` `[CLIPE FS-12 @5.7]`
4. **Ler contra o mapa real.** A arena da gravação é quase branca: efeito claro e aditivo some. De fora para dentro, do tom mais escuro e saturado para o mais claro. `[FOLHA fireball_v1/cast_b]` `[INF]`
5. **Um estilo não é outro estilo com outra cor.** Cada arquivo abre com o que só aquele estilo faz e termina com o que rejeitar.

Biblioteca de assets e como gerar novos: `assets/VfxLibrary/README.md`. Publicação e conferência de ids: `docs/ART_PIPELINE.md` seção 12.
