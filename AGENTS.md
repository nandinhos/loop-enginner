# AGENTS.md — Loop Enginner (instruções para agentes: Antigravity/agy, Claude Code, Codex, Muse)

## Comece por aqui

1. Leia [docs/HANDOFF.md](docs/HANDOFF.md) — onde estamos e a próxima ação.
2. Leia [docs/STATUS.md](docs/STATUS.md) — o que funciona, com que prova, e
   o que não está provado.
3. Confira branch, HEAD e árvore de trabalho contra o handoff.
4. Rode `bash tests/run-tests.sh` antes de mudar qualquer coisa: a linha de
   base tem que estar verde (todas as suítes). Se não estiver, pare e reporte.

## Documentos canônicos (um papel por arquivo)

| Arquivo | Papel |
|---|---|
| `README.md` | Uso e modelo de ameaça |
| `docs/GUIA-USO-PORTATIL.md` | Checklist para agentes e contrato do plano |
| `docs/STATUS.md` | Estado atual e provas, sem histórico |
| `docs/HANDOFF.md` | Só o delta e a próxima ação |
| `CHANGELOG.md` | Histórico de versões |
| `docs/ROADMAP.md` | Direção |
| `docs/dogfood/README.md` | Protocolo do dogfood, juiz, evidências e lições |
| `docs/arquivo/` | Histórico congelado; nunca é fonte do estado atual |

Um fato vive num arquivo só; os outros apontam para ele.

## Esteira de branches (modelo clássico: `dev` → `main`)

- `dev` é a esteira de desenvolvimento: todo trabalho parte dela e volta
  para ela. Trabalho longo usa uma branch de tópico (`feat/…`, `fix/…`)
  criada a partir da `dev` e integrada de volta nela.
- `main` é produção: só recebe a `dev` validada, por fast-forward
  (`git merge --ff-only dev`), com a suíte verde local e o CI remoto verde
  na `dev`. A tag de versão sai na `main`. Nunca se commita direto na `main`.
- Correção urgente sobre uma versão publicada: `fix/…` a partir da `main`,
  promovida e depois levada também para a `dev`.
- Push, promoção para a `main` e tags só com o ok do humano.

## Rotina de encerramento e retomada

Antes de encerrar, pausar ou repassar trabalho que alterou o projeto ou
produziu evidência relevante:

1. Reescreva `docs/HANDOFF.md` com branch, commit de referência, mudanças
   sem commit, próxima ação executável e bloqueios. Substitua, não acumule.
2. Atualize `docs/STATUS.md` se mudou o que funciona ou a prova.
3. Mudança de comportamento entra em `CHANGELOG.md` ("Não lançado").
4. Evidência de run real (PRE/RES, logs, traces) fica na pasta de auditoria
   lacrada, fora do repo; o STATUS cita a pasta e o resultado.
5. Confira se os arquivos concordam com o Git e as saídas observadas.
   Mantenha credenciais fora dos registros.

Na próxima sessão, confronte o handoff com o estado real. Para retomar um
run do wrapper, consulte também a sessão no repo-alvo.

## O que este projeto é

Runner de loops estruturados e autônomos sobre qualquer repo Git:
`lib/loop.sh` (núcleo, fork agnóstico do ralph-loop do bc-harness) +
`lib/loop-watch.sh` (painel “Loop Engineer”) atrás da CLI
`bin/loop-enginner` (install/uninstall reversíveis, run/watch/status/doctor).

## Invariantes — não quebre

- **Zero interferência no projeto-alvo.** O install escreve somente
  `.loop-enginner/` e a linha `/.loop-enginner/` em `.git/info/exclude`
  (nunca no `.gitignore`, nunca em arquivo rastreado). O uninstall remove
  somente o que está no `install.manifest` + runtime, preserva arquivos do
  usuário e é fail-closed sem manifest.
- **Runtime isolado.** Fragmentos de fase vivem em `.loop-enginner/run/`
  porque o split de fases faz `rm -rf` nesse diretório; nunca aponte esse
  `rm` para a raiz de `.loop-enginner/` (apagaria `PHASES.md` e `hook.sh`).
- **Contrato do loop é estável.** 4 gates mecânicos, sessão nova por fase,
  1 commit por fase, formato `## Phase N:` com tasks `- [ ]`, marcadores
  `LOOP-TASK`, estado TSV em `.loop-enginner/state/`.
- **Nada de reacoplar.** `tests/test-syntax.sh` falha se voltarem para a
  lib: `RALPH_*`, `ralph.sh`, `.phases/`, `bc-harness`, `claude-profiles`
  ou nomes de projetos específicos. Origem e créditos ficam só no `NOTICE`.
- **`lib/` é a fonte canônica.** Não há re-sincronização com os scripts
  originais: a lib divergiu deles e evolui só aqui, com revisão e suíte.
