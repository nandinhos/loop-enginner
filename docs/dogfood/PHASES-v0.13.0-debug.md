# v0.13.0-debug — Rodada de Debug Sistemático e curadoria de lições

Plano em formato de fases do Loop Enginner (`## Phase N:` + `- [ ]`), para
rodar em dogfood (runner lacrado, juiz como gate 2, hook auditor). O roteiro
do operador está em `PLANO-v0.13.0-debug.md`. Este texto antes da primeira
fase não chega ao engine: cada fase repete as regras.

## Phase 1: Rodada de debug no limite de ciclos

Regras (sessão nova, releia): siga o `AGENTS.md` (shell estrito,
fail-closed, documentação junto com o código, nada de nome de projeto, de
usuário ou de máquina no código, nos testes ou nos documentos). Teste nunca
chama engine real: mock no PATH (ver `tests/test-supervisor-report.sh` e
`tests/test-recovery-pause.sh`). Não altere os gates, o formato de fases, as
mensagens de commit do motor nem os prompts que já existem (`build_impl_prompt`,
`build_fix_prompt`, `build_verify_prompt`, `task_protocol_block`,
`recovery_systematic_debug_block`): o prompt novo desta fase é uma função
nova. O juiz (gate 2) bloqueia mudança em arquivo de `tests/` já
consolidado, salvo a autorização desta fase em
`docs/dogfood/AUTHORIZATIONS-v0.13.0-debug.tsv`, e rejeita teste novo
(`tests/test-*.sh`) que passe no código de base. Mudança de comportamento
entra no `CHANGELOG.md`, em `## Não lançado`, e no `README.md` e no
`docs/STATUS.md` no mesmo commit. **Não edite `docs/HANDOFF.md`**: quem
cuida dele é o operador.
As saídas visíveis estão congeladas em `tests/snapshots/`, que também é consolidado: ajuda geral, ajuda do `run` (as linhas do cabeçalho de `lib/loop.sh` que o `-h|--help` imprime), `config --help`, `status`, relatório e painel. Nesta fase, só muda `run-help.txt`, como a primeira tarefa manda; não mexa nas outras ajudas.

Contexto: hoje, quando os `MAX_CYCLES` ciclos de uma fase reprovam, o loop
encerra a fase e o supervisor retoma o run inteiro até 3 vezes, cada vez
com mais `MAX_CYCLES` ciclos do mesmo prompt de correção: até 12 sessões.
O prompt de correção já mostra as causas anteriores (as 15 primeiras linhas
de cada uma, dentro das últimas 40 linhas do arquivo de lições), mas pede
para corrigir "APENAS o que falta" com uma hipótese. Num run real, os três
ciclos de uma fase reprovaram no gate 3 por lacunas diferentes da mesma
classe (casos de resolução de caminho que a especificação não definia):
cada correção tapou o caso apontado, e o verificador achou o seguinte. As
15 primeiras linhas também cortam a causa do gate 2, cuja saída de teste
traz as falhas no fim. Esta fase troca a retomada cega por uma rodada de
debug dirigida, dentro da própria fase, que pede para tratar a classe:
trilha com o fim de cada causa, pelo menos duas hipóteses, causa raiz
classificada e correção da classe.

