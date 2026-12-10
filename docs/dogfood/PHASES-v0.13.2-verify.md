# v0.13.2-verify — esforço do verificador e modelo em uso no painel

Plano em formato de fases do Loop Enginner (`## Phase N:` + `- [ ]`), para
rodar em dogfood (runner lacrado, juiz como gate 2, hook auditor). O roteiro
do operador está em `PLANO-v0.13.2-verify.md`. Este texto antes da primeira
fase não chega ao engine: cada fase repete as regras.

## Phase 1: Esforço próprio para a sessão verificadora

Regras (sessão nova, releia): siga o `AGENTS.md` (shell estrito,
fail-closed, documentação junto com o código, nada de nome de projeto, de
usuário ou de máquina no código, nos testes ou nos documentos). Teste nunca
chama engine real: mock no PATH que grava os argumentos, como em
`tests/test-adapters-codex-claude.sh` (`args_line`), `tests/test-adapter-agy.sh`
e `tests/test-adapter-opencode.sh`. Não altere os gates (`gate0_engine_finished`,
`gate1_session_wrote`, `gate2_tests_pass`, `gate3_independent_verify`), os
prompts (`build_verify_prompt`, `task_protocol_block`) nem os
`adapter_*_gate0`: o juiz recusa. A mudança dos argumentos fica no ramo
`verify` de cada `adapter_<provider>_run` e no que vem depois dele. O juiz
(gate 2) bloqueia mudança em arquivo de `tests/` já consolidado e rejeita
teste novo (`tests/test-*.sh`) que passe no código de base. Nesta fase
nenhum teste existente é alterado: as asserções atuais de argumentos são o
controle de que nada muda sem a variável nova. Mudança de comportamento
entra no `CHANGELOG.md`, em `## Não lançado`, e no `README.md` e no
`docs/STATUS.md` no mesmo commit. **Não edite `docs/HANDOFF.md`**: quem
cuida dele é o operador.
Suítes nesta sessão: rode só as citadas nas tasks (por exemplo `bash tests/test-verify-effort.sh`,
as suítes de adapters e `bash tests/test-snapshots.sh`). A suíte completa leva
cerca de 9 minutos e quem a roda é o gate 2 (juiz), depois da sessão: não rode
`tests/run-tests.sh` nem o comando do gate 2 aqui.
As saídas visíveis estão congeladas em `tests/snapshots/`, que também é
consolidado: ajuda geral, ajuda do `run` (as linhas 2 a 90 do cabeçalho de
`lib/loop.sh`, que o `-h|--help` imprime), `config`, `status`, relatório e
painel. Nesta fase nenhuma delas muda: a linha nova do cabeçalho de
`lib/loop.sh` entra depois da linha 90, logo abaixo de
`LOOP_ENGINNER_VERIFY_MODEL`, e o intervalo `2,90p` não muda.

Contexto: o usuário quer o implementador num esforço (por exemplo
`--model sonnet --effort medium`) e o verificador do gate 3 em outro (por
exemplo `sonnet` com esforço `high`). Hoje `LOOP_ENGINNER_VERIFY_MODEL`
escolhe o modelo do verificador, mas nada escolhe o esforço dele. O
comportamento atual difere por provider: o verify do Claude e o do Codex
nunca recebem esforço; o do AGY e o do OpenCode herdam o esforço da
implementação (`LOOP_ENGINNER_AGY_EFFORT` e `LOOP_ENGINNER_OPENCODE_VARIANT`),
acrescentado depois do `case` nos dois modos. Esta fase cria
`LOOP_ENGINNER_VERIFY_EFFORT`, que vale só para a sessão verificadora,
mantém tudo como está quando ela está vazia ou ausente e registra no
`run.tsv` o modelo e o esforço que o verificador recebe de fato.

Tabela completa dos argumentos do verify (impl não muda em nenhum caso):

| Provider | `LOOP_ENGINNER_VERIFY_EFFORT` vazia ou ausente | `LOOP_ENGINNER_VERIFY_EFFORT=v` |
|---|---|---|
| claude | sem `--effort` (como hoje) | `--effort v`, uma vez |
| codex | sem `model_reasoning_effort` (como hoje) | `-c model_reasoning_effort=v`, uma vez |
| agy | `--effort <LOOP_ENGINNER_AGY_EFFORT>` se definida, senão nada (como hoje) | `--effort v`, uma vez, mesmo com `LOOP_ENGINNER_AGY_EFFORT` definida |
| opencode | `--variant <LOOP_ENGINNER_OPENCODE_VARIANT>` se definida, senão nada (como hoje) | `--variant v`, uma vez, mesmo com `LOOP_ENGINNER_OPENCODE_VARIANT` definida |

Valores aceitos (regra fail-closed para o resto): nos providers cujo
`effort_kind` é `levels` (claude, codex, agy), `low`, `medium`, `high`,
`xhigh` ou `max`; no OpenCode (`effort_kind` `variant`), um nome que case
com `^[A-Za-z0-9._-]+$`. O valor `—` nunca chega a uma CLI.

