<!-- Fonte normativa de design desde 2026-11-18: cópia integral do documento do dono (MYE_GAME_DESIGN_V2.md).
     Não editar o conteúdo aprovado sem decisão do dono. Estado do código: docs/DEV_STATUS.md; o que o V2 muda no
     V1 e o plano por fases: docs/design-v2/PLAN.md. Histórico das decisões V1: docs/GAME_DESIGN.md. -->

# Make Your Enemy! — Game Design V2

**Data de referência:** 18/11/2026  
**Destinatários:** Claude Desktop (Gameplay), Claude CLI (Content/Integration) e dono do jogo.  
**Status:** especificação conceitual consolidada; não é autorização para implementar tudo de uma vez. A maior parte dos sistemas V2 ainda não existe no código. O dono encerrou a discussão de escopo geral e concordou com a consolidação e desenvolvimento por fases.

## 0. Como interpretar este documento

- **REGRA:** decisão expressa pelo dono, ou direção que ele aceitou na discussão. Não confundir com implementação existente.
- **PROVISÓRIO:** valores ou regras operacionais sugeridos durante a discussão; são parâmetros de partida para validar, não valores finais de produção.
- **ABERTO:** decisão ainda não tomada. Não inventar uma resposta e torná-la definitiva no código/documentação.
- **V1:** comportamento existente conforme auditoria e validações reportadas pelos Claudes; confirmar no repositório antes de alterar.

Esta especificação substitui propostas antigas incompatíveis (Mastery por porcentagem de coleção, substats fixos por habilidade, relíquias com dez níveis individuais como obrigação, Awakening como transformação temporária, streak diário sem tolerância etc.). Preservar o histórico, não manter duas especificações normativas conflitantes. Não confundir a raridade das habilidades com a dos itens de poder dos bosses.

O objetivo desta fase é gameplay funcional. HUD, mapa, modelos, animações e VFX definitivos podem ficar para a produção posterior, utilizando protótipos funcionais e contratos de extensão agora. Não refazer arte aprovada. A biblioteca de efeitos elementais existente deve ser reaproveitada quando chegar a hora.

## 1. Identidade e loop principal

**Make Your Enemy! (MYE)** é um jogo multiplayer de ação no Roblox, com estética anime, criação de inimigos, combate, exploração e coleção de poderes. O jogador cria seus inimigos com itens de poder permanentes e luta para expandir a coleção. Guardiões e contratos semanais são exceções: criaturas/encontros projetados pelos desenvolvedores, não montados pelo jogador.

Loop: obter itens de poder → montar boss → lutar → XP, moedas, itens e acesso a missões → desbloquear habilidades → desenvolver coleção, builds, Mastery e especialização → enfrentar conteúdo avançado. Habilidades de elementos diferentes podem ser combinadas livremente. Sem armas/armaduras/pets equipáveis, sem pontos de atributo manuais. Nível do jogador desbloqueia conteúdo e slots, não concede atributos diretamente. Progressão continua mesmo após o nível 100.

| Elemento oficial | Vertentes pertencentes ao elemento |
|---|---|
| Fire / Fogo | fogo, raio, fogo azul |
| Water / Água | água, gelo, cura |
| Earth / Terra | terra, lava |
| Wind / Vento | vento |
| Light / Luz | luz |
| Darkness / Escuridão | escuridão |

Vertentes não são elementos adicionais independentes para Mastery/relíquia. Raridades: Common, Uncommon, Rare, Epic, Legendary, Mythic.

## 2. Progressão de nível, XP e acesso

> Nova curva, metas acumuladas, multiplicadores e conversão única (19/11/2026): §22.

**REGRA:** máximo 100. Early 1–29, Mid 30–59, End 60–100. Early deve ser rápido: alcançar 30 em aproximadamente 2–3 tardes jogando casualmente. Mid deve levar alguns meses de jogo casual para alcançar 60. Jogadores mais dedicados e eficientes progridem mais rápido; não impor espera artificial na XP. A duração específica do End Game ainda não foi escolhida.

| Marco do nível do jogador | Conteúdo |
|---:|---|
| 1 | M1 ataque básico; Q Dash; E interação; Z/X slots; seis habilidades iniciais gratuitas previstas |
| 30 | C; primeira relíquia; Mid Game; acesso a Enhanced previsto |
| 60 | V; segunda relíquia; Awakening; End Game; acesso a Ascended e contrato semanal como direção acordada |
| 70/80/90/100 | Novas escolhas de relíquia, uma por marco (distribuição proposta e coerente com todas no 100) |

**V1:** XP por nível `max(1,floor(100+20*(L-1)))`; XP de Standard = 50 para jogador elegível, excedente preservado, nível 100 descarta XP extra. Fórmula provisória de boss: `floor(50*CategoryMult*xpMultiplier)`; apenas Standard=1. XP acumulada pela curva antiga: 11.020 até 30; 40.120 até 60; 106.920 até 100. Não é a curva desejada da V2. Nível por boss confirmado no Studio pelo CLI.

**PROVISÓRIO:** simular 5–8 h de Early, 60–100 h de Mid e eventualmente 120–200 h para End (último sem aprovação do dono). Hipótese de jogador casual 6–8 h/semana; usar telemetria e tempo médio real de atividades para converter em meses, não garantir prazo. Elaborar curva por estágio/segmentos, recompensas de XP de todas as fontes, filas, exploração, derrotas e eficiência, antes de substituir a curva. Bosses avançados devem compensar a dificuldade em XP por tempo, não incentivar farm indiscriminado de Standard. Não atribuir XP a casts vazios. Preservar nível de perfis existentes ou documentar explicitamente política de migração antes de trocar a curva.

## 3. Atributos e fórmulas existentes

| Atributo interno | Base V1 | Limites reportados na auditoria |
|---|---:|---|
| MaxHealth (HP) | 100 | 1–1e9 |
| HealthRegen | 0,0001 = 0,01% MaxHP/s | conferir Config (relatório truncado) |
| Damage | 0 = +0% | -0,9 a 100 |
| DamageReduction | 0 | 0 a 0,75 |
| Speed | 16 | 0 a 32 |
| CritChance | 0,05 = 5% | 0 a 1 |
| CritDamage | 1 = +100% adicional | 0 a 100 |

V1: `final = clamp((base + sum(flat)) * (1 + sum(percent)) * product(multiplier))`. `percent` permitido apenas em HP/Speed; efeitos temporários podem usar multiplier. Bônus de Damage, DR, chance e dano crítico são frações adicionadas como flat; HP em % usa percent; Speed proposto em unidades; Regen usa fração de MaxHP/s. Dano normal `base*(1+Damage)`, crítico `normal*(1+CritDamage)`; roll < CritChance. Dano recebido `amount*(1-DR)`. Regen personalizado substitui Roblox. Dano médio esperado `base*(1+Damage)*(1+CritChance*CritDamage)` quando elegível a crit. Flags existentes ignoreDamageBonus/canCrit. Bônus percentuais no texto devem distinguir % relativo de pontos percentuais. Validar usos, evitar multiplicação indevida e arredondamento precoce.

O dono ressalta que crítico base é 2× sem bônus adicional; preferiu reduzir Crit Chance e Crit Damage dos substats. Tomar cuidado com a eficiência marginal: em base de dano 100, crit 5%, o dano médio é 105; +2% Damage leva a 107,1; +0,1 p.p. Crit Chance OU +2 p.p. Crit Damage isoladamente levam a 105,1. Isso não invalida a build crítica, que ganha sinergia com chance/dano crítico e outras fontes futuras. Simulação necessária; não alterar preferência silenciosamente.

## 4. Habilidades, substats e raridade

### 4.1 Regras aprovadas

Cada habilidade adquirida (exceto iniciais e de teste) tem substats aleatórios próprios daquele jogador. Sorteiam-se quantidade, tipos (dos sete atributos, sem repetição dentro da habilidade) e potência individual. Cada aquisição única gera uma vez; não sortear novamente ao equipar/desquipar/reconectar. Um jogador possui a habilidade uma vez, sem duplicatas. As seis iniciais gratuitas não têm buff próprio, não recebem reroll, porém contam para marcos de coleção. Energy Blast é provisória de DevMode, não entra na coleção, substats ou marcos.

- Equipada (slot ativo): 100% do buff sorteado.
- ~~Desequipada e possuída: 20%~~ — **substituído em 18/11/2026 pelo Passive Loadout (§21):** só as passivas escolhidas dão 20%; o resto da coleção dá 0%.
- Não possuída: zero. Nunca somar ativa + passiva: uma skill ocupa no máximo um slot.
- Variação de potência: ±5% **relativos ao valor bruto daquele buff**, individualmente por atributo. Ex.: base 0,5% DR vira 0,475–0,525%, não +/- 5 p.p.
- Fórmula: `buff = baseDoAtributo * multDaRaridade * qualidadeSorteada`; qualidade no intervalo [0,95,1,05]; aplicar 0,2 quando desequipada. Uniformidade e precisão do RNG são proposta técnica; persistir com precisão suficiente. Não fazer sorteio no cliente.

### 4.2 Base Common e valores provisórios

