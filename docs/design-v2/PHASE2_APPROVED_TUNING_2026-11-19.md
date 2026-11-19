# Fase 2: ajustes aprovados (F2, suavização da curva) e avaliação de persistência (2026-11-19)

Decisões do dono depois de `SIMULATION_F2_F3_2026-11-19.md`. Tudo abaixo continua sendo **hipótese de simulação**
(`tools/sim/progression_params.luau`), não medição.

Para reproduzir:
- `.tools\lune\lune.exe run tools/sim/progression` (com os valores do runtime);
- `.tools\lune\lune.exe run tools/sim/curve_compare` (curva antes/depois).

## 1. F2: Proposta A aplicada
- `Config/Mastery.CategoryMult = { Standard = 1, Enhanced = 2, Ascended = 3.5, Guardian = 5 }`.
- A XP do personagem não muda: `RewardConfig.Xp.CategoryMult` continua `1 / 3 / 7 / 10`.

### MXP/h por categoria (força relativa 1)

| Perfil | Standard | Enhanced | Ascended | Guardian |
|---|---|---|---|---|
| casual | 734 | 909 | 979 | 838 |
| efficient | 980 | 1147 | 1222 | 1122 |
| optimized | 1402 | 1533 | 1605 | 1586 |

### Horas até Mastery 50 / 100 (uso frequente)

| Perfil | Early | Mid | End |
|---|---|---|---|
| casual | 61,3 / 435,9 | 54,8 / 389,5 | 48,4 / 344,2 |
| efficient | 45,9 / 326,5 | 42,3 / 300,9 | 38,2 / **271,4** |
| optimized | 32,1 / 228,2 | 30,7 / 218,0 | 28,5 / 202,5 |

- As 271 h (efficient, End) foram aceitas pelo dono. A curva da Mastery **não** foi aumentada para voltar às 320 h.
- Provas avançadas e conteúdo definitivo ainda podem mudar a duração real.

### Farm de Standard contra Enhanced com força 1 (efficient)
Com a Proposta A, o Standard em relação ao Enhanced fica assim:
- poder 1: 0,85×;
- poder 5: 1,07×;
- poder 11: 1,18× (teto da escala);
- poder 20: 1,56×;
- poder 50: 1,90×.

O excesso acima do teto fica para a F3-a (seção 3), adiada.

## 2. Suavização da curva de XP (50–70)
Os trechos 50–60 e 60–70 formam **uma rampa de −51 XP por nível**: `slope = -51` nas âncoras 60 e 70 de
`Config/Progression.Xp.Anchors`, com suporte novo no `Progression/StepCurve`. Nenhuma âncora mudou.

### XP por nível

| Nível | 45–49 | 50 | 51 | 52 | 53 | 54 | 55 | 56 | 57 | 58 | 59 |
|---|---|---|---|---|---|---|---|---|---|---|---|
| Antes | 3125 | 5000 | 5000 | 5000 | 5000 | 5000 | 5000 | 5000 | 5000 | 5000 | 5000 |
| Depois | 3125 | 5230 | 5178 | 5128 | 5076 | 5026 | 4974 | 4924 | 4872 | 4822 | 4770 |

| Nível | 60 | 61 | 62 | 63 | 64 | 65 | 66 | 67 | 68 | 69 | 70–75 |
|---|---|---|---|---|---|---|---|---|---|---|---|
| Antes | 4490 | 4490 | 4490 | 4490 | 4490 | 4490 | 4490 | 4490 | 4490 | 4490 | 6285 |
| Depois | 4720 | 4668 | 4618 | 4566 | 4516 | 4464 | 4414 | 4362 | 4312 | 4260 | 6285 |

- **Antes:** degrau de −10,2% entre os níveis 59 e 60.
- **Depois:** cerca de −1% por nível, de 50 a 69, sem degrau no 60.
- **Limitação:** os degraus que já existiam nas pontas da rampa crescem um pouco.
  - No 50: de +60% para +67%.
  - No 70: de +40% para +48%.

  São fronteiras de trecho, da mesma natureza da curva Step em 30 e 40, por exemplo.
- **Alternativa não aplicada:** 50–60 plano e só 60–70 em rampa (−91 por nível). Mantém o degrau do 50 como está, mas
  concentra a redução no End.

### XP acumulada

| Nível | 50 | 55 | 60 | 65 | 70 |
|---|---|---|---|---|---|
| Antes | 56.000 | 81.000 | 106.000 | 128.450 | 150.900 |
| Depois | **56.000** | 81.638 | **106.000** | 129.088 | **150.900** |

### Tempo por trecho (horas, antes → depois)

