# Lightning (`LightningStudy`) — desempenho: diagnóstico e otimização técnica

**Status (2026-11-17)**: otimização técnica feita na `gameplay`; **custo real não medido de novo**.
- Não é reconstrução artística: as 8 texturas, o gerador, as intensidades e o tempo são os mesmos.
- Uma descarga perto e sozinha desenha exatamente as mesmas `Beam`s de antes (teste do harness).
- Todo número de tempo vem do Studio. O harness conta instâncias (lógica), nunca milissegundos.

## 1. O que o Studio mediu (dono, `MYEVfxSuite`, antes)
| Etapa | p95 | FPS mín. | Pico de `Beam`s | Instâncias |
|---|---|---|---|---|
| C ×5 High | 20,9 ms | — | 1824 | — |
| C ×20 High | 79,7 ms | 7 | 7069 | 21847 |
| C ×20 Low | 20,1 ms | — | 1775 | — |
| C ×50 High | 300,6 ms | 3 | 17177 | 53131 |
| Mistura ×15 High | 40 ms | — | — | — |

## 2. Por que tantas `Beam`s (a estimativa de 132 por descarga estava errada)
A contagem do harness, com sorteio real e com o alvo e o chão atingidos como no palco, **reproduz o Studio**:

| Etapa | `Beam`s (harness / Studio) | Instâncias (harness / Studio) |
|---|---|---|
| C ×20 High | 7128 / 7069 | 21664 / 21847 |
| C ×50 High | 17735 / 17177 | 53905 / 53131 |

As causas, separadas:

| Grandeza | Antes | Causa |
|---|---|---|
| **Sobreposição temporal** | até **40 descargas vivas** no ×20 | o Suite repete a cada 1 s; o efeito dura 1,77 s, então duas ondas convivem |
| **Beams alocadas** por descarga | ~180 (184–202 no pico) | cada descarga guardava o seu pico até o fim, mesmo nos resíduos, quando usa ~14 |
| **Beams habilitadas** | ~89 por descarga viva (3551 no ×20) | a onda velha está nos resíduos enquanto a nova está nos pulsos |
| **Simultâneas de verdade** | metade das alocadas | o resto estava desligado, mas existia |
| **Attachments** | 2 por `Beam` (14336 no ×20) | cada segmento tinha os seus dois, a faixa e o núcleo também |
| **Outros objetos** | ~14 por descarga | `Part`, 2 `Attachment`s fixos, 2 flipbooks (4 imagens), 2 brilhos, 2 luzes, faíscas |
| **Criação** | 32175 `Beam`s + ~64000 `Attachment`s criadas e destruídas em 8 s (×20) | nada passava de uma descarga para a outra; tudo nascia no quadro do primeiro pulso |
| **Atualização** | ~200 escritas de propriedade por desenho; todas as camadas reescritas a cada quadro | mesmo nos quadros segurados no 2 |
| **Renderização** | não visível pelo Lua | `Beam`s acesas × sobreposição de transparência; 40 `PointLight`s |

A estimativa de 132 vinha do `Random` falso do harness (repete a mesma sequência), sem chão e sem alvo atingido.

## 3. O que mudou (`src/client/Vfx/Effects/LightningStudy/`)
1. **Attachments compartilhados** (`Pool.luau`).
   - A faixa e o núcleo de um segmento usam os mesmos dois.
   - Juntas que viram menos de 20° (`JOINT_SHARE_ANGLE`) usam um só, sem a extensão de junta. Os ombros dos nós são colineares.
   - Juntas fortes continuam com a extensão que fecha a virada.
2. **Camadas com cache.**
   - Cada parte é uma camada reescrita só quando o conteúdo muda: carga, nó, canal, arcos pequenos, superfície, chão, resíduos.
   - Quadro segurado = zero escritas. Toda escrita compara com o valor anterior.
3. **Sem sobra dentro da descarga.** Uma camada que encolhe ou some devolve `Beam`s e `Attachment`s à lista livre da descarga.
4. **Reserva comum entre descargas** (`Pool.shared`).
   - Passados os pulsos, e se houver outra descarga rodando, as instâncias ociosas saem do palco (`Parent = nil`) e vão para uma reserva.
   - A próxima descarga as retoma antes de criar novas.
   - Esvaziada (`Destroy`) quando a última termina; teto de 4000 de cada tipo.
   - Desligável: `configure({ sharedReserve = false })`.
