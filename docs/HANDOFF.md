# HANDOFF — Loop Enginner

Só o delta e a próxima ação. O estado e as provas ficam no
[STATUS](STATUS.md); o histórico, no [CHANGELOG](../CHANGELOG.md). Na
retomada, confronte este arquivo com `git status` e `git log`.

## Onde estamos (2026-12-16)

- A v0.13.4 está publicada: `main`, `origin/main` e a tag anotada `v0.13.4`
  em `f4cf1a3`, com a suíte em 71 de 71 local e no CI da `dev`, da `main` e
  da tag (runs no STATUS). A `dev` segue a `main` com o registro de
  pós-publicação.
- O plano da versão foi para `docs/arquivo/PLANO-v0.13.4.md`.
- O `doctor` mostra `ok` nos quatro providers: Codex 0.172.0, Claude Code
  2.1.346, AGY 1.5.31 e OpenCode 1.18.33. Os providers se atualizam
  sozinhos; uma deriva nova pede remedição, com cota e ok do humano.
- Evidências da onda: `~/projects/loop-enginner-audit/v0.13.4-modelo-observado/`
  e `~/projects/loop-enginner-audit/v0.13.4-derived-from/`.
- Descartáveis guardados, com a evidência já na auditoria:
  `/tmp/le-runner-8102927`, `/tmp/le-verifica/{claude-tools,a4,opencode}`,
  `/tmp/le-verifica/a4-suite.sh`, `/tmp/le-verifica/a4-protecao.sha256`,
  os registros das sondas da v0.13.4 em
  `~/.claude/projects/-tmp-claude-1000-s-199553861966-scratchpad-sonda-0134-{antes,depois}`,
  os DIR de medição `/tmp/medicao-layout.{FdPWSacG,cpLJZQtT,5HHywDCZ,n8Pmp8HB}`
  e os registros de sessão do Claude Code em
  `~/.claude/projects/-tmp-le-verifica-claude-tools` e
  `~/.claude/projects/-tmp-le-verifica-a4`. Apagar só com o ok do humano.

## Próxima ação

Nenhuma em andamento. O humano vai alinhar a próxima sequência numa sessão
nova, a partir das candidatas abaixo. Cada uma pede plano e, se usar engine
real, ok de cota. A recomendação é começar pela 1: é a pendência de
segurança que a revisão automática apontou na v0.13.4, e se testa com mock.

Candidatas:

1. Variáveis da sessão do Claude Code herdadas pelo gate 2, pelo hook e
   pelas sessões do Codex, do AGY e do OpenCode. Sem `--isolate`, entre elas
   vão o endereço e o token da caixa de mensagens de quem lançou, e o gate 2
   consegue conectar (mock com socket vivo). Sob `--isolate`, o endereço não
   passa e o socket fica inacessível; só o token passa. Tirar no núcleo, uma
   vez só, com a lista num lugar comum.
2. Esforço do Codex, do AGY e do OpenCode provado com engine real.
3. Rodada de Debug Sistemático sobre um vermelho natural (não plantado), e
   a rodada nos outros providers.
4. Prompt do gate 3 comum aos quatro providers: permite comandos rápidos,
   mas o verify do Claude não tem mais shell (STATUS, "Não provado").
5. Rótulo "read-only" da ajuda do `run` e do painel: alinhar à barreira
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
