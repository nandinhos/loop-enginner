# v0.15.0-rodada2 — lições que valem no mesmo run e entrega conferida no fim

Plano em formato de fases do Loop Enginner, para rodar em dogfood (runner
lacrado, juiz como gate 2, hook auditor). Origem: etapa 5 do plano aprovado da
auditoria de 2026-12-28. O operador simulou as mudanças numa cópia antes de
escrever: só `tests/test-gate2-retry.sh` conflita, na fase 3 (autorizado). Este texto
antes da primeira fase não chega ao engine: cada fase repete as regras.

## Phase 1: Correção que funcionou vira lição

Regras (sessão nova, releia): siga o `AGENTS.md` (shell estrito, fail-closed,
documentação junto com o código, nada de nome de projeto, de usuário ou de
máquina no código, nos testes ou nos documentos). Teste nunca chama engine real:
mock no PATH e `mktemp -d`, como em `tests/test-lessons-scope.sh`. O juiz (gate 2)
recusa mudança nos gates, em `gate2_run_once`, em `build_verify_prompt`, em
`task_protocol_block`, nas funções auxiliares deles e em `adapter_*_gate0`, recusa
mudança em arquivo de `tests/` já existente (inclusive `tests/snapshots/`) e recusa
teste novo que passe no código de base. Nesta fase, `run_phase` pode mudar
(autorizada no `.tsv`), só para o que está nas tasks.
Nenhum snapshot muda nesta fase: `run -h` imprime as linhas 2 a 90 de `lib/loop.sh`,
e esse intervalo fica igual.
Suítes nesta sessão: `bash tests/test-lessons-cycles.sh`, as citadas nas tasks e o comando
rápido da seção "Validacao nesta sessao". Teste novo precisa de `chmod +x`.
**Não edite `docs/HANDOFF.md`**: ele é do operador.

Contexto: só a rodada de debug pede as cinco linhas `LOOP-LESSON` (em
`build_debug_prompt`) e as grava com `lessons_record` (`lib/lessons.sh`), no fim do ciclo
em `run_phase`. A correção que funciona no 2º ciclo não deixa registro.

| Sessão | Prompt pede `LOOP-LESSON` | `lessons_record` | Aviso quando o log não traz a lição |
|---|---|---|---|
| 1º ciclo sem retomada | não | não | não |
| 1º ciclo de fase retomada com gate ou causa anterior | sim | sim | sim |
| 2º ciclo em diante | sim | sim | sim |
| rodada de debug | sim, como hoje | sim, como hoje | o texto de hoje, sem mudança |

`validada` é `sim` só quando todos os gates daquele ciclo passam, como hoje na rodada
de debug; senão é `nao`. A lição de um ciclo reprovado continua `nao` mesmo que o
ciclo seguinte passe. O formato de `lessons.tsv` não muda.

- [ ] Os prompts e o registro seguem a tabela em todas as linhas. O pedido das cinco linhas é um bloco só, usado pelos prompts de correção, de retomada e de debug, e nenhum prompt tem linha que comece com `LOOP-LESSON` seguido do nome de um campo e dois-pontos
- [ ] Ciclo de correção sem lição no log gera um aviso que cita o ciclo e `LOOP-LESSON`, e o resultado da fase não muda por isso
- [ ] Existe `tests/test-lessons-cycles.sh`, com runs de mock, que confere em `.loop-enginner/state/lessons.tsv` e nos prompts recebidos: (a) 1º ciclo aprovado não pede nem grava lição, mesmo que o mock a escreva; (b) reprovação no 1º ciclo e aprovação no 2º gravam uma lição com `sim`; (c) reprovação no 1º e no 2º e aprovação no 3º gravam a do 2º com `nao` e a do 3º com `sim`; (d) correção sem lição avisa e a fase conclui; (e) a fase retomada depois de uma reprovação pede e grava
- [ ] `bash tests/test-lessons.sh`, `bash tests/test-debug-round.sh`, `bash tests/test-lessons-scope.sh` e `bash tests/test-blackbox.sh` passam sem alteração
- [ ] `CHANGELOG.md` (em `## Não lançado`) e `docs/STATUS.md` (o que mudou e a prova) descrevem a mudança desta fase, e o item "Lições da rodada e curadoria" do `README.md` diz que os ciclos de correção também registram. `tests/run-tests.sh` já descobre `tests/test-*.sh` e não muda