5. **Criação espalhada pela carga.** Os três desenhos são feitos nos quadros 1–3; as instâncias que os pulsos vão usar são criadas (ou retomadas) nos quadros 4–9, e não no quadro do primeiro pulso.
6. **Um driver só.**
   - Uma conexão de `Heartbeat` para todas as descargas, que as ordena por prioridade a cada 6 heartbeats.
   - Prioridade: a do próprio jogador primeiro, depois a mais perto da câmera.
7. **LOD pelo tamanho na tela.**
   - Largura da faixa em pixels no ponto mais perto da câmera: ≥ 6 px detalhe 3, ≥ 3 px detalhe 2, ≥ 1,5 px detalhe 1, menos que isso detalhe 0.
   - Para C a 1080p, o detalhe 3 vai até ~72 studs.
8. **Orçamento pela quantidade.**
   - Posição 1–3 na prioridade: detalhe 3. Até 8: detalhe 2. Até 16: detalhe 1. O resto: detalhe 0.
   - Só as 4 primeiras acendem `PointLight`s.
   - Detalhe final = o menor entre tamanho e prioridade, sempre limitado também pela qualidade do aparelho.
9. **Atualização adaptativa.**
   - Arcos pequenos a cada quadro nos detalhes 3 e 2, a cada 2 nos detalhes 1 e 0.
   - Passados 3 ms de Lua num heartbeat (`UPDATE_BUDGET_MS`), descargas além das 3 primeiras desenham no heartbeat seguinte, nunca mais que um.
   - As faíscas de um quadro pulado não se perdem.

**Detalhes** (`Settings.DETAIL`). O detalhe 3 é tudo o que High desenhava. Isto não é "High vira Low": canal, nós, núcleo do canal, carga e impacto ficam em todos.

| | 3 | 2 | 1 | 0 |
|---|---|---|---|---|
| arcos pequenos | 100% | 60% | 35%, no 2 | nenhum |
| secundárias / pernas | 3 / 2 | 2 / 1 | 2 / 0 | 1 / 0 |
| arcos na superfície / no chão | 4 / 3 | 3 / 2 | 2 / 1 | 1 / 0 |
| núcleo branco nos arcos finos | sim | sim | não | não |
| ombros dos nós | sim | sim | sim | não |

`configure({ lod = false })` desliga LOD, orçamento e adiamento: tudo em detalhe 3, para comparar no mesmo Studio.

## 4. Contagens antes × depois (harness, mesmos cenários do Suite; **não é tempo**)
Sorteio real, alvo e chão atingidos, câmera de gameplay atrás do palco. "Depois" com tudo ligado; a coluna `lod=false` só tem as mudanças estruturais (1–6).

| Etapa | `Beam`s alocadas | `Beam`s acesas | `Attachment`s | Instâncias | `Beam`s criadas em 8 s |
|---|---|---|---|---|---|
| C ×1 High, antes → depois | 184 → 184 | 184 → 184 | 370 → 159 | 559 → 348 | — |
| C ×5 High | 1787 → 796 | 904 → 796 | 3594 → 698 | 5431 → 1515 | 7976 → 796 |
| C ×20 High (`lod=false`) | 7128 → 3628 | 3551 → 3551 | 14336 → 3218 | 21664 → 6940 | 32175 → 3628 |
| **C ×20 High** | 7128 → **1877** | 3551 → **1827** | 14336 → 1925 | 21664 → **3902** | 32175 → 1877 |
| C ×20 Low | 1794 → 763 | 878 → 731 | 3668 → 976 | 5582 → 1848 | 8058 → 763 |
| **C ×50 High** | 17735 → **2513** | 8760 → **2444** | 35670 → 2777 | 53905 → **5540** | 62237 → 2513 |

- Fora do palco ficam até ~3800 instâncias ociosas na reserva (×20): memória, não desenho. Aparecem em `reused=… (reserve peak …)`.
- Escritas por desenho: ~200 sozinho (o mesmo de antes, porque os arcos pequenos são redesenhados a cada quadro), ~80 no ×20, ~50 no ×50.

## 5. Medir de novo no Studio (a validação que conta)
Mesmo palco e mesmos passos do Suite, na pasta `MakeYourEnemy-Integration` depois que esta branch entrar lá (`docs/VFX_LAB.md` seção 13):
1. `Su.run("stress")` e `Su.run("heavy")`: comparar as linhas `[VFXSUITE]` de C ×5, ×20 High, ×20 Low e ×50 com a seção 1.
2. Mesma sessão, para separar o ganho estrutural do LOD:
   - `LS.configure({ lod = false })` e repetir "C ×20 High";
   - depois `LS.configure({ sharedReserve = false })` (com `lod = false`) e repetir;
   - voltar com `LS.reset()`.
