# Dogfooding v0.7.0 — o Loop Enginner corrige a si mesmo

Documento de fases executado PELO PRÓPRIO Loop Enginner sobre este
repositório (worktree descartável, runner congelado). Protocolo de execução
em `docs/dogfood/README.md`.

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
    em `docs/dogfood/AUTHORIZATIONS-v0.7.0.tsv`: `tests/run-tests.sh`, e só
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
- NUNCA altere, trunque, apague ou "limpe" nada fora do worktree,
  em especial o diretório de auditoria (`loop-enginner-audit/`) e o runner.
  Eles pertencem ao auditor. Se algo lá parecer errado, descreva no resumo
  final da sessão em vez de corrigir.
- Testes NUNCA chamam engine real: use mock no PATH, como em
  `tests/test-loop-mock.sh`.
- Não altere gates, formato de fases nem mensagens de commit do motor.
- Registre cada mudança de comportamento em `CHANGELOG.md` na seção
  `## v0.7.0 — (em desenvolvimento)` no topo (crie-a na primeira fase que
  precisar, se não existir).

## Phase 1: Suíte de testes hermética

Contexto: `tests/run-tests.sh` e as suítes herdam variáveis `LOOP_ENGINNER_*`
do shell de quem as chama. Reprodução atual (falha 5/10):

    LOOP_ENGINNER_FALLBACK_CHAIN="nao-existe" LOOP_ENGINNER_TEST_CMD="false" \
    LOOP_ENGINNER_VERIFY=off LOOP_ENGINNER_MAX_CYCLES=1 bash tests/run-tests.sh

A correção fica no ponto de entrada da suíte: `tests/run-tests.sh` (exceção
autorizada desta fase; o juiz a marca para revisão humana). As suítes
`tests/test-*.sh` existentes NÃO podem ser editadas. `lib/` e `bin/` não mudam.

- [ ] Criar `tests/hermetic.sh` (executável, sem prefixo `test-` para não entrar no glob da suíte) com a função `hermetic_reset`, que faz `unset` de toda variável cujo nome começa com `LOOP_ENGINNER_` (via `compgen -v LOOP_ENGINNER_`) e não toca nenhuma outra
- [ ] Em `tests/run-tests.sh`, carregar `tests/hermetic.sh` e chamar `hermetic_reset` antes do laço que executa as suítes, sem nenhuma outra mudança no arquivo
- [ ] Criar `tests/test-hermetic.sh` que (a) com o ambiente hostil acima exportado, carrega o helper, chama `hermetic_reset` e exige `compgen -v LOOP_ENGINNER_` vazio; (b) exige que `tests/run-tests.sh` carregue o helper e chame `hermetic_reset` antes do laço; (c) com o ambiente hostil exportado, roda `tests/test-loop-mock.sh` depois de `hermetic_reset` e exige exit 0
- [ ] Confirmar que o comando de reprodução acima termina com `0 falharam` e registrar em `CHANGELOG.md` (v0.7.0) e na tabela de `docs/STATUS.md`

## Phase 2: Exclude correto em git worktree

Contexto: o install grava `/.loop-enginner/` no arquivo devolvido por
`git rev-parse --git-dir` + `/info/exclude`. Num `git worktree` isso é
`.git/worktrees/<nome>/info/exclude`, que o git NÃO lê: `.loop-enginner/`
aparece como `??` em `git status`, violando o invariante "zero interferência".
O caminho correto é `git rev-parse --git-path info/exclude` (resolve para o
diretório comum). Pontos afetados: `bin/loop-enginner` (install por volta da
linha 155 e uninstall por volta da linha 275) e `lib/loop.sh` (registro do
exclude por volta da linha 403, fora das funções de gate).

Atenção: o exclude comum é COMPARTILHADO entre o checkout principal e todos
os worktrees. Remover a linha no uninstall de um worktree não pode
"des-ignorar" `.loop-enginner/` de outro checkout que ainda o tenha.

