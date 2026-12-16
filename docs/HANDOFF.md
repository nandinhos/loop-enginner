# HANDOFF — Loop Enginner

Só o delta e a próxima ação. O estado e as provas ficam no
[STATUS](STATUS.md); o histórico, no [CHANGELOG](../CHANGELOG.md). Na
retomada, confronte este arquivo com `git status` e `git log`.

## Onde estamos (2026-12-15)

- A v0.13.3 está publicada: `main`, `origin/main` e a tag anotada
  `v0.13.3` em `09dab6c`, com a suíte em 69 de 69 local e no CI da `dev`,
  da `main` e da tag (runs no STATUS). A `dev` segue a `main` com o
  registro de pós-publicação e, só local (sem push), a correção de redação
  `b67af86` e o plano da v0.13.4.
- O plano da versão foi para `docs/arquivo/PLANO-v0.13.3.md`.
- O `doctor` mostra `ok` nos quatro providers: Codex 0.172.0, Claude Code
  2.1.346, AGY 1.5.31 e OpenCode 1.18.33. Os providers se atualizam
  sozinhos; uma deriva nova pede remedição, com cota e ok do humano.
- Evidências da onda: `~/projects/loop-enginner-audit/v0.13.3-supervisor-janela/`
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

Executar o [plano da v0.13.4](PLANO-v0.13.4.md), começando pelo item 1a. O
plano cobre o modelo observado do OpenCode no painel e no relatório e as
variáveis que a sessão do Claude Code passa às sessões filhas. Nenhum
código mudou ainda.

Espera o ok do humano: a cota do item 4b (2 sessões curtas do sonnet). Os
outros itens não dependem dela.

Candidatas para depois da v0.13.4:

1. Esforço do Codex, do AGY e do OpenCode provado com engine real.
2. Rodada de Debug Sistemático sobre um vermelho natural (não plantado), e
   a rodada nos outros providers.
3. Prompt do gate 3 comum aos quatro providers: permite comandos rápidos,
   mas o verify do Claude não tem mais shell (STATUS, "Não provado").
4. Rótulo "read-only" da ajuda do `run` e do painel: alinhar à barreira
   por provider, com os snapshots.
5. Variáveis da sessão do Claude Code herdadas pelas sessões do Codex, do
   AGY e do OpenCode, pelo gate 2 e pelo hook.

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