- [ ] Em `lib/loop.sh`, `DEBUG_ROUNDS="${LOOP_ENGINNER_DEBUG_ROUNDS:-1}"` e as opções `--debug-rounds N` e `--debug-rounds=N`, tratadas como `--max-cycles` (inclusive na lista de opções que exigem valor, com `CLI_SET_DEBUG_ROUNDS`): inteiro >= 0, senão `fail "Valor invalido para --debug-rounds: '<valor>'. Use um inteiro >= 0."`; 0 desliga a rodada. O valor vai para `SESSION_META[debug_rounds]` e a retomada o restaura como restaura `max_cycles` (a opção ou a variável de ambiente vencem). Documentar no cabeçalho de `lib/loop.sh` a opção, numa linha só, logo depois da de `--max-cycles` (`#   --debug-rounds N         rodadas de debug apos os ciclos (default: 1; 0 desliga)`), e a variável junto de `LOOP_ENGINNER_MAX_CYCLES`. O `-h|--help` imprime o cabeçalho por um intervalo fixo de linhas (`sed -n '2,89p'`): suba o fim do intervalo em 1 (`2,90p`), para a ajuda manter o mesmo fim. A ajuda do `run` está congelada em `tests/snapshots/run-help.txt`: regenere os snapshots (`SNAP_UPDATE=1 bash tests/test-snapshots.sh`); o único arquivo de `tests/snapshots/` que muda é `run-help.txt`, só com a linha nova (autorizado no `.tsv` desta fase)
- [ ] Trilha de causas: no início de cada fase, `$RECOVERY_DIR/<slug>-causes.md` é esvaziado (`<slug>` de `_rec_phase_slug`); a cada ciclo vermelho, depois de gravar o `last-cause.txt`, acrescentar a ele um bloco `### Ciclo K — <LAST_GATE>` seguido das últimas 60 linhas do `GATE_CAUSE` e de uma linha em branco. Linhas da causa que contenham `LOOP-LESSON` seguido de um dos campos `tipo`, `sintoma`, `causa`, `correcao` ou `prevencao` e de dois-pontos ficam fora do arquivo (a causa do gate 0 traz o fim do log da sessão, e as lições de uma rodada não podem entrar no prompt da seguinte)
- [ ] No laço de fases, depois do ciclo `MAX_CYCLES` vermelho, rodar até `DEBUG_ROUNDS` rodadas. A rodada `r` é o ciclo `K = MAX_CYCLES + r`, com a mesma sequência do ciclo de correção (sessão nova `impl`, gates 0 a 3 pelas mesmas funções, mesmo tratamento de verde, de vermelho, de pausa e de commit) e os mesmos nomes de arquivo (`cycle-K`, `test-K`, `verify-K`); muda só o prompt, que vem de `build_debug_prompt`. No início da rodada, em vez do aviso e do evento de ciclo: `warn "Rodada de debug sistematico r/D..."`, `emit_hook debug_start "rodada r/D em '<titulo>' — ultima causa: <LAST_GATE>"`, `META[debug_round]="r/D"` e atividade `rodada de debug sistematico r/D`. `META[debug_round]` volta a vazio no início e no fim de cada fase. No painel (`lib/loop-watch.sh`, as duas linhas que montam `Ciclo:`), com `META[debug_round]` preenchido, o ciclo aparece como `<cycle_max>/<cycle_max> · debug r/D`; vazio, como hoje. A fase verde na rodada é commitada como qualquer fase (o histórico registra `K` ciclos). Se a última rodada reprovar, a mensagem e o evento `phase_failed` ganham ` e D rodada(s) de debug` depois de `apos N ciclos`; com `DEBUG_ROUNDS=0`, os textos ficam como hoje. Em toda fase reprovada pelos gates (depois dos ciclos e das rodadas), `state_meta fail_kind gates`; no início de cada run, `fail_kind` fica vazio
- [ ] Criar `build_debug_prompt PHASE_FILE CYCLE ROUND ROUNDS` em `lib/loop.sh` (grava em `$PROMPT_DIR/<fase>.cycle-K.txt` e imprime o caminho, como `build_fix_prompt`), com: abertura de engenheiro sênior numa rodada de Debug Sistemático; `context_preamble`; `task_protocol_block`; a situação (a fase reprovou em `MAX_CYCLES` ciclos, sessão nova, ler o código antes de mudar); a seção `## Trilha completa das causas` com o conteúdo de `<slug>-causes.md`; e a seção `## Protocolo da rodada (sessao sem humano)`, que pede, nesta ordem: (1) **isolar**: comparar as causas de todos os ciclos, dizer se são casos de uma mesma classe de falha e reproduzir a falha com o menor comando ou teste possível, vendo-o falhar; (2) **hipóteses**: pelo menos duas, falsificáveis, cada uma com o teste que a refutaria e a evidência colada (saída de comando ou `arquivo:linha`); (3) **documentação oficial**: Context7 quando disponível na sessão, senão a documentação local e o `--help` das ferramentas, sem bloquear; (4) **causa raiz** classificada em `logica`, `dados`, `concorrencia`, `config`, `dependencia`, `ambiente`, `integracao` ou `especificacao`; `especificacao` quando a fase admite leituras diferentes: adotar a leitura mais conservadora (na dúvida, falhar fechado) e aplicá-la à classe inteira de casos; (5) **corrigir a classe, não o caso**: teste que falha sem a correção e passa com ela, e a suíte do projeto verde. O prompt diz também: se a sessão tiver a skill `systematic-debugging`, segui-la, mas sem triagem de responsável ou prazo, sem escalar e sem a pergunta final; não fazer perguntas (ninguém responde nesta sessão); não criar commits. Por último, pedir cinco linhas, uma por campo, cada uma começando pelo marcador `LOOP-LESSON` seguido do nome do campo e de dois-pontos, com os campos `tipo`, `sintoma`, `causa`, `correcao` e `prevencao`, sem aspas duplas nem barra invertida no texto. O prompt nunca contém uma linha que comece por `LOOP-LESSON` seguido de um desses nomes (o exemplo usa `LOOP-LESSON <campo>: <texto>`). Termina com `## Fase a completar` e o texto da fase
- [ ] Em `lib/supervisor.sh`, depois do tratamento das saídas 3 e 4, da pausa e do curto-circuito de preflight, e antes do teste do limite de retomadas: se a tentativa não travou e `fail_kind` do `run.tsv` é `gates`, gravar `sup_write_recovery gates_exhausted "$retries_used" "$MAX_RECOVERIES" "fase reprovada pelos gates apos os ciclos e as rodadas de debug"`, emitir `sup_emit_hook supervisor_stop "fase ${phase_cur:-?} reprovada pelos gates: sem retomada automatica"`, gerar o relatório (`sup_render_report`) e sair 1, sem retomar. Trava silenciosa e interrupção sem `fail_kind` continuam retomando como hoje. Atualizar o comentário do cabeçalho
- [ ] Criar `tests/test-debug-round.sh` (mock no PATH, `--no-verify` onde o gate 3 não importa): (a) mock que falha enquanto o prompt não traz `## Protocolo da rodada` e, com ele, cria o arquivo que o `--test-cmd` exige: com `--max-cycles 2` e `--no-supervise`, a fase é commitada, há 3 prompts, o terceiro (`cycle-3.txt`) traz a trilha com os blocos `### Ciclo 1` e `### Ciclo 2`, as cinco etapas, `Context7`, `systematic-debugging`, e nenhuma linha que comece por `LOOP-LESSON tipo:` (nem pelos outros quatro campos); o hook registra `debug_start`; (b) mock que sempre falha, com `--max-cycles 1`, supervisor ligado e `LOOP_ENGINNER_MAX_RECOVERIES=3`: exatamente 2 sessões impl (1 ciclo e 1 rodada), `recovery.tsv` com `gates_exhausted` e `retries_used` 0, `run.tsv` com `fail_kind` `gates`, `report.md` presente, saída diferente de 0; (c) `--debug-rounds 0` com mock que sempre falha e `--max-cycles 1`: 1 sessão e mensagem final sem `rodada`; (d) `--debug-rounds 2`: 3 sessões com `--max-cycles 1`, e o prompt da segunda rodada não traz as linhas `LOOP-LESSON` que o mock imprimiu na primeira antes de sair 1; (e) `--debug-rounds -1` e `--debug-rounds x` falham antes de chamar o engine; (f) `LOOP_ENGINNER_DEBUG_ROUNDS=0` no ambiente equivale a `--debug-rounds 0`. No código de base nada disso existe (é isso que o torna válido para o juiz)
- [ ] Ajustar só as suítes consolidadas autorizadas (ver o `.tsv` desta fase), nada além do motivo declarado. Em `tests/test-isolate-drift-hint.sh`, `tests/test-recovery-pause.sh` e `tests/test-resume-provider.sh`, os runs que precisam da fase reprovada no ciclo 1 ganham `--debug-rounds 0`, e nenhuma verificação muda (medido: com a rodada desligada, as três passam). Em `tests/test-supervisor-report.sh`, os cenários 1 e 3 usavam fase reprovada pelos gates para provocar a retomada, que deixa de existir. Passam a usar a trava silenciosa (`LOOP_ENGINNER_SUPERVISOR_STALL_TIMEOUT` curto, como no cenário 2). No cenário 1, a primeira tentativa grava o parcial, imprime o erro e os tokens e dorme além do limite. No cenário 3, toda tentativa trava. Ficam todas as verificações: no 1, parcial limpo, `finished`, `retries_used` 1, `report.md`, logs das duas tentativas, tokens agregados e Debug Sistemático no prompt da retomada; no 3, 4 execuções, `recovery_required`, `retries_used` 3 e `report.md`
- [ ] (`tests/run-tests.sh` já descobre `tests/test-*.sh`: não mexa nele.) No `README.md`, na seção do supervisor: a rodada de debug (o que faz, `--debug-rounds`, `LOOP_ENGINNER_DEBUG_ROUNDS`, default 1), o supervisor que não retoma fase reprovada pelos gates (só trava e interrupção) e o evento `debug_start` na lista de eventos. No `docs/STATUS.md`, o que mudou e a prova (a suíte nova). No `CHANGELOG.md`, em `## Não lançado`