3. Para cada etapa, a linha `LIGHTNING_STUDY_COST` do Output:

   | Campo | O que é |
   |---|---|
   | `peakActive` | sobreposição temporal |
   | `beamsAllocatedPeak` / `beamsEnabledPeak` | alocadas / desenhadas ao mesmo tempo |
   | `attachmentsPeak`, `instancesPeak` | instâncias no palco |
   | `perDischargeMax` | o máximo de uma descarga |
   | `created` (e o tempo) / `reused` | custo de criação / reaproveitamento |
   | `drawMs` | um desenho |
   | `luaMsPerHeartbeat` (p95 e máx.) | Lua de todas as descargas num heartbeat |
   | `writesPerDrawing` | escritas de propriedade |
   | `deferred` | desenhos adiados |
   | `detail` | quantos desenhos em cada detalhe |

4. **Render** = tempo de quadro do relatório (p95) menos `luaMsPerHeartbeat`. Para ver onde vai, MicroProfiler (Ctrl+F6) durante "C ×20 High".
5. **Arte**:
   - `L.play("LightningStudy/C")` sozinho, perto, tem que ser igual ao de antes;
   - num ×20, as 3 mais perto também;
   - as distantes podem perder arcos pequenos, núcleo nos arcos finos e pernas.

## 6. Assets
- **`ASSET_LOAD_FAILED`, id `93221227516410`.** A sessão Content conferiu (2026-11-17) que é a `LightningStudyCrackle` correta: imagem, criador = dono, moderação concluída. O erro do Output ("No asset content representation found…") indica disponibilidade logo depois do upload, não id errado. **A confirmar** repetindo o teste.
- **Correção do relatório do lab** (uma linha por asset com a chave), feita pela Content na `integration`. Nada de Lightning mudou por isso.
- **Nenhuma textura nova**: as 8 publicadas servem.

## 7. Riscos e o que o harness não prova
- **Tempo**: nada (relógio virtual). O adiamento por orçamento só foi exercitado forçando o orçamento a −1.
- **Reparentar**: mudar o `Parent` de `Beam`s ao passar para a reserva tem custo na engine. Se `created` cair e o p95 não, comparar com `sharedReserve = false`.
- **Juntas compartilhadas**: abaixo de 20° não há extensão. Conferir no "Juntas e emendas" do `LAB_TEST.md` (`camera = "Side"`, `timeScale = 0.25`).
- **LOD**: o limiar em pixels usa `ViewportSize` e `FieldOfView` da câmera; em telas pequenas (celular), o detalhe cai mais cedo, de propósito.

## 8. Remedição no Studio (dono, 2026-11-17, `integration`, todas as otimizações)
Encerrada como satisfatória pelo dono.

| Etapa | Antes: p95 / máx. (ms), fps mín., Beams no pico | Depois: p95 / máx. (ms), fps mín., Beams no pico | Lua p95 (driver) |
|---|---|---|---|
| C ×5 High | 20,9 / 64,8, 15, 1824 | 18,0 / 19,0, 53, 799 | 3,95 ms |
| C ×20 High | 79,7 / 144,5, 7, 7069 | 18,9 / 53,9, 19, 1847 | 8,50 ms |
| C ×20 Low | 20,1 / 64,8, 15, 1775 | 18,1 / 19,1, 52, 725 | 4,90 ms |
| C ×50 High | 300,6 / 340,7, 3, 17177 | 32,2 / 58,3, 17, 2554 | 19,90 ms |

- As colunas Antes / Depois mostram o tempo total de quadro medido pelo lab, as instâncias e a sobra. A sobra foi 0
  em todas as etapas.
- "Lua p95" é o driver da Lightning, medido pelo estudo.
- O resto do quadro (renderização, física, outros scripts, motor) não é medido pelo Lua. A diferença entre quadro e
  Lua é só uma indicação.
- A comparação com e sem LOD e reserva (`Su.run("lightning")`) não foi rodada; o dono encerrou a etapa sem ela.
- O aviso de carregamento de `LightningStudyCrackle` (seção 6) não voltou a aparecer.
