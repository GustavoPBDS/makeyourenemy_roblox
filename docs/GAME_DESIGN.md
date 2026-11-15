# Game Design (decisões)

## Implementado
- Elementos: Fire, Water, Wind, Earth, Light, Darkness.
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
  - Ainda não existe nenhuma skill oficial. Energy Blast é só um ataque de teste, disponível enquanto `DevMode` estiver ligado, e não entra em coleção.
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
- Atributos base (`Config/PlayerStats`): Max HP 100, HP Regen 0,01%/s, Damage +0%, Damage Reduction 0%, Speed 16, Crit Chance 5%, Crit Damage 100%. Limites: redução 75%, regeneração 5%/s, velocidade 32.
- Curva de XP (`Config/Progression`): `100 + 20 × (nível − 1)` por nível. XP por boss (`RewardConfig.Xp`): 50.
- Peso da sobrevivência no poder do jogador: 0 (só o dano conta na escala do boss).
- Todos os números de combate, recompensa e arena.
- Interface atual (será substituída).

## Planejado (não implementado — só direção; nada disto existe no código)

Fora de escopo, por decisão: armaduras, armas, pets e distribuição manual de pontos.

Progressão:
- Skills iniciais (aprovado, não implementado): todo jogador novo começa com seis skills básicas desbloqueadas, uma de cada elemento (Fire, Water, Wind, Earth, Light, Darkness), e escolhe livremente quais equipar em Z e X. O Dash continua fixo no Q. Ao derrotar o primeiro boss no tutorial individual, recebe uma sétima skill básica garantida. Nomes, danos, cooldowns, comportamentos e VFX dessas sete skills não foram definidos.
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
