---
name: audit
description: Auditoria estrutural do Make Your Enemy! (dependências, responsabilidades, duplicação, docs x código). Use quando pedirem /audit, revisão de arquitetura ou antes de um sistema novo grande. Só relata; não corrige.
---

# /audit — auditoria de arquitetura

Regras comuns e formato de relatório: `docs/TOOLKIT.md` (seções 2 e 5). Não alterar código.

1. Ler `docs/ARCHITECTURE.md`.
2. Rodar `.tools\lune\lune.exe run tools/dev/scan` e usar a saída como mapa (não abrir todos os arquivos).
3. Conferir, abrindo só o que for suspeito:
   - **Camadas**: `shared` não requer `server`/`client`; `client` não requer `server`; sem ciclos (o scanner acusa como PROBLEM).
   - **Ponto único**: remotes ligados só em `Main.server`; boss criado só por `ArenaService.summon`; dano só por `Boss:TakeDamage` / `CombatService.damagePlayer`; escala só em `EncounterScaling`; DataStore só em `PlayerDataService`.
   - **Responsabilidade**: módulo que cresceu demais ou mistura papéis (tamanho e número de dependências no `scan map`); lógica de jogo dentro de `client`; estado de jogo duplicado em dois módulos.
   - **Dados × lógica**: números mágicos fora de `src/shared/Config`; config sem uso; config que a lógica lê sem existir (o spec `Config` cobre o que já existe).
   - **Duplicação**: mesma regra em dois lugares (cooldown no cliente e no servidor é esperado; fórmula repetida não).
   - **Ciclo de vida**: todo objeto com `new` tem `Destroy` idempotente e é destruído por quem o criou.
   - **Docs × código**: `ARCHITECTURE.md`, `DEV_STATUS.md`, `PROJECT_HANDOFF.md`, comentários de cabeçalho dos módulos e mensagens do cliente ainda descrevem o código atual.
   - **Extensibilidade**: os pontos de `ARCHITECTURE.md` seção 9 continuam sendo o lugar certo para os sistemas planejados (`docs/GAME_DESIGN.md`, "Planejado").
4. Gravar `docs/audits/AAAA-MM-DD-audit.md` no formato padrão, continuando a numeração `MYE-NNN`.
5. Responder com: resumo por gravidade, o que é confirmado × suspeita, e o que precisa de autorização para mudar.
