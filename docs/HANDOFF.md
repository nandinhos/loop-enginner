# HANDOFF — Loop Enginner

Só o delta e a próxima ação. O estado e as provas ficam no
[STATUS](STATUS.md); o histórico, no [CHANGELOG](../CHANGELOG.md). Na
retomada, confronte este arquivo com `git status` e `git log`.

## Onde estamos (2026-12-16)

- A v0.13.6 está preparada na `dev` e não foi publicada: o preflight confere
  o modelo e o esforço do AGY com a própria CLI (código final em `108e8f4`).
  Suíte em 73 de 73 local. A `dev` está à frente de `origin/dev`, que está em `27aee55`.
- A v0.13.5 segue como a versão publicada: `main`, `origin/main` e a tag em
  `27aee55`.
- O plano é o [PLANO-v0.13.6](PLANO-v0.13.6.md). Ele vai para
  `docs/arquivo/` depois da publicação.
- Evidência em `~/projects/loop-enginner-audit/v0.13.6-preflight-agy/`.
- Dois providers se atualizaram sozinhos, e o `doctor` avisa: Claude Code
  2.1.348 (layout medido na 2.1.346) e AGY 1.5.32 (medido na 1.5.31). Só
  importa com `--isolate`, e remedir gasta cota. O Codex e o OpenCode estão
  `ok`.
- A CLI está instalada nesta máquina: `~/.local/bin/loop-enginner` aponta
  para este repositório. O comando roda o que estiver em checkout aqui, hoje
  a `dev`.
- Restam no `/tmp` sobras de ondas anteriores, de 2026-11-21 a 2026-12-10,
  cerca de 430 MB, sem conferência contra a auditoria: cinco
  `medicao-layout.*` (`0lbM0Sg4`, `40N7toco`, `IXkHvzmJ`, `TxHFEHrE`,
  `knFRvDsX`), `le-verifica/{agy,claude,codex,fallback,r2}`, `le-real.*`,
  `le-sonda-*`, `le-audit-*`, `le-preflight.*`, `le-juiz-base.*` e logs
  `le-*.log`. Apagar só com o ok do humano.

## Próxima ação

1. **Publicar a v0.13.6, com o ok do humano:** push da `dev`, CI verde,
   `git merge --ff-only dev` na `main`, CI verde e tag anotada `v0.13.6`.
   Depois, registrar os runs no STATUS e arquivar o plano.
2. **Usar o loop numa tarefa real de um projeto do humano.** O que falhar ou
   faltar ali define a versão seguinte. O plano lista o que observar.

Para a tarefa real, combinar antes com o humano:

- o projeto e a tarefa, com critérios que a suíte do projeto confira;
- o provider e o ok de cota. Em 2026-12-16 restavam 54% da semana na conta do
  ChatGPT (Codex e OpenCode) e 8% no AGY, que renova em 2026-12-19 às 20:48;
  confira de novo na hora;
- branch descartável ou `git worktree`, e o comando do painel (`watch`);
- se usa `--isolate`. Com Laravel Sail, o preflight recusa. Com o Claude ou o
  AGY, remedir antes o layout, 2 sessões em cada um.

## Decisões pendentes do humano

- Publicar a v0.13.6 (push, `main` e tag).
- Qual projeto e qual tarefa usar no passo 2.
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
