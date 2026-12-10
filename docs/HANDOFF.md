# HANDOFF — Loop Enginner

Só o delta e a próxima ação. O estado e as provas ficam no
[STATUS](STATUS.md); o histórico, no [CHANGELOG](../CHANGELOG.md). Na
retomada, confronte este arquivo com `git status` e `git log`.

## Onde estamos (2026-12-10)

- O [PLANO-v0.13.2](PLANO-v0.13.2.md) rodou A e B e preparou C, e a onda
  [PLANO-v0.13.2-verify](dogfood/PLANO-v0.13.2-verify.md), aprovada pelo
  humano ("aprovo"), está nas etapas 0 a 4. A `dev` local está à frente da
  `origin/dev` (`2c30f28`), e `main` e `origin/main` seguem em
  `4dde301` (v0.13.1). Nada foi publicado.
- **Dogfood aprovado (tentativa 2, base `72243aa`, Claude sonnet/medium):**
  2 fases no 1º ciclo, em 17m26s, com `VEREDITO: APROVADO`, revisão R1–R5
  sem bloqueio e suíte local com 66 de 66. As fases foram integradas na
  `dev` por fast-forward (`667e9ef`, `f1a7484`). A prova está no STATUS.
- A tentativa 1 (base `0cc85cb`) reprovou por ambiente: o `CLAUDE_MODEL`
  vazava para a suíte. A correção é `b2cc865`, e a evidência está em
  `~/projects/loop-enginner-audit/v0.13.2-verify-0cc85cb/tentativa-1/`.
- O worktree `~/projects/loop-enginner-dogfood` e a branch
  `dogfood/v0.13.2-verify` (já integrada) continuam lá. Os runners
  `/tmp/le-runner-0cc85cb` e `/tmp/le-runner-72243aa` também.
- **A (debug real no `spadaer`):** 3 runs reais. A mecânica da rodada
  ficou provada, mas o critério A4 (vermelho de código) não. Evidência em
  `~/projects/loop-enginner-audit/debug-real-spadaer`.
- **B:** `layout_version` do Claude em 2.1.340 e do AGY em 1.5.27
  (`dc14bb5`). O Claude já está em 2.1.341, e a remedição `r6` é a
  etapa 6 do plano.

## Próxima ação

1. **Etapa 5, run 4 no clone do `spadaer`**, pela seção "Etapa 5" do
   plano: preparação sem cota (reset para `9d2f7df`, `uninstall --purge`,
   reinstalação com o `bin/loop-enginner` da `dev`, `PHASES.md` da A2,
   Sail com linha de base de 95 testes) e fachada do `claude` no PATH.
   Depois, o run com `LOOP_ENGINNER_VERIFY_EFFORT=high`, lançado pela regra
   das variáveis da sessão (abaixo). Por último, os critérios, a evidência
   em `debug-real-spadaer/run4/` e a limpeza (`sail down -v`, linha de base
   do original).
2. **Etapa 6:** `mede.sh r6 claude`, também pela regra das variáveis da
   sessão, e `layout_version` atualizado, com
   `tests/test-provider-version.sh` vermelho antes e verde depois.
3. **Etapa 7:** release v0.13.2 (CHANGELOG, STATUS, suíte, `doctor` com
   `ok` nos quatro). Para publicar, o ok do humano numa linha antes do
   push: `git push origin dev` com o CI verde, `main` por fast-forward,
   tag anotada `v0.13.2`, `git push origin main v0.13.2` com o CI verde e
   o commit de pós-publicação (plano para `docs/arquivo/`).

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
- Variáveis da sessão do Claude Code herdadas pelo loop (`CLAUDE_EFFORT`
  etc.): o adapter só remove `CLAUDECODE`. Está no STATUS, em "Não
  provado". Proposta: medir na v0.13.3.
- Defeito do relatório visto no run 1 do `spadaer`, ainda sem correção:
  o rodapé de tokens do verify do Codex sai intercalado, e o modelo fica
  `n/d` no modo texto. Proposta: v0.13.3, junto com o modelo observado no
  painel.
- OpenCode: o humano conectou um provider em 2026-12-09, mas não disse
  qual.
- Apagar o clone `~/projects/le-debug-spadaer` só depois do run 4.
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
