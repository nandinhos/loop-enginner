# Testes e CI

A baseline executou dez suítes em fixtures, sem necessidade de provider real. CI existe em `.github/workflows/ci.yml:9`, com Ubuntu, checkout, ShellCheck e runner. Não foi executado workflow remoto nesta auditoria.

## F17 — medium / P1 — Teste de config não é hermético nem prova sucesso do run

✅ Confirmado por leitura do coordenador e revisão CLI. `tests/test-config.sh:30` grava cadeia agy opencode e `:31` um comando bash test.sh, mas só cria mock agy em `:50`; não cria test.sh nem mock opencode. Em `:67` e `:78` usa PATH herdado, suprime output e aceita qualquer exit com || true. Asserções validam captura de args, não conclusão da fase.

O teste pode depender da disponibilidade de opencode no host para ultrapassar preflight. Pode passar com run falho no Gate 2 e não demonstra a integração completa descrita. A baseline nesta máquina passou; CI limpo não foi executado, portanto não declaramos falha remota observada.

Aceite: todos os providers referenciados são mocks controlados, test command existe, execução deve retornar código esperado e status/commit são verificados; cenário de falha intencional separado do positivo.

## Lacunas priorizadas

| Gap | Motivo | Âncora |
|---|---|---|
| Negativos do commit e Gate 3 | Cenários novos reproduzidos passaram indevidamente | `tests/test-loop-mock.sh:42`; ver F03/F04 |
| Contenção simultânea e segundo supervisor | Teste atual só preenche lock previamente | `tests/test-recovery-pause.sh:190`; F02/F13 |
| Backup restaurável | Patch com head80 não é validado por round-trip integral | `lib/recovery.sh:182`; F01 |
| Worktree e multi-repo | Instalação e saúde têm branches não cobertos | F09/F14 |
| Múltiplos planos/runs | Histórico e tokens podem atravessar fronteiras | F15/F16 |
| TUI interativa e altura real | Testes de texto não provam terminal/altura | `tests/test-watch-gates.sh:182` |
| Matriz de compatibilidade | CI só Ubuntu e sem versões mínimas explícitas | `.github/workflows/ci.yml:9` |
| ShellCheck obrigatório fora de CI | Teste local permite skip se ausente | `tests/test-syntax.sh:26`; nesta sessão executou |

## Orientação de melhoria

Adicionar testes comportamentais que falhem com a implementação atual dos bugs, começando pelos quatro P0. Manter mocks e fixtures isolados; não usar smoke de provider real dentro da suíte. Não é necessário reescrever o runner ou introduzir novo framework para cobrir os casos prioritários.
