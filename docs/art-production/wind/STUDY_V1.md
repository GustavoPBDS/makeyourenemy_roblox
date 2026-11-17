# Wind V1: estudo direcionado e kit experimental (branch `content`, base `main@2c6dc39`, 2026-11-17)

Wind é elemento oficial. Modo: `/mye-art-production build`, com o plano aprovado pelo dono no pedido ("sem aprovação
intermediária"). Estudos visuais, não skills: nada de dano, empurrão, alcance ou cooldown.

## 1. Referências realmente abertas
| ID | Observado | Uso no kit |
|---|---|---|
| W-RAM-07 `[FOLHA]` | Faixas largas brancas semitransparentes, de contorno rasgado em zigue-zague, atravessam a cena em profundidades diferentes (na frente e atrás dos corpos); alguns riscos curtos e claros soltos. | Faixas pálidas de C em raios e alturas diferentes; borda rasgada da `WindBand`; riscos soltos. |
| W-RAM-08 `[FOLHA]` | Arcos verdes finos e estreitos cruzando o quadro em ângulos diferentes; fragmentos do chão levantados; no chão, cortes cruzados em X com poeira; depois riscos brancos finos e nuvens de poeira. | A inclinada (nunca horizontal), riscos de ponta na lâmina, detritos e poeira no contato. |
| Yoshida p.140 `[LIVRO]` | Vento desenhado como linhas de concentração saindo de um ponto; legenda: curvar um pouco as linhas dá espessura. Fragmentos angulosos soltos. | Linhas de concentração do contato com leve curva (aceleração lateral nas faíscas). |
| Yoshida p.166–167 `[LIVRO]` (redemoinho, Y-A05) | A capa é puxada, ondula e volta ao repouso em 6 desenhos; legenda: no vento, a ondulação (なびき) também importa. | C cresce, ondula (raio "respira") e se dissipa esticando; o arrasto conta tanto quanto a forma. |

Já registradas antes: W-RAM-05 e Yoshida p.175 (`knowledge/Wind.md`). Áudio: fora do escopo.

## 2. Direção (conceito único)
Vento é **linha e espaço vazio**. Nenhuma camada é corpo fechado:
- borda fina quase branca;
- corpo verde muito claro, translúcido;
- espaço vazio entre as camadas, que faz parte do desenho.

| Etapa | A lâmina | B corrente | C vórtice |
|---|---|---|---|
| Aparecer | a 70 %, abre em 2 desenhos | a faixa e os fios se abrem em 3 degraus | sobe do chão em 4 degraus |
| Viajar / manter | crescente inclinado 18°, com 2 ecos menores atrás e riscos nas pontas | faixa voltada à câmera, 3 fios em raios, voltas e sentidos diferentes, riscos e grãos arrastados para trás | 5 fitas (fios e faixas) em alturas e raios diferentes, cada uma com sua velocidade; o raio respira; poeira girando na base, detritos subindo |
| Contato | parte em riscos que continuam; arcos de pressão abrem em 4 degraus | pressão maior (×1,35); os fios se afastam e param | — |
| Sumir | afina pelas pontas em 5 desenhos | os rastros acabam sozinhos | estica (raio ×1,6, altura ×1,3), afina e some em 0,8 s |

**Pressão:** 2 arcos parciais (130° e 85°), inclinados em planos diferentes, mais linhas de concentração, poeira rala
e detritos. Nunca um anel fechado nem simétrico.

## 3. Técnica (decisões novas)
- **Fita** (`Wind/WindRibbon`): uma polilinha de Beams `FaceCamera` sobre Attachments compartilhados, um por vértice.
  - Cada vértice tem largura e transparência próprias, o que permite pontas de largura zero e esmaecer por partes.
  - Como cada segmento gira em torno do próprio eixo para a câmera, uma curva lê de frente, de lado e de cima. Só uma reta vista exatamente de ponta some.
  - A lâmina tem os dois pontos (`bow`) dobrados para fora do plano: vista de trás do lançador ainda é curva, não um traço.
- **Faixa de B:** `Trail` com `FaceCamera`, para ser lida também de cima. Os fios de B continuam Trails radiais que giram, e por isso torcem e não somem juntos.
- **Envelope assimétrico** (`Ribbon.taper`, pico fora do meio): crescente com largura máxima a ~40 % do comprimento.
  - Ao sumir, o envelope é elevado a uma potência crescente: as pontas somem primeiro.
- **Duas texturas, máscaras brancas tingidas pelo kit:**
  - `WindStrands`: fios partidos com pontas afiadas;
  - `WindBand`: borda clara, corpo pálido, serrilhas horizontais na borda interna.
  - Ambas se repetem ao longo da fita (`Wrap`, `TextureSpeed` para o fluxo).
- **Reaproveitado, sem id novo:** `LightningStudySpark` (riscos e linhas), `EarthDust` (poeira), `EarthChips` (detritos).
- **Infraestrutura:**
  - `KitTuning` (presets e ajuste ao vivo);
  - `Vfx/KitDriver` novo, genérico: um Heartbeat para todas as execuções;
  - reserva de Beams e Attachments esvaziada com a última execução;
  - LOD por distância (120) e orçamento de Beams vivos (900);
  - pré-carregamento via `assets` do demonstrador.
- **Cores:**
  - borda (250, 253, 255);
  - corpo (214, 240, 226);
  - faixa (226, 232, 236);
  - `LightEmission` 0,15: sem neon.

## 4. Entregáveis
- Kit: `src/client/Vfx/Wind/` (`init`, `WindPresets`, `WindRibbon`, `WindFx`, `WindScenes`), `src/client/Vfx/KitDriver.luau`.
- Demonstrador: `Effects/WindStudy` (`WindStudy/A|B|C`).
- Assets: `assets/Wind/v1/publish/` (2 PNG + `manifest.json`); ids em `tools/vfx/ids/WindV1.txt`; gerador `assets/VfxLibrary/prototypes/wind/export_wind_v1.py`.
- Imagens: `assets/Wind/v1/preview_textures.png` (cada faixa repetida duas vezes, no piso claro e no escuro) e `preview_scenes.png` (maquete das fitas, cores chapadas: **não é o Roblox**).
- Testes: `tests/specs/WindVfx.spec.luau` (registro, pontas finas, pressão, LOD, texturas estritas, parar a qualquer momento, sobreposição, limpeza).

## 5. Estado e riscos
- **TESTADO (harness):** ciclo de vida e contrato. **NÃO TESTADO:** aparência, leitura por ângulo e custo no Studio (ids vazios: as fitas não aparecem até publicar).
- Riscos a conferir no Studio:
  - quebra visível entre segmentos de Beam nas curvas fechadas de C;
  - `LightningStudySpark` pode parecer elétrico demais com tinta branca;
  - a faixa de B, voltada à câmera, pode parecer um tubo se ficar opaca (transparência 0,72);
  - a poeira de Terra pode ficar cinza demais em piso escuro.
- Custo previsto em High:
  - A: ~30 Beams;
  - C: ~50 Beams, mais 3 emissores de poeira e 1 de detritos.

## 6. Studio (dono, 2026-11-17, `integration`): aprovado como kit experimental V1, com refinamento artístico pendente
Ids das 2 texturas publicados (`assets/Publish/LavaWindV1/`).

`WindStudy/C` ×10 (`MYEVfxLab`):

| Casts | Quadro médio / p95 | FPS mín. |
|---|---|---|
| 190 | 16,8 / 19,0 ms | 27 |

**Limites destes números:**
- uma execução, num computador só (o do dono), no Studio;
- os trechos enviados **não comprovam a limpeza residual**: não trazem a linha de sobras do relatório;
- nada medido em celular nem no cliente publicado.
- O trecho não traz Lua, Beams nem instâncias.

**Pendências para o refinamento artístico (não resolvidas):**
1. Legibilidade, principalmente de dia.
2. Investigar transparência, contraste, LOD e carregamento das fitas.
3. Leitura das lâminas e correntes sem transformar o vento em massa sólida.
