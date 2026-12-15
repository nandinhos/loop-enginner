# HANDOFF — Loop Enginner

Só o delta e a próxima ação. O estado e as provas ficam no
[STATUS](STATUS.md); o histórico, no [CHANGELOG](../CHANGELOG.md). Na
retomada, confronte este arquivo com `git status` e `git log`.

## Onde estamos (2026-12-15)

- A v0.13.3 continua sem publicação. A `dev` local tem o commit da release
  `eab96f8` e, logo depois, o `ab133bf` (`fix (tests)`) da janela de trava
  do `test-supervisor-report`, com a suíte em 68 de 68 local. A `origin/dev`
  está em `91bbc09`, e a `main` e a `origin/main` seguem em `51416ab`
  (tag `v0.13.2`).
- A publicação parou porque a suíte em `eab96f8` deu 67 de 68. O vermelho
  já existia antes da release (base `91bbc09` falha igual, sob a mesma
  carga) e tinha duas causas com o mesmo sintoma:
  - **Modo A, do teste, corrigido:** a janela de trava de 2 s, contada em
    segundos inteiros, matava retomadas saudáveis antes do provider. Ela
    passou a 6 s.
  - **Modo B, do produto, aberto:** o supervisor dá 1 s entre `TERM` e
    `KILL`, e o `KILL` pode cortar o checkpoint do `on_exit`. A retomada
    recusa e o supervisor desiste sem usar as retomadas. Ver STATUS, "Não
    provado". Sob carga, aparece em cerca de 1 de 36 execuções do teste.
- O `doctor` mostra deriva de layout no Claude Code (2.1.346, medido em
  2.1.345) e no AGY (1.5.30, medido em 1.5.28). Isso só gera aviso.
- Evidência da investigação em
  `~/projects/loop-enginner-audit/v0.13.3-supervisor-janela/` (`LEIA.md`).
- Descartáveis da onda anterior, ainda guardados, com a evidência já na
  auditoria: `/tmp/le-runner-8102927`,
  `/tmp/le-verifica/{claude-tools,a4,opencode}`,
  `/tmp/le-verifica/a4-suite.sh`, `/tmp/le-verifica/a4-protecao.sha256`,
  `/tmp/medicao-layout.FdPWSacG` e os registros de sessão do Claude Code em
  `~/.claude/projects/-tmp-le-verifica-claude-tools` e
  `~/.claude/projects/-tmp-le-verifica-a4`. Apagar só com o ok do humano.

## Próxima ação

O humano decide três coisas, cada uma com o próprio ok:

1. **Defeito do supervisor (modo B):** corrigir antes de publicar ou
   deixar para a v0.13.4. Caminho proposto: carência entre `TERM` e `KILL`
   dimensionada pela medição (o `on_exit` chegou a 0,94 s) e o atalho de
   preflight do supervisor valendo só para a tentativa inicial, para que
   uma retomada recusada termine em `recovery_required`, com relatório. A
   correção precisa de um detector que falhe sem ela (atraso injetado no
   `on_exit`, como no experimento da evidência) e de README, STATUS e
   CHANGELOG no mesmo commit.
2. **Publicação:** antes da tag, um commit de docs que move a entrada do
   `test-supervisor-report` de "Não lançado" para a seção v0.13.3 do
   CHANGELOG, porque a tag vai no topo e inclui a correção. Depois,
   `git push origin dev`, CI verde, `main` por fast-forward, tag anotada
   `v0.13.3` no topo e push da `main` e da tag.
   Depois, um commit na `dev` que move `docs/PLANO-v0.13.3.md` para
   `docs/arquivo/`, registra os runs do CI no STATUS e reescreve este
   arquivo.
3. **Remedição do layout** do Claude Code 2.1.346 e do AGY 1.5.30, que
   consome cota.

Candidatas à v0.13.4, a decidir pelo humano:

1. O defeito do supervisor, se não entrar na v0.13.3.
2. Modelo observado no painel e no relatório: o OpenCode em modo texto dá
   `Observado: n/d nos logs`, embora o banco dele registre o modelo.
3. Esforço do Codex, do AGY e do OpenCode provado com engine real.
4. Rodada de Debug Sistemático sobre um vermelho natural (não plantado), e
   a rodada nos outros providers.
5. `CLAUDE_CODE_SESSION_ID` herdado: a sessão filha grava `derived-from`
   com o id da sessão de quem lançou o loop. Hoje só está documentado.
6. Prompt do gate 3 comum aos quatro providers: permite comandos rápidos,
   mas o verify do Claude não tem mais shell (STATUS, "Não provado").
7. Rótulo "read-only" da ajuda do `run` e do painel: alinhar à barreira
   por provider, com os snapshots.

## Decisões pendentes do humano

- `./install-global.sh`: a CLI não está no PATH.
- Repetir a sonda de bypass do AGY. Exige aprovação no AGY ou desligar o
  hook do CEH. Não contornar.
- Apagar o backup `plugins.bak-agy_iso_home` do AGY.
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