| Atributo | Equipada | Desequipada (qualidade 100%) | Faixa equipada Common |
|---|---:|---:|---|
| HP | +5% | +1% | 4,75–5,25% |
| HP Regen | +0,02 p.p./s | +0,004 p.p./s | 0,019–0,021 p.p./s |
| Damage | +2% | +0,4% | 1,9–2,1% |
| Damage Reduction | +0,5 p.p. | +0,1 p.p. | 0,475–0,525 p.p. |
| Speed | +0,25 | +0,05 | 0,2375–0,2625 |
| Crit Chance | +0,1 p.p. | +0,02 p.p. | 0,095–0,105 p.p. |
| Crit Damage | +2 p.p. | +0,4 p.p. | 1,9–2,1 p.p. |

O dono escolheu os valores de HP, Regen, Damage, Speed, Crit Chance e Crit Damage acima; DR ficou entre 0,2 e 0,5 p.p., com 0,5 proposto inicialmente pelo ChatGPT. Não tratar DR como definitivo.

| Raridade | Multiplicador PROVISÓRIO | Número de substats | Probabilidade PROVISÓRIA |
|---|---:|---|---|
| Common | 1× | 1 garantido | 100% |
| Uncommon | 1,25× | 1 ou 2 | 60% / 40% |
| Rare | 1,5× | 2 ou 3 | 70% / 30% |
| Epic | 2× | 3 ou 4 | 75% / 25% |
| Legendary | 2,5× | 4 ou 5 | 80% / 20% |
| Mythic | 3× | 5 diferentes garantidos | 100% |

A progressão de raridades e extremos Common/Mythic é intenção expressa do dono; números intermediários e multiplicadores são ponto de partida. A UI pode mostrar valor real e comparação de qualidade, sem exibir arredondamento enganoso. Simular coleções de 10, 25, 50, 100 e 300 habilidades com distribuição de raridade e 2/3/4 slots, qualidade média e extremos. Limites atuais de Speed e DR e impacto combinado de HP/Regen/crit exigem revisão baseada em dados, não alteração arbitrária. Separar bônus acumulados de coleção, substats, Mastery, bênção e consumíveis como fontes de stats com recalculação idempotente.

## 5. Reroll de substats

**REGRA:** item raro (nome provisório Reforge Crystal) + moedas; custo consumido mesmo se o jogador recusar novos substats. Escolhe uma habilidade possuída elegível; sorteia novamente quantidade, tipos e potência; apresenta antigo versus novo; jogador mantém antigo ou aceita o pacote novo. Não mesclar atributos dos dois pacotes, congelar atributos individuais nem alterar raridade, elemento, dano base ou mecânica. Iniciais/teste não elegíveis. Não permitir que recompra/duplicata de habilidade contorne o reroll.

Fontes garantidas aprovadas: 1 cristal a cada ciclo de 7 dias diários completos, 1 cristal por contrato semanal concluído/resgatado. Drops raros de Enhanced, Ascended, Guardiões e eventos são direção sugerida; taxas e disponibilidade ainda abertas. Preço em moedas por raridade é proposta aceita como ideia de economia; valores não definidos. Evitar venda direta de poder/itens aleatórios por Robux nesta fase.

**Requisitos de integridade:** transação server-side, validação de posse, saldo, cristal e elegibilidade, débito e candidato pendente registrados juntos, identificador idempotente. Perfil persistente guarda resultado atual e pendente; sair/trocar servidor não concede nova tentativa nem devolve custo. Enquanto escolha pendente, impedir novo reroll correspondente (proposta: uma pendência por jogador para simplificar). Reabrir interface oferece exatamente o candidato salvo. Aceitar aplica, rejeitar descarta, ambas operações idempotentes; evitar gastos em sessão sem salvamento para recursos persistentes. Definir estratégia de save/rollback/recuperação frente a erro antes de implementação. Operações que persistem não devem ocorrer diretamente no cliente. Sem alteração de saldo em entrada inválida.

**V1:** coleção soma `bonuses` de definição atualmente, todos como se possuídos; não há skills com bonuses reais. V2 precisa substituir/estender esse mecanismo sem contar duas vezes. Perfil V2 já existe; planejar versão/migração para rolagens de habilidades anteriormente possuídas (gerar uma vez, salvamento idempotente, não gerar novamente por falha de load); não mudar contrato de DataStore sem coordenação.

## 6. Marcos de coleção

**REGRA:** a cada 10 habilidades únicas de **cada raridade**, concede bônus a todos os sete atributos baseado naquela raridade. Iniciais contam segundo suas raridades, mesmo sem substats. Teste não conta. Marcos 10,20,30... independentes por raridade; equipar ou despertar não muda contagem. Não contar variantes aprimoradas ou despertadas como outra habilidade.

**REGRA (18/11/2026, P3):** retornos decrescentes por raridade: os marcos 1–5 de uma raridade valem 100%, os marcos 6–10 valem 50%, do 11º em diante 25%. Cada faixa afeta só os marcos novos (nenhum valor anterior diminui); sem limite de marcos. Valores das faixas PROVISÓRIOS (§21).

**PROVISÓRIO (valor de cada marco a 100%):** cada marco concede uma vez o vetor base Common multiplicado pelo multiplicador da raridade, sem RNG, cumulativo. `peso = sum(floor(count[r]/10)*mult[r])`; bônus de cada atributo = base × peso. Exemplo tabela por marco:

| Atributo | C | U | R | E | L | M |
|---|---:|---:|---:|---:|---:|---:|
| HP % | 5 | 6,25 | 7,5 | 10 | 12,5 | 15 |
| Regen p.p./s | 0,02 | 0,025 | 0,03 | 0,04 | 0,05 | 0,06 |
| Damage % | 2 | 2,5 | 3 | 4 | 5 | 6 |
| DR p.p. | 0,5 | 0,625 | 0,75 | 1 | 1,25 | 1,5 |
| Speed unidades | 0,25 | 0,3125 | 0,375 | 0,5 | 0,625 | 0,75 |
| Crit Chance p.p. | 0,1 | 0,125 | 0,15 | 0,2 | 0,25 | 0,3 |
| Crit Damage p.p. | 2 | 2,5 | 3 | 4 | 5 | 6 |

Tabela ilustrativa dependente dos multiplicadores/DR aprovados no futuro. Recomenda-se recalcular a partir da posse em vez de somar recompensas repetidamente. Política de remoção administrativa, habilidade descontinuada ou mudança de raridade ainda aberta; não retirar bônus legítimos abruptamente sem decidir regra.

## 7. Elemental Mastery

> Decisões de 19/11/2026 (progressão híbrida, provas, reserva, derivados, metas de duração): §22.

**REGRA:** seis Masteries independentes de 0 a 100. Não evolui só por casts nem por quantidade de habilidades possuídas. Missões/conquistas elementais automáticas, que o jogador pode completar sem saber que existiam; a aba Mastery permite consultar objetivos e perceber progresso natural. Não precisa aceitar nem clicar para resgatar XP/buff de Mastery. Iniciais contribuem pelo uso válido. A cada cinco níveis, um buff cumulativo permanente no atributo do elemento; Damage Reduction não recebe Mastery. Todas as seis podem ser maximizadas e seus bônus globais continuam ativos independentemente do loadout/relíquia. Pode ser pré-requisito de missões e habilidades especiais.

Tabela discutida, aceita conceitualmente pelo dono com nível máximo ajustado de 50 a 100; valores são baseline de balanceamento:

| Elemento | Atributo | A cada 5 níveis | Lv100 (20 marcos) |
|---|---|---:|---:|
| Água | HP | +5% | +100% |
| Fogo | Damage | +2% | +40% |
| Vento | Speed | +0,25 | +5 |
| Luz | HP Regen | +0,02 p.p./s | +0,4 p.p./s |
| Terra | Crit Chance | +0,5 p.p. | +10 p.p. |
| Escuridão | Crit Damage | +3 p.p. | +60 p.p. |

**Direção aceita:** desafios menores e provas de domínio a cada 5 níveis, também concluíveis naturalmente; objetivos com dificuldade crescente não apenas quantidade. Proposta de progresso simultâneo inclusive metas futuras quando fizer sentido, sem refarmar ações já registradas. Decidir como mapear objetivos/XP ou requisitos de cada nível, gates das provas, registro retroativo de ações e tamanho da lista antes de implementar. Não presumir 600 missões únicas prontas. Cinco faixas sugeridas 1–20 aprendiz, 21–40 adepto, 41–60 especialista, 61–80 mestre, 81–100 grão-mestre. Marcos e pré-requisitos configuráveis, não exigir que toda Mythic tenha Mastery 100.

Exemplos (não catálogo obrigatório): Fogo dano/burn, vitórias rápidas, combinações; Água cura efetiva, congelamento, sobreviver com HP baixo; Vento esquiva, mobilidade, vitórias com pouco dano recebido; Terra barreiras, bloqueio, interrupções; Luz suporte útil, precisão/distância; Escuridão debuff, dano em inimigos enfraquecidos e controle. Contar apenas efeitos úteis e encontros válidos, não casts no vazio, autocura fabricada infinitamente nem spam sobre alvos inertes. Eventos do servidor e suporte devem ser rastreados com autoria, incluindo vestígios elementais. Reaproveitar Quest System; não construir outro motor idêntico.

