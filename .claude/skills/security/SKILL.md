---
name: security
description: Auditoria de segurança do Make Your Enemy! - validação de remotes, autoridade do servidor, dano, recompensas, moedas, inventário, teleporte, fila, spam, cooldowns, dados persistentes e exploits de entrada/saída/reset. Use quando pedirem /security, ou ao adicionar remote ou sistema com recompensa ou persistência. Só relata; não corrige.
---

# /security — auditoria de segurança

Regras comuns e formato de relatório: `docs/TOOLKIT.md` (seções 2, 3 e 5). Não alterar `src/`.
Modelo de ameaça: o cliente é hostil. Dispara qualquer remote com qualquer argumento, em qualquer frequência e ordem; move o próprio personagem para qualquer lugar; sai, entra e reseta quando quer. Não altera estado do servidor nem lê `ServerScriptService` / `ServerStorage`.

1. Rodar `.tools\lune\lune.exe run tools/dev/scan remotes` e `.tools\lune\lune.exe run tests/run Remotes`. Todo remote precisa estar classificado no spec e ter handler só no sentido certo.
2. Para **cada remote cliente → servidor** (handlers em `src/server/Main.server.luau`), abrir o handler e responder:
   - Tipo, faixa, tamanho e NaN/inf de cada argumento são checados antes do uso?
   - O servidor decide sozinho quem é o alvo, quanto é o dano, qual é a recompensa e para onde é o teleporte?
   - Posse (item, habilidade, reserva) é conferida no servidor?
   - Há cooldown ou rate limit no servidor? A rejeição é barata?
   - A resposta vaza dado de outro jogador ou config só de servidor (`RewardConfig`)?
3. Fluxos a atacar (reproduzir no harness sempre que possível — `/find-bugs` passo 8):
   - **Dano**: de fora da arena, morto, fora de alcance, sem cooldown, com habilidade que não possui.
   - **Recompensa**: duas vezes (sair e voltar, dois encontros, concessão repetida), com menos de 5%, sem lutar.
   - **Moedas e inventário**: qualquer caminho em que valor do cliente chegue a `addCoins` / `addItem`.
   - **Teleporte**: entrar na arena sem o portão, voltar durante o bloqueio de morte, `ReturnToHub` de fora.
   - **Fila e reserva**: invocar sem reserva, furar a fila, duplicar entrada, segurar a arena, travar a fila ao sair.
   - **Spam**: inundar cada remote; custo por chamada rejeitada.
   - **Entrada, saída e reset**: sair durante `STARTING`, com save em voo, com reserva; resetar para fugir de penalidade; reentrar para zerar bloqueio.
   - **Dados**: carga que não conclui nunca escreve nem vira perfil padrão; só quem tem o session lock escreve; dado ilegível ou mais novo não é sobrescrito; nenhum módulo altera o perfil fora da API do `PlayerDataService`; valores são finitos e o saldo não fica negativo (`docs/PERSISTENCE.md`).
4. Conferir que nada de diagnóstico ou admin está em `src/` (ferramentas ficam em `tools/` e `tests/`, fora do Rojo). `GameConfig.DevMode` é item do `/release-check`.
5. Limite da plataforma (a posição do personagem é do cliente) só vira achado quando dá vantagem concreta; dizer qual.
6. Gravar `docs/audits/AAAA-MM-DD-security.md` no formato padrão.
