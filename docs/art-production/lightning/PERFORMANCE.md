# Lightning (`LightningStudy`) — desempenho: diagnóstico e otimização técnica

**Status (2026-11-17)**: otimização técnica feita na `gameplay` e **medida de novo no Studio pelo dono** (seção 8).
- **Ainda faltam**: os testes mistos e a avaliação artística final. Nenhuma otimização nova até lá.
- Não é reconstrução artística: as 8 texturas, o gerador, as intensidades e o tempo são os mesmos.
- Uma descarga perto e sozinha desenha exatamente as mesmas `Beam`s de antes (teste do harness).
- **Origem dos números**:
  - **Studio** (seções 1 e 8): os únicos de tempo.
  - **Harness** (seções 2 e 4): só contagens de instâncias (lógica), nunca milissegundos.
- Técnicas para reaproveitar em outras skills: seção 9.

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

## 8. Resultado medido no Studio (dono, 2026-11-17, depois da otimização)
**Origem**: `MYEVfxSuite` no Studio, com as 8 texturas carregadas (sem `ASSET_LOAD_FAILED`). Números do dono, não do harness.
A decomposição do C ×20 e o C ×50 vêm do `Su.run("lightning")`, executado pelo dono às 13h57 (integration com todas as
otimizações). Etapa encerrada como satisfatória pelo dono.

| Etapa | p95 antes → depois | Lua p95 (`luaMsPerHeartbeat`) | FPS mín. | `Beam`s antes → depois | Instâncias antes → depois |
|---|---|---|---|---|---|
| C ×20 High | 79,7 → **20,7 ms** | 10,27 ms | 7 → 22 | 7069 → 1865 | 21847 → 4021 |
| C ×50 High | 300,6 → **34 ms** | 20,89 ms | 3 → 18 | 17177 → 2570 | 53131 → 6054 |

No C ×50: pico de **100 descargas ativas ao mesmo tempo** e **zero instâncias residuais** no fim.

**Decomposição no C ×20** (mesma sessão do Studio, opções da seção 5):

| Configuração | p95 | Diferença |
|---|---|---|
| Antes (75e413b, teste anterior) | 79,7 ms | — |
| Sem LOD, sem reserva comum (`lod=false`, `sharedReserve=false`): só Attachments compartilhados, camadas com cache, criação espalhada e driver único | 65,7 ms | −14,0 ms |
| Sem LOD, com reserva comum | 50,2 ms | −15,5 ms |
| Todas as otimizações (LOD, orçamento por quantidade, atualização adaptativa) | 20,7 ms | −29,5 ms |

**Harness × Studio (contagens depois)**: os dois concordam, então a contagem do harness serve para prever instâncias. Não serve para prever tempo.

| Etapa | `Beam`s (harness / Studio) | Instâncias (harness / Studio) |
|---|---|---|
| C ×20 High | 1877 / 1865 | 3902 / 4021 (+3%) |
| C ×50 High | 2513 / 2570 | 5540 / 6054 (+9%) |

**Leitura** (estimativa, não medida à parte):
- Render ≈ p95 do quadro − Lua p95: ~10 ms no ×20 e ~13 ms no ×50. A subtração de dois p95 é aproximada: não são o mesmo quadro.
- No ×50 o Lua (20,89 ms) já é a maior parte do quadro.
  - O orçamento de 3 ms (`UPDATE_BUDGET_MS`) só adia um heartbeat as descargas além das 3 primeiras; não limita o total.
  - Fica registrado como observação. **Nenhuma otimização nova** antes dos testes mistos e da avaliação artística.

**Limites da comparação**:
- **O "antes" é de outro teste**: outra sessão do Studio, com `ASSET_LOAD_FAILED` (texturas faltando). Só a decomposição do C ×20 foi feita numa mesma sessão.
- **Uma execução por linha**: o p95 tem ruído entre execuções. As diferenças de 14 e 15 ms são indicativas, não exatas.
- **A ordem importa**: as etapas da decomposição podem ter rodado com a memória e o cache em estados diferentes.
- **A parte do LOD depende da câmera do Suite**: ali, muitas descargas estão longe ou atrás de outras. Numa arena com descargas perto da câmera o ganho é menor.
  - O piso é o caso "sem LOD, com reserva": 50,2 ms no ×20.
