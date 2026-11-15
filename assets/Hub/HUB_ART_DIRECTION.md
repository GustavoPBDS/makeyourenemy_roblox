# Central HUB — Art Pass V1: "Santuário dos Seis"

Estado: **proposta para avaliação visual**. Nada foi aplicado ao mapa. Renders em `renders/`.

## 1. Direção artística

**Conceito.** A praça central é um santuário antigo erguido no ponto de encontro dos seis elementos
(Fire, Water, Wind, Earth, Light, Darkness). Um anel de seis pilares, cada um guardando o emblema de um
elemento e um braseiro aceso, cerca o **Selo dos Seis**: um piso em mosaico cujos seis raios coloridos apontam
para o pilar do seu elemento. O jogador nasce no centro do selo, dentro do anel, e sai por seis arcos abertos.

**Relação com o que já existe.** O BossGate e a FrozenForest são frios: ardósia azul-escura, prata, gelo. O HUB
é o lugar quente e seguro do jogo: calcário cor de areia, bronze, ferragens escuras. A ardósia azul do portão volta
no HUB como acento (faixa dos pilares, telhados das lanternas, tímpanos, incrustações do piso) e as gemas da pedra-chave
dos arcos usam o mesmo azul das gemas do portão, para o mundo ler como um só.

**Paleta (sRGB).** Calcário 192/174/142 (claro 216/200/170, escuro 150/132/104) · Ardósia 56/64/82 · Bronze 136/100/56 ·
Ouro 226/190/112 · Elementos: Fire 236/118/54, Water 62/136/206, Wind 178/226/198, Earth 176/126/64,
Light 250/226/150, Darkness 98/62/152. Vegetação 52/98/54 → 118/166/86, flores 236/214/196.

**Linguagem de formas.** Arquitetura estilizada de proporções generosas (pilares de 11 studs, arcos de 16), molduras
simples com chanfros marcados, poucos ornamentos grandes em vez de muitos pequenos: faixa de ardósia com cravos de ouro
no pilar, volutas no capitel, dentículos no lintel, pedra-chave com gema. Nada de neon em superfície grande: a luz vem
das lanternas (vidro pequeno + PointLight) e dos braseiros (brasas + Fire + PointLight). Simetria só no anel central;
a borda da praça quebra a simetria com jardineiras, bancos e arbustos onde há espaço entre as saídas.

**Elementos.** Cada emblema é um medalhão de bronze sobre ardósia com um anel incrustado na cor do elemento e uma gema:
Fire = três chamas; Water = três ondas e uma gota; Wind = três rajadas em espiral; Earth = cordilheira sobre a linha do
chão com cristal; Light = sol de oito raios; Darkness = lua crescente com três estrelas.

## 2. Composição (coordenadas reais da praça)

Praça em `(0, 80)`, raio 60, como no blockout. Norte = -Z. Ângulos "Blender": 0 = leste, 90 = norte.

| Camada | O que | Onde |
|---|---|---|
| Selo | `HubSeal` (r 20), centro plano r 6,5 para o SpawnLocation | centro |
| Anel do santuário | 6 `HubPillar` + emblema + `HubBrazier` | raio 16, ângulos 0 Light, 60 Wind, 120 Water, 180 Darkness, 240 Earth, 300 Fire |
| Arcos | 6 `HubArch` entre pilares (vão 16 c/c, 13,6 de altura livre) | ângulos 30 + 60k: os eixos N (BossGate) e S (Collection) passam sob arcos |
| Lanternas do anel | 6 `HubLantern` atrás de cada pilar | raio 27 |
| Portais de saída | 2 `HubPillar` + `HubLintel` por saída (BossGate maior: vão 20, lintel ×1,3) + 2 lanternas | raio 52, nos 7 caminhos do blockout |
| Balaustrada | `HubBalustrade` (6 studs) + `HubBalusterPost`, aberta nas saídas (18; 26 no norte) | raio 57 |
| Verde e mobiliário | `HubPlanter` + arbusto, `HubBench`, arbustos soltos | raio 50–51 entre saídas; junto às lanternas do anel |
| Pisos (Parts do instalador) | PlazaPaving r 60 (Sandstone) e SanctuaryPaving r 21,5 (Slate) | sobre o Floor atual |

Espaço reservado: toda a coroa entre o raio 22 e o raio 48 fica livre para NPCs, relíquias, quadros de contratos e
missões; os tímpanos dos portais têm um medalhão liso para receber o brasão de cada região.

## 3. Assets (`exports/*.glb`, 1 unidade = 1 stud, origem no chão, frente = -Y no Blender / +Z no GLB)

| Asset | Tris | Tamanho (L×P×A) | Notas |
|---|---|---|---|
| HubPillar | 4 938 | 3,3 × 3,3 × 11,0 | emblema monta em (0, -0,55, 7,3) |
| HubArch | 1 936 | 15,4 × 2,3 × 4,7 (z 10,9–15,6) | vão 16 c/c, gema em ambas as faces |
| HubLintel | 2 172 | 16,6 × 2,1 × 5,6 | origem na base; medalhão = brasão futuro |
| HubLantern | 496 | 1,8 × 1,8 × 5,8 | 2 meshes: `_Stone`, `_Glass`; luz em (0, 0, 4,1) |
| HubBrazier | 1 220 | 2,8 × 2,8 × 1,5 | 2 meshes: `_Bowl`, `_Embers`; luz em (0, 0, 1,9) |
| HubSeal | 7 690 | 40 × 40 × 0,54 | relevo ≤ 0,24 acima da base de 0,3 |
| HubBalustrade | 1 168 | 6,0 × 0,9 × 2,9 | |
| HubBalusterPost | 284 | 1,2 × 1,2 × 4,2 | |
| HubPlanter | 208 | 4,5 × 4,5 × 1,3 | terra a 1,0 |
| HubBench | 204 | 4,8 × 1,5 × 1,6 | |
| HubShrubA / B | 2 600 / 2 598 | ≈ 3,6 × 2,5 × 2,3 | B tem flores |
| HubEmblem_× (6) | 1 078 – 2 802 | 3,0 × 0,5 × 3,0 | centrado no ponto de montagem |