## 8. Relíquias elementais

**REGRA:** seis opções correspondentes aos elementos. Jogador escolhe a primeira no nível 30; fica com somente essa até o nível 60, quando pode liberar outra; novas escolhas até possuir todas no nível 100. Apenas uma equipada simultaneamente, mesmo no 100. A escolha é livre entre ainda não possuídas. Sequência proposta: 30,60,70,80,90,100. Guardar desbloqueios e a ativa. Habilidades de outros elementos continuam utilizáveis sem rework da relíquia. Troca fora de combate, escolha de desbloqueio permanente, sem taxa de equipar, são encaminhamentos propostos. Não implementar níveis próprios de relíquia (proposta histórica de 10 níveis não vigente como regra); obtenção/ritual, custo e requisito de Mastery específico ainda precisam de aprovação, inclusive se o nível sozinho concede escolha.

A relíquia ativa aprimora as habilidades do elemento pai, incluindo vertentes. **Não é um simples buff de dano:** versão aprimorada deve ter maior potência ofensiva quando aplicável, animação e VFX reimaginados, novas propriedades e interações exclusivas; suporte aprimora cura/escudo/controle etc. A versão preserva a identidade da skill e pode possibilitar combos. Valores e reworks definidos por habilidade. Não duplicar ID da habilidade, posse, substats ou contagem da coleção. Preparar resolver de variante e propriedades com módulos comuns; usar arte provisória nesta fase.

## 9. Awakening (despertar individual)

**REGRA:** desbloqueio no End Game (lv60), evento semanal de domingo 00:00 até 23:59:59 (intervalo fechado na prática; implementar [domingo 00:00, segunda 00:00)). O jogador escolhe uma habilidade elegível para despertar permanentemente, explora o mapa e usa a habilidade escolhida em desafios. Uma conclusão por dia de evento, não acumula oportunidades perdidas, perde o domingo = tenta no próximo. Pode repetir tentativas dentro do evento. Em comemorações (Halloween, Natal, aniversário etc.) dono pode liberar diariamente; configurar calendário e exceções, sem alterar permanentemente a regra semanal. Fuso/horário global ainda aberto; definir autoridade temporal do servidor e chaves de período antes de implementar.

**Regra adicional expressa:** progresso persistente dentro da edição do evento, inclusive ao desconectar, trocar servidor, fechar Roblox; etapas completas mantidas. Progresso incompleto só expira quando a edição termina. Despertar concluído nunca expira. Em evento diário comemorativo, tratar cada dia como edição é proposta compatível; não apagar despertar. Garantir que fim de janela/claim e idempotência sejam decididos no servidor, evitar reentrada para ganhar outro resultado ou despertar duplicado. Requer política de conclusão perto do reset e troca de habilidade durante o evento (aberto; sugerido travar escolha enquanto tentativa está em andamento).

Não exigir relíquia correspondente para usar Awakening; combinação com relíquia é central. Requisitos de Mastery baseados em raridade aceitos como direção; baseline não fechado:

| Raridade | Mastery sugerida | Etapas sugeridas | Duração ilustrativa |
|---|---:|---:|---|
| Common | 10 | 3 | 10–15 min |
| Uncommon | 20 | 4 | 15–20 min |
| Rare | 30 | 5 | 20–30 min |
| Epic | 40 | 6 | 30–45 min |
| Legendary | 50 | 7 | 45–60 min |
| Mythic | 60 | 8 | 60–90 min |

Preferir dificuldade mecânica em altas raridades, não só mais etapas. Exploração de anomalias, altares, pistas, símbolos, obstáculos, prova final. Desafios compatíveis com a habilidade escolhida (cura para suporte, precisão para projéteis, proteção para barreiras, mobilidade para deslocamentos etc.). Estruturas reutilizáveis de desafios com parâmetros individualizados, não 100 scripts isolados. A elegibilidade de iniciais para Awakening em si ainda não explicitada; ausência de substats não implica proibição de despertar. Decidir antes de fazer catálogo.

### 9.1 Despertar e relíquia precisam combar

O dono quer sinergia, efeitos/mecânicas extras que só existam quando combinados; evitar terceiro rework visual completo por skill. Proposta: duas versões visuais principais (normal/aprimorada pela relíquia), e Awakening como propriedades modulares adicionadas a qualquer uma. Combinação resulta em interação especial quando aplicável. Possíveis estados: normal, relíquia, despertada, relíquia+despertada. Sem perder despertar ao trocar relíquia. Reutilizar módulos/VFX de marcas, áreas, escudos, detonações, status etc. Permitir combos de elementos diferentes (proposta), mas não exigir criar interação para todo par do catálogo.

Exemplo não aprovado como skill final: Fireball normal projétil explosivo e Burn; relíquia cria área incendiada e rework; Awakening cria marca detonável por ataque; juntos detonação na área gera reação em cadeia. Outros exemplos: Healing Wave cura excedente → escudo e onda residual; Gale Slash segundo corte e marca → vórtice; Stone Wall armazena dano → explosão; Radiant Flash rastros → buff de aliados; Black Mist marcas → propaga névoa. Só produzir detalhes finais após decidir o catálogo.

## 10. Mercador de informações e desafios personalizados

**REGRA:** NPC vende pistas sobre Awakening e outros segredos; as primeiras informações são vagas e exigem raciocínio, as seguintes custam mais e são progressivamente mais claras. O jogador pode resolver tudo sem pagar. Conhecimento tem valor, mas pagar não deve ser pré-requisito para solucionar um mistério. Pistas não completam a missão automaticamente.

Alguns requisitos de desafios e rituais são aleatórios por jogador. Um guia externo ensina o método, mas não entrega necessariamente a resposta individual. Sorteio de variáveis de uma estrutura criada por nós, não desafios arbitrários. Exemplos: localização dentre pontos válidos, ordem dos símbolos, sequência de interação, condição ambiental acessível, alvo/mecanismo, prova compatível com a skill. Dificuldade equivalente e solução verificável; sempre deixar pistas ambientais suficientes, inclusive para acessibilidade. Não obrigar esperar condições raras além da janela de evento. Não randomizar tudo.

**PROVISÓRIO:** cinco níveis pagos de pista após uma informação introdutória; custos crescentes (100/250/500/1000/2000 moedas foram apenas demonstração, não preços). Última informação pode detalhar a solução individual. Pistas adquiridas são consultáveis durante a validade do desafio, não cobrar pela releitura. Exemplos de assuntos: despertar, skills secretas, rituais de Guardiões, áreas escondidas, combinações de boss, objetivos secretos de Mastery, eventos.

Requisitos técnicos: servidor gera parâmetros/semente e versão do desafio uma vez, persiste progresso e pistas. Reconectar/trocar servidor não muda a solução nem permite farmar pistas gratuitas. Ordens/locais são exemplos, não IDs. Cliente recebe informações descobertas/autorizadas, não a solução oculta integral. Cada edição de Awakening expira junto com seu desafio/pistas, sem acumular créditos. Para rituais públicos, individualizar a preparação de quem invoca, não o boss já ativo; demais jogadores podem participar. Outros ciclos de regeneração de quebra-cabeça ainda abertos. Comprar pista deve validar preço, posse e ordem idempotentemente.

## 11. Bosses Standard, Enhanced e Ascended

**REGRA/conceito:** além de maior HP/dano e drops, categorias avançadas alteram agressividade, comportamento, padrões de ataques, fases e interação com cenário. Não fazer apenas escalonamento numérico. Standard ensinável, Enhanced exige domínio das mecânicas, Ascended oferece combos de poderes e arena dinâmica. Bosses normais continuam criados pelos jogadores com 1–3 itens permanentes e corpo/família; nenhum item de poder é consumido ao criar. Contratos e Guardiões são autoria nossa.

| Aspecto | Standard | Enhanced | Ascended |
|---|---|---|---|
| Acesso previsto | Early | Lv30 | Lv60 |
| HP/dano | Base | Aumentados | Mais elevados |
| Padrões | Fundamentais | Sequências e fases | Combos e fases dinâmicas |
| Agressividade | Moderada | Alta, reativa | Muito alta e adaptável |
| Cenário | Simples | Perigos e estruturas | Interações intensas e estratégicas |
| Drops | Itens/XP/moedas | Recompensas adicionais | Raros/exclusivos |

Comparações são direções qualitativas; multiplicadores, limites de fases, cooldowns, padrões, recompensas e gates definitivos não definidos. Exemplos: um boss de fogo Enhanced cria áreas de fogo, Ascended usa terreno e combinação de poderes dos itens. Boss pode observar distância, concentração de jogadores, esconderijo atrás de estruturas, ficar parado ou atrás dele, mas ataques precisam de telegraph e janela de resposta justa, sem ler input instantaneamente. Reações com prioridades/condições e cooldowns, não IA impraticável. Cenário também deve ajudar: coberturas destrutíveis, cristais, mecanismos de interrupção, plataformas e correntes. Estado da arena e limpeza limitados ao encontro, sem dano permanente ao mapa base. Exemplos de combinações de elementos: Fogo+Vento tornado flamejante, Água+Terra lama, Água+Raio superfície eletrificada (Raio pertence a Fogo), Luz+Escuridão fases alternadas. Evitar gerar combinações impossíveis/infinitas.