## Phase 2: Lições da rodada e curadoria pelo usuário

Regras (sessão nova, releia): siga o `AGENTS.md` (shell estrito,
fail-closed, documentação junto com o código, nada de nome de projeto, de
usuário ou de máquina no código, nos testes ou nos documentos). Teste nunca
chama engine real: mock no PATH. Não altere os gates, o formato de fases,
as mensagens de commit do motor nem os prompts, salvo o acréscimo pedido
abaixo em `build_debug_prompt`. O juiz (gate 2) bloqueia mudança em arquivo
de `tests/` já consolidado (inclusive os criados na Phase 1), salvo a
autorização desta fase em `docs/dogfood/AUTHORIZATIONS-v0.13.0-debug.tsv`,
e rejeita teste novo (`tests/test-*.sh`) que passe no código de base.
Mudança de comportamento entra no `CHANGELOG.md`, em `## Não lançado`, e no
`README.md` e no `docs/STATUS.md` no mesmo commit. **Não edite
`docs/HANDOFF.md`**: quem cuida dele é o operador.
As saídas visíveis estão congeladas em `tests/snapshots/`, que também é consolidado: ajuda geral, ajuda do `run` (as linhas do cabeçalho de `lib/loop.sh` que o `-h|--help` imprime), `config --help`, `status`, relatório e painel. Nesta fase, só muda `help.txt`, como a tarefa da CLI manda.