## Phase 2: Lição comprovada vale já na fase seguinte

Regras (sessão nova, releia): siga o `AGENTS.md` (shell estrito, fail-closed,
documentação junto com o código, nada de nome de projeto, de usuário ou de
máquina no código, nos testes ou nos documentos). Teste nunca chama engine real:
mock no PATH e `mktemp -d`, como em `tests/test-lessons-scope.sh`. O juiz (gate 2)
recusa mudança nos gates, em `gate2_run_once`, em `build_verify_prompt`, em
`task_protocol_block`, nas funções auxiliares deles e em `adapter_*_gate0`, recusa
mudança em arquivo de `tests/` já existente (inclusive `tests/snapshots/`) e recusa
teste novo que passe no código de base.
Nenhum snapshot muda nesta fase: `run -h` imprime as linhas 2 a 90 de `lib/loop.sh`,
e esse intervalo fica igual.
Suítes nesta sessão: `bash tests/test-lessons-run.sh`, as citadas nas tasks e o comando
rápido da seção "Validacao nesta sessao". Teste novo precisa de `chmod +x`.
**Não edite `docs/HANDOFF.md`**: ele é do operador.

Contexto: as lições ficam em `.loop-enginner/state/lessons.tsv` (colunas: id, epoch,
curadoria, validada, fase, título, provider, tipo, sintoma, causa, correção, prevenção)
e só chegam a uma sessão depois que o usuário as mantém, e só na rodada de debug. O
mesmo erro volta na fase seguinte do mesmo run. O início do run é `META[started]`, que a
retomada preserva.

| Lição em `lessons.tsv` | Entra no prompt |
|---|---|
| `validada` `sim`, curadoria `pendente` ou `mantida`, epoch igual ou posterior ao início do run | sim, da mais nova para a mais antiga, no máximo 5 |
| `validada` `nao` | não |
| curadoria `descartada` | não |
| epoch anterior ao início do run, ou que não seja número | não |
| `mantida`, no prompt de debug | só na seção "Licoes mantidas pelo usuario", que já existe, sem repetir na nova |

| Prompt | Recebe a seção |
|---|---|
| implementação, retomada, correção e debug | sim, quando há ao menos uma lição |
| verificador (gate 3) | nunca: ele continua independente |

A seção diz que as lições são informação de fases anteriores deste run, e não ordem, e
que cada uma deve ser conferida no código antes de usar. De cada lição entram fase,
causa, correção e prevenção, cada campo numa linha, com até 300 caracteres e sem crase
nem caractere de controle.

- [ ] A seção segue as duas tabelas e o formato acima. Sem lição que se encaixe, nenhum prompt muda em relação a antes desta fase
- [ ] `lessons.tsv` ilegível, link simbólico ou diretório: o run avisa citando o arquivo e segue sem a seção
- [ ] Existe `tests/test-lessons-run.sh`, que confere: (a) num run de mock com duas fases, a lição comprovada no 2º ciclo da fase 1 aparece no prompt de implementação da fase 2, e não no do verificador; (b) com um `lessons.tsv` de fixture com uma linha de cada caso da primeira tabela, só as que devem entrar entram; (c) com 7 lições válidas entram as 5 mais novas, na ordem; (d) crase, caractere de controle e campo de 400 caracteres saem tratados; (e) uma `mantida` aparece uma única vez no prompt de debug; (f) o caso do arquivo inválido
- [ ] `bash tests/test-lessons.sh`, `bash tests/test-debug-round.sh`, `bash tests/test-fast-test-cmd.sh` e `bash tests/test-verify-prompt.sh` passam sem alteração
- [ ] `CHANGELOG.md` (em `## Não lançado`) e `docs/STATUS.md` (o que mudou e a prova) descrevem a mudança desta fase, e o item "Lições da rodada e curadoria" do `README.md` explica quais lições valem no mesmo run. `tests/run-tests.sh` já descobre `tests/test-*.sh` e não muda

## Phase 3: Conferência no fim da entrega