- **Um computador só**: o do dono, no Studio. Nada medido em celular nem no cliente publicado.
- **Faltam**:
  - os cenários mistos (`Su.run("mixed")`) com a versão otimizada;
  - o custo de reparentar ao passar pela reserva, medido à parte (não isolado no MicroProfiler);
  - a verificação artística de perto e de longe (seção 5, item 5).

## 9. Técnicas reutilizáveis (para efeitos de skill futuros)
Medidas aqui com `Beam`s, mas valem para qualquer efeito montado com muitas instâncias curtas. Cada uma é técnica, não muda a arte quando o efeito está perto e sozinho.

1. **Pooling em dois níveis.**
   - **Por efeito**: uma lista livre. Uma parte que encolhe devolve as instâncias em vez de destruí-las.
   - **Entre efeitos**: uma reserva comum fora do palco (`Parent = nil`), com teto e esvaziada quando o último efeito termina.
   - **Doar só quando há outro efeito rodando**: um efeito sozinho que doa e retoma as próprias instâncias só gasta.
   - **Quando justifica**: efeitos que se sobrepõem no tempo (disparo repetido, várias pessoas). No C ×20 a reserva sozinha valeu −15,5 ms.
2. **Compartilhar Attachments.**
   - Duas `Beam`s sobre o mesmo trecho (faixa e núcleo) usam os mesmos dois.
   - Trechos encadeados com juntas quase retas usam um vértice só; juntas fortes mantêm as pontas próprias com sobreposição.
   - Corta as instâncias por `Beam` de ~3 para ~2 sem mudar o desenho.
3. **Camadas com cache.**
   - Dividir o efeito em camadas com uma chave de conteúdo: uma camada só é reescrita quando a chave muda. Quadro segurado = zero escritas.
   - Toda escrita de propriedade compara com o último valor.
4. **Criação fora do pico.** Criar ou retomar as instâncias nos quadros calmos (a carga), não no quadro do primeiro impacto.
5. **Driver único.**
   - Uma conexão de `Heartbeat` para todos os efeitos do mesmo tipo, desligada quando o último termina.
   - Facilita prioridade, orçamento e o relatório de custo.
6. **LOD dinâmico pelo tamanho na tela.**
   - O nível vem da largura em pixels do traço principal (`ViewportSize`, `FieldOfView`, ponto mais perto da câmera), não de uma distância fixa em studs.
   - Escala junto com a resolução e o tamanho do efeito.
7. **Prioridade visual.**
   - Ordem: o efeito do próprio jogador primeiro, depois os mais perto da câmera. Recalculada a cada poucos heartbeats.
   - Os primeiros N ficam com tudo; as faixas seguintes perdem primeiro o que é pequeno e secundário (arcos pequenos, núcleo nos traços finos, pernas, luzes).
   - **Nunca perdem** a leitura principal (canal, nós, carga, impacto).
   - **Recursos caros com teto absoluto**, independente do nível (aqui: 4 `PointLight`s).
8. **Orçamento adaptativo de atualização.**
   - Partes pequenas redesenhadas a cada 2 quadros nos níveis baixos.
   - Passado um teto de ms de Lua no heartbeat, os efeitos de prioridade baixa desenham no seguinte, no máximo um heartbeat de atraso.
   - Eventos pontuais desses quadros (faíscas) são emitidos assim mesmo.
9. **Medir separado.**
   - Uma linha de custo por lote separa sobreposição, alocadas, acesas, instâncias, criadas, reaproveitadas, ms por desenho, Lua por heartbeat e mistura de níveis.
   - Opções para desligar cada otimização no mesmo Studio (aqui: `lod`, `sharedReserve`).
   - Contar instâncias no harness com sorteio real: com o `Random` falso a estimativa sai baixa (seção 2).

**Como aplicar numa skill nova**:
- Começar pelas técnicas 2, 3 e 9, que não mudam nada visível.
- Medir no Suite.
- Só então acrescentar as técnicas 1 e 6–8, se a sobreposição ou a quantidade justificarem.
- A versão perto e sozinha tem que continuar idêntica, com um teste que prove isso.