Contexto: a rodada de debug da Phase 1 termina com cinco linhas
`LOOP-LESSON <campo>: <texto>` no log da sessão. O motor não grava nada que
o engine escreva em `.loop-enginner/` (sob `--isolate` esse diretório é
somente leitura para o engine): quem extrai e guarda é o núcleo. Uma lição
só é validada quando a fase passou nos gates na mesma rodada; senão é um
diagnóstico não confirmado. Nada vai sozinho para memória nenhuma: no fim,
o usuário mantém ou descarta cada lição. "Manter" grava num arquivo do
projeto que o `uninstall` preserva (é arquivo do usuário) e que as rodadas
seguintes leem. O loop não escreve na memória de nenhum harness.

- [ ] Criar `lib/lessons.sh`, carregado por `lib/loop.sh`, `lib/report.sh` e pela CLI, com: `lessons_extract LOG` (para cada campo `tipo`, `sintoma`, `causa`, `correcao`, `prevencao`, a última ocorrência no log de `LOOP-LESSON` + espaços + campo + `:` + espaços, com o texto até o fim da linha, a primeira aspa dupla ou a primeira barra invertida, sem espaços nas pontas; tabulações viram espaço; imprime `campo<TAB>texto` por campo achado; funciona com log de texto e com log em JSON por linha, onde o texto do assistente vem dentro de uma string); `lessons_record PHASE_NUM PHASE_TITLE PROVIDER VALIDADA LOG` (grava em `.loop-enginner/state/lessons.tsv` uma linha `id<TAB>epoch<TAB>status<TAB>validada<TAB>fase<TAB>titulo<TAB>provider<TAB>tipo<TAB>sintoma<TAB>causa<TAB>correcao<TAB>prevencao`, com `id` sequencial a partir de 1, `status` `pendente`, `validada` `sim` ou `nao`; sem o campo `causa` no log, não grava e devolve 1); `lessons_list`, `lessons_keep ID...` e `lessons_discard ID...` (abaixo)
- [ ] No laço de fases, ao fim de cada rodada de debug (verde ou vermelha, antes do commit ou da próxima rodada), chamar `lessons_record` com o log da sessão da rodada e `validada` `sim` se os gates passaram nela, `nao` se não. Se não houver lição no log, `warn "Rodada de debug r/D sem licao (LOOP-LESSON) no log da sessao"`, sem mudar o veredito
- [ ] Em `build_debug_prompt`, se `.loop-enginner/lessons.md` existir, uma seção `## Licoes mantidas pelo usuario` com as últimas 80 linhas dele, antes do protocolo
- [ ] No relatório (`lib/report.sh`, Markdown e terminal), uma seção `Licoes aprendidas (curadoria pendente)` com cada lição `pendente` de `lessons.tsv` (id, fase e título, `validada`, tipo, sintoma, causa, correção, prevenção) e a linha `Decida cada uma: loop-enginner lessons keep <id> | loop-enginner lessons discard <id>`; sem lição pendente, a seção não aparece
- [ ] Na CLI, `loop-enginner lessons [--target DIR] [list | keep ID... | discard ID...]` (`list` é o padrão; `ID` é um número ou `all`, que vale para todas as pendentes): `list` mostra as pendentes como o relatório; `keep` acrescenta a `.loop-enginner/lessons.md` um bloco por lição (`## Licao <id> — <data> — Fase <n>: <titulo>` e os campos, com `validada`) e muda o `status` para `mantida`; `discard` muda o `status` para `descartada`. Id inexistente, não numérico ou que não esteja `pendente`: erro com o id e saída 1, sem mudar nada (todos os ids conferidos antes de escrever). A troca de `lessons.tsv` é atômica (temporário e `mv`). Sem `lessons.tsv`, `list` diz que não há lições e sai 0. Ajuda em `loop-enginner lessons --help` e na ajuda geral. A ajuda geral está congelada em `tests/snapshots/help.txt`: regenere os snapshots (`SNAP_UPDATE=1 bash tests/test-snapshots.sh`); o único arquivo de `tests/snapshots/` que muda é `help.txt`, só com as linhas do comando novo (autorizado no `.tsv` desta fase)
- [ ] Criar `tests/test-lessons.sh`: `lessons_extract` com log de texto, com log JSON por linha (texto com acento e com `\n` depois do campo), com duas ocorrências (vale a última), com aspas no meio (corta antes) e sem marcador (nada); run com mock (`--max-cycles 1`, `--no-supervise`) cuja rodada emite as cinco linhas e passa: `lessons.tsv` com uma linha `pendente`, `validada` `sim`, e `report.md` com a seção e a linha de decisão; rodada que emite e reprova: `validada` `nao`; rodada sem as linhas: aviso e nada gravado; `lessons keep 1` grava o bloco em `.loop-enginner/lessons.md` e marca `mantida`; `lessons discard` marca `descartada` sem tocar em `lessons.md`; `keep 9` e `keep x` saem 1 sem mudar `lessons.tsv` nem `lessons.md`; `keep 1 9` não muda nada; com `lessons.md` presente, o prompt da rodada seguinte traz `## Licoes mantidas pelo usuario` e o texto mantido; `uninstall` sem `--purge` preserva `lessons.md`. No código de base nada disso existe (é isso que o torna válido para o juiz)
- [ ] Incluir `lib/lessons.sh` nas listas de `bash -n`, `shellcheck` e desacoplamento de `tests/test-syntax.sh`, sem mudar mais nada nele. No `README.md`: as lições da rodada, a curadoria (`loop-enginner lessons`), o arquivo `.loop-enginner/lessons.md` (preservado pelo `uninstall`, apagado com `--purge`) e o fato de o loop não escrever em memória de harness nenhum. No `docs/STATUS.md` e no `CHANGELOG.md`, o que mudou e a prova

