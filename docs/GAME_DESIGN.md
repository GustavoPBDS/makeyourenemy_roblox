# Game Design (decisões)

## Implementado
- Elementos: Fire, Water, Wind, Earth, Light, Darkness.
- Papel de cada elemento nas skills do jogador (direção oficial, 2026-11-15):
  - Fire: maior potencial de dano.
  - Water: cura, congelamento e dano moderado.
  - Wind: ataques cortantes, dano e mobilidade.
  - Earth: dano considerável, proteção, barreiras físicas, stun e explosões.
  - Light: ataques rápidos e buffs para o jogador e aliados.
  - Darkness: debuffs e ataques dimensionais e espaciais.
- Raridades: Common, Uncommon, Rare, Epic, Legendary, Mythic.
- Itens são permanentes; criar/derrotar boss não consome.
- Famílias corporais: HumanoidAgile (inicial), HumanoidTitan (bloqueada). No código as duas estão liberadas durante o desenvolvimento.
- Boss usa de 1 a 3 itens de poder, sem repetição. Stats = (base + soma dos bônus dos itens) × família. Elemento = o mais frequente (empate: primeiro item).
- Cada item dá ao boss a habilidade do seu `abilityId` (`Config/BossAbilities`).
- Um boss público por servidor, na arena, invocado pelo Boss Gate. Regras: `PROJECT_HANDOFF.md`.
- Progressão V1 (fundação):
  - Nível 1 a 100, em três estágios: Early Game (1–29), Mid Game (30–59), Endgame (60–100). O nível marca a jornada e libera conteúdo; não dá pontos nem aumenta atributos.
  - XP vem de vencer bosses, para quem tem direito à recompensa (≥ 5% de contribuição). O excedente passa de nível; no nível 100 o XP para.
  - Sete atributos: Max HP, HP Regen, Damage, Damage Reduction, Speed, Crit Chance, Crit Damage. Dano normal = base × (1 + Damage). Crit Damage é dano **adicional**: crítico = normal × (1 + Crit Damage); 100% = 2×.
  - A coleção de habilidades dá bônus permanentes: cada habilidade possuída soma o bônus da sua definição, uma única vez, equipada ou não.
  - Diferenças de jogo em relação a antes: a regeneração padrão do Roblox (cerca de 1% por segundo) foi substituída pela nossa, de 0,01% por segundo, então o jogador praticamente não se cura sozinho; ataques têm 5% de chance de crítico em dobro (+5% de dano médio). Vida, velocidade e dano normal não mudaram.
- Controles: M1 = ataque básico; Q = Dash, fixo e não substituível; Z, X, C, V = slots de skill 1 a 4; **E é reservada para interação com o mundo** (hoje o Boss Gate; no futuro NPCs, portões, altares de relíquias, contratos e outros objetos) e nunca ativa combate. No celular, botões de toque para o Dash e para cada slot ocupado.
- Skill System V1:
  - Slots por estágio: Z e X desde o nível 1; C a partir do 30; V a partir do 60. Liberam sozinhos ao atingir o nível.
  - O jogador equipa skills da própria coleção, uma por slot, sem repetir; pode trocar e remover, menos durante um encontro ativo. Elementos diferentes podem ser usados juntos.
  - O bônus permanente de uma skill vale por tê-la na coleção, equipada ou não.
  - Seis formas oficiais de obter skills: Skill Quests (principal), Boss Drops, Guardian Drops, Daily Rewards, Weekly Contracts e Events. Todas concedem pela mesma entrada no servidor.
  - Skills do jogador e itens de criação de boss são coisas separadas.
  - Skill inicial: todo jogador a tem desde sempre, em perfil novo ou antigo. Não é salva, não entra na coleção e não dá bônus permanente (é gratuita).
  - **Fireball** (Fire, Common, inicial) é a primeira skill oficial e a referência de qualidade de uma skill básica (`docs/ART_PIPELINE.md`). O jogador concentra fogo na mão (0,45 s) e arremessa uma esfera na direção mirada; ela explode no primeiro inimigo ou superfície sólida e deixa o inimigo queimando. Fora do alcance, apaga sem explodir.
  - Energy Blast continua só como ataque de teste, disponível enquanto `DevMode` estiver ligado, e não entra em coleção.
