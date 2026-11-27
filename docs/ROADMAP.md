# Roadmap

## Feito (v0.1.0)

- Fork agnóstico do loop (`lib/loop.sh`) e do painel (`lib/loop-watch.sh`),
  sem dependência de instalação externa nem de nomes/projetos de origem.
- CLI `loop-enginner` com `install`/`uninstall` reversíveis por manifest,
  runtime inteiro dentro de `.loop-enginner/` e zero escrita em arquivo
  rastreado do projeto-alvo.
- Engines `codex` (default) e `claude`, contrato de fases `## Phase N:`,
  4 gates mecânicos e 1 commit por fase, como no loop original.
- Hook de eventos, estado observável em TSV e dashboard ao vivo.

## Concluído após a v0.1.0 (v0.2.0 – v0.6.0)

Pacote de adapters de provider e cadeia de fallback configurável:

- **v0.2.0 — Antigravity (`agy`)** em `adapters/agy.sh`: adapter em modo batch
  (`--output-format text`, `--print-timeout`) atrás da seam `adapters/`.
- **v0.3.0 — OpenCode (`opencode`)** em `adapters/opencode.sh`: adapter em modo
  batch (`opencode run --auto` no `impl` e `--agent plan` no `verify`).
- **v0.4.0 — Cadeia de fallback configurável** em `lib/fallback.sh`:
  `--fallback-chain` / `LOOP_ENGINNER_FALLBACK_CHAIN` (vazio, `auto` ou lista
  explícita fail-closed), gatilhos pós-falha com guarda absoluta de exit code e
  vigia de inatividade por provider (`streaming` vs `batch`).
- **v0.5.0 — Observabilidade dos gates, Debug Sistemático, Retomada Segura, Pausa, Supervisor e Relatório:**
  rodapé dividido (`LOGS RECENTES` | `GATES`), `lib/recovery.sh` (Context7 +
  memória opcional, `--resume`, `run.lock`, `pause`), `lib/supervisor.sh`
  (ativo por padrão, 3 tentativas, trava silenciosa) e `lib/report.sh`
  (`.loop-enginner/state/report.md` e visualização estilizada com métricas
  de tempo, modelo e tokens observados).
- **v0.6.0 — Painel responsivo e configuração prévia:** enquadramento vertical
  dinâmico e barras de progresso nos gates (`lib/loop-watch.sh`), descoberta de
  modelos/esforço nos adapters `agy`/`opencode`, `loop-enginner config`
  (`.loop-enginner/config.env`) e flags `--model`/`--effort` no run.

## Próximo (Fase D) — validação e auto-aperfeiçoamento

- Arrumação: shellcheck obrigatório na suíte, docs e tags de versão em dia.
- **Dogfooding:** o próprio Loop Enginner executa um `PHASES.md` de correção e
  aperfeiçoamento sobre este repositório, a partir de um runner congelado
  (cópia da última tag) apontando para uma worktree descartável — o runner
  nunca executa o código que a fase está editando.
- Testes de caracterização: hoje entram homologados no commit base. Adiado
  até existir um caso real: uma autorização `caracterizacao` dentro do run,
  com `sha256` homologado por pausa e revisão humana entre fases.
- Validação ao vivo por engine (`agy`, `opencode`, `codex`, `claude`),
  fallback real, pausa/retomada, supervisor e relatório.
- Correções F01–F18 da análise profunda (segurança de runtime, retomada,
  providers e observabilidade), integradas na v0.8.0; critérios e limites em
  [EXECUTION.md](EXECUTION.md).