| Perfil | 45–50 | 50–55 | 55–60 | 60–65 | 65–70 | 70–75 | 1–50 | 1–60 | 1–70 | 1–100 |
|---|---|---|---|---|---|---|---|---|---|---|
| casual | 17,7 → 17,7 | 28,4 → 29,1 | 28,4 → 27,6 | 18,1 → 18,6 | 18,1 → 17,5 | 25,3 | 65,3 | 122,0 | 158,1 | 382,1 |
| efficient | 12,5 → 12,5 | 20,0 → 20,5 | 20,0 → 19,5 | 12,5 → 12,9 | 12,5 → 12,1 | 17,5 | 46,0 | 86,0 | 111,0 | 266,0 |
| optimized | 8,4 → 8,4 | 13,5 → 13,8 | 13,5 → 13,2 | 8,4 → 8,7 | 8,4 → 8,2 | 11,8 | 31,0 | 57,9 | 74,8 | 179,5 |

**Impacto no resto da progressão:**
- os níveis 1–49 e 70–100 ficaram iguais;
- os tempos acumulados em 50, 60, 70 e 100 ficaram iguais (metas preservadas);
- dentro da rampa, cada metade de trecho muda cerca de ±0,5 h.

Slots, estágios e marcos não dependem do custo por nível, então nada mais muda.

## 3. F3-a: escolhida, implementação adiada
**Regra futura:** usar a vida teórica do boss **sem** o teto do `EncounterScaling` como referência para reduzir a XP e a
MXP de quem está muito acima do poder esperado. Ela depende de revisar antes a avaliação de poder do jogador, na futura
revisão do `EncounterScaling` (Desktop).

Requisitos registrados para essa revisão:
1. DPS estimado das habilidades equipadas.
2. Dano direto, periódico e em área.
3. Cooldowns e tempo de execução.
4. Capacidade ofensiva e defensiva.
5. Vida efetiva, regeneração, cura e proteção.
6. Buffs e debuffs.
7. Relíquias e Awakening.
8. Potencial de suporte.
9. Prevenção de manipulação do cálculo por troca de equipamentos, habilidades ou fontes de atributos.
10. Tratamento justo de jogadores solo e grupos.

Limites:
- o nível do personagem nunca entra isolado como poder;
- a F3-a não penaliza quem é eficiente por jogar bem, nem o iniciante que contribui legitimamente contra inimigos
  avançados;
- nenhuma penalidade nas chances de drop.

## 4. Persistência da curva suavizada (avaliação; nenhuma migração nova)
**Fatos:**
- A suavização só muda o custo dos níveis 50 a 69. Os níveis 1–49 e 70–100 são idênticos, testado em `Config.spec`.
- O único perfil V4 salvo fora do harness é o do dono no universo de teste 10776742534, no **nível 3**. O jogo publicado
  nunca rodou V4, então não há perfil V4 em produção.
- A fórmula congelada da migração V3 → V4 **não mudou**: `xp' = floor(xp × new(L) / old(L))`, com `old` congelado e `new`
  = curva vigente do V4. Um perfil V3 de nível 50–69 que migrar daqui em diante converte direto para a curva suavizada,
  preservando nível e porcentagem. É o comportamento correto, porque a fórmula mira a curva com que o perfil passa a ser
  lido.

**Conclusão:** **nenhum perfil salvo é afetado**, então **não é necessária nenhuma conversão nem V5** agora. Um perfil V4
que estivesse entre 50 e 69 manteria o nível e teria a XP limitada ao novo custo (`LevelMath.sanitize`). A porcentagem
mudaria no máximo cerca de 5% (razão entre os custos).

**Plano, se uma mudança de curva atingir níveis com perfis já salvos (por exemplo, depois de publicar V4):**
- campo `progression.curve`, com a revisão da curva em que a XP está expressa (ausente = revisão 1);
- tabelas de revisão congeladas no `ProfileSchema`, como a curva V3;
- conversão na leitura: `xp' = floor(xp × need_atual(L) / need_rev(L))`, limitada ao novo custo, gravando a revisão atual.
  É idempotente, porque com a revisão atual nada converte;
- campo novo compatível (servidores antigos preservam campos desconhecidos), sem subir `VERSION`;
- servidores com curvas diferentes durante uma publicação distorceriam só os níveis alterados. Por isso a troca de todos os
  servidores deve ser junta, como no V4.

Nada disso foi implementado. Fica para aprovação do dono quando for necessário.

## 5. Mastery como requisito de habilidades (regra; nada mudou nas skills)
- Uso **seletivo**, nunca derivado da raridade. Referências, não regras:
  - starters e habilidades convencionais: nenhum;
  - elementais especializadas: 10–30;
  - secretas: 30–60;
  - avançadas: 60–90;
  - supremas: possivelmente 100.
- Uma Mythic pode não exigir Mastery, e uma Rare pode exigir domínio avançado.
- **Formato:** `Abilities[id].requirements.mastery = { [elemento] = nível }`. O validador de ciclos
  (`MasteryProofs.cycles`), inclusive entre elementos, já lê esse campo.
- **Pendente:** exigir o requisito no desbloqueio (`ProgressionService.unlockAbility`, que hoje só checa `level`). Entra
  junto com a primeira skill que o usar, porque mexe em um sistema fora desta rodada.
- Nenhuma skill foi criada e nenhum requisito existente foi alterado.
