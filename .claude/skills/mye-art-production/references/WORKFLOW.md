# Fluxo operacional
Fonte artística: ArtLibrary V7 `techniques/PRODUCTION.md`, `VFX.md`, `VALIDATION.md`; abrir `ANIMATION.md` e `AUDIO.md` só quando dentro do escopo. Regras do projeto: CLAUDE.md e ART_PIPELINE.md reais. Este fluxo complementa, não substitui.

## A — Contrato e diagnóstico
Localize definição da habilidade e implementação atual. Registre elemento/vertente, estágio de progressão, habilidade, rig, câmera, target, trajetória, hit efetivo, duração, estados e cancelamento. Separe invariantes de gameplay das mudanças permitidas. Capture baseline real se disponível. Para VFX only, markers e animações são entradas imutáveis; se insuficientes, reporte, não edite. Não presume acesso ao Studio.

## B — Estudo por tarefa
Use guia da vertente e referências seletivas. Consulte YOSHIDA_INDEX.md e YOSHIDA_APPLICATION.md para fundamentos de forma/timing; escolha poucas páginas relevantes e registre se abriu de fato ou usou apenas o índice. ArtLibrary V7 continua fonte primária para estilos não tratados diretamente no livro. Em vez de copiar anime, explique a técnica observada em forma, antecipação, direção, massa, velocidade, contraste, impacto e dissipação. Separe observação do que é adaptação original. Uma imagem fica insuficiente para provar fluidez. Se necessário, consulte trecho local e frames em ordem; se ferramenta não permite vídeo, declare isso. Priorize materiais locais inspecionados.

## C — Direção e storyboard
Produza um conceito principal (alternativa somente se o principal tiver risco real). Hierarquia: forma dominante, suporte e detalhes. Defina o que NÃO usar (por exemplo esfera neon, estrela radial, partículas idênticas). Timeline: entrada/antecipação, lançamento, percurso/estado, contato, dissipação/cleanup. Preencha segundos a partir da implementação; se ausentes, valores provisórios identificados. Para early/mid/endgame, aumente sofisticação e contraste de forma em vez de apenas tamanho/brilho. Evite ruído visual e o mesmo impacto em todos os elementos. O dono aprova intenção antes de build.

## D — Produção original
Verifique toolkit e assets existentes; reutilize elementos sem homogeneizar o efeito. Escolha o meio pela forma desejada: mesh para volume, trail para caminho, beam para conexão, particles/flipbooks para detalhes temporais. Quando não for possível gerar asset necessário, entregue especificação verificável (dimensão, alpha, frames, curva, uso) e marque dependência. Não substituir arte por explosões genéricas por conveniência. Assets de terceiros só com licença verificada.

## E — Integração e teste
Implementar mudanças locais e reversíveis. Consulte IMPLEMENTATION.md e QUALITY_GATE.md. Conservar comportamento e baseline de gameplay; comparação antes/depois no mesmo enquadramento e mesma iluminação. Teste isolado + gameplay normal + concorrência e qualidade reduzida conforme capacidade. Sem métricas inventadas.

## F — Refinamento e memória
Classifique cada defeito (forma, timing, contraste, leitura, composição, técnica, performance) e proponha uma mudança testável por vez. Duas iterações autônomas no máximo. Não refazer a skill inteira para corrigir um detalhe. Somente dono confirma qualidade final. Registrar referências, causas, parâmetros reais, limitações e evidências. Reutilizar técnicas, não copiar toda composição visual.
