# HANDOFF — Loop Enginner

Só o delta e a próxima ação. O estado e as provas ficam no
[STATUS](STATUS.md); o histórico, no [CHANGELOG](../CHANGELOG.md). Na
retomada, confronte este arquivo com `git status` e `git log`.

## Onde estamos (2026-12-16)

- A v0.13.5 está publicada: `main`, `origin/main` e a tag anotada `v0.13.5`
  em `27aee55`, com a suíte em 72 de 72 local e o CI verde na `dev`, na `main`
  e na tag (runs no STATUS).
- A `dev` está à frente de `origin/dev` só com docs: o plano da v0.13.6 e
  este registro. Sem push, à espera do ok.
- O trabalho está em pausa: o humano está em outro projeto. Nenhum código da
  v0.13.6 foi escrito.
- A CLI está instalada nesta máquina: `~/.local/bin/loop-enginner` aponta
  para este repositório. O comando roda o que estiver em checkout aqui, hoje
  a `dev`.
- O Claude Code se atualizou sozinho para 2.1.348, e o layout foi medido na
  2.1.346: o `doctor` avisa. Os outros três estão `ok`.
- Restam no `/tmp` sobras de ondas anteriores, de 2026-11-21 a 2026-12-10,
  cerca de 430 MB, sem conferência contra a auditoria: cinco
  `medicao-layout.*` (`0lbM0Sg4`, `40N7toco`, `IXkHvzmJ`, `TxHFEHrE`,
  `knFRvDsX`), `le-verifica/{agy,claude,codex,fallback,r2}`, `le-real.*`,
  `le-sonda-*`, `le-audit-*`, `le-preflight.*`, `le-juiz-base.*` e logs
  `le-*.log`. Apagar só com o ok do humano.

## Próxima ação

Decisão do humano (2026-12-16): em vez da onda com cota em laboratório,

1. **Fechar a v0.13.6 só com a correção do AGY**, sem cota:
   [PLANO-v0.13.6](PLANO-v0.13.6.md). Primeiro passo: teste vermelho do
   preflight, com mock.
2. **Usar o loop numa tarefa real de um projeto do humano.** O que falhar ou
   faltar ali define a versão seguinte. O plano lista o que observar.

Para a tarefa real, combinar antes com o humano:

- o projeto e a tarefa, com critérios que a suíte do projeto confira;
- o provider e o ok de cota. Em 2026-12-16 restavam 54% da semana na conta do
  ChatGPT (Codex e OpenCode) e 8% no AGY, que renova em 2026-12-19 às 20:48;
  confira de novo na hora;
- branch descartável ou `git worktree`, e o comando do painel (`watch`);
- se usa `--isolate`. Com Laravel Sail, o preflight recusa. Com o Claude, remedir
  antes o layout (2.1.348 instalado, 2.1.346 medido), o que gasta 2 sessões.

## Decisões pendentes do humano

- Qual projeto e qual tarefa usar no passo 2.
- Push dos commits de docs da `dev`.
- Bypass do AGY: repetir ou não a sonda. No verify, o AGY roda com o
  sandbox dele, mas um comando com `BypassSandbox=true` saiu do sandbox sem
  pedir aprovação (AGY 1.5.18, 2026-11-28; `curl` com 200). Falta provar que,
  sob `--isolate`, esse comando continua preso no `bwrap`: na sonda de
  2026-11-29 o modelo nem tentou. Repetir gasta cota e exige que o humano
  aprove no AGY ou desligue o hook do CEH. Não contornar. Recomendação:
  deixar como está e usar `--isolate` com o AGY. Detalhes no STATUS.
- Apagar o backup `~/.gemini/antigravity-cli/plugins.bak-agy_iso_home`.
- Tags históricas `v0.1.0`–`v0.6.0` (candidatos no
  [handoff arquivado](arquivo/HANDOFF-ate-v0.9.0.md)).

## Regras que não mudam

- Run real consome cota: só com o ok explícito do humano.
- Todo run real lançado de dentro do Claude Code (`ciclo.sh`, run 4,
  `mede.sh`) sai sem as variáveis da sessão, calculadas na hora do
  lançamento, e não por uma lista fixa:
  `env $(env | cut -d= -f1 | grep '^CLAUDE' | grep -vx CLAUDE_CODE_EXPERIMENTAL_CODE_MODE | sed 's/^/-u /') <comando>`. Fica só a `CLAUDE_CODE_EXPERIMENTAL_CODE_MODE`,
  que vem do `.zshrc` do humano.
- `git push`, tags e `./install-global.sh` também só com o ok do humano.
- Commits em pt-BR, sem `Co-Authored-By` (ver `AGENTS.md`).
- Evidência antes de afirmar. Um critério tem que provar que a ação
  aconteceu: ausência de efeito não prova nada.
- Não contornar o hook do CEH nem os bloqueios de segurança.
- Segredo nunca aparece no chat, em log, em commit ou em argumento de
  comando. Conferência só por metadado (caminho, tamanho, modo, igual ou
  diferente). Entrada de segredo só no terminal do humano, sem eco, para um
  arquivo privado referenciado pela configuração.
- Comandos `sudo` vão para o terminal do humano, sem `!` na frente.
- `strace` instalado no sistema (6.8) para as medições de layout.
