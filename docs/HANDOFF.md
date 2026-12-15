# HANDOFF — Loop Enginner

Só o delta e a próxima ação. O estado e as provas ficam no
[STATUS](STATUS.md); o histórico, no [CHANGELOG](../CHANGELOG.md). Na
retomada, confronte este arquivo com `git status` e `git log`.

## Onde estamos (2026-12-15)

- A v0.13.3 está fechada no commit `chore (release)` de 2026-12-15, na
  `dev`, e a publicação foi aprovada pelo humano, desde que cada gate
  passe ("corrigir, remedir e posteriormente publicar", "adapte e
  remeça"). A `origin/dev` está em `91bbc09`, e a `main` e a `origin/main`
  seguem em `51416ab` (tag `v0.13.2`).
- Entram na versão, além do que já estava no `eab96f8`:
  - a correção do supervisor (`75e85d4`): espera o checkpoint antes do
    `KILL` (`LOOP_ENGINNER_SUPERVISOR_TERM_GRACE`, padrão 30 s) e encerra
    com `recovery_required` quando uma retomada é recusada;
  - a janela de trava de 6 s do `test-supervisor-report` (`ab133bf`);
  - o layout do Claude Code 2.1.346 (`6141f30`, `r8`) e do AGY 1.5.31
    (`f28639f` e `aeb85e6`, `r8`), com o token OAuth novo do AGY
    (`antigravity-oauth-token-unified`) declarado como credencial.
- O `doctor` mostra `ok` nos quatro providers.
- Evidências: `~/projects/loop-enginner-audit/v0.13.3-supervisor-janela/`
  e `~/projects/loop-enginner-audit/v0.13.0-medicao-3a8e436/`
  (`medicao-NOTAS.md`, r7 e r8).
- Descartáveis guardados, com a evidência já na auditoria:
  `/tmp/le-runner-8102927`, `/tmp/le-verifica/{claude-tools,a4,opencode}`,
  `/tmp/le-verifica/a4-suite.sh`, `/tmp/le-verifica/a4-protecao.sha256`,
  os DIR de medição `/tmp/medicao-layout.{FdPWSacG,cpLJZQtT,5HHywDCZ,n8Pmp8HB}`
  e os registros de sessão do Claude Code em
  `~/.claude/projects/-tmp-le-verifica-claude-tools` e
  `~/.claude/projects/-tmp-le-verifica-a4`. Apagar só com o ok do humano.

## Próxima ação

Publicar a v0.13.3: `git push origin dev` e CI verde; `main` por
fast-forward; tag anotada `v0.13.3` no topo; push da `main` e da tag, com
CI verde. Depois, um commit na `dev` que move `docs/PLANO-v0.13.3.md` para
`docs/arquivo/`, registra os runs do CI no STATUS e reescreve este
arquivo. Se um gate falhar, parar e perguntar ao humano.

Candidatas à v0.13.4, a decidir pelo humano:

1. Modelo observado no painel e no relatório: o OpenCode em modo texto dá
   `Observado: n/d nos logs`, embora o banco dele registre o modelo.
2. Esforço do Codex, do AGY e do OpenCode provado com engine real.
3. Rodada de Debug Sistemático sobre um vermelho natural (não plantado), e
   a rodada nos outros providers.
4. `CLAUDE_CODE_SESSION_ID` herdado: a sessão filha grava `derived-from`
   com o id da sessão de quem lançou o loop. Hoje só está documentado.
5. Prompt do gate 3 comum aos quatro providers: permite comandos rápidos,
   mas o verify do Claude não tem mais shell (STATUS, "Não provado").
6. Rótulo "read-only" da ajuda do `run` e do painel: alinhar à barreira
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
