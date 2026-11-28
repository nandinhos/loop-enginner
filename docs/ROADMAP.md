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
- Validação ao vivo por engine: `agy` (dogfood v0.7.0), `opencode` (22/11),
  `codex` e `claude` (Etapa 2, 2026-11-28, já como adapters). Pendente:
  fallback real, pausa/retomada, supervisor e relatório.
- Correções F01–F18 da análise profunda (segurança de runtime, retomada,
  providers e observabilidade), integradas na v0.8.0; critérios e limites em
  [EXECUTION.md](EXECUTION.md).

## Próximo (Fase E, v0.9.0) — isolamento do loop no nível do sistema

Plano detalhado: [dogfood/PHASES-v0.9.0-isolamento.md](dogfood/PHASES-v0.9.0-isolamento.md).
Foi acrescentada uma fase de MCP/conectores, depois que o run real do claude
recebeu Gmail, Drive e ClickUp na sessão `impl`.

Aberta em 2026-11-28, depois da sonda do verificador agy ([EXECUTION.md](EXECUTION.md)).
Lá, `BypassSandbox=true` saiu do sandbox da agy sem aprovação. A sessão
`impl` já roda sem sandbox nenhum. Por isso a defesa não pode depender do
provider: o próprio wrapper isola as sessões.

- **Escopo:**
  - modo opt-in `--isolate` / `LOOP_ENGINNER_ISOLATE=bwrap`, que embrulha as
    sessões `impl` e `verify` com `bwrap`;
  - raiz somente leitura;
  - escrita só no worktree alvo (`verify`: nem nele), em `/tmp` privado e
    nos diretórios de estado que o provider exigir (sessão, cache, login),
    levantados por provider;
  - sem `$HOME` gravável.
- **Fail-closed:** com `--isolate` pedido e `bwrap` ausente, ou com user
  namespace bloqueado (AppArmor no Ubuntu 24.04+), o run aborta explicando.
  Nunca roda sem isolamento em silêncio.
- **Fora do escopo desta fase:**
  - bloquear rede: o provider precisa da API, e filtrar por destino é uma
    fase própria;
  - container/Docker.
- **Critérios de aceite:**
  - teste com mock no PATH prova que o mock, rodando dentro do isolamento,
    não escreve na `$HOME` nem fora do worktree e escreve no worktree;
  - teste do caminho fail-closed (sem `bwrap` no PATH);
  - suíte verde no CI;
  - 1 run real com agy sob `--isolate` (com ok do humano), com sondas de
    escrita na `$HOME` e via bypass, e registro PRE/RES.
- **Viabilidade já verificada (2026-11-28):** `bubblewrap 0.9.0` sem
  privilégio neste WSL. Com `--ro-bind / /` e bind do repo, `touch` na
  `$HOME` deu `Read-only file system` e `/tmp` ficou gravável.
- **Perguntas abertas:**
  - quais diretórios de estado a agy e o opencode exigem graváveis;
  - se o CI (`ubuntu-latest`) permite user namespace sem privilégio. Se não
    permitir, o teste do isolamento é pulado lá, de forma explícita.
