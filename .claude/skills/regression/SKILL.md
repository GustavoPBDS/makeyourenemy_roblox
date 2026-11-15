---
name: regression
description: Verificação de regressão do Make Your Enemy! depois de qualquer alteração em src/ ou default.project.json - roda testes, scanner e rojo build, e lista o que ainda precisa de teste manual no Studio. Use quando pedirem /regression e ao terminar qualquer tarefa de código.
---

# /regression — verificação de regressão

1. Rodar `.tools\lune\lune.exe run tools/dev/check` (testes + scanner + `rojo build`). Mostrar o resumo real; não declarar que passou sem a saída.
2. Se um teste falhar: ler a mensagem e abrir só o spec e o módulo envolvidos. Decidir com evidência se o **código** regrediu ou se o **comportamento mudou de propósito**. Só no segundo caso atualizar o teste, dizendo qual regra mudou. Nunca enfraquecer nem apagar um teste para passar.
3. Se o scanner acusar PROBLEM: corrigir a causa (remote não declarado, `print` fora do `Log`, global obsoleto, camada errada).
4. Mudança de comportamento precisa de teste novo. Regras em `docs/TOOLKIT.md` seção 3 (remote novo, campo persistente novo, objeto com ciclo de vida, provar que o teste falha).
5. Listar o que a mudança exige de **TESTE MANUAL no Studio** (visual, físico, UI, streaming, cliente) em passos numerados; marcar o resto como TESTADO (harness) ou NÃO TESTADO.
6. Remote novo ou removido: lembrar de reiniciar o `rojo serve`.
7. Se a mudança alterou arquitetura, estado de um sistema ou regra do projeto: seguir `/update-docs`.