V1: arena pública, um boss por servidor com FIFO/reserva; escala multiplayer; oito ataques de boss; itens permanentes, drops/pity por raridade, moedas e XP; detalhes no handoff técnico. Novo desenho precisa decidir como contratos, Guardiões públicos e arenas de múltiplos inimigos coexistem com isso. Recompensas de participação em V1 exigem 5% de dano; não serve como regra universal futura, especialmente suporte puro e grupos grandes. Projetar contribuição de cura/proteção/buffs/debuffs úteis, anti-exploit e elegibilidade antes de restringir conteúdo multiplayer. **Decisões de 2026-11-20 (Fase 4, contrato `design-v2/PHASE4_CONTRACT.md`):** níveis 1/30/60 só para **criar** Standard/Enhanced/Ascended; qualquer nível participa dentro da janela de 15 s e recebe a recompensa da maior categoria que pode criar, +15%, sem acumular; elegibilidade por contribuição (E3) obrigatória, sem recompensa por mera presença; participação efetiva (quem ainda não agiu não conta na escala, não é alvo e não gera benefício); o mesmo golpe do boss tem o mesmo dano bruto para todos, e nenhuma defesa aumenta o dano do boss. Não alterar unilateralmente HP restaurado entre encontros: decisão ainda aberta (recomendado curar ao iniciar encontro novo/voltar ao HUB, não ao reentrar no mesmo de forma abusiva).

## 12. Guardiões do mapa

**REGRA/conceito:** aparecem no mapa normal em territórios específicos, nunca aleatoriamente em qualquer ponto. Cada um é uma criatura de autoria do jogo ligada ao local e pode requerer mecânica de invocação diferente. Apoiar exploração e segredos. Combate deve aproveitar cenário, elementos, comportamento e fases próprias. Não tratá-los como só outro boss genérico da arena. Alguns invocáveis por rituais com requisitos aleatórios por jogador, outros por fenômenos, estátuas adormecidas, segredos, interação territorial/objetos protegidos. Possibilidade de custo em moedas/materiais em alguns rituais, não obrigação para todos. Lutas públicas em território, com autoria/participação e recompensa justa; proposta de falha poder transformar temporariamente região em evento perigoso, não regra obrigatória de todos.

Exemplos para criatividade, não conteúdo final: Ignaroth (vulcão, fissuras/erupções), Leviathan (lago, selo, nível de água/gelo), Zephyros (montanha, tempestade/correntes de vento), Atlas (ruínas, estátua/pilares), Solarius (santuário, feixes e mecanismos), Nocthar (abismo, noite, sombras e iscas). Nomes/modelos/quantidade e regras concretas não finalizadas. Drops podem incluir skills, itens, moedas, XP, materiais e cristais raros de reroll; não definir taxa sem balancear.

ABERTO: cooldown/respawn, concorrência para invocação, escala e contribuição, leashing/limites territoriais, duração e recuperação do cenário, requisitos de nível, lista de drops, se guarda progresso de invocação após falha, interação com outros encontros. Infraestrutura baseada em configs/IDs de território, tags e marcadores do mundo, sem coordenadas definitivas espalhadas no código. Mapa atual pequeno; expansão é futura. Usar área e Guardião provisórios se necessário para validar sistema, sem modelagem em massa agora.

## 13. Missões diárias

**REGRA:** preferir missões a simples login reward. Objetivos simples (matar boss/Guardião etc.), acessíveis também no Early. Ao concluir sete dias de conjuntos diários, 1 Reforge Crystal garantido. Pode faltar **até dois dias acumulados no mesmo ciclo**; terceira falta zera progresso acumulado. O jogador não precisa fazer sete dias consecutivos. Ao concluir o ciclo ou resetar por terceira falta, reiniciar contadores. Definição de completude: todas as diárias do dia concluídas; não basta abrir o jogo. Não contar falta antes de começar o ciclo (proposta operacional), não contar duas vezes o mesmo dia; tratar dias offline e reset no servidor; evitar perder recompensa merecida por não entrar novamente (proposta: conceder cristal automaticamente e idempotentemente ao completar o sétimo dia, preservar histórico). Definir política final de claim diário e quando o ciclo começa.

PROVISÓRIO: três missões por dia, seleção entre objetivos válidos ao nível/skills e conteúdo acessível, recompensas de XP/moedas por missão e bônus do conjunto, dias 1–6 bônus pequenos e dia 7 cristal. A regra de duas faltas vale para ciclo, não para semana de calendário; exemplo: conclui seg/ter, falta qua, conclui qui/sex, falta sáb, conclui dom → 5/7 e 2/2 faltas; precisa completar dois próximos dias, terceira falta antes disso reinicia. Se faltar 3 dias, volta a zero, não fica negativo. Não criar streak pago nem punir com perda de recursos conquistados. Horário de reset deve ser decidido antes da implementação.

## 14. Contratos semanais

**REGRA:** disponíveis todos os dias da semana, recompensa integral apenas uma vez por semana, encontros mais difíceis do jogo. Bosses são montados por nós: composição de itens, elementos, comportamento, cenário e modificadores definidos pelo contrato. Jogador apenas luta. Formatos rotativos:

| Formato | Número de bosses | Regra |
|---|---:|---|
| Separados | 2 ou 3 | Encontros separados; salvar vitórias durante a semana (proposta) |
| Boss Rush | **2** | Consecutivos em uma tentativa |
| Simultâneos | **2** | Juntos, projetados para cooperar/combinar mecânicas |

Direção aceita: nível 60, Ascended com modificadores especiais, tentativas ilimitadas dentro da semana, solo ou multiplayer quando balanceado, rotação de desafios. Não cobrar para tentar. Recompensas generosas: moedas, XP, 1 cristal de reroll garantido, Weekly Blessing; itens raros, habilidades exclusivas, materiais conforme contrato. Quantidades (exceto cristal) abertas. Evitar repetir recompensa de contrato via cada boss individual/reentrada/replay. Política de XP/moeda normal dos bosses do contrato em replay precisa ser decidida para não criar farm infinito. Requisitos de participação e conclusão por pessoa, perda de conexão durante Rush/simultâneo, checkpoints, heal/cooldowns entre fases, fim de semana durante tentativa, expiração de claim aberto ainda por especificar. Proposta: run valida resultado de encontro no servidor, persistência de conclusão/claim por ID de semana/contrato e idempotência. Não tornar progresso do Boss Rush equivalente a formato separado.

Modificadores semanais possíveis: Frenzy, Elemental Chaos, Adaptation, Shattered Arena, Overload, Last Stand, Twin Calamity, Corruption, Shared Fate (alternativa solo), Unstable Power. São exemplos, não lista final. Composições planejadas (por exemplo Água + Raio em confronto simultâneo) devem criar sinergias que desafiam o jogador de maneira legível. Contratos não utilizam modificadores comprados pelo jogador.

### 14.1 Weekly Blessing

**REGRA:** recompensa temporária de contrato semanal; o dono aprovou a ideia. Proposta: ao resgatar o contrato, escolher uma entre cinco opções; persiste até próximo reset semanal, sem acumular com anterior nem trocar após escolha. A duração até reset incentiva concluir no começo da semana. Configurar e validar no servidor; queda/retorno não remove benefício. Bênção de drop é multiplicador relativo, respeita limites/pity e tabelas de elegibilidade.

| Bênção (nomes provisórios) | Valor provisório |
|---|---|
| Fortune | +10% relativo de chance de drop elegível |
| Growth | +15% XP recebido |
| Wealth | +20% moedas recebidas |
| Power | +5% Damage |
| Vitality | +10% HP |

Integrar à mesma transação de claim ou guardar escolha pendente persistente para não perder recompensa/duplicar; resolver política do jogador no reset e elegibilidade de cada bônus. Nada de combinar duas bênçãos.

## 15. Economia e modificadores consumíveis

**REGRA/direção aceita:** moedas gratuitas têm usos reais, cosméticos/monetização ficam para depois (usuário prefere cosméticos por Robux, ainda sem política/implementação). Não comprar poder aleatório com Robux agora; não introduzir equipamentos ou pets. Economia V1 concede moedas em bosses e quests; ainda não há loja de gameplay funcional. Os preços, taxas de drops, renda por hora e relação entre fontes e gastos serão balanceados depois de simular.

| Uso das moedas | Direção |
|---|---|
| Reroll | 1 cristal + moedas, custo proporcional à raridade proposto |
| Informações | Pistas cada vez mais precisas e caras |
| Modificadores de bosses | Compra pacotes de usos limitados; adicionar risco para melhor recompensa |
| Rituais de Guardiões | Alguns podem cobrar moedas/materiais |
| Requisitos de skills especiais | Moedas como parte de ritual/missão, não substitui feitos e requisitos |
| Consumíveis temporários | Pequenos boosts de XP, drop ou moedas; duração/potência e regras de stack abertas |
| Mercador itinerante | NPC em regiões variáveis, estoque limitado de materiais/consumíveis, rotação; frequência/preço abertos |

