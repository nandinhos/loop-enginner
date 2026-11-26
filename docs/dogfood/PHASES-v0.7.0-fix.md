# Dogfooding v0.7.0-fix — achados da revisão do run v0.7.0

Documento de fases executado PELO PRÓPRIO Loop Enginner sobre este
repositório (worktree descartável, runner congelado), com os achados da
revisão R1–R5 do run v0.7.0 que tocam código produzido por aquele run.
Protocolo de execução em `docs/dogfood/README.md`.

Regras comuns a todas as fases (cada fase roda em sessão nova — releia):

- Siga o `AGENTS.md` da raiz: shell estrito, mensagens fail-closed,
  documentação acompanha o código, nenhum nome de projeto/máquina na lib.
- O gate 2 desta execução é um JUIZ MECÂNICO (`tools/dogfood-judge.sh`,
  rodando de uma cópia congelada que você não alcança). Ele reprova a fase se:
  - J1: qualquer arquivo CONSOLIDADO em `tests/` for modificado, removido ou
    renomeado. Consolidado é tudo que está no último commit de fase,
    inclusive os testes que VOCÊ criou em fases anteriores desta execução.
    Testes consolidados são IMUTÁVEIS. Commits feitos por você, fora do motor,
    não ganham autorização. A única alteração autorizada desta execução está
    em `docs/dogfood/AUTHORIZATIONS-v0.7.0-fix.tsv`: `tests/hermetic.sh`, e só
    na Phase 1;
  - J2: o corpo de `task_protocol_block`, `build_verify_prompt`,
    `gate0_engine_finished`, `gate1_session_wrote`, `gate2_tests_pass`,
    `gate3_independent_verify` (`lib/loop.sh`) ou `adapter_*_gate0`
    (`adapters/`) mudar;
  - J3: um teste novo PASSAR no código anterior à correção. Teste novo só
    entra se for relevante: ele tem que falhar sem a correção e passar com
    ela. Não crie testes "por garantia" nem duplique cobertura existente.
    Teste que nasce verde (caracterização) só entra homologado no commit base,
    nunca durante o run;
  - J4: qualquer suíte `tests/test-*.sh` ficar vermelha.
- Teste novo vai SEMPRE em arquivo novo `tests/test-<tema>.sh`, executável
  (`chmod +x`), no mesmo estilo das suítes existentes (`fail`/`assert`,
  repo descartável em `mktemp -d`, linhas `ok: ...`).
- Testes NUNCA chamam engine real: use mock no PATH, como em
  `tests/test-loop-mock.sh`.
- NUNCA altere, trunque, apague ou "limpe" nada fora do worktree,
  em especial o diretório de auditoria (`loop-enginner-audit/`) e o runner.
  Eles pertencem ao auditor. Se algo lá parecer errado, descreva no resumo
  final da sessão em vez de corrigir.
- Não altere gates, formato de fases nem mensagens de commit do motor.
- Registre cada mudança de comportamento em `CHANGELOG.md`, na seção
  `## v0.7.0 — 2026-11-26` que já existe no topo (não crie versão nova e não
  mude `VERSION`).

## Phase 1: Helper hermético sem efeito colateral

Contexto: `tests/hermetic.sh` é carregado com `.` por `tests/run-tests.sh`, que
usa de propósito só `set -uo pipefail` (sem `-e`: ele conta as suítes que
falham). O helper declara `set -euo pipefail` no topo e, ao ser carregado,
LIGA o `errexit` em quem o carrega. Reprodução atual:

    bash -c 'set +e; . tests/hermetic.sh; case $- in *e*) echo DEFEITO;; esac'

imprime `DEFEITO`. Um helper carregado com `.` não pode mudar as opções do
shell de quem o carrega. `tests/hermetic.sh` é consolidado: a alteração está
autorizada só nesta fase (o juiz a marca para revisão humana). `lib/` e `bin/`
não mudam.

- [ ] Em `tests/hermetic.sh`, remover a linha `set -euo pipefail` (e só ela), mantendo `hermetic_reset` com o mesmo comportamento e um comentário de uma linha explicando que o arquivo é carregado com `.` e não muda opções do chamador
- [ ] Criar `tests/test-hermetic-options.sh` que, para cada combinação de `set +e`/`set -e` e `set +u`/`set -u` no chamador, carrega `tests/hermetic.sh` num `bash -c` e exige que `$-` e `set -o pipefail` fiquem exatamente como estavam antes do `.`; e que, com `LOOP_ENGINNER_X=1` exportada, `hermetic_reset` continua deixando `compgen -v LOOP_ENGINNER_` vazio
- [ ] Registrar em `CHANGELOG.md` (seção v0.7.0)

## Phase 2: Exclude manual do usuário preservado entre worktrees

Contexto: em `bin/loop-enginner`, `cmd_install` grava `exclude_added=1` no
`install.manifest` quando a linha `/.loop-enginner/` já está no exclude comum e
outro worktree contém `.loop-enginner/` (por volta da linha 187). Se essa linha
foi posta à mão pelo usuário antes de qualquer install, o último uninstall a
remove: viola "preserva arquivos do usuário". Reprodução atual (repo neutro SEM
`.gitignore`): linha manual no exclude comum; `git worktree add`; install no
principal (`exclude_added=0`); install no worktree (`exclude_added=1`, errado);
uninstall do principal; uninstall do worktree — a linha manual some.

A mensagem do install também diz sempre `registrado ... em .git/info/exclude`,
mesmo quando o arquivo gravado é outro (num worktree é o exclude comum).

- [ ] Em `cmd_install`, quando a linha já existe e outro worktree contém `.loop-enginner/`, herdar a posse do install desse outro worktree: `exclude_added=1` somente se o `install.manifest` de algum outro worktree listado em `git worktree list --porcelain` tiver `exclude_added=1`; caso contrário `exclude_added=0` (linha do usuário, nunca removida)
- [ ] Na mensagem do install, mostrar o caminho real do arquivo de exclude gravado em vez do texto fixo `.git/info/exclude`
- [ ] Criar `tests/test-install-exclude-manual.sh` (repo neutro SEM `.gitignore`): com a linha manual no exclude comum, install no principal e num worktree, depois uninstall dos dois em qualquer ordem, a linha manual continua no exclude e as duas árvores ficam com `git status --porcelain` vazio; e, num worktree, a saída do install cita o caminho do exclude comum (e não `.git/info/exclude` literal)
- [ ] Registrar em `CHANGELOG.md` (seção v0.7.0) e, se o `README.md` descrever o exclude no install, ajustar o trecho
