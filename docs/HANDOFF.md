# HANDOFF — Loop Enginner

Só o delta e a próxima ação. O estado e as provas ficam no
[STATUS](STATUS.md); o histórico, no [CHANGELOG](../CHANGELOG.md). Na
retomada, confronte este arquivo com `git status` e `git log`.

## Onde estamos (2026-12-29)

- A v0.14.0 está publicada (`21b160a`). A `dev` tem a mais, com commits locais
  sem push: caixa-preta, correções do `trace` e do painel e, agora, as etapas 1 e
  2 do plano da auditoria (gate 2, verificador e juiz). Provas e limites no STATUS.
- O ciclo 4 do `gacpac-ti` terminou (3 runs, 15 fases). A auditoria dos três está
  em `~/projects/loop-enginner-audit/auditoria-desempenho-2026-12-28/`.
- O `config.env` do `gacpac-ti` (fora do Git) tem agora 4 ciclos, limite de
  comando de 14 min e o padrão de falha de ambiente.
- A instabilidade do gate visual de lá aparece mesmo sem contêiner reiniciando:
  o experimento não confirmou essa hipótese. A suspeita atual é a rede espelhada
  do WSL, sem prova ainda.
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

A rodada 1 terminou aprovada e está na `dev` local, sem push (prova e tempos no STATUS).

A suíte e o juiz agora rodam em paralelo (números no STATUS).

O plano da rodada 2 está em `docs/dogfood/PHASES-v0.15.0-rodada2.md`, com as
autorizações ao lado. O `ciclo.sh` passa `LOOP_ENGINNER_FAST_TEST_CMD`, e o worktree já
está no ramo `dogfood/v0.15.0-rodada2`.

1. **O humano roda o preparo** (sem cota, pede `sudo`), depois do último commit na
   `dev`: `ENGINE=claude CICLO=v0.15.0-rodada2 bash ~/projects/loop-enginner-audit/operador/prepara.sh`.
   Commit novo na `dev` depois disso exige refazer.
2. **Com o ok do humano (gasta cota):** rodada 2 pelo `ciclo.sh`, com `MODEL=sonnet
   EFFORT=medium`. É a primeira prova real das mudanças da rodada 1, da suíte
   paralela e do andamento no painel. As quatro fases novas só entram em uso no run
   seguinte, porque quem conduz é o runner lacrado.

## Decisões pendentes do humano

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
