# HANDOFF — Loop Enginner

Só o delta e a próxima ação. O estado e as provas ficam no
[STATUS](STATUS.md); o histórico, no [CHANGELOG](../CHANGELOG.md). Na
retomada, confronte este arquivo com `git status` e `git log`.

## Onde estamos (2026-12-10)

- A onda [PLANO-v0.13.2-verify](dogfood/PLANO-v0.13.2-verify.md), aprovada
  pelo humano ("aprovo"), cumpriu as etapas 0 a 6, e só falta a 7 (release e publicação). A `dev` local está à
  frente da `origin/dev` (`2c30f28`), e `main` e `origin/main` seguem em
  `4dde301` (v0.13.1). Nada foi publicado.
- **Dogfood aprovado (tentativa 2, base `72243aa`, Claude sonnet/medium):**
  2 fases no 1º ciclo, em 17m26s, com `VEREDITO: APROVADO`, revisão R1–R5
  sem bloqueio e suíte local com 66 de 66. As fases foram integradas na
  `dev` por fast-forward (`667e9ef`, `f1a7484`). A prova está no STATUS.
- A tentativa 1 (base `0cc85cb`) reprovou por ambiente: o `CLAUDE_MODEL`
  vazava para a suíte. A correção é `b2cc865`, e a evidência está em
  `~/projects/loop-enginner-audit/v0.13.2-verify-0cc85cb/tentativa-1/`.
- **Run 4 no clone do `spadaer` (etapa 5):** verde no ciclo 1, em 1m33s.
  As sessões gravadas pelo Claude Code mostram `output_config.effort`
  `medium` na implementação e `high` no verify. O painel real mostra as
  três linhas novas. O A4 segue não provado. Evidência em
  `debug-real-spadaer/run4/` (`RESULTADO.md`, `SHA256SUMS`). Clone
  está no commit do run 4 (`cb5c08e`), com o Sail desligado por `down -v`.
  O original ficou igual à linha de base.
- **Remedições `r6` (etapa 6):** Claude 2.1.341 (`85d74e0`) e AGY 1.5.28
  (`8d8686f`, com o ok do humano: "remedir agy"). As duas saíram 0, sem
  `dentro`, e o `doctor` mostra `ok` nos quatro providers. Notas em
  `v0.13.0-medicao-3a8e436/medicao-NOTAS.md`.
- O worktree `~/projects/loop-enginner-dogfood`, a branch
  `dogfood/v0.13.2-verify` (já integrada) e os runners em `/tmp` continuam
  lá.

## Próxima ação

1. **Etapa 7, release v0.13.2 (sem cota, sem push):**
   - mover as entradas de `## Não lançado` para `## v0.13.2` no CHANGELOG
     e trocar a data do cabeçalho `## v0.13.2 — 2026-12-09` pela data real
     da release, porque o conteúdo da versão mudou em 2026-12-10;
   - no STATUS, atualizar o item "Versão" (o que a 0.13.2 traz agora:
     esforço do verificador, painel, suíte hermética para variáveis de
     provider, layouts do Claude 2.1.341 e do AGY 1.5.28) e o item "Suíte";
   - rodar `rg -n 'Read,Glob,Grep|somente leitura|só leitura|read-only' README.md docs/GUIA-USO-PORTATIL.md docs/dogfood/README.md`
     e corrigir qualquer texto que diga que o verify do Claude só tem
     ferramentas de leitura (o run 4 desmentiu isso; ver STATUS);
   - rodar a suíte completa sem as variáveis da sessão, com
     `CI_REQUIRE_BWRAP=1 bash tests/run-tests.sh` (a última foi em
     `f1a7484`, antes de `85d74e0` e `8d8686f`), e o `doctor` com `ok` nos
     quatro;
   - fazer o commit `chore (release): ...`.
2. **Publicação, com o ok do humano numa linha antes do push:**
   `git push origin dev` com o CI verde no SHA, `git switch main && git merge --ff-only dev`,
   tag anotada `v0.13.2`, `git push origin main v0.13.2` com o CI verde, e o
   commit de pós-publicação na `dev`: runs do CI no STATUS e no HANDOFF, e
   `docs/PLANO-v0.13.2.md` e `docs/dogfood/PLANO-v0.13.2-verify.md` para
   `docs/arquivo/`, indexados no `docs/arquivo/README.md`.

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
  depois de conferir na documentação do Claude Code.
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