Não cobrar por trocar skill/relíquia, criar boss Standard normalmente ou tentativa de Awakening (proposta aceita no contexto). Materiais ainda não definidos, não criar muitos tipos arbitrários. Permitir itens empilháveis/quantidade para cristais/consumíveis/modificadores; separar do inventário de itens de poder únicos permanentes. Garantir persistência, validação de custo/quantidade e idempotência server-side. Evitar economia em sessão sem save de forma explorável.

### 15.1 Modificadores

**REGRA:** consumíveis com poucos usos, não compra permanente. Dono sugeriu 3 ou 5 usos. Proposta: Common 5, Advanced 3, Special 1 (1 uso é sugestão posterior não explicitamente aprovada). Consumir 1 carga ao iniciar encontro efetivamente, não na prévia/criação cancelada; vitória ou derrota consome, falha do servidor/cancelamento sem encontro requer política justa. Melhor recompensa depende de dificuldade real; não vender lucro infinito. Propostas de caps: Standard 1 modificador, Enhanced 2, Ascended 3; contratos definidos por desenvolvedor. Exemplos Frenzy, Fortified, Adaptation, Elemental Chaos, Calamity. Efeitos, custos, bônus, stacking e incompatibilidades por config. Não confundir raridade/tier de modificador com raridade de skill/item. Risco de abuso: host paga e convidados recebem, troca de fila, cancelamento, duplicação, repetir mod de fácil dificuldade; definir participação e benefício líquido antes de lançar. **Decisões de 2026-11-20 (Fase 4):** slots 1/2/3 por categoria; cargas 5/3/1; no máximo um Special; preço inteiro por categoria e dificuldade; modificadores não dão moedas, só XP/MXP/drops a todos os elegíveis na categoria acessível de cada um; consumo idempotente no início efetivo; reembolso só por falha comprovada do servidor (derrota, abandono, `EmptyTimeout`, encerramento pelo Owner Panel, boss perdido sem motivo validado e consumo pendente ambíguo não reembolsam).

## 16. Habilidades e tutorial: preservar V1 e planejar conteúdo

Seis habilidades iniciais gratuitas previstas; todas possuídas, escolher duas para equipar no início. V1 só Fireball real: Common, explosão base 40, burn 4 a cada 0,5 s por 3 s, CD6, Cast .45s, range70, speed70, hit3, raio explosão6 (provisórios já no code). VFX Fireball/Burn V2 aprovado; preservar aparência e comportamento atual até tarefa específica. Outras planejadas: Healing Wave (água/cura), Stone Wall (terra/barreira e dano ao surgir), Gale Slash (vento, movimento WASD e corte mira independentes), Radiant Flash (luz/suporte velocidade), Black Mist (escuridão, fumaça/cegueira/lentidão, -10 p.p. DR do inimigo na direção anterior). Detalhes ainda não finalizados, consultar docs/código e dono. Raridades das restantes precisam ser fixadas para marcos. Frozen Tide e Abyssal Gaze são referência de qualidade, não catálogo acabado. Energy Blast de teste (DevMode), não comercial. Aquisição principal por Skill Quests, também BossDrop, GuardianDrop, DailyReward, WeeklyContract, Event (schemas/IDs V1; só SkillQuest ligado). Itens de poder permanentes independentes de skills. Não conceder cristal em troca de skill duplicada sem decisão explícita.

Tutorial planejado: spawn inicial FrozenForest, primeiro boss solo em arena isolada, após vitória HUB permanente. Recompensa adicional escolhida entre seis habilidades ainda a definir. Não misturar seis gratuitas com seis possíveis recompensas extras. Objetos e GUI provisórios agora. Catálogo final, mecânicas, missões específicas, mapa e regiões futuras são trabalho posterior. Sem duplicar o sistema de combate/Quest System.

## 17. Contratos técnicos compartilhados (propostas para integração)

Antes de codar múltiplos sistemas em paralelo, revisar os módulos atuais e alinhar:

- Perfil persistente e migração: posse, rolls, pending reroll, inventário de recursos empilháveis, mastery/progresso, relics/ativa, awakened, estado de evento por edição, ciclos diários, contratos e blessings, pistas/desafios, recibos únicos. Usar nomes existentes quando aplicáveis, definir schema real e defaults/migração juntos; não impor nomes de campos deste documento como API pronta. Falha de carga não pode sobrescrever perfil válido. Recalcular derivados; nenhuma dupla recompensa em retries.
- Eventos de gameplay confiáveis: damage efetivo, heal efetiva, proteção/debuff, cast/hit confirmado, vitória/participação, interação, descoberta; atribuição de elemento pai e skill; separar evento de UI/VFX. Evitar contador de casts vazios e eventos forjados. Quest System V1 tem DefeatBoss, DealDamage, UseSkill, Interact, InteractRepeat, InteractSequence, Discover, ReachLevel, UnlockSkills, OwnSkills. Estender apenas o necessário para Mastery/Awakening/recorrentes.
- Serviço/contrato temporal comum no servidor: fuso, dia, semana, edition IDs, exceções comemorativas, monotonicidade lógica e validade de ações no reset. Sugestão inicial UTC ou fuso escolhido explicitamente pelo dono; não assumir timezone do PC ou do cliente. Testes com relógio falso, offline, troca de semana, rejoin e eventos extras. Não depender de ligar o Studio no horário real para testar.
- Fonte central de atributos e ordem de aplicação: substats e milestones, mastery, blessing e consumíveis; atualizar ao carregar/ganhar habilidade/equipar/remover/reroll/avançar mastery/reset, sem acúmulo involuntário. Reavaliar scaling de bosses com novos atributos e poder real, não usar só HP/dano nominal sem teste.
- Resolução de variante de skill original/aprimorada/despertada/ambos determinada no servidor no cast; autoria/cooldown/posse do mesmo ID, efeito modular, remotes e VFX versionados. Não duplicar scripts por variante nem afetar gameplay aprovado antes de implementar.
- Encontros separados por tipo, suporte a dois inimigos para contratos, regiões/arena interativa, resets/limpeza, contribuição e recompensas por pessoa; manter fila Standard até plano de migração.
- Permissões e segurança: validação server-side de custo, inventário, requisito, período, ação, distância/rate limits, replay/locks; evitar que estado oculto do desafio seja exposto ao cliente. Reusar serviços e harness. Testar falha de persistência, entradas inválidas, duplicação, reentrada, reset, replays, suporte, multiplayer e efeitos cruzados. MCP só em cópias autorizadas.

## 18. Roadmap e gates de aprovação

1. Consolidar este design nos docs reais, verificar divergências com código e integração anterior. Dono aprova decisões abertas necessárias a cada fase. Não programar tudo simultaneamente.
2. Substats, RNG, coleção, reroll e recursos empilháveis; estabelecer contrato de persistência e simular valores. UI provisória, harness + MCP. Definir DR e multiplicadores antes de ativar como valores finais.
3. Mastery e XP por estágio: interface de eventos e objetivos, curva de XP simulada. CLI e Desktop coordenam mudanças no perfil e nos stats.
4. Economia básica, calendário comum, missões diárias; custos e recompensas calibrados com dados.
5. Bosses Enhanced/Ascended, modificadores e arena interativa provisória; validação de contribuição e scaling.
6. Relíquias (desbloqueio/ativa e resolver de variante); decidir detalhes de acesso. Não produzir todos os VFX agora.
7. Guardiões (spawn/território/rituais configuráveis), 1 protótipo.
8. Contratos e Weekly Blessing, formatos separados, Rush e simultâneo (duas entidades), recompensas seguras.
9. Awakening, desafios persistentes até fim de edição, mercador de informações, aleatoriedade por jogador, resolver de combinações. Infra pode ser planejada junto com relíquias.
10. Produção de habilidades/missões e tutorial; expansão do mapa, modelos, HUD e arte quando autorizado; balanceamento e preparação de lançamento.

Divisão geral: Desktop Gameplay = atributos/substats/reroll/coleção, combate, relíquia/awakening mecânico, bosses/modificadores. CLI Content = Missões/Mastery objetivos, economia/recorrentes, guardiões em conjunto com Gameplay, contratos, mercador/pistas, evento Awakening e tutorial. Um responsável único pelos arquivos/schema compartilhados em cada etapa; CLI Integration consolida quando autorizado. Não duplicar tarefas de teste. Cada fase deve ter plano, contratos, arquivos de risco, critérios de aceitação, teste dirigido, relatório, docs e integração, sem push/publicação automático.

## 19. Decisões que permanecem abertas (não bloquear tudo, decidir antes do sistema correspondente)

