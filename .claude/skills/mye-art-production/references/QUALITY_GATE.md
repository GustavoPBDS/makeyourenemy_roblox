# Gate artístico (proposta de avaliação operacional)
**Neste projeto, antes de qualquer nota**: colar o veredito de `tools/vfx/ReportVfxAssets.lua` (Studio). Com algum asset do efeito `EMPTY` ou `FAILED`, os critérios de silhueta, composição e autenticidade ficam `NT`: o que está na tela é um substituto (`references/PROJECT.md`, `docs/ART_PIPELINE.md` seção 12).

Avalie cada item como 0 = defeito impeditivo; 1 = necessita revisão; 2 = adequado; 3 = forte; NT = não testado; NA = fora do escopo. Não atribua nota sem evidência observável. Notas orientam revisão, não substituem aprovação.

| Critério | Evidência esperada |
|---|---|
| Silhueta e identidade | forma legível no fundo real, reconhecível sem depender só da cor |
| Composição | foco dominante, suporte não compete, ausência de ruído excessivo |
| Timing e força | antecipação/lançamento/hit/dissipação distintos; trajetória e força coerentes |
| Gameplay e leitura | telegraph, alcance e hit sincronizados; não comunica perigo falso |
| Autenticidade | técnica adaptada, não cópia; sem sprites repetidos/efeitos genéricos inadequados |
| Integração | rig/markers reais, sem alteração fora de escopo, assets carregados de verdade |
| Performance | instâncias/conexões estabilizam; sem acúmulo; stress e gráficos baixos |
| Áudio/animação | somente quando no escopo: cues, espacialização, articulações, peso, recuperação |

## Teste proposto (ajustar ao projeto)
1. Baseline e pós-mudança no mesmo mapa, câmera, luz e qualidade. Registrar vídeo/capturas frente/lado/gameplay; tempo real e lento quando possível. Comparar legibilidade, fluxo e hit. Verificar assets carregados versus fallback.
2. Teste isolado; cenário com múltiplos casts (sugestão 1/5/10 se viável), morte/cancelamento, fim de estado, nível gráfico baixo; números são sugestões de teste, não limites oficiais. Registrar dispositivo, cenário, quantidade, FPS/frame-time e instâncias antes/pico/depois se mensuráveis. Fixar orçamento com baseline real e dono; sem medições não prometer FPS.
3. Confirmar testes de gameplay existentes; falha no contrato, vazamento, telegraph enganoso ou efeito intenso inadequado bloqueiam entrega como validada. Testes de código aprovados não provam qualidade visual.
4. Qualquer 0 ou 1 demanda revisão; NT permanece pendente. Não promover a aprovado sem decisão expressa do dono, mesmo com todos 2/3. Após duas iterações reportar defeitos remanescentes e aguardar orientação.

Para Fireball, usar REVIEW.md de V1: verificar formato de chama, impacto irregular, burn aderente, fallback; em escopo VFX only não corrigir pose. Para Frozen Tide e Abyssal Gaze, conferir VALIDATION.md da V7.