- [ ] Com `LOOP_ENGINNER_VERIFY_EFFORT` definida, a sessão verificadora dos quatro providers recebe o esforço exatamente como a tabela manda, com um único flag de esforço (`--effort`, `model_reasoning_effort` ou `--variant`) e com o valor da variável; a sessão de implementação recebe os mesmos argumentos de hoje. Vazia ou ausente, os argumentos de verify e de impl dos quatro são os de hoje, e as suítes existentes de adapters passam sem alteração
- [ ] Um valor fora da regra aborta o run com saída 1 antes de qualquer sessão de engine, com uma mensagem que cita `LOOP_ENGINNER_VERIFY_EFFORT`, o valor e o provider. A conferência vale para o engine e para cada provider da cadeia de fallback, porque a sessão verificadora pode rodar em qualquer um deles: `minimal`, por exemplo, passa com `--engine opencode` e aborta com `--engine claude` ou numa cadeia que inclua o claude. Um provider da cadeia sem adapter pronto fica fora da conferência (o fallback para ele continua tratado como hoje). A conferência fica no preflight de `lib/loop.sh`, perto de onde `VERIFY_MODEL` é resolvido
- [ ] O `run.tsv` traz `META verify_model` e `META verify_effort` iguais ao modelo e ao esforço que o argv do verify recebe com o provider efetivo, ou `—` quando o argv não tem o flag. Isso vale no início do run (`state_init`) e na troca de provider pelo fallback (`state_sync_provider`). Exemplos: claude sem variáveis dá `sonnet` e `—`; agy com `LOOP_ENGINNER_AGY_MODEL=m` e `LOOP_ENGINNER_AGY_EFFORT=low`, sem as variáveis do verificador, dá `m` e `low` (hoje o `run.tsv` mostra `—` para o modelo, mas o verify recebe `m`)
- [ ] Existe `tests/test-verify-effort.sh`, com mock no PATH que grava os argumentos de cada chamada e runs de uma fase com `--max-cycles 1 --debug-rounds 0`: (a) nos quatro providers, com esforço de implementação `low` (`--effort low` no `run`) e `LOOP_ENGINNER_VERIFY_EFFORT=high`, a chamada de verify tem um único flag de esforço, com `high`, e a de impl continua com `low`; claude e codex conferidos pela linha completa de argumentos; (b) sem a variável, o verify do claude e o do codex não têm nenhum flag de esforço, e o do agy e o do opencode têm o esforço da implementação; (c) cada caso define `LOOP_ENGINNER_FALLBACK_CHAIN` explicitamente: `LOOP_ENGINNER_VERIFY_EFFORT=altissimo` com `--engine claude` e cadeia vazia sai 1, cita a variável, e o mock não foi chamado nenhuma vez; `minimal` aborta com `--engine claude` e cadeia vazia e com `--engine opencode` e cadeia `opencode claude`, e passa com `--engine opencode` e cadeia vazia; (d) em cada caso de (a) e (b), `META verify_model` e `META verify_effort` do `run.tsv` são iguais aos valores do argv do verify, ou `—` sem o flag; (e) nenhum argv gravado contém `—`. No código de base nada disso existe (é isso que o torna válido para o juiz)
- [ ] (`tests/run-tests.sh` já descobre `tests/test-*.sh`: não mexa nele.) O cabeçalho de `lib/loop.sh` documenta a variável numa linha logo abaixo de `LOOP_ENGINNER_VERIFY_MODEL` (`#   LOOP_ENGINNER_VERIFY_EFFORT      esforco do verificador (default: o do provider)`). O `templates/config.env.example` traz `#LOOP_ENGINNER_VERIFY_EFFORT=high` com um comentário, logo depois de `LOOP_ENGINNER_VERIFY_MODEL`. No `README.md`, o parágrafo que diz que a verificação do Codex usa "sempre o esforço padrão dele" passa a citar a variável, e a seção do gate 3 explica a variável e a tabela acima. No `docs/STATUS.md`, o que mudou e a prova (a suíte nova). No `CHANGELOG.md`, em `## Não lançado`. Nenhum arquivo de `tests/snapshots/` muda

## Phase 2: Painel mostra o modelo e o esforço em uso, do implementador e do verificador