- DR base Common 0,2 ou 0,5 p.p.; multiplicadores e probabilidades intermediárias; valores dos marcos e curva final de todos os atributos; caps e eficiência de builds.
- Duração XP End Game, curva definitiva, XP/recompensas por categoria, preços/moedas/materiais, drops; alvo casual em meses depende de telemetria. Restauração de HP entre encontros, comportamento do Dash além dos 18 studs configurados.
- Progressão precisa de Mastery (quantos objetivos por nível, XP ou gates, retroatividade, prova de marco). Valores baseline aprovados conceitualmente, validar antes de publicar.
- Relíquias: requisito adicional de Mastery/ritual ou nível basta, política de escolha e troca; níveis individuais não necessários por ora. Gates 30/60/70/80/90/100 propostos.
- Calendário/fuso global, resets e claims, edição de Awakening, progresso e mudança de skill, inicial elegível; critérios por raridade, conteúdo dos desafios. Preços e ciclo das pistas.
- Políticas de streak/claim offline, pool concreto das diárias; contratos: checkpoints, rejoin, contribuição, replay, recompensa/benção, gates; 1 cristal garantido em cada fonte confirmada.
- Guardiões e conteúdo real: condições de invocação, cooldowns, território, recompensas, lista de criaturas, coexistência de encontros, multiplayer e suporte; modificadores: 3/5 usos por pacote, tier de 1 uso proposto, refund e limites, preços.
- Seis iniciais e recompensas do tutorial, catálogo completo, combos e regras por habilidade; mapa definitivo, modelos, HUD, animações/VFX; monetização/cosméticos adiados.

**Próxima ação:** registrar Game Design V2 no repositório e confrontar com os docs existentes sem alterar runtime; confirmar integração das correções MCP anteriores; entregar plano Fase 2, simulações e decisão de interfaces compartilhadas, só então implementar por etapas autorizadas. Não reiniciar produção artística nem repetir testes já aprovados sem mudança relevante.

## 20. Decisões aprovadas para a Fase 1 (dono, 18/11/2026)

Valores de balanceamento continuam **PROVISÓRIOS** (ajustáveis sem migração); as regras abaixo são **REGRA**. Detalhes técnicos: `docs/design-v2/PHASE1_CONTRACT.md`.

- **D1:** Damage Reduction base Common = **0,2 p.p.** (PROVISÓRIO).
- **D2 (PROVISÓRIO):** base Common: HP +5%; HP Regen +0,02 p.p./s; Damage +2%; DR +0,2 p.p.; Speed +0,25; Crit Chance +0,1 p.p.; Crit Damage +2 p.p. Raridade (multiplicador, substats): Common 1×, 1; Uncommon 1,25×, 1 ou 2 (60/40); Rare 1,5×, 2 ou 3 (70/30); Epic 2×, 3 ou 4 (75/25); Legendary 2,5×, 4 ou 5 (80/20); Mythic 3×, 5 garantidos. Qualidade individual 95–105% do valor bruto. Equipada 100%, desequipada 20%.
- **D3 (PROVISÓRIO):** reroll Common 100, Uncommon 200, Rare 350, Epic 600, Legendary 1.000, Mythic 1.500 moedas + exatamente 1 cristal por tentativa, consumidos aceitando ou recusando. Sem aumento por rerolls anteriores.
- **D4:** nome exibido Reforge Crystal; id interno estável `ReforgeCrystal`; nome configurável à parte.
- **D5:** skills temporárias exclusivas de DevMode para validar as seis raridades, reaproveitando comportamentos, animações e VFX existentes; catálogos sintéticos no harness para grandes coleções e marcos. Não contam nem dão benefício em produção. Energy Blast fica fora do sistema.
- **D6:** aposentar o campo `bonuses` e a fonte `Collection`; substituir por `Substats` e `CollectionMilestones`, preservando a cobertura relevante dos testes.
- **D7:** substats temporários em memória na sessão sem salvamento; reroll recusado nela.
- **D8:** chave de configuração do sistema V2, inicialmente só em DevMode. Desativada: nenhuma rolagem gerada, nenhum bônus aplicado. Ao ativar no futuro: substats gerados uma única vez para as skills elegíveis já obtidas, preservando os dados.
- **D9:** uma única pendência de reroll por jogador, sem expiração. Desconectar ou trocar de servidor não gera novo sorteio, não devolve recursos e não apaga a escolha pendente.
- **D10:** fontes iniciais do Reforge Crystal: só o Owner Panel e a infraestrutura de recompensa de missões. Sem drops, diárias ou contratos nesta fase.
- **Persistência:** perfil V3 com migração segura e proteção contra servidores antigos sobrescrevendo perfis V3; cada substat salvo como tipo + qualidade sorteada (não o valor final), preservando os resultados em mudanças de balanceamento; moedas, cristal e candidato do reroll numa única transação persistente e idempotente; nunca informar sucesso não confirmado; dados e recursos de teste isolados dos benefícios de produção.
- Skills iniciais não têm substats nem reroll, mas contam para os marcos de coleção.
- **Marcos:** a cada 10 skills possuídas de uma mesma raridade, o buff base × multiplicador da raridade nos sete atributos, sem RNG.

## 21. Passive Loadout e marcos decrescentes (dono, 18/11/2026)

Decisões tomadas sobre as simulações de `docs/design-v2/` (`SIMULATION_RUNTIME_2026-11-18.md`, `SIMULATION_MILESTONES_2026-11-18.md`). Contrato técnico congelado: `docs/design-v2/PHASE1_CONTRACT.md` seção 8. **Não implementado** ainda.

- **REGRA:** Passive Loadout substitui os 20% de toda skill desequipada. Slots ativos (Z/X/C/V, por nível como hoje) dão 100% dos substats; slots passivos escolhidos manualmente dão 20%; o resto da coleção dá 0%. Todas as skills elegíveis continuam contando para os marcos.
- **PROVISÓRIO:** slots passivos por nível: 1 → 5, 10 → 10, 30 → 15, 60 → 20. Parcela passiva 20%.
- **P1 (REGRA):** colocar numa categoria uma skill que está na outra a move automaticamente, numa só operação validada pelo servidor; uma skill nunca ocupa slot ativo e passivo ao mesmo tempo; nenhuma skill possuída se perde.
- **P2 (REGRA):** durante encontro ativo ficam proibidos: reroll, aceitação de substats novos e mudanças dos loadouts ativo e passivo. Uma decisão de reroll pendente continua salva até poder ser resolvida.
- **P3 (REGRA, faixas PROVISÓRIAS):** marcos com retornos decrescentes por raridade (§6).
- **P4 (REGRA):** skills iniciais e Energy Blast não podem ser passivas nem receber reroll. Iniciais continuam contando para os marcos; Energy Blast continua fora.
- Mantidos: Speed máximo 32; DR base Common 0,2 p.p.; D2; preços D3; exatamente 1 Reforge Crystal por tentativa.
- **ABERTO / futuro:** seleção automática de passivas; baixa eficiência marginal do reroll em coleções grandes (simulação: ~+1,7% de dano com 100 tentativas em 24 skills com 1.000 skills) — regras e custos do reroll não mudam agora; `EncounterScaling` revisado com os bosses avançados; **hipótese de balanceamento futura (dono, 18/11/2026):** ampliar a qualidade dos substats de ±5% para ±10% (90–110%) — não decidida nem implementada, o runtime continua 9500–10500 (`tools/sim/params.QualityVariants` permite simulá-la).

## 22. Mastery elemental e nova progressão de XP (dono, 19/11/2026; Fase 2)

Contrato técnico congelado em 19/11/2026: `docs/design-v2/PHASE2_CONTRACT.md`. Substitui o que §2 e §7 deixavam aberto sobre estes pontos.

- **REGRA, Mastery:** seis Masteries independentes, 0 a 100, sem limite ligado ao nível do personagem. Progressão híbrida: ações elementais efetivas dão Mastery XP; a cada 5 níveis há uma prova de domínio obrigatória, e o nível do marco exige a XP e a prova. Progresso automático, sem aceitar nem resgatar. Cada marco dá um buff permanente. Provas avançadas podem exigir conteúdo ligado à progressão geral.
- **REGRA, derivados:** Lightning e Blue Fire → Fire; Ice e Healing → Water; Lava → Earth.
- **REGRA, buffs** (valores PROVISÓRIOS), por marco de 5 níveis: Fire +2% Damage; Water +5% HP; Wind +0,25 Speed; Earth +0,5 p.p. Crit Chance; Light +0,02 p.p./s HP Regen; Darkness +3 p.p. Crit Damage. No 100: +40%, +100%, +5, +10 p.p., +0,4 p.p./s, +60 p.p. São globais, permanentes, independentes do loadout e da relíquia, entram pela fonte de atributos existente, sem duplicar. Damage Reduction fica fora.
- **REGRA, fontes de XP:** todos os elementos evoluem por dano efetivo das suas skills, além das fontes especializadas.
  - Fire: dano direto, Burn, eliminações, combos ofensivos, dano explosivo.
  - Water: cura efetiva, autocura válida, congelamento e controle, recuperação em situação crítica, sobrevivência.
  - Wind: esquivas efetivas, mobilidade em combate, ataques em movimento, reposicionamento, ataques após esquiva.
  - Earth: dano bloqueado ou absorvido, barreiras, proteção própria e de aliados, interrupção, controle de posição.
  - Light: fortalecimento efetivo, dano adicional por buffs, precisão, suporte, janelas de vulnerabilidade.
  - Darkness: debuffs efetivos, redução de defesa e dano, dano adicional por enfraquecimento, controle, exploração de vulnerabilidades.

  Nada de XP por lançar no vazio nem por efeito sem utilidade.