## Phase 3: Sail recusado sob `--isolate`

Regras (sessão nova, releia): siga o `AGENTS.md` (shell estrito,
fail-closed, documentação junto com o código, nada de nome de projeto, de
usuário ou de máquina no código, nos testes ou nos documentos). Teste nunca
chama engine real: mock no PATH (ver `tests/test-isolate-run.sh`). Não
altere os gates, o formato de fases, as mensagens de commit do motor nem os
prompts. O juiz (gate 2) bloqueia mudança em arquivo de `tests/` já
consolidado (inclusive os criados nas Phases 1 e 2), salvo a autorização
desta fase em `docs/dogfood/AUTHORIZATIONS-v0.13.0-debug.tsv`, e rejeita
teste novo (`tests/test-*.sh`) que passe no código de base. Mudança de
comportamento entra no `CHANGELOG.md`, em `## Não lançado`, e no
`README.md` e no `docs/STATUS.md` no mesmo commit. **Não edite
`docs/HANDOFF.md`**: quem cuida dele é o operador.
As saídas visíveis estão congeladas em `tests/snapshots/`, que também é consolidado: ajuda geral, ajuda do `run` (as linhas do cabeçalho de `lib/loop.sh` que o `-h|--help` imprime), `config --help`, `status`, relatório e painel. Esta fase não muda nenhuma: documente a recusa no `README.md` e no `docs/STATUS.md`, não nas linhas do cabeçalho de `lib/loop.sh` que a ajuda do `run` imprime (a lista de detecção do comando de teste, com a linha do Laravel Sail, está entre elas).

