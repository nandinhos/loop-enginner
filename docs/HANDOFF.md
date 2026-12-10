# HANDOFF — Loop Enginner

Só o delta e a próxima ação. O estado e as provas ficam no
[STATUS](STATUS.md); o histórico, no [CHANGELOG](../CHANGELOG.md). Na
retomada, confronte este arquivo com `git status` e `git log`.

## Onde estamos (2026-12-10)

- O [PLANO-v0.13.2](PLANO-v0.13.2.md) rodou A e B e preparou C. A `dev`
  local está à frente da `origin/dev` (`2c30f28`): os 2 commits do plano,
  `dc14bb5`, `c77ccdf`, a preparação da release `4e8126e`, o registro
  `bf8d538` e o commit do plano da onda seguinte. `main` e `origin/main`
  seguem em `4dde301` (v0.13.1). Nada foi publicado.
- **Onda seguinte aprovada pelo humano em 2026-12-10** ("aprovo"):
  [PLANO-v0.13.2-verify](dogfood/PLANO-v0.13.2-verify.md). Cobre o esforço
  próprio do verificador (`LOOP_ENGINNER_VERIFY_EFFORT`), o modelo e o
  esforço em uso no painel (dogfood com Claude sonnet/medium), o run 4 no
  `spadaer` (sonnet/medium com verificador sonnet/high) e a remedição `r6`
  do Claude, que se atualizou para 2.1.341. Ela entra na v0.13.2 antes da
  publicação.
- **A (debug real no clone do `spadaer`):** 3 runs de engine real.
  - Run 1 (Codex): verde no ciclo 1.
  - Run 2 (Claude haiku): abriu a rodada por falso negativo do verificador,
    que não achava o log do gate 2. Esse defeito do loop foi corrigido em
    `c77ccdf`.
  - Run 3: a mesma configuração do run 2 com a correção, verde no ciclo 1.

  A mecânica da rodada ficou provada com engine real. A rodada sobre um
  vermelho de código segue não provada: o critério A4 não foi cumprido, e
  isso está registrado no STATUS. Evidência em
  `~/projects/loop-enginner-audit/debug-real-spadaer` (`RESULTADO.md`,
  `SHA256SUMS`). O `spadaer` original ficou igual à linha de base.
- **B (remedição r5):** Claude 2.1.340 e AGY 1.5.27 saíram 0 e passaram a
  ser os `layout_version` (`dc14bb5`). As notas estão em
  `v0.13.0-medicao-3a8e436/medicao-NOTAS.md`.
- **C:** `CI_REQUIRE_BWRAP=1 bash tests/run-tests.sh` deu 64 de 64, com
  saída 0 e sem `PULADO`. `VERSION` está em 0.13.2, e o CHANGELOG tem
  `## v0.13.2 — 2026-12-09`. Em 2026-12-10, o `doctor` mostra deriva no
  Claude: versão 2.1.341, layout verificado em 2.1.340.

## Próxima ação

Seguir as etapas do [PLANO-v0.13.2-verify](dogfood/PLANO-v0.13.2-verify.md),
a começar pela preparação, que o humano roda no terminal dele (pede `sudo`):
`CICLO=v0.13.2-verify ENGINE=claude bash ~/projects/loop-enginner-audit/operador/prepara.sh`.
Depois, o run do dogfood com
`CICLO=v0.13.2-verify ENGINE=claude MODEL=sonnet EFFORT=medium bash ~/projects/loop-enginner-audit/operador/ciclo.sh`.

Terminada a onda, publicar a v0.13.2, **com o ok do humano** numa linha
antes do push:

1. `git push origin dev` e esperar o CI verde no SHA da `dev`.
2. `git switch main && git merge --ff-only dev`, depois a tag anotada
   `v0.13.2` na `main`.
3. `git push origin main v0.13.2` e esperar o CI verde na `main`.
4. Commit de pós-publicação na `dev`, com os runs do CI no STATUS e no
   HANDOFF. Mover o plano para `docs/arquivo/` e indexá-lo no
   `docs/arquivo/README.md`.

## Decisões pendentes do humano

- Defeito do relatório visto no run 1, sem correção: o rodapé de tokens do
  verify do Codex intercalado e o modelo `n/d` no modo texto (STATUS, "Não
  provado"). Proposta da onda: v0.13.3, junto com o modelo observado no
  painel.
- OpenCode: o humano conectou um provider em 2026-12-09 (o `auth.json`
  mudou às 10:14), mas não disse qual. A checagem de modelo, sem run de
  debug, espera essa resposta.
- Apagar o clone `~/projects/le-debug-spadaer`. Containers, volume e rede
  dele já foram removidos.
- Lições do operador candidatas a memória, ainda não gravadas:
  1. um prompt que cita artefato do loop dá o caminho absoluto, porque
     `.loop-enginner/` fica no exclude e o ripgrep não o lista;
  2. nesta máquina, os pools de rede do Docker estão esgotados, e um clone
     com Sail precisa de uma sub-rede explícita num override excluído;
  3. um clone Laravel descartável precisa de `vendor/`, `.env` e
     `public/build`.
- `./install-global.sh`: a CLI não está no PATH. Os runs usaram o caminho
  absoluto.
- Repetir a sonda de bypass do AGY: exige aprovação no AGY ou desligar o
  hook do CEH. Não contornar.
- Apagar o backup `plugins.bak-agy_iso_home` do AGY.
- Tags históricas `v0.1.0`–`v0.6.0` (candidatos no
  [handoff arquivado](arquivo/HANDOFF-ate-v0.9.0.md)).

## Regras que não mudam

- Run real consome cota: só com o ok explícito do humano.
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