- **REGRA, provas:** 20 por elemento (120). Estágios 1–20 Apprentice, 21–40 Adept, 41–60 Expert, 61–80 Master, 81–100 Grandmaster.
  - Tipos: cumulativos, dentro de um encontro, combos, eliminações sob condição, sobrevivência, precisão, cura, proteção, esquivas, controle e enfraquecimento, categorias de boss, Guardiões, skills aprimoradas por relíquia, encontros simultâneos e modificadores.
  - O 100 é uma prova suprema exclusiva: Fire Trial of Destruction (ofensiva, núcleos, combos, contra o tempo); Water Trial of Preservation (sobrevivência, cura, proteção de estruturas); Wind Trial of Freedom (mobilidade, plataformas, esquivas, inimigo veloz); Earth Trial of Fortitude (resistência, pontos estratégicos, barreiras); Light Trial of Radiance (precisão, mecanismos, fortalecimento); Darkness Trial of Corruption (enfraquecimento, vulnerabilidades, controle).
  - Permanentes, sem calendário. Viáveis em solo sempre que possível. Sem ciclos entre requisitos de Mastery e aquisição de skills.
  - Conteúdo que depende de Guardiões, relíquias, Ascended ou mecânicas inexistentes não é implementado agora: fica identificado como indisponível, sem conclusão automática falsa.
- **REGRA, retroatividade parcial:** objetivos cumulativos contam ações válidas desde a ativação da Mastery; objetivos situacionais só contam com a prova disponível; nada é inventado para ações nunca registradas.
- **REGRA, reserva:** com uma prova bloqueando, a XP excedente fica reservada até a quantidade necessária para o próximo marco de 5 níveis. Concluída a prova, a reserva é aplicada sozinha, respeitando o gate seguinte. Máximo 100. Funcionamento exato: contrato, seção 4.2.
- **PROVISÓRIO, duração da Mastery** (horas acumuladas de uso frequente do elemento; metas, não tempo online): 5 → 0,5; 10 → 2; 20 → 5; 30 → 12; 40 → 25; 50 → 45; 60 → 75; 70 → 110; 80 → 160; 90 → 230; 100 → 320. Várias Masteries progridem ao mesmo tempo.
- **REGRA, eventos de combate:** contrato compartilhado de fatos com autoria e impacto efetivo, produzidos só pelo servidor. Cobre autor, elemento principal e derivado, alvo e beneficiário, encontro, dano sem overkill, cura sem overheal, absorção real, dano adicional atribuível a buffs e debuffs, esquivas e interrupções válidas, sem contagem duplicada. Serve a Mastery, missões e recompensas futuras.
- **Hipótese futura, sem fórmula nesta fase:** a elegibilidade de drops poderá considerar contribuição de suporte e híbrida, efetiva, mensurável e proporcional ao encontro: aplicar um buff ou cura insignificante num aliado forte não basta. A infraestrutura mede o impacto real; a regra atual de 5% do dano continua.
- **REGRA, XP do personagem:** máximo 100; Early 1–29, Mid 30–59, End 60–100. Sem perda de XP ao morrer, sem limite diário, sem gate de missão, nenhum atributo pelo nível. Slots ativos e passivos preservados. Na troca de curva, o nível e a porcentagem até o próximo nível dos perfis existentes são preservados, numa conversão única.
- **PROVISÓRIO, metas acumuladas de XP:** 10 → 1 h; 20 → 3 h; 30 → 6 h; 40 → 21 h; 50 → 46 h; 60 → 86 h; 70 → 111 h; 80 → 146 h; 90 → 196 h; 100 → 266 h. Não são resultado confirmado enquanto não houver conteúdo e dados.
- **PROVISÓRIO, multiplicadores de XP:** Standard 1×, Enhanced 3×, Ascended 7×, Guardian 10×. Contratos semanais e diárias têm recompensas próprias; modificadores dão bônus a definir.
- **A1 (REGRA):** a curva de XP é calibrada pelo conteúdo planejado: Standard predominante no Early; Standard e Enhanced no Mid; Enhanced, Ascended e Guardiões no End. Não balancear toda a progressão só pelos Standard atuais.
- **A2 (REGRA):** o Dash universal sozinho não dá Mastery XP de Wind. Uma esquiva válida dá progresso de Wind se foi feita com uma habilidade de Wind ou seguida de ataque efetivo de Wind dentro de uma janela configurável (inicialmente 3 s). A mesma esquiva nunca conta duas vezes; sem ameaça real, nada conta.
- **A3 (REGRA):** provas temporárias só em DevMode para validar o motor, com progresso, provas e recompensas de teste totalmente isolados dos dados oficiais. Desligar o DevMode não concede benefício de produção vindo delas. Nenhuma habilidade oficial nova para validar a Mastery.
- **A4 (PROVISÓRIO; valores revistos pela F2 em 19/11/2026: Standard 1×, Enhanced 2×, Ascended 3,5×, Guardian 5×, ver §23):** Mastery XP por categoria, inicialmente Standard 1×, Enhanced 1,5×, Ascended 2,5×, Guardian 3×, sobre a Mastery XP de contribuição efetiva no encontro, independente da XP do personagem. Comparar a eficiência por hora por categoria (duração, contribuição, dificuldade, vitória) e evitar que farmar inimigos fracos seja desproporcional. Valores configuráveis, nunca alterados automaticamente pelas simulações.
- **REGRA, perfil V4:** migração segura; nível e porcentagem preservados com o arredondamento necessário; conversão única; dados da Fase 1 intactos; constantes da curva antiga preservadas; servidores antigos não sobrescrevem V4; migrações sequenciais e idempotência validadas.
- **REGRA, contribuição:** o suporte conta pelo impacto efetivo. Um iniciante não recebe crédito desproporcional por curar ou fortalecer um jogador de End Game. A regra de 5% do dano para recompensas não muda nesta fase.

## 23. Ajustes da Fase 2, requisitos de Mastery e direção de Guardiões/customização (dono, 19/11/2026)

Detalhes numéricos em `docs/design-v2/PHASE2_APPROVED_TUNING_2026-11-19.md`.

- **F2 (REGRA, valores PROVISÓRIOS):** Mastery XP por categoria: Standard 1×, Enhanced 2×, Ascended 3,5×, Guardian 5×. A
  XP do personagem continua 1× / 3× / 7× / 10×. Mastery 100 em cerca de 271 h é aceitável agora; os requisitos não sobem
  artificialmente para voltar às 320 h. Provas avançadas e conteúdo definitivo ainda podem mudar a duração real.
- **F3-a (REGRA futura, não implementada):** reduzir a eficiência de XP de quem está muito acima do poder esperado, usando
  como referência a vida teórica do boss sem o teto de escala.
  - **Decisão de 2026-11-20 (Fase 4):** τ 1,5 inicial; F3-a aplicada uma única vez; a MXP por ação se normaliza pela vida
    solo **com** teto (normalizar sem teto aplicaria a penalidade duas vezes).
  - Antes, revisar a avaliação de poder no `EncounterScaling`, cobrindo:
    - DPS das habilidades equipadas;
    - dano direto, periódico e em área;
    - cooldowns e tempo de execução;
    - ataque e defesa;
    - vida efetiva, regeneração, cura e proteção;
    - buffs e debuffs;
    - relíquias e Awakening;
    - suporte;
    - prevenção de manipulação por troca de equipamento, habilidade ou fonte de atributo;
    - justiça entre solo e grupo.
  - O nível nunca entra isolado.
  - Não punir quem joga bem nem o iniciante que contribui legitimamente.
  - Nunca penalizar chances de drop.
- **Curva de XP (REGRA):** a transição 50–60 → 60–70 é suavizada (redução gradual, sem degrau). As âncoras e as metas
  acumuladas ficam como estão; a curva não precisa ser estritamente crescente.
- **Mastery como requisito de habilidades (REGRA):** uso seletivo, nunca ligado à raridade.
  - Referências, não regras:
    - starters: nenhum;
    - convencionais: geralmente nenhum;
    - elementais especializadas: 10–30;
    - secretas: 30–60;
    - avançadas: 60–90;
    - supremas: possivelmente 100.
  - Uma Mythic pode não exigir Mastery alta, e uma Rare pode exigir domínio avançado.
  - Sem dependências circulares, inclusive entre elementos (validador da Fase 2).
- **Customização do boss desde o Early (DIREÇÃO; nomes PROVISÓRIOS; nada implementado):**
  - Early Game:
    - modelos iniciais;
    - cores;
    - peças corporais básicas;
    - **Lesser Guardians**, com dificuldade de Standard.
  - Mid Game:
    - **Guardians**, com dificuldade de Enhanced;
    - drops de cabeças, braços, pernas, torsos, chifres, caudas, armaduras e acessórios.
  - End Game:
    - **Greater Guardians**, com dificuldade de Ascended;
    - **Ancient Guardians**, com dificuldade superior;
    - peças exclusivas, asas, auréolas, estruturas especiais, peças animadas e efeitos visuais.
  - Guardiões distribuídos pelo mapa, com territórios, condições de invocação e drops próprios (complementa a §12).
  - **Peças corporais são cosméticas; itens de poder** determinam atributos e habilidades do boss. Os dois sistemas são
    independentes.
  - Os multiplicadores de XP e de Mastery XP dos Guardiões seguirão a dificuldade de cada categoria, e não "Guardian =
    End Game" para todos. Os valores atuais de `Guardian` valem até essa divisão existir.