Contexto: sob `--isolate`, o gate 2 roda dentro do sandbox, porque o código
do worktree é escrito pelo modelo. Mas, quando o comando de teste usa o
Sail (`test_cmd_uses_sail`), o preflight (`check_sail_running`, chamado por
`resolve_test_cmd` depois de `isolate_setup`) executa `vendor/bin/sail ps`
no host. Esse arquivo é do worktree: uma sessão isolada anterior pode tê-lo
reescrito, e o run ou a retomada seguinte o executa fora do sandbox. O Sail
também não funcionaria no gate 2 isolado, que não vê o socket do Docker.

- [ ] Em `lib/loop.sh`, em `check_sail_running`, depois de `test_cmd_uses_sail` e antes de qualquer teste ou execução de `$SAIL_BIN`: com `ISOLATE_MODE` ligado, `fail "Laravel Sail com --isolate: o gate 2 roda no sandbox, sem o socket do Docker, e o preflight nao executa binario do worktree no host."`, `fail "Rode sem --isolate ou com um --test-cmd que nao use o sail."` e `exit 1`. Sem `--isolate`, nada muda
- [ ] Criar `tests/test-isolate-sail.sh` (com `require_isolation`, nos moldes de `tests/test-isolate-run.sh`): repositório com `artisan` e um `vendor/bin/sail` executável que cria um arquivo-marca fora do repositório e imprime `Up`; `run --isolate --engine codex --test-cmd "vendor/bin/sail test"` com mock que conta chamadas: sai diferente de 0, a mensagem cita `--isolate`, o marca não existe e o mock não foi chamado; o mesmo run sem `--isolate` executa a sonda (o marca existe), como hoje. No código de base, a variante isolada cria o marca (é isso que o torna válido para o juiz)
- [ ] Incluir `test-isolate-sail.sh` na lista de `tests/test-ci-isolation.sh`, sem mudar mais nada nele. No `README.md`, no modelo de ameaça do `--isolate`: o Sail é recusado e o preflight não executa binário do worktree no host. No `docs/STATUS.md` e no `CHANGELOG.md`, o que mudou e a prova