Regras (sessão nova, releia): siga o `AGENTS.md` (shell estrito,
fail-closed, documentação junto com o código, nada de nome de projeto, de
usuário ou de máquina no código, nos testes ou nos documentos). Teste nunca
chama engine real: mock no PATH. Não altere os gates, os prompts nem os
`adapter_*_gate0`. O juiz (gate 2) bloqueia mudança em arquivo de `tests/`
já consolidado (inclusive o `tests/test-verify-effort.sh` da Phase 1),
salvo a autorização desta fase em
`docs/dogfood/AUTHORIZATIONS-v0.13.2-verify.tsv`, e rejeita teste novo
(`tests/test-*.sh`) que passe no código de base. Mudança de comportamento
entra no `CHANGELOG.md`, em `## Não lançado`, e no `README.md` e no
`docs/STATUS.md` no mesmo commit. **Não edite `docs/HANDOFF.md`**: quem
cuida dele é o operador.
Suítes nesta sessão: rode só as citadas nas tasks (por exemplo `bash tests/test-verify-effort.sh`,
as suítes de adapters e `bash tests/test-snapshots.sh`). A suíte completa leva
cerca de 9 minutos e quem a roda é o gate 2 (juiz), depois da sessão: não rode
`tests/run-tests.sh` nem o comando do gate 2 aqui.
As saídas visíveis estão congeladas em `tests/snapshots/`. Nesta fase só
mudam `watch-120.txt`, `watch-80.txt` e `watch-80-color.txt`, e só nas duas
linhas da caixa ENGINE descritas abaixo (autorizadas no `.tsv` desta
fase). Ajuda geral, ajuda do `run`, `config`, `status` e relatório não
mudam. Regenere com `SNAP_UPDATE=1 bash tests/test-snapshots.sh` e confira
com `git diff tests/snapshots/` que a diferença é só essa.

Contexto: no painel (`lib/loop-watch.sh`, `draw_header`), a caixa ENGINE
tem cinco linhas: `Engine:`, `Provider:`, `Configurado:` (o `META model`),
`Esforço:` (o `META reasoning_effort`) e `Profile:`. Sem `--model` e sem
`--effort`, as duas do meio mostram `—`, que o usuário lê como "não sei".
Na verdade significam "o padrão do provider". O verificador não aparece
em lugar nenhum. Esta fase mostra o que está em uso, sem mudar a altura
das caixas.

Regras da caixa ENGINE (continua com cinco linhas, na mesma ordem de cima
para baixo):

| Linha | Texto |
|---|---|
| 1 | `Engine: <META engine>` (como hoje) |
| 2 | `Provider: <META provider>` (como hoje, com a mesma cor de aviso no fallback) |
| 3 | `Modelo: <M>`, em que `<M>` é o `META model`; o valor `—` vira `padrão`; a chave ausente no `run.tsv` (run antigo) vira `—`. Com `META profile` preenchido e diferente de `—`, acrescenta ` · profile <profile>` |
| 4 | `Esforço: <E>`, com `META reasoning_effort` e as mesmas regras de `padrão` e `—` |
| 5 | `Verificador: desligado` quando `META verify_mode` é `off`; senão `Verificador: <VM>, esforço <VE>`, com `META verify_model` e `META verify_effort` e as mesmas regras de `padrão`; sem as duas chaves no `run.tsv` (run antigo), `Verificador: —` |

O texto longo é cortado com `…` pelo mecanismo que a caixa já usa
(`pad_v`). Nos três snapshots, a linha `Configurado: m1` vira
`Modelo: m1` e a linha `Profile: —` vira `Verificador: —` (o `run.tsv` de
fixture não tem as chaves do verificador). Nada mais muda neles.

- [ ] O `run.tsv` traz `META verify_mode` com o modo efetivo do gate 3 (`always`, `auto` ou `off`; `--no-verify` dá `off`), gravado em `state_init`, inclusive na retomada
- [ ] O painel (`watch --once`) mostra a caixa ENGINE exatamente pelas regras da tabela acima, em cores e sem cores, a 80 e a 120 colunas. Os três snapshots do painel diferem dos de base só nas duas linhas descritas, e os outros snapshots não mudam
- [ ] Existe `tests/test-watch-engine-box.sh`, que monta `run.tsv` de fixture e roda `bash lib/loop-watch.sh --once --no-color` com `LOOP_ENGINNER_WATCH_COLS=120` e `LOOP_ENGINNER_WATCH_LINES=40` (como `tests/test-snapshots.sh`; a 120 colunas nenhuma das linhas conferidas é cortada), conferindo: (a) `Modelo: sonnet`, `Esforço: medium` e `Verificador: sonnet, esforço high` com os valores preenchidos; (b) `Modelo: padrão`, `Esforço: padrão` e `Verificador: sonnet, esforço padrão` com `—`; (c) `Verificador: desligado` com `verify_mode` `off`; (d) `Modelo: m1 · profile p1` com profile preenchido; (e) `Verificador: —` e `Modelo: —` sem as chaves; (f) ponta a ponta com mock do claude no PATH: `run --engine claude --model sonnet --effort medium` com `LOOP_ENGINNER_VERIFY_EFFORT=high` e, depois do run, `watch --once` mostra as três linhas de (a). No código de base nada disso existe
- [ ] (`tests/run-tests.sh` já descobre `tests/test-*.sh`: não mexa nele.) No `README.md`, na seção do painel, a caixa ENGINE nova (o que cada linha mostra e o que `padrão` significa). No `docs/STATUS.md`, o que mudou e a prova. No `CHANGELOG.md`, em `## Não lançado`
