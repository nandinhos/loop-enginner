# HANDOFF — Loop Enginner

Atualizado em 2026-11-26 (pós-`v0.7.0`, encerramento da Fase D).
Destinatário: próximo agente e o humano que o conduz.

## Como retomar em 2 minutos

```bash
cd loop-enginner
bash tests/run-tests.sh        # baseline: 15 passaram, 0 falharam
```

## Estado real do repositório

- `main`, `origin/main` e `origin/dev` apontam para o mesmo commit (`v0.6.0`
  publicada). **Não existe branch `dev` local**; o fluxo antigo de "revisar
  `origin/dev..dev` e promover" não se aplica mais.
- Fases A (`v0.2.0`–`v0.4.0`), B (`v0.5.0`) e C (`v0.6.0`) concluídas —
  detalhes em `CHANGELOG.md` e `docs/STATUS.md`.
- `shellcheck` ausente nesta máquina: `tests/test-syntax.sh` imprime
  `skip: shellcheck ausente`, logo "`shellcheck -S error` limpo" **não está
  provado** até instalar (`sudo apt install -y shellcheck`) e rodar a suíte.
- Install global (`./install-global.sh`) ainda não executado nesta máquina.

## Fase D — validação e auto-aperfeiçoamento (dogfooding)

O plano completo está em [docs/dogfood/README.md](dogfood/README.md) e o
documento de fases que o próprio loop executa em
[docs/dogfood/PHASES-v0.7.0.md](dogfood/PHASES-v0.7.0.md).

Defeitos encontrados na análise de 2026-11-26 (todos resolvidos na v0.7.0):

1. **Suíte não hermética:** [RESOLVIDO na Phase 1 — prova: `tests/test-hermetic.sh`] com `LOOP_ENGINNER_*` herdadas do shell
   (ex.: `LOOP_ENGINNER_FALLBACK_CHAIN=nao-existe LOOP_ENGINNER_TEST_CMD=false`)
   `bash tests/run-tests.sh` dá `5 passaram, 5 falharam`. Dentro do loop isso
   produz gate 2 vermelho falso. Resolvido com `hermetic_reset` em `tests/hermetic.sh` carregado antes do laço em `tests/run-tests.sh`.
2. **Exclude em `git worktree`:** [RESOLVIDO na Phase 2 — prova: `tests/test-install-worktree.sh`] `bin/loop-enginner` (install/uninstall) e
   `lib/loop.sh` usam `git rev-parse --git-dir`/info/exclude; num worktree isso
   resolve para `.git/worktrees/<nome>/info/exclude`, que o git **não lê** —
   `.loop-enginner/` aparece como `??` (viola "zero interferência"). Resolvido usando `git rev-parse --git-path info/exclude` e preservação ordenada do exclude comum entre múltiplos worktrees.
3. **CLI `config` frouxa:** [RESOLVIDO na Phase 3 — prova: `tests/test-cli-args.sh`] `loop-enginner config --help` →
   `erro: diretorio alvo nao existe: --help`; opções com valor
   (`--target`, `--engine`, …) sem argumento quebram por `set -u` em vez de
   falhar com mensagem; o mesmo vale para `run --target`. Resolvido com suporte a `-h`/`--help` com exit 0 (sem criar arquivos), rejeição fail-closed de opções desconhecidas e validação de argumentos obrigatórios com `die "<opcao> exige um valor"`.

Proteções do dogfooding (decididas com o humano em 2026-11-26):

- O juiz mecânico é **auditor**, não verificação adversarial: o adversarial é
  o gate 3 e o juiz de review. Ver a tabela de papéis em `docs/dogfood/README.md`.
- Testes consolidados são imutáveis. Alteração só por autorização de feature
  (`docs/dogfood/AUTHORIZATIONS-*.tsv`), por fase.
- O runner é lacrado por `sha256`. `chmod a-w` não protege contra o mesmo usuário
  (verificado); a barreira real é `sudo chown -R root:root`. O hook auditor detecta
  adulteração e pede pausa; o orquestrador acompanha `events.tsv`/`alerts.tsv`.

## Fora de escopo sem pedido explícito do humano

- Run com engine real (consome quota) — só nas etapas do plano de dogfooding
  que o humano liberar.
- Mudar gates, formato de fases ou mensagens de commit do motor.
- `git push`, tags remotas e `./install-global.sh`.
