# Game Design: decisões V1 implementadas (e onde o V2 as muda)

**Fonte normativa desde 2026-11-18: `docs/GAME_DESIGN_V2.md`** (documento do dono). Este arquivo guarda o que o
código V1 **faz hoje**. Quando uma regra V1 implementada for diferente da V2, a regra V1 continua valendo no jogo até
a fase do V2 que a substitui; a marca **→ V2** aponta a seção nova. Plano por fases, dependências e divergências:
`docs/design-v2/PLAN.md`. Sistema planejado nunca aparece aqui como implementado.

## Implementado (V1)
- Elementos: Fire, Water, Wind, Earth, Light, Darkness. **→ V2 §1:** as vertentes pertencem ao elemento pai (Fire:
  fogo, raio, fogo azul; Water: água, gelo, cura; Earth: terra, lava) e não são elementos para Mastery ou relíquia.
- Papel de cada elemento nas skills do jogador (direção oficial, 2026-11-15):
  - Fire: maior potencial de dano.
  - Water: cura, congelamento e dano moderado.
  - Wind: ataques cortantes, dano e mobilidade.
  - Earth: dano considerável, proteção, barreiras físicas, stun e explosões.
  - Light: ataques rápidos e buffs para o jogador e aliados.
  - Darkness: debuffs e ataques dimensionais e espaciais.
- Raridades: Common, Uncommon, Rare, Epic, Legendary, Mythic (as das skills e as dos itens de boss são coisas
  separadas, V2 §0).
- Itens são permanentes; criar/derrotar boss não consome (confirmado em código e no Studio em 2026-11-18).
- Famílias corporais: HumanoidAgile (inicial), HumanoidTitan (bloqueada). No código as duas estão liberadas durante o desenvolvimento.
- Boss usa de 1 a 3 itens de poder, sem repetição. Stats = (base + soma dos bônus dos itens) × família. Elemento = o mais frequente (empate: primeiro item).
- Cada item dá ao boss a habilidade do seu `abilityId` (`Config/BossAbilities`).
- Um boss público por servidor, na arena, invocado pelo Boss Gate. Regras: `PROJECT_HANDOFF.md`. **→ V2 §11:**
  Enhanced/Ascended mudam comportamento, padrões e cenário, não só números.
- Progressão V1 (fundação):
  - Nível 1 a 100, em três estágios: Early Game (1–29), Mid Game (30–59), Endgame (60–100). O nível marca a jornada e libera conteúdo; não dá pontos nem aumenta atributos.
  - XP vem de vencer bosses, para quem tem direito à recompensa (≥ 5% de contribuição). O excedente passa de nível; no nível 100 o XP para. **→ V2 §2:** a curva V1 não é a desejada (Early ~2–3 tardes, Mid alguns meses); nova curva só depois de simular, com política para perfis existentes. **→ V2 §2:** a progressão continua depois do nível 100 (por outros sistemas). **→ V2 §11:** os 5% não servem como regra futura para suporte e grupos grandes.
  - Sete atributos: Max HP, HP Regen, Damage, Damage Reduction, Speed, Crit Chance, Crit Damage. Dano normal = base × (1 + Damage). Crit Damage é dano **adicional**: crítico = normal × (1 + Crit Damage); 100% = 2×.
  - A coleção de habilidades dá bônus permanentes: cada habilidade possuída soma o bônus fixo da sua definição (`bonuses`), uma única vez, equipada ou não. Nenhuma skill real tem `bonuses` hoje. **→ V2 §4 e §6 (substitui):** cada skill adquirida tem substats aleatórios próprios do jogador (100% equipada, 20% desequipada) e a coleção dá marcos a cada 10 skills de cada raridade.
- Controles: M1 = ataque básico; Q = Dash, fixo e não substituível; Z, X, C, V = slots de skill 1 a 4; **E é reservada para interação com o mundo** (hoje o Boss Gate; no futuro NPCs, portões, altares de relíquias, contratos e outros objetos) e nunca ativa combate. No celular, botões de toque para o Dash e para cada slot ocupado.
- Skill System V1:
  - Slots por estágio: Z e X desde o nível 1; C a partir do 30; V a partir do 60. Liberam sozinhos ao atingir o nível.
  - O jogador equipa skills da própria coleção, uma por slot, sem repetir; pode trocar e remover, menos durante um encontro ativo. Elementos diferentes podem ser usados juntos.
  - O bônus permanente de uma skill vale por tê-la na coleção, equipada ou não. **→ V2 §4 (substitui):** equipada 100%, desequipada 20%, não possuída 0.
  - Seis formas oficiais de obter skills: Skill Quests (principal), Boss Drops, Guardian Drops, Daily Rewards, Weekly Contracts e Events. Todas concedem pela mesma entrada no servidor. Só Skill Quest está ligada.
  - Skills do jogador e itens de criação de boss são coisas separadas.
  - Skill inicial: todo jogador a tem desde sempre, em perfil novo ou antigo. Não é salva, não entra na coleção e não dá bônus permanente (é gratuita). **→ V2 §4 e §6:** continua sem substats e sem reroll, mas **conta para os marcos de coleção** pela sua raridade.
  - **Fireball** (Fire, Common, inicial) é a primeira skill oficial e a referência de qualidade de uma skill básica (`docs/ART_PIPELINE.md`). O jogador concentra fogo na mão (0,45 s) e arremessa uma esfera na direção mirada; ela explode no primeiro inimigo ou superfície sólida e deixa o inimigo queimando. Fora do alcance, apaga sem explodir.
  - Energy Blast continua só como ataque de teste, disponível enquanto `DevMode` estiver ligado, e não entra em coleção, substats nem marcos. Com `DevMode` desligado, um loadout salvo com ela carrega vazio (`Skills.spec`).
