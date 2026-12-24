# HANDOFF — Loop Enginner

Só o delta e a próxima ação. O estado e as provas ficam no
[STATUS](STATUS.md); o histórico, no [CHANGELOG](../CHANGELOG.md). Na
retomada, confronte este arquivo com `git status` e `git log`.

## Onde estamos (2026-12-24)

- A v0.14.0 está preparada na `dev`, sem push: gate 3 com 10 tasks ou mais,
  relatório completo e reforço na rodada de debug. As provas com o Claude real
  que faltavam foram feitas em 2026-12-24 (US$ 0,55). Resultado, limites e
  evidência no STATUS.
- A última versão publicada é a v0.13.6: `main`, `origin/main` e a tag em
  `e5ed903`.
- O [plano](arquivo/PLANO-v0.13.6.md) foi arquivado. Ele lista o que observar
  na tarefa real.
- Evidência em `~/projects/loop-enginner-audit/v0.13.6-preflight-agy/`.
- Dois providers se atualizaram sozinhos, e o `doctor` avisa: Claude Code
  2.1.358 (layout medido na 2.1.346) e AGY 1.6.3 (medido na 1.5.31). Só
  importa com `--isolate`, e remedir gasta cota. O Codex e o OpenCode estão
  `ok`.
- A CLI está instalada nesta máquina: `~/.local/bin/loop-enginner` aponta
  para este repositório. O comando roda o que estiver em checkout aqui, hoje
  a `dev`.
- As sobras das ondas anteriores no `/tmp` (55 itens, cerca de 430 MB) foram
  apagadas com o ok do humano. As medições tinham cópia idêntica na auditoria.

## Próxima ação

**Publicar a v0.14.0**, com o ok do humano: push da `dev`, CI verde, promoção
para a `main` por fast-forward e tag. Depois, registrar os runs do CI no STATUS.

Para outra tarefa real, combinar antes com o humano:

- o projeto e a tarefa, com critérios que a suíte do projeto confira;
- o provider e o ok de cota. Em 2026-12-16 restavam 54% da semana na conta do
  ChatGPT (Codex e OpenCode) e 8% no AGY, que renova em 2026-12-19 às 20:48;
  confira de novo na hora;
- branch descartável ou `git worktree`, e o comando do painel (`watch`);
- se usa `--isolate`. Com Laravel Sail, o preflight recusa. Com o Claude ou o
  AGY, remedir antes o layout, 2 sessões em cada um.

## Decisões pendentes do humano

- Publicação da v0.14.0 (push da `dev`, promoção e tag).
- Lições pendentes: a da fase 9 no `gacpac-ti` (já corrigida aqui), a manter ou
  descartar com `loop-enginner lessons`.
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
