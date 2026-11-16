---
name: mye-vfx-lab
description: MYE VFX Lab do Make Your Enemy! - registrar efeitos visuais e versões no runtime client/Vfx, rodar os testes de ciclo de vida, e orientar a captura, comparação e leitura do relatório do laboratório no Studio (tools/vfxlab). Use quando pedirem /mye-vfx-lab, ao criar ou revisar o VFX de uma habilidade, ou ao investigar efeitos que não somem, assets provisórios e custo de VFX.
---

# /mye-vfx-lab — efeitos visuais no laboratório

Referência completa: `docs/VFX_LAB.md`. Não há acesso ao Studio daqui: o que é visual ou de desempenho real é
medido pelo usuário com o laboratório e entregue como `[VFXLAB-REPORT]` + vídeo.

## Versão de um look de skill oficial (Fireball e as próximas)
- Versão nova = `src/client/Vfx/Looks/<id>/v<n>.luau` derivando da anterior; declara `textures` e `settle`. Nasce
  experimental; o lab a lista como `<id>/v<n> [experimental]`. A versão do jogo só muda em `Config/VfxLooks`
  (decisão do dono). Contrato: `docs/VFX_LAB_INTEGRATION.md` seção 11. Testes: `tests/run VfxLooks` e `Vfx`.
- Impostor multidirecional: `Vfx/Impostor` (11.5); validação técnica com `impostorProbe` (`docs/VFX_LAB.md` seção 10).

## Registrar um efeito ou uma versão (efeitos do registro)
1. Um módulo em `src/client/Vfx/Effects/<Id>.luau` seguindo o contrato de `src/client/Vfx/init.luau`
   (id único, `version`, `ability`, `element`, `phases`, `duration`, `components`, `assets`, `play(ctx)` devolvendo
   `stop, duration`). Versão nova = módulo novo (`Nome@v2`); nunca editar a antiga durante uma comparação.
2. Tudo sob `ctx.parent`; `stop()` idempotente; durações divididas por `ctx.timeScale` se `supportsTimeScale`.
3. Ponte no jogo: se o servidor envia um `CombatFx` novo, uma linha em `Combat.client` (`fx.<Kind>` → `Vfx.play`).
   O servidor não muda; nenhum remote novo.
4. Teste de ciclo de vida em `tests/specs/Vfx.spec.luau` (instâncias, conexões e tarefas voltam à linha de base
   após a duração; `stop()` limpa). Rodar `.tools\lune\lune.exe run tests/run Vfx` e depois o `check`.

## Pedir a medição ao usuário
Procedimento exato (Play → visão Client → colar `tools/vfxlab/MYEVfxLab.lua`), a chave do efeito
(`_G.MYEVfxLab.list()`), as condições (`set { distance, camera, background, count }`) e o que devolver:
`capture("<chave>")` ou `compare("<A>", "<B>", "sequential")`, o texto `[VFXLAB-REPORT]` e o vídeo.

## Ler o relatório
- Avisos: `EFFECT_LEFTOVER` / `EFFECT_NOT_FINISHED` = limpeza quebrada (ver `stop` e `duration`);
  `DEFAULT_PARTICLE_TEXTURE` / `BUILT_IN_PARTICLE_TEXTURE` / `ASSET_*` (inclusive `ASSET_KEY_EMPTY`) = asset
  provisório ou id errado — **não avaliar a arte** enquanto houver; `EFFECT_LEFTOVER_ATTACHED` = sobra na mão ou no
  alvo; `IMPOSTOR_TEXTURE_MISSING` = folha do impostor sem id;
  `PERF_DEGRADATION` e "growth across N runs" = acúmulo entre disparos.
- Métricas são custo e limpeza (medidas). Qualidade artística é decisão humana: nunca derivar nota das métricas.
- Comparar versões só com runs nas mesmas condições (mesma linha `conditions`).

## Limites
Harness não simula física, renderização nem memória real; números só valem do Studio. Interface do laboratório e
aparência do palco são TESTE MANUAL.