- Quest System V1 (só a infraestrutura; nenhuma missão oficial existe):
  - Missões são a principal forma de obter skills. Não se limitam a derrotar bosses: exploração, segredos, objetos, interação com o ambiente e desafios de combate.
  - Três formas: cumulativa (objetivos simultâneos), sequencial (uma etapa libera a próxima) e secreta (revelada aos poucos).
  - O progresso é automático: o jogador não precisa aceitar missões. Uma missão específica pode exigir início manual quando isso fizer parte do desafio.
  - Missões de skill são permanentes: não expiram. **→ V2 §13, §14, §9:** diárias, contratos semanais e edições de Awakening expiram (precisam do serviço de calendário).
  - Nada é creditado retroativamente: só conta o que acontece depois que o objetivo passa a contar. Condições como nível e tamanho da coleção são lidas do estado atual. **→ V2 §7:** a retroatividade dos objetivos de Mastery é decisão aberta.
  - A recompensa é resgatada uma vez. Quem já tem a skill por outra fonte não ganha o bônus de novo.
  - A tecla E continua sendo a única tecla de interação com objetos do mundo.

## Provisório (valores no código hoje)
- Itens iniciais: EmberCore (Fire), TideOrb (Water), GaleFeather (Wind), StoneFist (Earth), GlowShard (Light).
- Todo jogador tem ataque básico e Dash. Dano e cooldown do Dash e do Energy Blast de teste são provisórios. O Dash percorre ~20,5 studs com `distance = 18` (decisão aberta, V2 §19).
- Fireball (`Config/Abilities`): cooldown 6 s; explosão 40; queimadura 4 a cada 0,5 s por 3 s (24); alcance 70; velocidade 70; raio de acerto 3; raio da explosão 6. Total 64 por uso (10,7 por segundo de cooldown), contra 20 do Dash (4 por segundo) e 10 por ataque básico. A explosão usa Damage e críticos; a queimadura usa Damage e nunca é crítica; acertar de novo reinicia a queimadura em vez de acumular.
- Atributos base (`Config/PlayerStats`): Max HP 100, HP Regen 0,01%/s, Damage +0%, Damage Reduction 0%, Speed 16, Crit Chance 5%, Crit Damage 100%. Limites: redução 75%, regeneração 5%/s, velocidade 32 (revisão por dados no V2 §4.2, não arbitrária).
- Curva de XP (`Config/Progression`): `100 + 20 × (nível − 1)` por nível. XP por boss (`RewardConfig.Xp`): 50.
- Peso da sobrevivência no poder do jogador: 0 (só o dano conta na escala do boss).
- Todos os números de combate, recompensa e arena.
- Interface atual (será substituída).

## Planejado
Tudo o que é planejado está em `docs/GAME_DESIGN_V2.md`, com as marcas REGRA / PROVISÓRIO / ABERTO, e nada disso
existe no código. Fora de escopo, por decisão: armaduras, armas, pets e distribuição manual de pontos.

Skills planejadas que continuam valendo (V2 §16): seis iniciais gratuitas, uma por elemento; só a Fireball existe.
Healing Wave (Water: cura em área e pequeno dano), Gale Slash (Wind: dash seguindo WASD e corte independente na
direção mirada), Stone Wall (Earth: barreira temporária com dano ao surgir), Radiant Flash (Light: ataque rápido e
buff de velocidade para aliados), Black Mist (Darkness: fumaça com cegueira e lentidão, −10 p.p. de redução de dano
dos inimigos). Skill extra do tutorial e referências Frozen Tide (Water) e Abyssal Gaze (Darkness): sem definição.

## Histórico: direções V1 substituídas pelo V2 (não usar)
- "Maestria elemental baseada em coleção" → Mastery por objetivos elementais automáticos, 0–100 por elemento (V2 §7).
- "No nível 30 o jogador evolui a relíquia" → relíquias sem níveis próprios; uma escolha no 30, outra no 60 e uma
  por marco 70–100, só uma ativa, aprimora as skills do elemento com versão reimaginada (V2 §8).
- "Despertar no endgame" sem regra → Awakening individual permanente, por evento de domingo (V2 §9).
- "Boss semanal" e "recompensas diárias" → contratos semanais com Weekly Blessing e missões diárias com ciclo de 7
  dias e tolerância de duas faltas (V2 §13, §14).
- "Bônus fixo por skill possuída" → substats aleatórios e marcos de coleção (V2 §4, §6).
- "Ainda sem definição: obtenção, fórmulas, raridades, economia" → definidos em parte no V2; o que segue aberto está
  no V2 §19.

Onde cada sistema se encaixa no código: `docs/ARCHITECTURE.md` seção 9 e `docs/design-v2/PLAN.md`.
