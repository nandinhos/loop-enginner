# HANDOFF — Loop Enginner

Só o delta e a próxima ação. O estado e as provas ficam no
[STATUS](STATUS.md); o histórico, no [CHANGELOG](../CHANGELOG.md). Na
retomada, confronte este arquivo com `git status` e `git log`.

## Onde estamos (2026-12-10)

- A etapa 7 da onda [PLANO-v0.13.2-verify](dogfood/PLANO-v0.13.2-verify.md)
  foi feita localmente, sem push. O commit é `b9cfbb0`, `chore (release):
  publica a v0.13.2 (verify, painel, suíte e layout)`, na `dev`, seguido
  do `915d8e0`, `docs (release): corrige o verificador no exemplo de
  plano`.
  - CHANGELOG: `## v0.13.2 — 2026-12-10` junta as entradas de `Não
    lançado`, que ficou vazio. Os dois bullets de layout viraram um só
    (2.1.341 e 1.5.28, `r5` e `r6`).
  - STATUS: itens "Versão" e "Suíte" atualizados. Os três itens `sem
    release` passaram para `v0.13.2`. O A4 está registrado como não
    provado. A barreira do verify do Claude ficou precisa: sem `--isolate`,
    é só o prompt.
  - README, guia e `templates/PHASES.example.md`: o verificador "tem a
    instrução de só ler", e o modelo de ameaça do README descreve a barreira
    do verify de cada provider (o template entrou no `915d8e0`).
- Provas da etapa 7, sem as variáveis `CLAUDE*` da sessão:
  - `CI_REQUIRE_BWRAP=1 bash tests/run-tests.sh` deu 66 de 66, com saída 0
    e sem `PULADO`, na base `16c041a` (5m 23s) e no `915d8e0` limpo, que
    tem todas as edições da release (5m 20s). O commit seguinte muda só este
    HANDOFF, que nenhuma suíte lê.
  - `bin/loop-enginner doctor` mostra `ok` nos quatro providers: Codex
    0.172.0, Claude 2.1.341, AGY 1.5.28 e OpenCode 1.18.33.
- A `dev` local está à frente da `origin/dev` (`2c30f28`). A `main` e a
  `origin/main` seguem em `4dde301` (v0.13.1). Não há tag `v0.13.2`, e
  nada foi publicado.
- O worktree `~/projects/loop-enginner-dogfood`, a branch
  `dogfood/v0.13.2-verify` (já integrada) e os runners em `/tmp` continuam
  lá.

## Próxima ação

1. **Publicação, com o ok do humano numa linha antes do push:**
   - `git push origin dev` e o CI verde no SHA da `dev`;
   - `git switch main && git merge --ff-only dev`;
   - tag anotada `v0.13.2` na `main`;
   - `git push origin main v0.13.2` e o CI verde na `main`.
2. **Pós-publicação, na `dev`:** os runs do CI no STATUS (item "Suíte") e
   no HANDOFF. Mover `docs/PLANO-v0.13.2.md` e
   `docs/dogfood/PLANO-v0.13.2-verify.md` para `docs/arquivo/`, indexados
   no `docs/arquivo/README.md`, e consertar os links que apontam para eles.

## Decisões pendentes do humano

- Lições candidatas a memória, ainda não gravadas (as do `CLAUDE_MODEL` e
  das variáveis da sessão foram gravadas em 2026-12-10):
  1. um prompt que cita artefato do loop dá o caminho absoluto, porque
     `.loop-enginner/` fica no exclude e o ripgrep não o lista;
  2. nesta máquina, os pools de rede do Docker estão esgotados, e um clone
     com Sail precisa de uma sub-rede explícita num override excluído;
  3. um clone Laravel descartável precisa de `vendor/`, `.env` e
     `public/build`.
- Apagar o worktree do dogfood, a branch `dogfood/v0.13.2-verify` e os
  runners em `/tmp` depois da release.
- Verify do Claude sem restrição real de ferramentas (`--allowedTools` com
  `--dangerously-skip-permissions`; no run 4, 2 chamadas `Bash` só
  leitura). Proposta: v0.13.3, com `--tools` no lugar de `--allowedTools`,
  depois de conferir na documentação do Claude Code. A ajuda do `run` e o
  painel ainda dizem "read-only" do verificador. O README, o guia e o
  exemplo de plano já foram corrigidos na release. A ajuda e o painel mudam
  com essa correção, porque mexem nos snapshots.
- Variáveis da sessão do Claude Code herdadas pelo loop (`CLAUDE_EFFORT`
  etc.): o adapter só remove `CLAUDECODE`. Está no STATUS, em "Não
  provado". Proposta: medir na v0.13.3.
- Defeito do relatório visto no run 1 do `spadaer`, ainda sem correção:
  o rodapé de tokens do verify do Codex sai intercalado, e o modelo fica
  `n/d` no modo texto. Proposta: v0.13.3, junto com o modelo observado no
  painel.
- OpenCode: o humano conectou um provider em 2026-12-09, mas não disse
  qual.
- Apagar o clone `~/projects/le-debug-spadaer`: o run 4 já terminou, e a evidência está na auditoria.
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