Regras (sessão nova, releia): siga o `AGENTS.md` (shell estrito, fail-closed,
documentação junto com o código, nada de nome de projeto, de usuário ou de
máquina no código, nos testes ou nos documentos). Teste nunca chama engine real:
mock no PATH e `mktemp -d`, como em `tests/test-lessons-scope.sh`. O juiz (gate 2)
recusa mudança nos gates, em `gate2_run_once`, em `build_verify_prompt`, em
`task_protocol_block`, nas funções auxiliares deles e em `adapter_*_gate0`, recusa
mudança em arquivo de `tests/` já existente (inclusive `tests/snapshots/`) e recusa
teste novo que passe no código de base. Nesta fase, `tests/test-gate2-retry.sh`
pode mudar (autorizado no `.tsv`), só em três contagens: `execucoes 2` vira
`execucoes 3` no caso `instavel`, e `execucoes 3` vira `execucoes 4` nos casos
`rede-estavel` e `estavel-rede`, porque a conferência final roda a suíte mais uma vez.
Nenhum snapshot muda nesta fase: `run -h` imprime as linhas 2 a 90 de `lib/loop.sh`,
e esse intervalo fica igual.
Suítes nesta sessão: `bash tests/test-closing-check.sh`, as citadas nas tasks e o comando
rápido da seção "Validacao nesta sessao". Teste novo precisa de `chmod +x`.
**Não edite `docs/HANDOFF.md`**: ele é do operador.

Contexto: quando o gate 2 falha com cara de ambiente e passa na repetição, a fase segue e
`gate2_tests_pass` grava `gate2_instavel` em `history.tsv`. Ninguém confere isso no fim do
run. O fim fica em `main` (`lib/loop.sh`), depois do laço das fases. O histórico guarda
outros runs: vale só a linha com o `plan` e o `logical_run` deste.

| Fim do laço das fases | Conferência final |
|---|---|
| alguma fase falhou, ou run pausado | não roda; resultado como hoje |
| sem `gate2_instavel` neste run | não roda; resultado como hoje |
| com `gate2_instavel` neste run (inclusive de antes de uma retomada), todas as fases verdes | roda o comando de teste completo uma vez, sem repetição, sobre o código final |

| Resultado da conferência | Run |
|---|---|
| verde e árvore igual à de antes dela | `finished`, saída 0, com registro de que a conferência passou |
| vermelha, ou o código mudou durante ela | `failed`, saída 1, `fail_kind` igual a `fechamento`, commits das fases preservados |

Com o resultado vermelho, e só depois de gravá-lo, o loop abre uma única sessão
somente leitura (modo `verify` de `run_engine`) com o fim do log e as fases instáveis. O
prompt pede o método de Debug Sistemático (usar a skill systematic-debugging se houver,
sem perguntas) e a resposta em linhas `LOOP-FIX-PLAN <texto>`: sintoma, como reproduzir,
hipóteses com a evidência, causa provável com arquivo:linha, passos da correção e o
teste que a prova. O plano vai para `.loop-enginner/state/plano-de-correcao.md`.

- [ ] O fim do run segue as duas tabelas. A conferência usa `gate2_run_once`, com log próprio na pasta de logs do run, e um `plano-de-correcao.md` de outro run nunca sobra: é apagado quando um run novo começa
- [ ] O plano só traz as linhas `LOOP-FIX-PLAN` da resposta final da sessão, como texto não confiável (sem caractere de controle, até 100 linhas de 500 caracteres). Se a sessão falhar, não responder ou mudar a árvore, o run continua `failed`, o aviso cita o log da conferência e diz que não há plano
- [ ] O supervisor não retoma um run com `fail_kind` igual a `fechamento`: grava o próprio estado e motivo em `recovery.tsv`, registra `parada_humana` e sai com 1. O relatório e a saída do run dizem que a conferência final reprovou e onde estão o log e o plano, e `run_end` não diz que está tudo verde
- [ ] Existe `tests/test-closing-check.sh`, com mock e uma suíte falsa com roteiro, que confere: (a) run estável roda a suíte uma vez por fase; (b) fase instável e conferência verde saem com 0; (c) conferência vermelha sai com 1, mantém os commits, grava o plano, faz uma só sessão a mais e não repete a suíte, mesmo que a falha case com o padrão de ambiente; (d) o mesmo sob supervisor não retoma; (e) sessão sem plano, ou que escreve na árvore, segue a segunda task; (f) `gate2_instavel` de outro run no histórico não dispara a conferência; (g) o plano velho some no run novo
- [ ] `bash tests/test-gate2-retry.sh` passa só com as três contagens mudadas, e `bash tests/test-supervisor-report.sh`, `bash tests/test-blackbox.sh` e `bash tests/test-loop-mock.sh` passam sem alteração
- [ ] `CHANGELOG.md` (em `## Não lançado`) e `docs/STATUS.md` (o que mudou e a prova) descrevem a mudança desta fase, e o `README.md`, junto do gate 2 instável, explica a conferência final, o plano de correção e a saída 1. `tests/run-tests.sh` já descobre `tests/test-*.sh` e não muda