- **Teste automatizado nunca chama engine real.** Runs de teste usam mock
  no PATH (ver `tests/test-loop-mock.sh`). Run real é manual, em branch
  descartável, e consome quota — não faça sem o humano pedir.

## Convenções

- **Shell estrito:** `set -euo pipefail` (o watch usa `-uo` por desenho),
  `bash -n` e `shellcheck -S error` limpos, mensagens de erro fail-closed
  (na dúvida, aborta explicando — nunca segue no escuro).
- **Commits (pt-BR, sem `Co-Authored-By`):**
  `[feat|fix|refactor|docs|test|style|perf|chore] (escopo opcional): descrição`,
  1ª linha ≤ 72 caracteres. Ex.: `feat (adapters): adiciona adapter do agy`.
  Exceção herdada e documentada: os commits emitidos pelo próprio motor
  (`feat(phase-N): …`, `wip(phase-N): incomplete`) são do loop, não seus.
- **Documentação acompanha o código:** mudou comportamento → atualize
  `README.md`, `docs/STATUS.md` e `CHANGELOG.md` no mesmo commit.
- **Evidência antes de afirmar:** nunca diga "testado/sem regressão" sem
  comando, exit code e saída registrados na resposta.

## Mapa rápido

| Caminho | O que é |
|---|---|
| `bin/loop-enginner` | CLI (install/uninstall/new/run/resume/pause/supervise/report/trace/watch/status/doctor) |
| `adapters/` | Adapters de provider por contrato de sessão (`codex.sh`, `claude.sh`, `agy.sh`, `opencode.sh`) |
| `lib/loop.sh` | Núcleo do loop (preflight, gates 0–3, sessões, Debug Sistemático, pausa, commits) |
| `lib/fallback.sh` | Cadeia de fallback configurável, gatilhos pós-falha e vigia por provider |
| `lib/provider-version.sh` | Leitura da versão instalada do provider para diagnóstico e medição |
| `lib/duration.sh` | `duration_to_seconds`, compartilhada por adapters e fallback (carregada também dentro do bwrap) |
| `lib/proc.sh` | `kill_tree`, sinal para uma árvore de processos (vigia do fallback e supervisor) |
| `lib/term.sh` | Formatação comum de painel e relatório (`term_plain`, `pad_v`, `repeat_v`, `fmt_duration`, bordas das caixas) |
| `lib/log-model.sh` | `log_model`, o modelo que a CLI do provider anuncia no começo do log (relatório e painel) |
| `lib/stream-result.sh` | `stream_result`, leitura do evento de resultado de um log stream-json (verify do Claude e relatório) |
| `lib/recovery.sh` | Lock de concorrência (`run.lock`), snapshot/retomada segura e Debug Sistemático |
| `lib/supervisor.sh` | Monitor/supervisor padrão ativo (até 3 retomadas e detecção de trava silenciosa) |
| `lib/report.sh` | Relatório pós-execução (`.loop-enginner/state/report.md` e visual estilizado) |
| `lib/blackbox.sh` | Diário do run (`diario.tsv`): `bb` grava cada evento na hora; falha dele nunca derruba o run |
| `lib/trace.sh` | Caixa-preta: monta `CAIXA-PRETA.md` com a rota, os erros tratados e as lacunas |
| `lib/run-times.sh` | `run_times`, tempo do run por etapa a partir do diário (relatório e `history`) |
| `lib/history.sh` | Comparação entre os runs do projeto (`loop-enginner history`), só leitura |
| `lib/loop-watch.sh` | Painel de terminal (lê estado TSV; tecla `p` altera pedido de pausa; rodapé `LOGS RECENTES` \| `GATES`) |
| `install-global.sh` | Symlink em `~/.local/bin` (máquina), com `--uninstall` |
| `templates/` | `PHASES`, `config.env` e `hook` de exemplo copiados no install |
| `tests/run-tests.sh` | Suíte completa (sintaxe, install, run com mock, juiz), em paralelo |
| `tests/suites.sh` | Executor paralelo das suítes, comum ao `run-tests.sh` e ao J4 do juiz |
| `tests/lib.sh` | Helpers comuns da suíte (`fail`, `assert*`, `git_init_repo`, `require_isolation`) |
| `tools/measure-layout.sh` | Mede escritas recusadas no estado do provider e analisa traces de uma medição anterior |
| `tools/dogfood-judge.sh` | Juiz mecânico (gate 2) do dogfooding: testes consolidados imutáveis, autorização por feature, gates protegidos, teste novo precisa provar o defeito |
| `tools/dogfood-audit-hook.sh` | Hook auditor do dogfooding: eventos, selo do runner (alerta + pausa) e ledger do consolidado |
| `tools/dogfood-evidence.sh` | Registrador de evidências (PRE antes de RES, só-acréscimo, `--verificar`) |
| `docs/dogfood/` | Protocolo e fases do auto-aperfeiçoamento (o loop rodando sobre este repo) |
| `docs/ROADMAP.md` | Direção futura |
