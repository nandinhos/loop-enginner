# STATUS — Loop Enginner

Atualizado em 2026-11-28 · Versão: **0.8.0** + não lançado (adapters codex/claude) · Branches: `main` à frente da v0.8.0; `dev` atrás da `main`

## Feito e provado (evidência: `bash tests/run-tests.sh` → 29/29)

| Área | Estado | Prova |
|---|---|---|
| Run de correção `v0.7.0-fix` pelo próprio loop (`agy`, máquina 2) | ✅ | 2 fases `tudo verde`, C1–C7 OK, vermelho na BASE e verde no HEAD (P6.1–P6.4), mutantes M8–M11 pegos, review R1–R5 APROVADO, bootstrap P7.1; `docs/dogfood/registros/v0.7.0-fix-m2/` |
| Helper hermético sem efeito colateral (`tests/hermetic.sh`) | ✅ | `tests/test-hermetic-options.sh`: `$-` e `pipefail` do chamador intactos em 8 combinações |
| Exclude manual preservado entre worktrees (`bin/loop-enginner`) | ✅ | `tests/test-install-exclude-manual.sh`: linha manual preservada e linha do install removida nas duas ordens de uninstall; mensagem com caminho real |
| Registrador de evidências (`tools/dogfood-evidence.sh`) | ✅ | `tests/test-dogfood-evidence.sh` (7 checagens, 2 mutantes pegos) |
| CLI fail-closed em opções e ajuda (`bin/loop-enginner`) | ✅ | `tests/test-cli-args.sh`: ajuda em `config` sem criar arquivos (exit 0), rejeição de opções desconhecidas, validação de argumentos obrigatórios em `config` e `run` sem `unbound variable` |
| Suporte a `git worktree` no exclude (`bin/loop-enginner`, `lib/loop.sh`) | ✅ | `tests/test-install-worktree.sh`: resolução via `git rev-parse --git-path info/exclude`, preservação multi-worktree e árvore limpa sem `.gitignore` |
| Suíte de testes hermética (`tests/hermetic.sh`, `tests/run-tests.sh`) | ✅ | `tests/test-hermetic.sh`: isolamento de `LOOP_ENGINNER_*` herdadas do shell, `tests/run-tests.sh` hermético e reprodução hostil com 13/13 verdes |
| Núcleo `lib/loop.sh` (fork agnóstico) | ✅ | `tests/test-loop-mock.sh`: run mock gera commit por fase |
| Adapter Antigravity (`agy`) | ✅ | `tests/test-adapter-agy.sh` + run real validado pelo usuário em `/tmp/loop-enginner-demo` (2 fases, commits `b21898d`, `fb48416`, `606c78e`, `ea12835`); verificador com permissão de terminal de sessão (`--settings`, `command(*)`) sob `--sandbox` read-only, provado com o agy real e no dogfood v0.7.0 (2026-11-26); a sonda de 2026-11-28 provou repo/`$HOME` read-only e rede recusada, mas `BypassSandbox=true` escapa (ver `EXECUTION.md`) |
| Adapters Codex e Claude (`adapters/codex.sh`, `adapters/claude.sh`) | ✅ | `tests/test-adapters-codex-claude.sh`: argumentos impl/verify caracterizados na `main` e iguais após a extração, contrato dos quatro adapters, núcleo (`lib/*.sh`) sem caso por provider e gate 3 do codex sem contar o eco do transcript; 15 mutantes pegos. Run real em 2026-11-28 (`docs/dogfood/registros/etapa2-adapters/`): codex e claude com 2 fases `finished`, 1 commit por fase, `Gate 3 — 2/2` nas duas fases, `sonnet` no verificador do claude e `LOOP-TASK` no stream |
| Isolamento `--isolate` (bwrap): sessões, gate 2 e git do motor no sandbox | ✅ (mock) | `tests/test-isolate.sh` (helper), `tests/test-isolate-run.sh` (run completo; hook do commit roda isolado; adulteração dos controles do git aborta antes do commit, com e sem gates 2/3; vigia mata o provider; retomada mantém o isolamento) e `tests/test-adapters-state.sh`. Aceites A2/A3 reais nos 4 providers; o A4 (run real isolado) está pendente |
| MCP e conectores desligados nas sessões do loop (4 adapters) | ✅ | `tests/test-adapters-mcp.sh` (5 mutantes pegos) + aceite A1 real por provider: claude 18→0 servidores; codex sem tentativa de MCP; agy `Permission denied for mcp(...)`; opencode `MCP-INDISPONIVEL` |
| Adapter OpenCode (`opencode`) | ✅ | `tests/test-adapter-opencode.sh` (impl + verify read-only + batch + doctor/status) |
| Cadeia de fallback configurável (`lib/fallback.sh`) | ✅ | `tests/test-fallback.sh` (troca por quota, guarda `exit 0`, vigia por provider, `auto` e fail-closed) |
| Painel dividido, enquadramento responsivo e barras nos gates | ✅ | `tests/test-watch-gates.sh`: W=120, W=100, W=96, W=80, W=140x41, `--once` e alinhamento sob `LC_ALL=POSIX`; a suíte passa com `env -u LANG -u LC_ALL` e sem `opencode` no PATH |
| Debug Sistemático, `resume`, lock e `pause` (`lib/recovery.sh`) | ✅ | `tests/test-recovery-pause.sh`: limpeza segura restrita à fase incompleta, fail-closed externo, `run.lock`, pausa graciosa e `SIGTERM` |
| Supervisor ativo + Relatório pós-conclusão (`lib/supervisor.sh`, `lib/report.sh`) | ✅ | `tests/test-supervisor-report.sh`: até 3 retomadas, trava silenciosa, `recovery_required`, respeito a pausa e relatório `.md`/terminal com tokens factuais |
| Configuração prévia, modelos/esforço e `config.env` (`bin/loop-enginner config`) | ✅ | `tests/test-config.sh`: geração de config.env, status, run com flags de modelo/esforço e preservação no uninstall |
| Juiz do dogfooding (`tools/dogfood-judge.sh`) | ✅ | `tests/test-dogfood-judge.sh` (12 cenários): consolidado imutável inclusive entre fases, autorização por feature só na fase declarada, commit fora do motor, ledger contra reescrita, teste novo inútil, gate alterado, regressão, env herdado |
| Hook auditor (`tools/dogfood-audit-hook.sh`) | ✅ | `tests/test-dogfood-audit.sh`: eventos, ledger após o commit, selo quebrado → ALERTA + pausa; e2e com o motor real. Ensaio do protocolo completo com mock em 2026-11-26: juiz APROVADO no gate 2, gate 3 barrou, 0 commits, selo intacto |
| CLI install/uninstall reversível | ✅ | `tests/test-install.sh`: árvore limpa antes/depois |
| CLI completa (`install`/`uninstall`/`config`/`new`/`run`/`resume`/`pause`/`supervise`/`report`/`watch`/`status`/`doctor`) | ✅ | `doctor`, `status`, `version`, `config` e `run --help` executados |
| Sintaxe + shellcheck + desacoplamento | ✅ | `tests/test-syntax.sh` (grep anti-resíduo em `lib/` e `adapters/`) |
| Fork original | Histórico | O script de sincronização existe; hashes idênticos da lib atual não foram revalidados e o script pode sobrescrever extensões posteriores |
| Install global (symlink) | ✅ provado em prefixo descartável | `PREFIX=/tmp/le-prefix ./install-global.sh` + doctor + `--uninstall` |
| Repositório remoto (GitHub) | ✅ | `https://github.com/nandinhos/loop-enginner` (público, `main` e `dev`) |