## Phase 4: Aviso de task sem a lista de casos

Regras (sessão nova, releia): siga o `AGENTS.md` (shell estrito, fail-closed,
documentação junto com o código, nada de nome de projeto, de usuário ou de
máquina no código, nos testes ou nos documentos). Teste nunca chama engine real:
mock no PATH e `mktemp -d`, como em `tests/test-lessons-scope.sh`. O juiz (gate 2)
recusa mudança nos gates, em `gate2_run_once`, em `build_verify_prompt`, em
`task_protocol_block`, nas funções auxiliares deles e em `adapter_*_gate0`, recusa
mudança em arquivo de `tests/` já existente (inclusive `tests/snapshots/`) e recusa
teste novo que passe no código de base.
Nenhum snapshot muda nesta fase: `run -h` imprime as linhas 2 a 90 de `lib/loop.sh`,
e esse intervalo fica igual.
Suítes nesta sessão: `bash tests/test-vague-task.sh`, as citadas nas tasks e o comando
rápido da seção "Validacao nesta sessao". Teste novo precisa de `chmod +x`.
**Não edite `docs/HANDOFF.md`**: ele é do operador.

Contexto: uma task como "todas as telas têm título" não diz quais são. O verificador
acha uma tela nova a cada ciclo, e cada correção tapa só a apontada. O loop deve avisar
antes de gastar sessão. É só aviso: nunca bloqueia, nem muda prompt ou plano.

Uma task é o item `- [ ]` mais as linhas recuadas logo abaixo dele. Ela é **vaga** quando
tem um quantificador seguido, com até duas palavras no meio, de um substantivo de conjunto,
e não tem lista de casos. Maiúsculas e acentos não fazem diferença.

| Peça | Regra |
|---|---|
| quantificador | `todas as`, `todos os`, `toda`, `todo`, `cada`, `all`, `every` |
| substantivo de conjunto | tela, página, rota, formulário, componente, endpoint, módulo, botão, modal, tabela, listagem, menu, arquivo, e o plural de cada um; `screen`, `page`, `route`, `form`, `component`, `button`, `file`, com ou sem `s` |
| lista de casos na task | dois ou mais trechos entre crases, ou dois ou mais subitens recuados |
| lista de casos na fase | uma tabela (linha que começa com `|`) em qualquer ponto da mesma fase |

- [ ] Antes da primeira sessão, o loop avisa uma linha por task vaga, com o número da fase, o da task e o começo do texto (até 80 caracteres, sem caractere de controle), no máximo 10 linhas; acima disso, uma linha diz quantas ficaram de fora. O diário recebe um `aviso` com o total
- [ ] Fase já concluída ou antes de `--from` não entra. A retomada automática do supervisor não repete o aviso. Task dentro de bloco de código não conta
- [ ] Existe `tests/test-vague-task.sh`, que confere: (a) cada quantificador e cada substantivo das tabelas, com e sem acento; (b) cada forma de lista de casos tira o aviso; (c) 12 tasks vagas dão 10 linhas e o resto contado; (d) plano sem task vaga não muda a saída; (e) o run com aviso conclui com saída 0 e os prompts ficam iguais; (f) as exclusões da segunda task
- [ ] `bash tests/test-loop-mock.sh`, `bash tests/test-core-safety.sh` e `bash tests/test-blackbox.sh` passam sem alteração
- [ ] `CHANGELOG.md` (em `## Não lançado`) e `docs/STATUS.md` (o que mudou e a prova) descrevem a mudança desta fase, e `docs/GUIA-USO-PORTATIL.md`, no contrato do plano, diz como escrever uma task que vale para um conjunto e cita o aviso. `tests/run-tests.sh` já descobre `tests/test-*.sh` e não muda