Total do conjunto: **36 678** triângulos em 18 arquivos. Na composição completa (149 itens): ≈ **256 k** triângulos
e ≈ 450 instâncias (modelos, meshes, colisores e luzes) — o equivalente a 6 árvores da floresta (38–52 k cada).
Nenhuma mesh passa de 8 k.

Cor: só vertex colours (`Color`, byte, com oclusão ambiente já embutida). Sem UV nem textura: nenhum upload de
imagem, e o Roblox aplica o material da MeshPart por cima (deixar `Plastic`/`SmoothPlastic` e `Color` branco).

## 4. Arquivos

```
assets/Hub/
  hub_lib.py               helpers (torno, anéis, frames, materiais de render, bake de AO, export)
  generate_hub_assets.py   gera tudo -> HubAssets.blend, exports/*.glb, HubAssets_stats.json
  hub_layout.py            layout (Python) -> compose_hub.py e bloco Lua do instalador
  compose_hub.py           cena de referência -> HubComposition.blend + renders/hub_*.png
  render_hub_previews.py   prévias por asset -> renders/preview_*.png
  inspect_hub.py           reimporta os GLB -> HubAssets_report.md
  HubAssets.blend          fonte editável (todos os assets lado a lado, 48 studs entre eles)
  HubComposition.blend     composição de referência (praça, caminhos, câmera, sol)
  exports/                 18 GLB
  renders/                 hub_overview, approach_south, sanctuary, pillar_detail, north_gateway, rim_walk,
                           flat_overview / flat_sanctuary (cor de vértice pura, sem material de render)
tools/InstallHubArt.lua    instalador REPORT / INSTALL / UPDATE / RESTORE
```

Comandos (na pasta `assets/Hub`):

```
blender --background --factory-startup --python generate_hub_assets.py            # [-- --no-ao] [--only A,B]
blender --background HubAssets.blend --python render_hub_previews.py -- 32 720
blender --background --factory-startup --python compose_hub.py -- 64 1600 900      # [view,view]
blender --background --factory-startup --python inspect_hub.py
python hub_layout.py --write-lua ../../tools/InstallHubArt.lua                      # depois de mudar o layout
```

## 5. Integração no Studio (só depois da aprovação)

1. Importar cada `exports/<Asset>.glb` (3D Importer, escala 1 unidade = 1 stud, sem textura) e mover para
   `ServerStorage.EnvironmentAssets.Hub.<Asset>` com o nome exato do arquivo. `Color` das MeshParts branco.
2. Colar `tools/InstallHubArt.lua` na Command Bar em modo Edit com `MODE = "REPORT"`: valida os 18 modelos, mostra o
   plano e não muda nada.
3. `MODE = "INSTALL"`: cria `Workspace.GameWorld.SpawnPlaza.HubArt` (pisos, santuário, portais, balaustrada, verde),
   move `SpawnDais`, `Post` ×4 e `Label` para `ServerStorage.EnvironmentBackups.HubArt` e baixa o `SpawnLocation` até o
   selo (só Y; `ALIGN_SPAWN = false` desliga). `Floor`, `Paths`, Terrain e as outras regiões não são tocados.
4. Se os emblemas ficarem virados para dentro: `FRONT_IS_POSITIVE_Z = false` e `MODE = "UPDATE"`.
5. `MODE = "RESTORE"` desfaz tudo (originais de volta, HubArt removido, SpawnLocation na altura original).

Colisão: as MeshParts ficam sem colisão; o instalador cria colisores invisíveis simples (cilindro no pilar, bloco na
balaustrada, cilindro raso no selo etc.). Arcos e lintéis ficam a ≥ 11 studs do chão. Luzes: `PointLight` em lanternas e
braseiros (`ADD_LIGHTS`), `Fire` nos braseiros (`ADD_FIRE`).

## 6. Pendências e limitações

- Renders Cycles usam um material procedural (grão, desgaste de arestas, poeira) que **não existe no Roblox**: no jogo
  a aparência fica entre os renders `hub_*` e os `flat_*` (cor de vértice + luz do Roblox).
- Importação no Studio não testada daqui: conferir cor de vértice, eixo da frente e escala no `REPORT`.
- Não há árvore do HUB ainda (só arbustos e jardineiras): candidato a V2 reutilizando `frozen_tree_lib` com paleta
  quente, ou um asset próprio.
- Sem água/fonte: o centro ficou livre por causa do SpawnLocation. Uma fonte em outro ponto da coroa fica para V2.
- Brasões de região nos tímpanos dos portais, NPCs, placas e relíquias: espaço reservado, nada feito.
- O caminho para a Expansion recebe portal igual aos outros; se a região for cortada, remover a entrada em `EXITS`.