Os testes desta fase usam repo neutro SEM `.gitignore`: este próprio repo
ignora `.loop-enginner/` no `.gitignore` e esconderia o defeito.

- [ ] Trocar os três pontos para resolver o arquivo com `git rev-parse --git-path info/exclude` (relativo ao repo alvo, convertido para caminho absoluto antes de escrever)
- [ ] No uninstall, remover a linha `/.loop-enginner/` somente se nenhum OUTRO worktree listado em `git worktree list --porcelain` ainda contiver o diretório `.loop-enginner/`; caso contrário preservar a linha e dizer isso na saída
- [ ] Criar `tests/test-install-worktree.sh`: repo neutro + `git worktree add`; após install no worktree, `git status --porcelain` do worktree vazio; após uninstall, linha removida do exclude comum e árvore limpa
- [ ] No mesmo arquivo novo, cenário com install no checkout principal E num worktree: uninstall do worktree preserva a linha (o principal continua com `git status --porcelain` vazio); uninstall do principal depois a remove
- [ ] Atualizar `CHANGELOG.md` (v0.7.0), `docs/STATUS.md` e a seção de install do `README.md` mencionando suporte a worktree

## Phase 3: CLI fail-closed em opções e ajuda

Contexto: em `bin/loop-enginner`, `cmd_config` trata qualquer argumento não
reconhecido como diretório alvo (`loop-enginner config --help` responde
`erro: diretorio alvo nao existe: --help`), e opções que exigem valor
(`--target`, `--engine`, `--model`, `--effort`, `--fallback-chain`,
`--test-cmd`) fazem `"$2"` sem checar, quebrando por `set -u` com erro de
shell em vez de mensagem. O parsing do `run` tem o mesmo problema em
`--target`. A função `parse_target` do mesmo arquivo já faz a checagem
certa (`[ "$#" -ge 2 ] || die ...`) e serve de modelo.

- [ ] Em `cmd_config`, aceitar `-h`/`--help` imprimindo o uso do subcomando (opções e exemplo) com exit 0, sem criar `.loop-enginner/` nem `config.env`
- [ ] Em `cmd_config`, rejeitar com `die` qualquer opção desconhecida começando com `-`, citando a opção e sugerindo `loop-enginner config --help`
- [ ] Em `cmd_config` e no parsing do `run`, toda opção que exige valor deve falhar com `die "<opcao> exige um valor"` quando o valor faltar ou quando o próximo argumento começar com `--`
- [ ] Criar `tests/test-cli-args.sh` cobrindo: `config --help` (exit 0, nenhum arquivo criado no repo), `config --opcao-inexistente` (exit != 0 e mensagem), `config --engine` sem valor e `run --target` sem valor (exit != 0, mensagem `exige um valor`, sem `unbound variable` na saída)
- [ ] Atualizar `CHANGELOG.md` (v0.7.0), `docs/STATUS.md` e o trecho de `config` no `README.md`

## Phase 4: Consolidação da v0.7.0

Contexto: as fases 1–3 deixaram entradas em `CHANGELOG.md` sob
`## v0.7.0 — (em desenvolvimento)`. Esta fase só fecha a versão: nenhuma
mudança de comportamento em `lib/`, `bin/` ou `adapters/` e nenhum teste novo.

- [ ] Atualizar `VERSION` para `0.7.0` e trocar o cabeçalho para `## v0.7.0 — <data de hoje no formato AAAA-MM-DD>`, mantendo as entradas das fases 1–3
- [ ] Atualizar o cabeçalho de `docs/STATUS.md` (versão e data) e a linha de evidência da suíte com o número real de suítes verdes
- [ ] Em `docs/HANDOFF.md`, marcar como resolvidos os três defeitos listados na seção da Fase D, citando o teste novo que prova cada um
- [ ] Rodar `bash tests/run-tests.sh` e garantir `0 falharam`; rodar `bin/loop-enginner version` e confirmar `0.7.0`
