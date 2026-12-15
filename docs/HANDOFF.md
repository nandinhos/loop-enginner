# HANDOFF — Loop Enginner

Só o delta e a próxima ação. O estado e as provas ficam no
[STATUS](STATUS.md); o histórico, no [CHANGELOG](../CHANGELOG.md). Na
retomada, confronte este arquivo com `git status` e `git log`.

## Onde estamos (2026-12-15)

- A v0.13.3 continua sem publicação. A `dev` local está 9 commits à
  frente da `origin/dev` (`91bbc09`), contando este handoff. Entre eles: a release `eab96f8`, a janela de
  trava do teste `ab133bf`, o handoff `15116fb`, a correção do supervisor
  `75e85d4` e a remedição do Claude `6141f30`. A `main` e a `origin/main`
  seguem em `51416ab` (tag `v0.13.2`). Árvore limpa.
- **Supervisor corrigido (`75e85d4`):** espera o loop sair depois do `TERM`
  por até `LOOP_ENGINNER_SUPERVISOR_TERM_GRACE` (padrão 30 s), e uma
  retomada recusada no preflight encerra com `recovery_required` e
  relatório. Detector `test-supervisor-term-grace`, vermelho na base e
  verde com a correção, com os dois mutantes pegos. Suíte 69 de 69.
- **Claude Code 2.1.346 remedido (`6141f30`, `r8`):** saída 0, e o
  `layout_version` passou para 2.1.346.
- **AGY 1.5.31 não passou (`r7`, saída 4):** a credencial declarada
  `antigravity-oauth-token` não existe mais, e o token está em
  `antigravity-oauth-token-unified`, não declarado no adapter (somente
  leitura sob `--isolate`). O run terminou e não houve escrita recusada no
  estado. O `layout_version` do AGY ficou em 1.5.28, e o `doctor` mostra
  deriva só nele. Detalhes no STATUS e em
  `~/projects/loop-enginner-audit/v0.13.0-medicao-3a8e436/medicao-NOTAS.md`.
- Evidência do supervisor em
  `~/projects/loop-enginner-audit/v0.13.3-supervisor-janela/` (`LEIA.md`).
- Descartáveis da onda anterior, ainda guardados, com a evidência já na
  auditoria: `/tmp/le-runner-8102927`,
  `/tmp/le-verifica/{claude-tools,a4,opencode}`,
  `/tmp/le-verifica/a4-suite.sh`, `/tmp/le-verifica/a4-protecao.sha256`,
  `/tmp/medicao-layout.FdPWSacG` e os registros de sessão do Claude Code em
  `~/.claude/projects/-tmp-le-verifica-claude-tools` e
  `~/.claude/projects/-tmp-le-verifica-a4`. Os DIR das medições de hoje,
  `/tmp/medicao-layout.cpLJZQtT` e `/tmp/medicao-layout.5HHywDCZ`, entram
  na mesma lista. Apagar só com o ok do humano.

## Próxima ação

O humano decide o AGY antes da publicação:

1. **Ajustar o adapter e remedir:** declarar
   `antigravity-oauth-token-unified` como `cred` no `state_layout` do
   `adapters/agy.sh`, no lugar do `antigravity-oauth-token`, com teste, e
   decidir o `-unified-session` (vazio hoje). Depois, `mede.sh r8 agy`, que
   é outra medição e pede outro ok de cota. Com saída 0, o
   `layout_version` passa para 1.5.31.
2. **Publicar com o AGY em deriva:** a v0.13.3 sai com o Claude remedido e
   o AGY em 1.5.28, e o ajuste do adapter vai para a v0.13.4.

Publicação, nos dois casos: um commit de docs que move o "Não lançado"
para a seção v0.13.3 do CHANGELOG (data da publicação) e acerta a linha
"Versão" do STATUS; suíte completa e `doctor` no commit final;
`git push origin dev`, CI verde, `main` por fast-forward, tag anotada
`v0.13.3` no topo e push da `main` e da tag, com CI verde. Depois, um
commit na `dev` que move `docs/PLANO-v0.13.3.md` para `docs/arquivo/`,
registra os runs do CI no STATUS e reescreve este arquivo.

Candidatas à v0.13.4, a decidir pelo humano:

1. O ajuste do adapter do AGY, se não entrar na v0.13.3.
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