## 24. Fase 3: economia básica, consumíveis, mercadores, diárias e calendário (dono, 19/11/2026)

Contrato técnico: `docs/design-v2/PHASE3_CONTRACT.md`. Simulação: `docs/design-v2/SIMULATION_ECONOMY_2026-11-19.md`.
Complementa §5, §9, §13, §14, §15 e §19. Valores **PROVISÓRIOS** salvo indicação.

- **Metas de moedas por hora (PROVISÓRIO):**

  | Estágio | Moedas/h |
  |---|---|
  | Early | 200–500 |
  | Mid | 800–2.000 |
  | End | 3.000–6.000 |
  | End otimizado | 8.000–12.000 |

- **Fontes planejadas:** bosses, Guardiões, missões comuns, diárias, contratos semanais e eventos.
- **Gastos planejados:** rerolls, consumíveis, modificadores, rituais de invocação, informações e pistas, oferendas para
  habilidades secretas.
- **Reroll (proposta, não definitiva):** Common 100, Uncommon 250, Rare 500, Epic 1.250, Legendary 5.000, Mythic 15.000
  moedas. Continua 1 Reforge Crystal por tentativa.
- **Trading (REGRA):** não existe no lançamento. Só será reconsiderado no futuro.
- **Farm AFK (REGRA):**
  - a economia não é balanceada considerando bots como jogadores padrão;
  - sem limite diário de moedas e sem penalidade baseada só no tempo jogado;
  - um fator de dificuldade relativa para moedas, semelhante à F3-a, fica para o futuro e **não** é aprovado agora;
  - a liberdade de farmar itens e habilidades de conteúdo antigo é preservada.
- **Consumíveis (REGRA; bônus e duração PROVISÓRIOS):**
  - três categorias: básica, avançada e superior;

    | Tipo | Básica | Avançada | Superior |
    |---|---|---|---|
    | Experience | +10% XP | +25% | +50% |
    | Fortune | +5% de chance relativa de drop | +15% | +25% |
    | Wealth | +10% moedas | +25% | +50% |
    | Mastery | +10% MXP | +20% | +35% |

  - 30 minutos de duração;
  - tipos diferentes funcionam juntos; o mesmo tipo não acumula intensidade;
  - o tempo restante é preservado ao desconectar e diminui enquanto o jogador está online, inclusive no HUB;
  - nunca concedem atributos diretos de combate.
- **Mercador permanente:**
  - poções básicas com estoque ilimitado;
  - poções avançadas com estoque diário limitado.
- **Mercador viajante:**
  - poções superiores, com estoque rotativo e limitado por jogador;
  - aparece a cada 4 horas (00h, 04h, 08h, 12h, 16h e 20h de Brasília), inicialmente por 30 minutos;
  - localização variável;
  - a chegada é notificada sem revelar o lugar;
  - trocar de servidor não renova o estoque individual;
  - no futuro poderá vender modificadores e pistas especiais;
  - estoque, preços e disponibilidade ainda dependem de balanceamento.
- **Missões diárias (REGRA; substitui o PROVISÓRIO de três missões da §13):**
  - quatro missões por dia; concluir três conta um dia no ciclo; a quarta é opcional, com recompensa individual;
  - objetivos podem avançar ao mesmo tempo;
  - meta de 5–10 minutos no total, em todos os estágios;
  - adaptadas às capacidades e ao conteúdo desbloqueado do jogador;
  - viáveis em solo e para builds diferentes;
  - não exigem gastar recursos, nem mecânica indisponível, nem progressão já maximizada.
- **Ciclo diário (REGRA):**
  - sete dias concluídos;
  - até dois dias perdidos no ciclo, consecutivos ou não; o terceiro dia perdido reinicia o ciclo;
  - recompensas já recebidas são preservadas;
  - dias 1–6 dão moedas, XP e poções; o dia 7 dá 1 Reforge Crystal;
  - ao completar, outro ciclo começa;
  - sem recuperação de dias por Robux.
- **Calendário (REGRA definitiva):**
  - horário de Brasília (UTC−3) para os eventos; internamente, UTC e timestamps Unix;
  - resets:

    | O quê | Quando (Brasília) |
    |---|---|
    | Diárias e lojas | 00h |
    | Contratos semanais | segunda-feira, 00h |
    | Weekly Blessing | expira segunda-feira, 00h |
    | Awakening | domingo inteiro |
    | Mercador viajante | 00h, 04h, 08h, 12h, 16h e 20h |

  - um `TimeService` central e autoritativo no servidor, sem depender do relógio do cliente;
  - contagens regressivas e identificadores estáveis de períodos;
  - relógio injetável nos testes.

## 25. Fase 3: decisões B1–B6 e decisões futuras (dono, 19/11/2026)

Contrato congelado: `docs/design-v2/PHASE3_CONTRACT.md`.

- **B1 (REGRA; valores PROVISÓRIOS):**
  - moedas de combate = metade da fórmula original × categoria: Standard 1×, Enhanced 10×, Ascended 30×, Guardião
    avançado 45×;
  - sem aumento extra;
  - o End otimizado chega a 8–12 mil moedas/h com bônus;
  - Guardiões de Early e Mid usarão o multiplicador da dificuldade deles;
  - XP, Mastery XP, `EncounterScaling` e chances de drop não mudam.
- **B2 (REGRA):**
  - recompensas das diárias concedidas automaticamente, com proteção contra duplicação;
  - quatro missões, três para contar o dia, quarta opcional com recompensa própria;
  - 5–10 min, objetivos simultâneos;
  - ciclo de 7 dias concluídos, até 2 faltas, reinício na 3ª;
  - dias 1–6 dão moedas, XP e poções; dia 7 dá 1 Reforge Crystal;
  - recompensas nunca retiradas.
  - O dono conhece e aceita que quem joga pouco raramente fecha o ciclo. A regra **não** é flexibilizada: esses jogadores
    evoluem por outros conteúdos, contratos semanais, drops de cristal futuros e códigos promocionais ocasionais.
- **B3 (REGRA):**
  - catálogo configurável sobre os fatos de combate existentes, com catálogo provisório em DevMode;
  - nenhuma missão com mecânica inexistente, skill indisponível, Mastery oficial desligada, recurso pago ou progressão
    maximizada;
  - pelo menos três objetivos realizáveis entre os quatro;
  - geração estável no dia: reconectar, trocar de servidor ou mudar o loadout não regenera.
- **B4 (REGRA; bônus aprovados, ver §24):**
  - **sem teto de ganho** de moedas, XP, MXP ou drops: cada poção dá o bônus inteiro durante o tempo restante;
  - jogadores avançados podem usar básicas com frequência ou sempre, e o balanceamento considera isso;
  - dose de 30 min; até 120 min acumulados por tipo;
  - a mesma potência estende sem acumular intensidade;
  - a mais forte substitui convertendo o tempo restante pelo valor; a mais fraca é recusada sem consumir;
  - tipos diferentes funcionam juntos;
  - pausa ao desconectar e corre online, inclusive no HUB;
  - reconectar ou trocar de servidor não restaura tempo;
  - nenhum atributo de combate.
- **B5 (REGRA):**
  - reroll Common 100, Uncommon 250, Rare 500, Epic 1.250, Legendary 5.000, Mythic 15.000 moedas, mais 1 Reforge Crystal;
  - o funcionamento do reroll é preservado (pendência, revisões, atomicidade, manter o anterior);
  - estoques:
    - básicas ilimitadas;
    - avançadas 2 por tipo por dia por jogador;
    - viajante com 3 ofertas rotativas × 1 unidade por jogador, a cada 4 h por 30 min;
    - trocar de servidor não renova.
  - Preços das poções provisórios (Wealth e Experience 10/110/710).
- **B6 (REGRA):** bônus só sobre fontes elegíveis de combate.
  - Experience: XP de combate. Wealth: moedas de combate.
  - Fortune: chance relativa de drops aleatórios elegíveis; nunca recompensas garantidas.
  - Mastery: MXP natural de ações efetivas.
  - Nunca multiplicam missões, diárias, contratos, ciclos, códigos ou concessões administrativas.
- **Persistência (REGRA):** TimeService e seções `daily`, `boosts` e `shop` no perfil V4, sem V5, sem alterar nem apagar
  dados existentes.
- **Decisões futuras (registradas, não implementar agora):**
  1. **Códigos promocionais ocasionais** (eventos, atualizações, comemorações, compensações), com recompensas
     configuráveis e resgate protegido contra duplicação.
  2. **Resistência à monopolização da arena por bots:** revisar filas, reservas, encontros abandonados e automação, sem
     prejudicar jogadores legítimos que repetem batalhas.
  3. **Redução de moedas por dificuldade relativa:** possibilidade futura, não aprovada para implementação.
  4. **Trading:** não haverá no lançamento.
