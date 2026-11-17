# Water V1 (e Lightning) no Studio: registro da primeira rodada

Worktree `MakeYourEnemy-Integration`, Play na visão Client, roteiro `tools/vfxlab/MYEVfxSuite.lua`. Relatórios do
dono: `stress`, `mixed`, `cleanup`, `heavy` (2026-11-17, 11:17 a 11:30). A imagem e o vídeo citados pelo dono não
chegaram à sessão: o diagnóstico visual abaixo vem do código, das texturas e dos relatórios.

## 1. Avaliação do dono
- "Gostei da direção artística de Water, especialmente Healing H2." H2 fica **como está** (nenhum ajuste).
- Problema: "em determinadas perspectivas, a frente da massa líquida parece vazia, oca ou incompleta. O rastro e as
  laterais aparecem, mas a cabeça do projétil não possui volume suficiente."
- Desempenho de Water e Healing promissor; limpeza com zero sobras em todas as linhas.

## 2. Falhas de carregamento (investigadas antes de mexer em texturas)
| Id | Chave | Tipo | Nome no Roblox | Moderação | Conteúdo |
|---|---|---|---|---|---|
| 93221227516410 | `LightningStudyCrackle` | Image (1) | igual à chave | Completed | não baixado |
| 103899703537930 | `WaterCrest` | Image (1) | igual à chave | Completed | não baixado |
| 113177408030374 | `WaterPuddle` | Image (1) | igual à chave | Completed | não baixado |
| 113841773454962 | `WaterFilm` | Image (1) | igual à chave | Completed | miniatura confere com o PNG |
| 109723258485401 | `WaterFoam` | Image (1) | igual à chave | Completed | miniatura confere com o PNG |

Fonte: API pública do Roblox (`economy.roblox.com/v2/assets/<id>/details` e `thumbnails.roblox.com/v1/assets`),
consultada em 2026-11-17. As 30 chaves foram conferidas do mesmo jeito, e todas batem. Criador: a conta do dono.
Envio: 13:58 UTC (10:58 no horário do teste), cerca de 20 a 30 minutos antes das rodadas.

**Conclusão:** os ids estão certos, são imagens, pertencem ao dono e foram aprovados na moderação. O Output do
Studio registrou `failed due to: No asset content representation found while do_not_fallback_to_baseline is set to
true`. A hipótese é indisponibilidade logo depois do envio, enquanto o Roblox ainda processava as imagens. Ainda
falta repetir o teste para confirmar. Nenhum id foi trocado e nenhuma textura foi publicada de novo.

**Efeito no teste:** um id com falha deixa a camada invisível, porque não há substituto. Na rodada, a cabeça ficou
sem `WaterFoam` e o corpo sem `WaterFilm`. Isso agravou a frente vazia, mas não a explica sozinho (seção 3).

## 3. Frente oca: diagnóstico
| Hipótese | Resultado |
|---|---|
| Textura ausente | **Contribui**: `WaterFoam` (espuma da cabeça) e `WaterFilm` falharam nessa rodada |
| Orientação do `Trail` | Descartada: mesma convenção (U 0 na ponta nova) da `FireballV2Trail`, aprovada no Studio sem a cópia invertida. `WaterFlow1..4` têm o nariz cheio em U 0 |
| Estiramento | Descartado: corpo de 34 × 0,32 ≈ 10,9 studs por 2,3 de largura (4,7:1) para uma imagem de 5,3:1 |
| Orientação dos `Attachment`s | Sem defeito: os do corpo ficam nos lados da cabeça, e o `Trail` usa `FaceCamera` |
| Geometria do meio arco | **Contribui**: visto de frente, o arco do `WaterCurl` contorna um espaço sem nada dentro |
| Transparência e ordem de desenho | Secundária: corpo com 0,05; sem ordenação garantida entre `Trail` e `Beam` |
| **Perda de volume pela perspectiva** | **Causa principal**: um `Trail` é uma fita. Vista de frente (ou de trás, na ponta), ela se reduz a uma linha. Na cabeça só sobravam o arco e a espuma, que não ficava na cabeça (partículas soltas a 34 studs/s ficam para trás) |

## 4. Correção (Luau, sem textura nova)
- Camada `front` em `WaterCurrent.luau`: partículas `WaterDropRound` voltadas para a câmera, presas à cabeça
  (`LockedToPart`).
  - Ficam a 0,1 da largura atrás da ponta, dentro do nariz do corpo.
  - São cerca de 4 por corrente, em todos os tiers (é o próprio corpo, então não depende da qualidade).
  - Surgem e somem com transparência, e giram até ±20°.
- `WaterDropRound` já tem as três cores do corpo (realce claro, azul médio, lado escuro).
- Presets: `head = { size = 0.95, life = { 0.14, 0.22 }, rate = 24 }`, e C com `size = 0.8`, porque a crista já
  ocupa a frente. `size` é o diâmetro visível em fração da largura. `Water.tune("B", { head = { size = 0 } })`
  desliga a camada, para comparar antes e depois.
- Fica igual: corpo, película, meio arco, espuma, gotas, crista, impacto, qualidade, noite e toda a cura (H1/H2).
- Valores são escolha técnica inicial, ajustáveis por `tune`. **TESTE MANUAL** decide.

## 5. Relatório de carregamento (lab e roteiro)
- **Antes:** `ASSET_LOAD_FAILED x61: ... could not load <id>`. Uma linha por código, a contagem misturava assets e
  rodadas, e só ficava o último id. A pré-carga também repetia o mesmo id para cada emissor.
- **Agora:**
  - uma linha por asset, com a chave do `Config/VfxAssets`, as vezes e os efeitos;
  - cada rodada do relatório ganha `load failed (this run): <Chave id> xN`;
  - a linha de erro do próprio motor (`ContentId: ... failed due to: ...`) entra na rodada aberta;
  - a pré-carga pede cada id uma vez por rodada.
- Roteiro: cada linha `[VFXSUITE]` ganha `LOAD FAILED <chaves>` daquela etapa. `Su.readiness()` agora carrega cada
  id publicado e lista os que falharem naquele momento.

## 6. Pendente (TESTE MANUAL)
Repetir as rodadas com `ASSET_LOAD_FAILED` e conferir a frente da corrente de vários ângulos
(`docs/VFX_LAB.md` 13.6).