- Quest System V1 (só a infraestrutura; nenhuma missão oficial existe):
  - Missões são a principal forma de obter skills. Não se limitam a derrotar bosses: exploração, segredos, objetos, interação com o ambiente e desafios de combate.
  - Três formas: cumulativa (objetivos simultâneos), sequencial (uma etapa libera a próxima) e secreta (revelada aos poucos).
  - O progresso é automático: o jogador não precisa aceitar missões. Uma missão específica pode exigir início manual quando isso fizer parte do desafio.
  - Missões de skill são permanentes: não expiram.
  - Nada é creditado retroativamente: só conta o que acontece depois que o objetivo passa a contar. Condições como nível e tamanho da coleção são lidas do estado atual.
  - A recompensa é resgatada uma vez. Quem já tem a skill por outra fonte não ganha o bônus de novo.
  - A tecla E continua sendo a única tecla de interação com objetos do mundo.

## Provisório
- Itens iniciais: EmberCore (Fire), TideOrb (Water), GaleFeather (Wind), StoneFist (Earth), GlowShard (Light).
- Todo jogador tem ataque básico e Dash. Dano e cooldown do Dash e do Energy Blast de teste são provisórios.
- Fireball (`Config/Abilities`): cooldown 6 s; explosão 40; queimadura 4 a cada 0,5 s por 3 s (24); alcance 70; velocidade 70; raio de acerto 3; raio da explosão 6. Total 64 por uso (10,7 por segundo de cooldown), contra 20 do Dash (4 por segundo) e 10 por ataque básico. A explosão usa Damage e críticos; a queimadura usa Damage e nunca é crítica; acertar de novo reinicia a queimadura em vez de acumular.
- Atributos base (`Config/PlayerStats`): Max HP 100, HP Regen 0,01%/s, Damage +0%, Damage Reduction 0%, Speed 16, Crit Chance 5%, Crit Damage 100%. Limites: redução 75%, regeneração 5%/s, velocidade 32.
- Curva de XP (`Config/Progression`): `100 + 20 × (nível − 1)` por nível. XP por boss (`RewardConfig.Xp`): 50.
- Peso da sobrevivência no poder do jogador: 0 (só o dano conta na escala do boss).
- Todos os números de combate, recompensa e arena.
- Interface atual (será substituída).

## Planejado (não implementado — só direção; nada disto existe no código)

Fora de escopo, por decisão: armaduras, armas, pets e distribuição manual de pontos.

Progressão:
- Skills iniciais: todo jogador começa com seis skills básicas desbloqueadas, uma de cada elemento, e escolhe quais equipar em Z e X. O Dash continua fixo no Q. Só a Fireball existe; as outras cinco estão definidas e **não implementadas** (cada uma só entra no catálogo quando estiver completa, no padrão da Fireball):
  - Healing Wave (Water): cura em área e pequeno dano.
  - Gale Slash (Wind): dash seguindo WASD e corte de vento independente na direção mirada.
  - Stone Wall (Earth): barreira física temporária, com dano durante o surgimento.
  - Radiant Flash (Light): ataque rápido de luz e buff de velocidade para aliados.
  - Black Mist (Darkness): explosão de fumaça negra que causa cegueira e lentidão e reduz em 10 pontos percentuais a redução de dano dos inimigos.
- Skill básica adicional (não implementado): depois do primeiro boss do tutorial, o jogador escolhe uma skill básica a mais entre os seis elementos. Essas seis recompensas ainda serão definidas e produzidas.
- Referências de qualidade seguintes (não implementado): Frozen Tide (Water, intermediária) e Abyssal Gaze (Darkness, endgame). Com a Fireball, formam o padrão a ser seguido por qualquer sessão.
- O catálogo de skills: quantas por elemento, raridades, dano, cooldown e bônus de cada uma; chances de drop.
- As missões oficiais: objetivos, etapas, pré-requisitos e recompensas de cada Skill Quest; os objetos, NPCs, altares e regiões do mapa que elas usam.
- Guardian Drops, Daily Rewards, Weekly Contracts e Events como sistemas (a infraestrutura de missões já aceita novas categorias e novos eventos; expiração e reinício não existem).
- Nível 30: relíquias elementais. O jogador escolhe um elemento principal e evolui a relíquia para aprimorar as habilidades desse elemento (dano, buffs, VFX).
- Maestria elemental baseada em coleção.
- Despertar de habilidades no endgame, combinável com o aprimoramento por relíquia.

Conteúdo:
- Bosses avançados e ascendidos; modificadores de boss; boss semanal; desafios de endgame.
- Recompensas diárias.
- Tutorial individual com o primeiro boss (detalhes em `PROJECT_HANDOFF.md`).
- Monetização (futura).

Ainda sem definição: como se obtêm habilidades, fórmulas, raridades das habilidades, economia e recompensas.
Onde cada um desses sistemas se encaixa no código: `docs/ARCHITECTURE.md` seção 9.