## Linha `dev` integrada na v0.8.0 (F01–F18)

Correções da análise profunda de 21/11 (runtime, lock, retomada, providers,
observabilidade), com suítes próprias. A reconciliação por achado e os limites
de cada prova estão em [EXECUTION.md](EXECUTION.md). Na integração, o F09
(exclude compartilhado) foi substituído pela posse herdada da v0.7.0. A prova
real com OpenCode Go (22/11, commit `36297cd`) e o guia
[portátil](GUIA-USO-PORTATIL.md) vêm dessa linha. A investigação OpenCode /
Context Mode continua adiada ([plano](PLANO-CONTEXT-MODE.md)).

## Não provado / não feito

- **Fallback real** entre providers (só com mock). Os runs reais de codex/claude (Etapa 2) provaram painel (`watch --once`), relatório e supervisor: no 1º run do codex, o supervisor fez as 3 retomadas antes de parar.
- **Install global nesta máquina:** o symlink em `~/.local/bin` ainda não foi criado (`./install-global.sh` após revisão final).

## Decisões fechadas (não reabrir sem o humano)

1. Núcleo = **fork completo** no repo (não depende de instalação externa).
2. Instalação em projeto = **clone global + install reversível** por
   manifest; nada copiado para dentro do projeto-alvo além de exemplos.
3. Engines atuais = **`codex|claude|agy|opencode`** (com seam em `adapters/*.sh`).
4. Nome/pasta = **`loop-enginner`** (grafia do dono); o banner visual
   continua “Loop Engineer”.
