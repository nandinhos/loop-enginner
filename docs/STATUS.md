# STATUS — Loop Enginner

Estado atual: o que funciona, com que prova, e o que não está provado.
Histórico de versões: [CHANGELOG](../CHANGELOG.md). Próxima ação:
[HANDOFF](HANDOFF.md). Registros anteriores: [arquivo/](arquivo/README.md).

- **Versão:** 0.9.0 publicada em 2026-11-30 (`main`, `feat/isolamento` e tag
  `v0.9.0` em `2b69234`).
- **Suíte:** `CI_REQUIRE_BWRAP=1 bash tests/run-tests.sh` → exit 0, 40 de 40,
  local e no CI remoto (run `46355433844`, sem testes pulados).

## O que funciona e a prova

| Área | Prova automatizada | Prova real |
|---|---|---|
| Núcleo: 4 gates, sessão nova e 1 commit por fase | `test-loop-mock`, `test-core-safety`, `test-runtime-safety` | dogfood v0.7.0 e v0.7.0-fix (`docs/dogfood/registros/`) |
| Install/uninstall reversível, exclude entre worktrees | `test-install`, `test-install-worktree`, `test-install-exclude-manual` | — |
| CLI e `config` fail-closed | `test-cli-args`, `test-cli-regressions`, `test-config`, `test-cli-loader` | `doctor`, `status`, `version` |
| Adapters (codex, claude, agy, opencode) no contrato comum | `test-adapters-codex-claude`, `test-adapter-agy`, `test-adapter-opencode`, `test-provider-*` | runs de 2 fases com os quatro (Etapa 2 e 22/11) |
| MCP e conectores desligados por padrão | `test-adapters-mcp` (5 mutantes) | aceite A1 nos quatro providers |
| Fallback, vigia por provider e cota (429) | `test-fallback`, `test-usage-limit` | fallback real: não provado |
| Retomada, lock, pausa, Debug Sistemático | `test-recovery-pause`, `test-resume-provider` | — |
| Supervisor e relatório | `test-supervisor-report`, `test-report-isolate` | supervisor fez 3 retomadas num run real do codex |
| Painel (`watch`) | `test-watch-gates`, `test-watch-isolate` | — |
| `--isolate` (bwrap): sessão, gate 2 e git do motor no sandbox | `test-isolate`, `test-isolate-run`, `test-isolate-state`, `test-isolate-state-metadata`, `test-cli-isolate-alert` | A2/A3 nos quatro; A4 Codex e AGY aprovados no runner `4574f5c` |
| Estado dos providers sob `--isolate` (`state_layout`, promoção da credencial) | `test-isolate-state`, `test-isolate-run` §7 | sondas L1–L3 e A4 em Codex e AGY; A5 (logins preservados) |
| Juiz, hook auditor e registrador do dogfood | `test-dogfood-judge`, `test-dogfood-audit`, `test-dogfood-evidence` | run v0.7.0-fix aprovado (C1–C7, R1–R5) |
| Suíte hermética e desacoplamento do upstream | `test-hermetic*`, `test-syntax` | — |

As evidências dos aceites reais da v0.9.0 ficam fora do repo, lacradas, em
`~/projects/loop-enginner-audit/aceites-isolamento-20261129/evidencia/`.
Para conferir: `DOGFOOD_EVIDENCE_DIR=<essa pasta> <essa pasta>/registrar.sh --verificar`.

## Não provado ou fora da proteção

- Claude e OpenCode não têm layout de estado medido: `--isolate` os recusa.
- Keyring por IPC, sockets abstratos e rede continuam alcançáveis no sandbox.
  O isolamento não protege confidencialidade.
- **Furo de integridade confirmado (2026-11-30):** os sockets de arquivo do
  host continuam alcançáveis, porque o bind de `/` é somente leitura, mas o
  `connect()` funciona. Nesta máquina, de dentro do bwrap com os argumentos
  do `--isolate`, o `/_ping` do `/var/run/docker.sock` respondeu `OK`, e o
  usuário está no grupo `docker`. Pelo daemon do Docker, um provider pode
  gravar no host. Os sockets de IPC do VS Code em `$XDG_RUNTIME_DIR` também
  ficam visíveis. Correção pendente (P0 no HANDOFF).
- Renovação real de token sob isolamento não foi observada (UNKNOWN).
- Bypass do sandbox do AGY (`BypassSandbox=true`): a sonda sob `--isolate`
  ficou inconclusiva (o modelo não executou o comando).
- Fallback real entre providers, só com mock.
- Install global nesta máquina (`./install-global.sh`) não foi feito.

## Decisões fechadas (não reabrir sem o humano)

1. Núcleo = fork completo no repo, sem dependência de instalação externa.
2. Instalação em projeto = clone global + install reversível por manifest.
3. Engines = `codex|claude|agy|opencode`, cada um num arquivo de `adapters/`.
4. Nome = `loop-enginner` (grafia do dono); banner "Loop Engineer".
5. Sob `--isolate`, histórico, bancos e memórias do provider são descartados;
   a credencial volta ao host só por promoção condicionada.
6. Só roda isolado o provider com layout medido por trace.
