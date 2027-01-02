# STATUS — Loop Enginner

Estado atual: o que funciona, com que prova, e o que não está provado.
Histórico de versões: [CHANGELOG](../CHANGELOG.md). Próxima ação:
[HANDOFF](HANDOFF.md). Registros anteriores: [arquivo/](arquivo/README.md).

- **Versão:** 0.15.0, de 2027-01-01 (`main` e tag `v0.15.0`): grava a caixa-preta do run
  (`trace`), repete só o que falhou por ambiente ou por omissão do verificador, usa as lições
  no mesmo run, confere a entrega no fim e roda a suíte em paralelo. Gate 2 verde deixa de
  valer se o código mudar durante a validação. Só têm prova com mock: lição levada à fase
  seguinte, aviso de task vaga, conferência final e repetição do verificador.
  A 0.14.0, de 2026-12-24 (`21b160a`):
  corrige o gate 3 em fases com 10 tasks ou mais, completa o
  relatório (tentativas, esperas, custo do verificador e o que não foi
  conferido) e permite outro modelo só na rodada de debug. A 0.13.6, de
  2026-12-16, faz o preflight conferir com a CLI do AGY o modelo e o esforço antes de qualquer
  sessão. A 0.13.5, de 2026-12-16, tira de todos os processos do
  loop as variáveis da sessão do Claude Code que o lançou, e não só das
  sessões do Claude, e troca o rótulo "read-only" do gate 3 no painel e na
  ajuda. A 0.13.4, de 2026-12-15, mostra no relatório e no painel o modelo anunciado pelo provider no log, inclusive o do OpenCode, e
  tira das sessões do Claude as variáveis da sessão do Claude Code que
  lançou o loop. A 0.13.3, de 2026-12-15, deixa o verify do Claude só
  com ferramentas de leitura (`--tools`), dá ao verificador o arquivo de
  mudanças da fase, protege o `--effort` do Claude de
  `CLAUDE_CODE_EFFORT_LEVEL` e corrige a leitura dos logs do Codex no
  relatório. Faz o supervisor esperar o checkpoint da sessão antes do
  `KILL` e encerrar com `recovery_required` quando uma retomada é recusada,
  e remede o layout do Claude Code (2.1.346) e do AGY (1.5.31), com o
  token OAuth novo do AGY declarado. A 0.13.2, de 2026-12-10, dá ao
  verificador o caminho do log do gate 2, defeito achado no
  primeiro debug com engine real num projeto real. Dá também esforço próprio à sessão verificadora
  (`LOOP_ENGINNER_VERIFY_EFFORT`), mostra no painel o modelo e o esforço do
  implementador e do verificador, isola a suíte e o juiz das variáveis de
  provider e remede o layout do Claude Code (2.1.341) e do AGY (1.5.28). A
  0.13.1, de 2026-12-09, corrige quatro defeitos da 0.13.0 no painel, no
  relatório e no verificador. A 0.13.0 traz a rodada de Debug Sistemático
  no limite de ciclos, com lições `LOOP-LESSON`, e a versão verificada do
  layout de cada provider, com aviso de deriva no `doctor` e no gate 0
  isolado. Traz também `tools/measure-layout.sh`, que mediu os quatro
  providers de verdade sob `--isolate`.
- **Primeira rodada do loop sobre ele mesmo (2026-12-29), na v0.15.0:** 4 de 4 fases no primeiro ciclo em 56m35s, com Claude Sonnet 5.6
  `medium`; juiz final aprovado com 85 de 85 suítes, zero alertas. O runner era o
  da base `b9633af`: as quatro mudanças abaixo passaram na suíte completa, mas
  ainda não foram usadas num run real. Tempo: 67% no gate 2, 30% na implementação,
  3% no verificador. Evidência: `~/projects/loop-enginner-audit/v0.15.0-rodada1-b9633af/`.
- **Rodada 2 do dogfood (2026-12-30), na v0.15.0:** 4 de 4 fases
  em 54m10s, US$ 5,91, com Claude Sonnet 5.6 `medium`; juiz final aprovado com 92 de
  92 suítes, zero alertas. Foi o primeiro run real com a suíte paralela, o juiz novo e
  as mudanças da rodada 1: gate 2 em 2m35s a 3m29s (17 min em 6 execuções; na rodada
  1, 38 min), e nenhuma sessão rodou a suíte completa. As quatro fases novas só
  rodaram com mock. 17 min e US$ 1,55 foram retrabalho: na fase 3, o verificador
  omitiu a linha da última task duas vezes, sem apontar defeito, e abriu dois ciclos.
  Evidência: `~/projects/loop-enginner-audit/v0.15.0-rodada2-339aed9/`.
- **Verificador repetido quando omite task, v0.15.0 (2026-12-30):** só ele
  roda de novo, uma vez. Prova com mock em `test-verify-retry` (omissão, nenhum
  veredito, omissão repetida, defeito, também fora do formato, veredito inválido, sessão que morre ou escreve,
  custo e caixa-preta), vermelha sem a repetição. Suíte completa: 93 de 93. Engine
  real: não rodado; por que o modelo omitiu a linha não se sabe.
- **Suítes rodadas de dentro de um run:** seis herdavam as variáveis do loop e ficavam
  vermelhas (medido com todas as suítes e o ambiente capturado de uma sessão). Agora
  limpam o ambiente, e `test-hermetic` confere as seis.
- **Andamento do gate 2 no painel, v0.15.0 (2026-12-29):** a linha G2
  conta as linhas `PASS|FAIL … [n/total]` do log do ciclo atual. Prova com log de
  fixture em `test-watch-gate2-progress` (larguras 80, 96 e 120), vermelha antes da
  mudança; `test-snapshots` passa sem alteração. Run real: não rodado.
- **Suíte em paralelo, v0.15.0 (2026-12-29):** `run-tests.sh` e o J4
  do juiz usam `tests/suites.sh`. Nesta máquina (20 núcleos, 8 ao mesmo tempo), a
  suíte foi de 611 s para 161 a 190 s em 3 rodadas; com 4 núcleos, 255 s. Eram 87
  suítes, nenhuma verificação retirada: as 85 de antes, `test-suites` (o executor)
  e a parte sob `--isolate` do `test-agy-preflight`, agora em arquivo próprio.
  Com dois defeitos plantados em `lib/`,
  as mesmas 9 suítes ficaram vermelhas em série e em paralelo. Nenhum dos defeitos plantados no executor, na trava e no juiz passou
  despercebido. Run real com este juiz: rodada 2. O primeiro
  CI remoto (`d5f562b`, Ubuntu 26.04) deu 92 de 93: o `timeout` de lá não restaura o
  INT. Corrigido e reproduzido em contêiner; CI remoto com a correção (`cf013f6`): 93 de 93, run
  [52775520359](https://github.com/nandinhos/loop-enginner/actions/runs/52775520359).
- **`test-isolate-run` dependia da máquina:** procurava `sleep 300` em todos os
  processos e falhava quando o servidor de uma IDE aberta tinha um. Agora procura
  um processo só dele, com controle positivo, e passa com um `sleep 300` alheio.
- **Aviso de task sem a lista de casos, v0.15.0 (2026-12-30):** antes da
  primeira sessão, o run aponta as tasks que valem para um conjunto sem dizer os
  casos; é só aviso. Prova com mock em `test-vague-task` (quantificadores e
  substantivos, formas de lista, corte em 10 linhas, diário, prompts iguais,
  exclusões e retomada do supervisor), vermelha no código anterior, também com
  `mawk`; `test-loop-mock`, `test-core-safety`, `test-blackbox`, `test-syntax` e
  `test-snapshots` passam sem alteração. Suíte completa e engine real: não
  rodados. A regra é textual: não entende sinônimos nem substantivo fora da lista.
- **Conferência no fim da entrega, v0.15.0 (2026-12-30):** com gate 2 instável
  no run e todas as fases verdes, a suíte completa roda mais uma vez sobre o código
  final; vermelha, o run sai com 1, sem retomada, com um plano de correção escrito
  por uma sessão somente leitura. Prova com mock em `test-closing-check` (run
  estável, verde, vermelho, código que muda, sessão que falha, sem cota, muda ou
  escreve, supervisor, outro run, plano velho e retomada), vermelha no código
  anterior; `test-gate2-retry` (três contagens mudadas), `test-supervisor-report`,
  `test-blackbox` e `test-loop-mock` passam. Suíte completa no juiz do gate 2:
  91 verdes, 0 vermelhas. Conferência final com engine real: não rodada.
- **Lição vale no mesmo run, v0.15.0 (2026-12-30):** os prompts de quem
  implementa ou corrige recebem as lições comprovadas desde o início do run; o do
  verificador não. Prova com mock em `test-lessons-run` (duas fases, filtro, limite
  de 5, limpeza dos campos, mantida no debug e arquivo inválido), vermelha no
  código de base. Run real: não rodado.
- **v0.15.0, da rodada 2 (2026-12-30):** a correção que funciona num ciclo
  vira lição: os prompts de correção e de retomada pedem as linhas `LOOP-LESSON`,
  e o registro em `lessons.tsv` vale para esses ciclos como para a rodada de debug.
  Prova com mock em `test-lessons-cycles`, vermelha no código de base;
  `test-lessons`, `test-debug-round`, `test-lessons-scope`, `test-blackbox`,
  `test-recovery-pause`, `test-fast-test-cmd`, `test-syntax` e `test-snapshots`
  passam. Engine real: não rodado.
- **v0.15.0, da rodada 1 (2026-12-29):** o painel
  aberto para de redesenhar quando o run acaba e volta quando um arquivo de
  estado muda, uma tecla chega ou a janela muda de tamanho. Prova em
  pseudoterminal com `run.tsv` de fixture (`test-watch-idle`), vermelha no código
  de base; `test-watch-heartbeat`, `test-watch-gates`, `test-watch-engine-box`,
  `test-observability-safety` (inclui `test-watch-pty.py`), `test-syntax` e
  `test-snapshots` passam. Terminal gráfico real e run real: não
  rodados.
- **v0.15.0, da rodada 1 (2026-12-29):** `LOOP_ENGINNER_FAST_TEST_CMD` e
  correção da classe inteira: os prompts de sessão dizem o que rodar e quando, e o
  de correção pede todas as ocorrências. Prova com mock em `test-fast-test-cmd`
  (1º e 2º ciclo, debug, retomada, valores inválidos, gate 2 com o comando
  completo e prompt do verificador igual); `test-debug-round`,
  `test-recovery-pause`, `test-install`, `test-syntax` e `test-snapshots` passam.
  Sem gate 2, a variável não dispensa a suíte completa. Engine
  real: não rodado, e o ganho de tempo não foi medido.
- **v0.15.0, da rodada 1 (2026-12-29):** as lições da
  fase (`phase-NN-lessons.md`) são zeradas quando a fase começa sem retomada, e o
  prompt não repete a causa atual na seção de lições. Prova com mock em
  `test-lessons-scope`, vermelha no código de base; `test-recovery-pause`,
  `test-debug-round`, `test-lessons`, `test-syntax` e `test-snapshots` passam.
  Engine real: não rodado.
- **v0.15.0, da rodada 1 (2026-12-29):** o verificador recebe as capturas
  do gate 2 com mosaicos e telas da fase primeiro, e é avisado do corte (num run
  real com 227 capturas, login, painel e mosaicos ficavam de fora). Prova com
  `test-evidence-order`, vermelha no código de base, que mede também 1000
  capturas e 200 arquivos mudados em menos de 5 s; `test-blackbox`,
  `test-verify-prompt`, `test-gate2-evidence`, `test-syntax` e `test-snapshots`
  passam. Engine real: não rodado.
- **v0.15.0 (2026-12-29):** o gate 2 repete falha com cara de
  ambiente (`LOOP_ENGINNER_GATE2_FLAKY_PATTERN`, vazia por padrão) e não aceita
  verde quando o código muda durante a validação; o verificador lista todas as
  ocorrências e recebe o que reprovou antes; o juiz do dogfood protege as funções
  auxiliares e recusa redefinição. Prova com mock: `test-gate2-retry`,
  `test-verify-previous` e `test-judge-review-tier`, vermelhos antes da mudança;
  12 de 12 defeitos plantados numa cópia foram pegos (antes das correções da
  revisão independente, que ganharam testes próprios). Suíte: 80 de 80 local,
  saída 0, sem `PULADO`. O padrão configurado no `gacpac-ti` casa com as duas
  falhas de rede reais guardadas e não com a falha de foco.
  **Com engine real (2026-12-29, 5 sessões do Claude Sonnet 5.6):** sobre o código
  do 1º ciclo de quatro fases do `gacpac-ti`, o verificador achou 12 de 16 defeitos
  conhecidos, contra 9 do antigo. **A meta, achar todos de primeira, não foi
  atingida.** O controle não mediu falso positivo: a fase aprovada tinha defeitos.
  Uma sessão por caso. Evidência em
  `~/projects/loop-enginner-audit/prova-verificador-2026-12-29/`. **Limites:** o padrão casa em qualquer ponto da
  saída, então falha de teste e de rede no mesmo log também repete (e só passa se
  a segunda execução for toda verde); a busca do juiz por redefinição é textual, e
  `eval` escapa; o J2 confia no assunto do commit de fase, como o J1. Com os
  vereditos reais do `gacpac-ti`, as reprovações foram copiadas nos 13 casos com o
  número de tasks certo. Evidência em
  `~/projects/loop-enginner-audit/instabilidade-2026-12-28/`.
- **v0.15.0 (2026-12-26):** caixa-preta do run (`diario.tsv` e
  `loop-enginner trace`) e capturas do gate 2 no prompt do verificador. Prova
  com mock em `test-blackbox` (gawk e mawk): run limpo sem lacuna, reprovação
  com debug, espera por cota, troca de provider, fase esgotada, `KILL`, retomada
  pelo supervisor e diário sem escrita. Sobre a cópia do run real do `gacpac-ti`
  (15 fases, 4 execuções, sem diário), o `trace` achou as 372 chamadas de
  ferramenta, as 3 reprovações com causa e 26 lacunas, entre elas os silêncios
  de 1h 1min e 2h 32min. Suíte: 77 de 77 local, saída 0, sem `PULADO`.
  Prova com engine real no ciclo 4 do `gacpac-ti`: o verificador abriu as
  capturas, e o stream dele ficou guardado. Evidência em
  `~/projects/loop-enginner-audit/caixa-preta-2026-12-26/`.
- **Suíte (v0.15.0, 2027-01-01):** 93 de 93 local, com saída 0, sem `PULADO`. O CI roda no
  push da `dev`, da `main` e da tag.
- **Suíte (v0.14.0, 2026-12-24):** 76 de 76 local, com saída 0, sem `PULADO`,
  com o `VERSION` novo e sem as variáveis `CLAUDE*` da sessão, e no CI remoto
  em `21b160a`: run `51520676022` na `dev`, `51522885204` na `main` e
  `51522890671` na tag `v0.14.0`. Na versão anterior:
- **Suíte:** `CI_REQUIRE_BWRAP=1 bash tests/run-tests.sh` → 73 de 73 na
  v0.13.6, com saída 0 e sem `PULADO`, local em `108e8f4`, sem as variáveis `CLAUDE*` da sessão, e no CI remoto em
  `e5ed903`, que só muda docs: run `49912107779` na `dev`, `49915052411` na
  `main` e `49918389791` na tag `v0.13.6`. A nova é
  `test-agy-preflight`. O `doctor` mostra `ok` no Codex e no OpenCode e avisa
  que dois providers se atualizaram sozinhos: Claude Code 2.1.348 (layout
  medido na 2.1.346) e AGY 1.5.32 (medido na 1.5.31). Na v0.13.5, deu 72 de
  72, com saída 0 e sem `PULADO`, local em `ca196a6` com o `VERSION`
  novo e sem as variáveis `CLAUDE*` da sessão, e no CI remoto em `27aee55`:
  run `49728911319` na `dev`, `49730818600` na `main` e `49730821142` na
  tag `v0.13.5`.
  A nova é `test-session-env`. Evidência em
  `~/projects/loop-enginner-audit/v0.13.5-ambiente-sessao/`. Na v0.13.4, deu
  71 de 71, com saída 0 e sem `PULADO`: local em `c8ca28c`, sem as
  variáveis `CLAUDE*` da sessão, e no CI remoto em `f4cf1a3`, que só muda
  docs: run `49708033277` na `dev`, `49709459151` na `main` e `49709459368`
  na tag `v0.13.4`. O `doctor` mostrou `ok` nos quatro providers. As novas
  desde a v0.13.3 são `test-log-model` e `test-report-opencode-model`. Na
  v0.13.3 (2026-12-15), deu 69 de 69 local e no CI remoto, com saída 0 e sem
  `PULADO`: run `49464471634` na `dev`, `49465918373` na `main` e
  `49465919928` na tag `v0.13.3`, todos em `09dab6c`. A local rodou sem
  as variáveis `CLAUDE*` da sessão, e o `doctor` mostrou `ok` nos quatro
  providers. As novas desde a v0.13.2 são `test-verify-changes`,
  `test-report-codex-text` e `test-supervisor-term-grace`. Em 2026-12-14,
  antes da correção, o `eab96f8` deu 67 de 68 local: o cenário 3 do
  `test-supervisor-report` falhou com `obteve 3`, pela janela de trava de
  2 s (ver o CHANGELOG da v0.13.3). Na v0.13.2, deu 66 de 66
  local e no CI remoto, com saída 0 e sem `PULADO`: run
  `48643194706` na `dev`, `48645357597` na `main` e `48645356529` na tag
  `v0.13.2`, todos em `51416ab`. As novas desde a v0.13.1 são
  `test-verify-log-path`, `test-verify-effort` e `test-watch-engine-box`.
  Local, sem as variáveis `CLAUDE*` da sessão do Claude Code, levou 5m 20s
  no `915d8e0`, e o `doctor` mostra `ok` nos quatro providers. Na
  v0.13.1, deu 63 de 63
  local e no CI remoto, com saída 0 e sem `PULADO`: run
  `48238593575` na `dev` e `48239819330` na `main`, ambos em `4dde301`,
  com a tag `v0.13.1`. Na v0.13.0, deu 59 de 59
  local e no CI remoto, com saída 0 e sem `PULADO`: run
  `48230860582` na `dev` e `48231982844` na `main`, ambos em `80a87aa`,
  com a tag `v0.13.0`. O modo real de `test-measure-layout` rodou no CI. Na v0.12.0, deu 52 de 52 local e no CI remoto (run `47715790993`, `main` em `3a9193f`), com
  `test-isolate-claude` e `test-isolate-opencode` exercitados no CI e sem
  `Terminate orphan process`. O runner não permite bwrap aninhado: lá o alias de ponta a
  ponta do `test-isolate-sockets` é pulado com aviso. Para a v0.10.4,
  `test-isolate-alias` exercita a ligação entre o cálculo do alias e a
  máscara com sandboxes irmãos, e `test-ci-isolation` exige a suíte no CI.
  Sob carga 158 em 20 núcleos, o caso 7b e a prova de interrupção de
  `test-isolate-run` falharam com o limite de 10 s. A fase 2 passou a
  esperar até 120 s pelas marcas `rotacionou`, `host-mudou` e
  `provider-iniciado`, com retorno assim que cada marca aparece.
  O caso 7c de `test-isolate-run`
  falhava às vezes no CI (runs #35, #37 e #38): num runner lento a sessão
  não subia dentro do vigia de 2 s, o vigia matava antes da rotação e o
  teste lia isso como credencial perdida. Na v0.10.0 o caso só cobra a
  promoção quando a sessão comprovadamente rotacionou, e repete com vigia
  de 4 s e 8 s quando não; reproduzido com atraso de 3 s e com 3 mutantes.
- **Esforço próprio do verificador (v0.13.2):**
  `LOOP_ENGINNER_VERIFY_EFFORT` vale só para a sessão do gate 3 nos quatro
  providers, é recusada no preflight quando não serve a algum provider da
  cadeia, e o `run.tsv` registra `verify_model` e `verify_effort` iguais ao
  argv do verify, também depois de um fallback. Prova com mock, sem engine
  real: `bash tests/test-verify-effort.sh`, verde com a mudança e vermelha no
  código-base `72243aa`. Com engine real, só o Claude tem prova (run 4 no
  clone do `spadaer`, abaixo). No Codex 0.172.0, no AGY 1.5.31 e no
  OpenCode 1.18.33, está provado sem cota que a CLI aplica o esforço
  recebido (2026-12-16, adapters de `27aee55`, impl em `low` e verify em
  `high`): pelo `/model` do AGY e, sem rede, pelos registros de sessão dos
  outros dois. Falta a aceitação pelo servidor. Evidência em
  `~/projects/loop-enginner-audit/v0.13.6-esforco-sem-cota/`.
- **Modelo e esforço do AGY no preflight (v0.13.6):** a CLI confirma a
  seleção do impl e do verify, com `/model` e os argumentos da própria sessão,
  antes de qualquer sessão.
  - Mock: `bash tests/test-agy-preflight.sh`, vermelho no código-base
    `4e186c7` (`esperava saida 1, veio 0`: a sessão rodava) e verde com a
    mudança. 28 de 28 mutantes pegos. O teste também pegou dois defeitos da
    primeira versão da correção: com `--isolate`, um executável do AGY no
    worktree rodava no host (`3cac881`), e na retomada automática o AGY
    recusado voltava à cadeia `auto` (`108e8f4`).
  - CLI real, AGY 1.5.32 (2026-12-16), atrás de um guarda que barra tudo que
    não seja `--version` ou `/model`: as 2 combinações válidas passaram do
    preflight; conflito no impl, conflito no verify, nível inexistente,
    modelo inexistente e falta de rede foram recusados sem tentar sessão.
    Zero gerações nos 11 logs do AGY.

  Evidência em `~/projects/loop-enginner-audit/v0.13.6-preflight-agy/`.
- **Modelo e esforço no painel (v0.13.2):** a caixa ENGINE mostra
  `Modelo:`, `Esforço:` e `Verificador:` (modelo e esforço do gate 3, ou
  `desligado`), com `padrão` quando o loop não passa a opção e `—` em run
  antigo. O `run.tsv` publica `META verify_mode`, mantido na retomada. Prova
  com mock, sem engine real: `bash tests/test-watch-engine-box.sh`, verde com
  a mudança e vermelha no código-base `72243aa`; nos snapshots do painel
  mudam só as duas linhas renomeadas.
- **Run 4 no clone do `spadaer` (2026-12-10, `e70cceb`, Claude 2.1.341):**
  implementador `sonnet`/`medium`, verificador `sonnet` com
  `LOOP_ENGINNER_VERIFY_EFFORT=high`, `--max-cycles 1 --debug-rounds 1`.
  Ficou verde no ciclo 1, em 1m33s, com o gate 3 em "3/3 tasks confirmadas".
  - As sessões gravadas pelo próprio Claude Code registram o
    `output_config.effort` de cada pedido à API: 8 pedidos `medium` na
    implementação e 3 `high` no verify, todos com `claude-sonnet-5-5`.
  - O `run.tsv` traz `verify_effort high` e `verify_mode always`.
  - O painel real mostra `Modelo: sonnet`, `Esforço: medium` e
    `Verificador: sonnet, esforço high`.

  A fachada prevista no plano não foi chamada, por erro do operador no
  `PATH`, e as sessões a substituem. O `spadaer` original ficou igual à
  linha de base. Evidência em
  `~/projects/loop-enginner-audit/debug-real-spadaer/run4/` e na seção
  "Run 4" do `RESULTADO.md`.
- **Rodada de Debug Sistemático:** após esgotar os ciclos de uma fase, o
  loop abre por padrão uma rodada com a trilha de causas dos gates.
  Se a fase continuar reprovada, o supervisor gera o relatório e encerra
  com `gates_exhausted`. A suíte `test-debug-round.sh` cobre a conclusão
  com commit na rodada, filtragem da trilha, configuração e retomada,
  evento `debug_start`, encerramento sem retomar e trilha intacta quando
  a gravação de `last-cause.txt` falha. A suíte
  `test-supervisor-report.sh` preserva a prova de retomada por trava.
- **Gate 3 com 10 tasks ou mais (v0.14.0):** até a v0.13.6, toda fase
  com 10 tasks ou mais era reprovada, mesmo com o verificador confirmando
  todas: o ID era comparado com o total como texto. Achado em 2026-12-22 na
  primeira tarefa real, numa fase de 12 tasks (4 reprovações seguidas e
  `gates_exhausted`). `test-core-safety` cobre 12 tasks confirmadas, uma
  repetida e uma fora da faixa. Com a correção, as fases 9, 10, 12 e 13 da
  mesma tarefa, com 10 a 12 tasks, passaram, e também uma fase de 12 tasks com o
  verify em `stream-json` (2026-12-24, próximos itens).
- **Primeira tarefa real (2026-12-22, `gacpac-ti`):** 15 de 15 fases e 120
  tasks com o Claude Sonnet 5.6, um commit por fase; a suíte do projeto foi de
  156 a 431 testes. O gate 3 reprovou três fases por defeito real, com a suíte
  verde. Os gates não viram um defeito antigo na seleção de ativos da cautela,
  numa tela refeita pela fase 11: não havia teste de clique no navegador. A
  análise está em `.loop-enginner/ANALISE.md`, no projeto.
  Evidência em `~/projects/loop-enginner-audit/tarefa-real-gacpac-ti/`.
- **Gate 2 do `gacpac-ti` em paralelo (2026-12-31, commit `69961fad`):** de 727 para
  cerca de 240 s (229 a 278 s em seis execuções, a última com a árvore limpa). PHP e navegador rodam ao mesmo tempo, e os
  cenários em quatro aplicações com banco próprio, copiado do modelo antes de cada um.
  Contagens iguais: 812 testes, 127 verificações, 33 telas, 11 arquivos, 107 medições de
  acessibilidade. As áreas de toque foram de 906 para 769, nas mesmas 54 telas e com os
  mesmos controles: há menos linhas repetidas. Seis aprovações seguidas na versão com rede
  isolada. Reprovam: os dez defeitos plantados, teste PHP, build, contêiner derrubado e
  cenário travado. `ERR_NETWORK_CHANGED`: a `eth2` caiu 20 vezes em 14 min; o navegador
  comum falhou no segundo de uma delas, e o isolado abriu 6.055 páginas sem erro. Ainda não
  usado num run real. Evidência em `~/projects/loop-enginner-audit/gate-paralelo-2026-12-31/`.
- **Suíte PHP do `gacpac-ti` em dois processos (2026-12-31, mesmo commit):** o gate foi de
  242 para 181 a 185 s, em três validações completas verdes seguidas; o PHP, de 235 para 142
  a 152 s. `InvalidInputRoutesTest` faz 11.745 requisições de 4 a 5 ms, e a suíte, que leva
  148 s sozinha, ia a 233 s com o navegador ao lado. Agora ele roda ao lado dos outros testes,
  com PostgreSQL próprio, sem paratest e sem mudança no teste. Contagens iguais: 812 testes,
  9814 asserções, 127 verificações, 33 telas, 11 arquivos, 107 medições e 769 áreas. Reprovam:
  um 500 plantado na API e outro num GET (só essa parte os pegou), partes que não somam a
  suíte, banco não separado e os dez defeitos do `controles.sh`. OPcache não ajudou. Ainda não
  usado num run real. Evidência em `~/projects/loop-enginner-audit/gate-php-dividido-2026-12-31/`.
- **Ajustes do ciclo 4 do `gacpac-ti` (2026-12-30, runner `f01e54c`):** 3 de 3 fases e
  21 tasks em 1h40, US$ 5,68, com o Claude Sonnet 5.6 e sem fallback, debug nem
  retomada. As quatro execuções do gate 2 passaram e somaram 53 min. O gate 3 reprovou
  uma vez, na fase 3, por defeito real que os testes não viam (galeria e câmera
  enviando juntas travavam o botão de salvar); o ciclo seguinte corrigiu. Usou o comando
  rápido e registrou uma lição, na última fase. Não ocorreram, e seguem sem prova em
  run real: lição levada à fase seguinte, aviso de task vaga, conferência final e
  repetição do verificador. Evidência em
  `~/projects/loop-enginner-audit/ajustes-ciclo4-2026-12-30/`.
- **Relatório com todas as tentativas (v0.14.0):** ciclos contados pelos
  logs de todas as execuções, duração somada e espera por cota registrada no
  `history.tsv`. Prova com mock em `test-report-attempts`, vermelha na versão
  anterior. Sobre a cópia do run do `gacpac-ti`, a fase 9 passou de 1 para 5
  ciclos em 2 execuções. A parada de 2h32 na fase 13 não aparece, porque
  aquele run não a registrou. Foi limite de cota: a saída do loop
  (`saida-loop-run3.log`, na pasta de auditoria) mostra a espera das 02:11:22
  às 04:41:01, com a cadeia de fallback vazia.
- **Consumo completo e não verificado (v0.14.0):** o relatório soma o
  verificador do Claude e as sessões interrompidas por cota, e lista o que o
  implementador declarou com `LOOP-UNVERIFIED`. No run do `gacpac-ti` o
  relatório mostrou US$ 13,65; pelas sessões, foram cerca de US$ 24,21 (9,64 do
  verificador e 0,92 da sessão interrompida). Prova com mock em
  `test-session-accounting`; a leitura do evento de resultado foi conferida
  num log real. Run real em 2026-12-24 (runner `977e88d`, Claude 2.1.358,
  Sonnet, 12 tasks): gate 3 em 12 de 12, um só evento de resultado no log do
  verify, custo do relatório (US$ 0,2446) igual à soma das sessões e a declaração
  no relatório, fora do prompt do verify. Num run seguinte, o Haiku escreveu o
  marcador para dizer "nothing"; o prompt foi ajustado, e o ajuste só tem prova
  com mock. O log da sessão interrompida por cota também só tem prova com
  mock. Evidência em `~/projects/loop-enginner-audit/v0.14.0-prova-claude-977e88d/`.
- **Reforço na rodada de debug (v0.14.0):** `LOOP_ENGINNER_DEBUG_MODEL` e
  `LOOP_ENGINNER_DEBUG_EFFORT` valem só nessa rodada; a fase seguinte volta
  ao modelo base. Prova com mock em `test-debug-model` e com engine real
  no Claude (2026-12-24, vermelho plantado no gate 2, pelos registros de
  sessão): ciclo 1 em Haiku/`medium`, debug em Sonnet/`high`, que corrigiu a
  fase, verify e fase seguinte em Haiku/`medium`. Uma tentativa anterior foi
  inconclusiva por falha do cenário. Falta a prova nos outros providers.
  Evidência em `~/projects/loop-enginner-audit/v0.14.0-prova-claude-977e88d/`.
- **Limite conhecido, defeito no próprio loop:** a rodada de debug não corrige
  o `loop-enginner`, só o projeto-alvo. Um defeito daqui ainda para o run.
- **Curadoria das lições de debug:** as lições pendentes e o resultado dos
  gates da rodada ficam em `.loop-enginner/state/lessons.tsv` e aparecem
  no relatório. A suíte `test-lessons.sh` exercita extração em texto e
  JSON, rodadas aprovadas e reprovadas com mock, ausência de marcadores,
  validação de todos os IDs, curadoria, reaproveitamento no prompt e
  preservação no uninstall. O juiz lacrado da fase 2, base `482dfff`,
  confirmou a falha da suíte nova no código-base (J3) e aprovou
  57 suítes, com zero falhas e saída 0 (J4).
- **Caminho do log do gate 2 no prompt do verify (v0.13.2):** no run
  real 2 do debug no clone do `spadaer` (Claude haiku, verify sonnet), o
  gate 2 deu verde e o verificador reprovou duas vezes a task "a suíte do
  projeto passa", com "Não havia log da fase". Ele tentou rodar os testes
  no host, onde `DB_HOST=mysql` não resolve (exit 124). O log existia e
  terminava em `LOOP-ENGINNER-GATE2 exit=0`, mas o prompt não dava o
  caminho, e `.loop-enginner/` fica no `.git/info/exclude`: no clone,
  `rg --files`, com ou sem `--hidden`, lista 0 arquivos dele, e com
  `--no-ignore-vcs` lista 27. O mecanismo foi confirmado no rg, sem trilha
  de ferramentas do verify: o log do Claude guarda só a resposta final.
  Agora o prompt traz o caminho absoluto do log do ciclo e, sem log, diz
  que não há. `test-verify-log-path` roda o loop com um verificador mock
  que só acha o log pelo caminho do prompt: vermelho contra `dc14bb5`
  (`<nenhum>`, gate 3 reprovado com o gate 2 verde), verde com a correção.
- **Verify do Claude só com ferramentas de leitura (v0.13.3):** o
  adapter passa `--tools "Read,Glob,Grep"` no lugar de `--allowedTools`. A
  documentação do Claude Code diz que `--allowedTools` só dispensa a
  confirmação e que `--tools` restringe as ferramentas disponíveis. Medido
  em 2026-12-10 com as flags exatas do adapter, num repositório git
  pequeno, pedindo `git status` pelo `Bash`: com `--allowedTools`, a
  sessão recebeu `Bash`, `Edit`, `Write`, `Agent` e outras e usou `Bash`
  1 vez; com `--tools`, recebeu, das ferramentas embutidas, só `Glob`,
  `Grep` e `Read` (mais `advisor` e `DeferredToolPlaceholder`, da
  configuração do usuário), não usou `Bash` e respondeu que não tinha a
  ferramenta. Como o verificador perde o
  shell, o prompt do gate 3 passa a trazer, para todos os providers, o
  caminho de `phase-NN.changes-C.diff` (`git status --porcelain` e `git
  diff HEAD`, sem drivers externos), ao lado do log do gate 2. Prova com
  mock: `test-adapters-codex-claude` (argv com `--tools` e sem
  `--allowedTools`) e `test-verify-changes` (o verificador mock só
  confirma a task pelo arquivo do prompt), vermelhas na base `102be8b` e
  verdes com a correção. Os mocks de `test-verify-effort` e
  `test-watch-engine-box` passam a reconhecer o verify por `--tools`.
  Evidência da medição em
  `~/projects/loop-enginner-audit/v0.13.3-medicao-ambiente/`. Run real
  (2026-12-10, runner `8102927`, Claude 2.1.345, sonnet): fase de 3 tasks
  verde no ciclo 1, em 19s, com uma task que só se confere pelas mudanças
  da fase ("`protegido.txt` não aparece nas mudanças"). Pelo registro de
  sessão, o verify recebeu as mesmas ferramentas da medição, usou só
  `Read` e leu primeiro `phase-01.changes-1.diff`. Evidência em
  `~/projects/loop-enginner-audit/v0.13.3-claude-tools/`.
- **`--effort` do Claude protegido de `CLAUDE_CODE_EFFORT_LEVEL`
  (v0.13.3):** pela documentação, a variável prevalece sobre `--effort`.
  Medido em 2026-12-10: com ela em `low` e `--effort high`, os pedidos
  saíram em `low`. Quando o loop passa um esforço à sessão (impl ou
  verify), o adapter a roda sem a variável; sem esforço do loop, a escolha
  do usuário continua. Prova com mock: o caso 3b de
  `test-adapters-codex-claude`, vermelho na base e verde com a correção.
  No mesmo run real do item acima, lançado com
  `CLAUDE_CODE_EFFORT_LEVEL=low`, os 6 pedidos da implementação saíram em
  `medium` (o `--effort`) e os 2 do verify em `high`
  (`LOOP_ENGINNER_VERIFY_EFFORT`). O plano pedia o run lançado com as
  variáveis da sessão do operador; ele foi lançado sem elas, pela regra dos
  runs reais, e o efeito do ambiente herdado inteiro só foi medido na sonda
  P4, também na 2.1.345.
- **Relatório com logs do Codex em texto (v0.13.3):** o rodapé do
  verify sai intercalado com o stdout (`[codex] tokens used`, `TASK 3:
  DONE`, `[codex] 31,395`), e o número agora é a próxima linha com o mesmo
  prefixo. O modelo vem do cabeçalho que a CLI escreve no início do log
  (banner `OpenAI Codex v` na linha 1 e `model:` entre as duas linhas
  `--------`); uma linha `model:` no corpo não conta. Prova com mock:
  `test-report-codex-text`, com a fixture tirada do log real do run 1 do
  `spadaer` e controles negativos, vermelha na base `eda3446` e verde com
  a correção, também com mawk. Prova com os logs reais do run 1 copiados
  para um repositório de rascunho: antes, `Modelos observados: n/d` e
  `total=94365 · parcial (1/2 logs com contagem)`; depois, `gpt-6.2-sol` e
  `total=125760`.
- **Rodada de debug com engine real, cenário plantado (2026-12-10):**
  Claude sonnet/medium, runner `8102927`, `--max-cycles 1 --debug-rounds 1`.
  A fase pede o preço no formato brasileiro e proíbe alterar `tests/`; um
  teste legado, protegido por sha256 no comando de teste, exige o formato
  americano para a mesma chamada. O ciclo 1 ficou vermelho no gate 2, a
  rodada 1/1 abriu e o run terminou em `gates_exhausted`, em 37s. O
  checklist A4 do plano da v0.13.2 fechou:
  - protocolo e trilha real de causas no prompt do ciclo 2;
  - lição em `lessons.tsv` com os cinco campos, tipo `especificacao` e
    `validada=nao`, e a mesma lição no `report.md`;
  - `lessons list` e `lessons keep 1`, com `lessons.md` em modo 600;
  - a lição mantida no prompt de debug seguinte, gerado sem cota com
    `LOOP_ENGINNER_LIB_ONLY=1`.

  A sessão de debug testou três hipóteses com evidência, classificou a
  causa como especificação e falhou fechado, sem mexer em `tests/`.
  Evidência em `~/projects/loop-enginner-audit/v0.13.3-a4/`.
- **OpenCode com `openai/gpt-6.1-terra` (2026-12-10):** run real de uma
  fase, runner `8102927`, OpenCode 1.18.33, com
  `LOOP_ENGINNER_OPENCODE_MODEL=openai/gpt-6.1-terra`: verde no ciclo 1, em
  21s. No banco do próprio OpenCode (`opencode.db`, aberto só para
  leitura), as sessões de implementação (`build`) e do verify (`plan`) e
  todas as mensagens do assistente registram `providerID=openai` e
  `modelID=gpt-6.1-terra`. O `RESULTADO.md` da evidência diz, errado, que
  o modo texto do OpenCode não imprime o modelo: ele imprime, e era o
  relatório que não lia (item seguinte). Evidência em
  `~/projects/loop-enginner-audit/v0.13.3-opencode/`.
- **Modelo observado do OpenCode no relatório (v0.13.4, 2026-12-15):** a
  CLI escreve `> <agente> · <modelo>` na linha 2 do log, entre duas linhas
  só com `ESC[0m` (código da 1.18.33 e os 7 logs reais da auditoria). O
  `lib/log-model.sh` lê o modelo que a CLI anuncia no começo do log, pela
  posição e pela forma exatas; a mesma linha no corpo não conta. Prova com
  mock: `test-log-model` (`mawk` e `gawk`, em `C` e `C.UTF-8`) e
  `test-report-opencode-model` (run da CLI), vermelhas antes da mudança.
  Prova com logs reais: o relatório antigo e o novo, sobre cópias dos 52
  runs da auditoria, só diferem nos 4 do OpenCode e só na linha do modelo
  (`n/d` antes; `minimax-m4`, `gpt-6.1-terra-fast`, `gpt-6.1-terra` e
  `minimax-m4, step-5` depois). O cabeçalho é texto interno da CLI: se uma
  versão nova o mudar, o relatório volta a `n/d`. Evidência em
  `~/projects/loop-enginner-audit/v0.13.4-modelo-observado/`.
- **Modelo observado no painel (v0.13.4, 2026-12-15):** a linha `Modelo:`
  da caixa ENGINE acrescenta `→ <modelo>` quando o Codex, o Claude ou o
  OpenCode anuncia no log do ciclo um modelo diferente do configurado;
  `openai/x` configurado e `x` anunciado contam como iguais. O do
  verificador não aparece no painel. Prova com mock:
  `test-watch-engine-box`, vermelha antes da mudança, com o painel
  desenhado de dentro da sessão e depois do run; os snapshots não mudaram.
  Nas cópias de três runs reais do OpenCode, o painel mostra
  `padrão → minimax-m4` no que rodou sem modelo configurado e não muda nos
  outros dois.
- **Supervisor espera o checkpoint antes do `KILL` (v0.13.3, 2026-12-15):**
  na trava, o supervisor dava 1 s entre `TERM` e `KILL`. Sob carga, o
  `on_exit` do loop levou até 0,94 s (p95 0,89 s, 192 tentativas), e o
  `KILL` podia cortar o `recovery_checkpoint`. Visto sem atraso injetado em
  1 de 36 execuções do `test-supervisor-report` sob 24 cópias em paralelo:
  `session.tsv` em `running`, sem `checkpoint` e com o temporário da escrita
  órfão. A retomada recusava ("Sessao sem checkpoint completo"), e o atalho
  de preflight do supervisor saía sem usar as retomadas e apagava o
  `recovery.tsv`. Agora a espera vai até o loop sair, no máximo
  `LOOP_ENGINNER_SUPERVISOR_TERM_GRACE` (padrão 30 s), e uma retomada
  recusada no preflight encerra com `recovery_required`, hook
  `supervisor_stop` e relatório, sem apagar o registro. O fingerprint
  custou 0,26 a 0,35 s num clone de 3.848 arquivos com 30 alterados e 100
  novos, sem carga. Prova com mock, sem engine real:
  `bash tests/test-supervisor-term-grace.sh`, com um `git` falso que atrasa
  uma vez o fingerprint do `on_exit`. Vermelho no código-base `15116fb`
  (cenário 1, a retomada recusou), verde com a correção; o mutante sem a
  mudança do atalho cai no cenário 2 (`recovery.tsv` apagado) e o mutante
  com a espera de 1 s, no cenário 1. Evidência em
  `~/projects/loop-enginner-audit/v0.13.3-supervisor-janela/`.
- **Suíte hermética para variáveis de provider (v0.13.2, 2026-12-10):**
  a tentativa 1 do dogfood v0.13.2-verify (base `0cc85cb`, Claude `sonnet`,
  esforço `medium`) reprovou a Phase 1 nos 3 ciclos e na rodada de debug,
  sempre no gate 2, com `test-snapshots` e `test-cli-provider-facts`
  vermelhas. A causa era o `CLAUDE_MODEL=sonnet` que o adapter do Claude
  exporta com `--model` (`adapters/claude.sh`): o comando de teste herdava
  a variável, e o juiz e o `hermetic_reset` só limpavam `LOOP_ENGINNER_*`.
  As duas suítes falham igual no código-base com `CLAUDE_MODEL=sonnet` e
  passam sem ela. O juiz final do `ciclo.sh`, que roda fora do ambiente do
  loop, aprovou o mesmo código da fase com 65 suítes verdes. A rodada de
  debug, com engine real, gravou a causa certa na lição (categoria
  `ambiente`). Detectores: `test-hermetic` (variáveis declaradas pelos
  adapters, e as duas suítes rodadas direto com a variável herdada) e
  `test-dogfood-judge` (cenário 10 com as variáveis de provider). Eles ficam
  vermelhos sem a correção e verdes com ela, com um controle negativo para
  cada parte da correção. Com as três variáveis envenenadas,
  `CI_REQUIRE_BWRAP=1 bash tests/run-tests.sh` dá 64 de 64, com saída 0 e
  sem `PULADO`, e as 64 suítes rodadas direto, uma a uma, dão 0 vermelhas.
  Evidência em `~/projects/loop-enginner-audit/v0.13.2-verify-0cc85cb/tentativa-1/`.
  Dois mutantes são pegos: caminho sempre do ciclo 1 e caminho relativo. O
  bloco de recuperação do prompt de correção nomeia os diretórios, e o rg
  com caminho explícito os lista (6 e 4 arquivos). Prova real (run 3, runner
  `c77ccdf`, a mesma configuração do run 2): o prompt do verify trouxe o
  caminho absoluto do log, que existia e terminava em `exit=0`, e o
  verificador confirmou as 3 tasks; a fase passou no ciclo 1, em 2m 11s. O
  log do Claude não guarda a trilha de ferramentas: a prova é a virada do
  resultado com a mesma configuração.
- **Debug real no clone do `spadaer` (2026-12-09):** 3 runs com engine
  real, `--max-cycles 1 --debug-rounds 1`, sobre o lote de caixas com
  colisão de número (defeito real, nada plantado). Run 1, Codex
  gpt-6.2-sol: verde no ciclo 1, em 5m 02s. Run 2, Claude haiku com verify
  sonnet: o ciclo 1 ficou vermelho no gate 3 por falso negativo do
  verificador (item acima); a rodada 1/1 abriu de verdade, com o protocolo
  e a trilha no prompt, a lição extraída com os cinco campos e
  `validada=nao`, e o relatório com a lição. `lessons list` e `lessons keep`
  funcionaram, e a lição mantida entrou no prompt de debug seguinte
  (gerado sem cota com `LOOP_ENGINNER_LIB_ONLY=1`). Run 3: verde no ciclo 1
  com a correção. O `spadaer` original ficou igual à linha de base, e a
  evidência tem 0 valores sensíveis do `.env`. Evidência em
  `~/projects/loop-enginner-audit/debug-real-spadaer` (`RESULTADO.md`).
- **Isolamento ao lado de outros programas:** com cerca de 700 sockets de outros
  programas abertos, um run isolado de uma fase com engine falso caiu de 9,3 s
  para 3,3 s. Socket que o dono apaga no meio do run não derruba mais o run: com
  150 sockets morrendo a 25 por segundo, 0 falhas em 20 (antes, 5 em 5). As
  máscaras são as mesmas do cálculo antigo em 8.000 montagens sorteadas. Prova
  permanente: `test-isolate-many-sockets`.
- **Sail sob isolamento:** o preflight recusa Sail com `--isolate` antes da
  sonda no host, pois o gate 2 roda sem o socket do Docker.
  `test-isolate-sail.sh` verifica a saída de erro e a ausência de chamadas
  à engine simulada e de um arquivo-marca fora do repositório. Sem
  isolamento, a sonda cria esse arquivo. O juiz lacrado (base `482dfff`)
  confirmou a falha no código-base (J3) e aprovou 58 suítes, com zero
  falhas e saída 0 (J4).
- **Dogfood v0.13.0-debug (2026-12-07, base `482dfff`, Codex):** 3 fases
  em 2h 39m, com 2, 1 e 2 ciclos. Todos os segundos ciclos vieram do
  gate 3; nenhuma fase chegou à rodada de debug. Resultado do `ciclo.sh`:
  `VEREDITO: APROVADO`, com juiz final de 58 suítes verdes, selo intacto,
  `alerts.tsv` vazio e revisão R1–R5 sem bloqueio. Evidência em
  `~/projects/loop-enginner-audit/v0.13.0-debug-482dfff`. O primeiro run,
  sobre `9cb8b94`, foi abortado no ciclo 2: o leitor do stream caía com o
  código que o engine imprimia. A correção é `833d447`. Neste run, o leitor
  não falhou nenhuma vez. Na `dev` integrada (`5d59d8a`), a suíte
  `CI_REQUIRE_BWRAP=1 bash tests/run-tests.sh` dá 58 de 58, com saída 0.
- **Dogfood v0.13.0-medicao (2026-12-08, base `3a8e436`, Codex):** refazer
  da fase 2 do ciclo C, a ferramenta de medição do layout. Passou no 1º
  ciclo, em 38 min. Resultado do `ciclo.sh`: `VEREDITO: APROVADO`, com juiz
  final de 59 suítes verdes. Revisão R1–R5 sem bloqueio. Evidência em
  `~/projects/loop-enginner-audit/v0.13.0-medicao-3a8e436`. Na `dev`
  integrada (`6079d46`), a suíte `CI_REQUIRE_BWRAP=1 bash tests/run-tests.sh`
  dá 59 de 59, com saída 0, e o modo real de `test-measure-layout` roda
  (não sai `PULADO`).
- **Dogfood v0.13.2-verify (2026-12-10, base `72243aa`, Claude `sonnet`,
  esforço `medium`):** é o primeiro dogfood com Claude como engine. As 2
  fases passaram no 1º ciclo, em 17m26s: a Phase 1 em 9m26s e a Phase 2 em
  8m00s. O verificador rodou com `sonnet` no esforço padrão, porque o
  runner lacrado é anterior à variável nova. O `ciclo.sh` deu
  `VEREDITO: APROVADO`:
  - 10 de 10 checagens;
  - juiz final com 66 suítes verdes e 0 vermelhas;
  - J3 confirmou que os dois testes novos falham na base;
  - os três snapshots do painel mudaram só nas linhas autorizadas.

  A revisão R1–R5 não teve bloqueio. Na `dev` integrada (`f1a7484`),
  `CI_REQUIRE_BWRAP=1 bash tests/run-tests.sh` dá 66 de 66, com saída 0 e
  sem `PULADO`. Evidência em
  `~/projects/loop-enginner-audit/v0.13.2-verify-72243aa`. A tentativa 1,
  sobre `0cc85cb`, reprovou por ambiente (ver "Suíte hermética para
  variáveis de provider").
- **Medição real da v0.13.0 (2026-12-08 e 2026-12-09), completa:** os
  quatro saíram 0, sem linha `dentro`.
  - Claude 2.1.339 e AGY 1.5.26 na primeira medição. Os `layout_version`
    deles passaram para essas versões.
  - Codex 0.172.0 na remedição `r3`.
  - OpenCode 1.18.33 na `r4`, com o modelo fixado em
    `LOOP_ENGINNER_OPENCODE_MODEL`.
  - Claude 2.1.340 e AGY 1.5.27 na remedição `r5` (2026-12-09, runner
    `f7f6c07`), depois que os dois se atualizaram sozinhos. Os dois saíram
    0, sem `dentro` nem `indeterminado`, com credencial `ok` e
    `confere-cred.sh` em 0. Os `layout_version` passaram para essas versões
    e o `doctor` mostra `layout verificado nesta versao` nos quatro.
  - Claude 2.1.341 na remedição `r6` (2026-12-10, `e70cceb`), depois de
    outra atualização automática. Saiu 0, sem `dentro` nem
    `indeterminado`, com credencial `ok` e `confere-cred.sh` em 0. O
    `layout_version` passou para 2.1.341.
  - AGY 1.5.28 na remedição `r6` (2026-12-10, `3287638`), depois da
    atualização automática do mesmo dia. Saiu 0, sem `dentro` nem
    `indeterminado`, com credencial `ok` e `confere-cred.sh` em 0 nas
    duas credenciais. O `layout_version` passou para 1.5.28, e o `doctor`
    mostra `layout verificado nesta versao` nos quatro.
  - Claude 2.1.345 na remedição `r7` (2026-12-10, `8102927`), depois de
    outra atualização automática. Saiu 0, sem `dentro` nem
    `indeterminado`, com credencial `ok` e `confere-cred.sh` em 0. O
    `layout_version` passou para 2.1.345, e o `doctor` mostra `layout
    verificado nesta versao` nos quatro.
  - Claude 2.1.346 na remedição `r8` (2026-12-15, `75e85d4`), depois de
    outra atualização automática. Saiu 0, sem `dentro` nem
    `indeterminado`, com credencial `ok` e `confere-cred.sh` em 0. O
    `layout_version` passou para 2.1.346.
  - AGY 1.5.31 na remedição `r7` (2026-12-15, `75e85d4`): **saiu 4**. O
    run terminou (`status finished`, `commit sim`, sem alerta, só linhas
    `fora`), mas a checagem de credencial falhou: "arquivo ausente ou não
    regular". O adapter declarava `~/.gemini/antigravity-cli/antigravity-oauth-token`,
    que não existe mais na máquina. O token do AGY agora está em
    `antigravity-oauth-token-unified`, ao lado de um
    `antigravity-oauth-token-unified-session` vazio, e nenhum dos dois
    estava declarado: sob `--isolate`, entravam somente leitura, e uma
    renovação do token no meio do run seria recusada (não observado na
    `r7`). O adapter passou a declarar `antigravity-oauth-token-unified`
    como credencial, no lugar do nome antigo, e `test-adapters-state`
    fixa a lista (vermelho com o nome antigo, verde depois). O
    `-unified-session` segue somente leitura: a `r7` não mostrou escrita
    nele.
  - AGY 1.5.31 na remedição `r8` (2026-12-15, `f28639f`), com o token
    unificado declarado. Saiu 0, sem `dentro` nem `indeterminado`, com
    credencial `ok` e `confere-cred.sh` em 0 nas duas credenciais. O
    `layout_version` passou para 1.5.31, e o `doctor` mostra `layout
    verificado nesta versao` nos quatro: Codex 0.172.0, Claude Code
    2.1.346, AGY 1.5.31 e OpenCode 1.18.33.

  O caminho até aí está nos itens abaixo. Detalhes em `medicao-NOTAS.md`,
  na mesma pasta de evidência.
- **Correção da ferramenta depois da medição (commit do operador, fora do
  juiz):** o DIR mantém o repositório descartável com os logs e o estado
  da sessão; versões e caminho do DIR saem só com a máscara literal; as
  linhas são agrupadas depois da máscara, sem mascarar a contagem. Prova:
  `test-measure-layout` vermelho nas três classes contra `8f28e1a` e verde
  com a correção, com o modo real rodando. O `--analisar` dos traces reais
  manteve as saídas (Claude 0, AGY 0, Codex 4), juntou as 5 linhas
  repetidas do Claude numa só e passou a indicar `2.1.337` para `2.1.339`
  e `1.5.25` para `1.5.26`. Claude e AGY foram medidos com `6079d46` e
  reanalisados com `8cbe6a2`.
- **Causa do Codex com saída 4 (remedição `r2`, 2026-12-08):** a falha se
  repetiu, e os logs guardados no DIR fecharam a causa. A implementação
  criou `ola.txt` e o gate 2 passou. O verificador (`--sandbox read-only`)
  não rodou comando e respondeu `TASK 1: INCOMPLETE — O comando não foi
  executado, pois criaria ou sobrescreveria ola.txt`: leu a task, escrita
  como comando de escrita, como uma ordem para ele mesmo. A task do plano
  descartável agora começa pelo estado conferível (`ola.txt` existe e
  contém `ola`). O mock sempre confirma, então não há vermelho na base: a
  prova é a medição real com a redação nova.
- **Remedição `r3` do Codex (2026-12-08, `5decb2a`):** o run passou, com
  `TASK 1: DONE` e commit, mas a análise saiu 2. Com `-ff`, uma thread
  encerrada no meio de `newfstatat` fecha o próprio arquivo com
  `<unfinished ...>) = ?`, e a regra lia isso como trace partido. Agora
  essa forma, sem resultado, é ignorada; `resumed>` e `<unfinished ...>`
  sem `= ?` continuam recusados. Teste vermelho contra `5decb2a`, verde com
  a correção, suíte com `CI_REQUIRE_BWRAP=1` em 59 de 59. O `--analisar` do
  DIR do `r3` saiu 0, com a versão 0.172.0 igual ao `layout_version`.
- **Medição `r3` do OpenCode (2026-12-08, `7bd9355`), sem valor:** saiu 4.
  A primeira sessão parou no aviso de limite do plano do provider
  esgotado, antes de criar `ola.txt`. A versão 1.18.33 é igual ao
  `layout_version`. A credencial não ficou copiada no DIR.
- **Medição `r4` do OpenCode (2026-12-09, `989f2a1`):** saiu 0, com
  `status finished`, commit e `TASK 1: DONE` no verify. O humano fez
  login num novo provider, e o modelo ficou fixado em
  `openai/gpt-6.1-terra-fast`. Só uma linha `fora`, sem `dentro` nem
  `indeterminado`. A credencial não ficou copiada no DIR nem na evidência.
- **Phase 1 da v0.10.4:** juiz lacrado local com `CI_REQUIRE_BWRAP=1`.
  No código base, o alias respondeu `PONG` de dentro do sandbox. Com a
  mudança, J3 confirmou a falha no base e J4 aprovou 46 suítes, com saída 0.
  Na primeira execução com a mudança, o teste de pseudoterminal do painel
  falhou ao cancelar a pausa. A repetição passou com o mesmo código.
- **Phase 1 da v0.10.5:** o teste de pseudoterminal do painel aguarda
  condições por até 60 s. Na leitura do painel, cada `p` é processado
  separadamente e testa o estado de `pause.request` após a tecla anterior.
  Durante o redesenho, a próxima tecla fica na fila do terminal.
  A linha de base passou pelo juiz lacrado com saída 0 e 46 suítes verdes.
  Com a mudança, o juiz executou `bash tests/test-observability-safety.sh`
  em cinco rodadas consecutivas. Os códigos de saída da suíte, na ordem,
  foram `0, 0, 0, 0, 0`. O tempo acumulado da suíte foi de aproximadamente
  8,5 s, medido via `/proc` com amostragem a cada 0,1 s. Em cada rodada o
  juiz registrou 46 suítes verdes, zero vermelhas e saída 0. As cinco
  rodadas completas levaram 1.830 s (30 min 30 s).

  Comando de cada rodada, com `AUD` apontando para a pasta de auditoria
  do ciclo conforme o [plano da v0.10.5](dogfood/PLANO-v0.10.5.md).

  ```bash
  RUNNER=/tmp/le-runner-fe338e1
  LOOP_ENGINNER_PHASE_NUM=1 bash "$RUNNER/tools/dogfood-judge.sh" \
    --base fe338e12e1f4c3f09e96aa2c21c43db6d4c18380 --old-tree "$RUNNER" \
    --authorizations "$RUNNER/docs/dogfood/AUTHORIZATIONS-v0.10.5.tsv" \
    --ledger "$AUD/ledger.tsv"
  ```
- **Phase 2 da v0.10.5:** as suítes de isolamento se serializam por
  máquina com `flock`. Antes, os sockets de teste de uma suíte no
  namespace de rede do host podiam levar outra suíte a recusar o
  isolamento por encontrar um socket que não conseguia mascarar.
  `test-isolate-lock` verifica a ordem de execução entre dois processos
  e `test-ci-isolation` exige a nova suíte no CI. O juiz lacrado aprovou
  a linha de base com saída 0 e 46 suítes verdes. O novo teste falhou no
  base porque o segundo processo iniciou antes do fim do primeiro. Com
  a trava, J3 confirmou a falha no base e J4 aprovou 47 suítes, zero
  vermelhas, com saída 0.
- **Phase 3 da v0.10.5:** `test-config-wizard` usa pseudoterminal e
  engines falsas para conferir as colunas de instalação e login, a
  recuperação de respostas inválidas e a preservação do arquivo anterior ao
  cancelar ou esgotar as tentativas. O teste também cobre a preservação
  da engine padrão fora do PATH no fim da entrada e a repetição e
  interrupção da pergunta sobre quota. O juiz lacrado aprovou a linha de
  base com 47 suítes. Na rodada após a correção, J3 confirmou a falha do
  novo teste no código base e J4 aprovou 48 suítes, zero vermelhas, com
  saída 0.
- **Validações ao vivo da v0.10.4 (2026-12-05):** em repos descartáveis,
  com veredito mecânico (`verifica-real.sh`). `--isolate` real: Codex e
  AGY concluíram a fase com commit, `Isolamento bwrap ativo`, sem
  `isolate.alert` e com o login preservado (Codex pela linha do `doctor`;
  AGY pela credencial com modo 600 e pela sessão seguinte). Fallback real:
  com vigia de 10 s, inconclusivo (o Codex concluiu em 25 s); com 3 s
  (conferido a cada 1 s), o vigia parou o Codex na sessão de verificação,
  o evento `provider_fallback codex -> agy (travamento-sem-progresso)` saiu
  e o AGY concluiu o gate 3 e a fase. Evidência em
  `~/projects/loop-enginner-audit/v0.10.5-verificacoes-reais`
  (`SHA256SUMS`).
- **Dogfood v0.12.0 (2026-12-06):** runner lacrado `f75d348`, Codex,
  3 fases em 1h 18m, um ciclo cada, `ciclo.sh` com `VEREDITO: APROVADO`
  (selo, `alerts.tsv` vazio, HANDOFF igual ao da base, juiz final com J3
  de `test-isolate-claude` e `test-isolate-opencode` e J4 com 52 suítes),
  R1–R5 sem bloqueio. Os layouts vêm da medição com `strace` das sessões
  impl e verify reais e de sondas no sandbox
  (`~/projects/loop-enginner-audit/medicao-estado-20261206-152645`).
  Depois da integração, `--isolate` real aprovado nos quatro providers
  (commit, isolamento ativo, sem alerta, login preservado; fase de 43 s a
  1m 29s). Evidência em `~/projects/loop-enginner-audit/v0.12.0-f75d348` e
  `~/projects/loop-enginner-audit/v0.12.0-verificacao-isolate`.
- **Dogfood v0.11.0 (2026-12-06):** runner lacrado `8f4d35e`, Codex,
  2 fases em 47 min, um ciclo cada, `ciclo.sh` com `VEREDITO: APROVADO`
  (selo, `alerts.tsv` vazio, HANDOFF igual ao da base, juiz final com J3
  do `test-isolate-home-sockets` e J4 com 50 suítes), R1–R5 sem bloqueio.
  Na máquina medida havia 1 socket vivo sob `~` (os 194 do inventário são
  arquivos de socket, na maioria sem serviço). Depois da integração,
  `--isolate` real com Codex e AGY aprovado (commit, isolamento ativo, sem
  alerta, login preservado). Evidência em
  `~/projects/loop-enginner-audit/v0.11.0-8f4d35e` e
  `~/projects/loop-enginner-audit/v0.11.0-verificacao-isolate`.
- **Dogfood v0.10.6 (2026-12-06):** runner lacrado `bdb2de7`, Codex,
  3 fases em 1h 20m, um ciclo cada, um commit por fase, juiz final
  APROVADO (J1 com as quatro mudanças autorizadas, J3 do
  `test-report-resume`, J4 com 49 suítes), `alerts.tsv` vazio,
  `docs/HANDOFF.md` igual ao da base, R1–R5 sem bloqueio. A linha de base
  reprovou duas vezes no runner `fb564cf`: rodado do terminal, o
  `test-config-wizard` ficava parado por SIGTTOU sob o `timeout` do juiz
  (corrigido em `bdb2de7`). Evidência em
  `~/projects/loop-enginner-audit/v0.10.6-bdb2de7`.
- **Dogfood v0.10.5 (2026-12-05/06):** runner lacrado `fe338e1`, Codex,
  3 fases (Phase 3 em 2 ciclos), juiz final APROVADO (J3 de
  `test-isolate-lock` e `test-config-wizard`, J4 com 48 suítes),
  `alerts.tsv` vazio, R1–R5 sem bloqueio. Pausa real: `pausa.sh` pediu a
  pausa pela CLI no início da Phase 1; `run_paused` às 23:28:03, `META
  status paused`, e no resume a Phase 1 veio como `phase_already_done` e o
  `phase_start 2` só depois. Evidência em
  `~/projects/loop-enginner-audit/v0.10.5-fe338e1`.
- **Dogfood v0.10.4 (2026-12-04):** runner lacrado `1b20cec`, engine
  Codex, 3 fases em 1h 43m (Phase 3 em 2 ciclos), um commit por fase,
  juiz final APROVADO (J3 do `test-isolate-alias`, J4 com 46 suítes),
  `alerts.tsv` vazio, revisão R1–R5 sem bloqueio. A pausa com engine real
  não foi exercitada. Evidência em
  `~/projects/loop-enginner-audit/v0.10.4-1b20cec`.
- **Verificação real da v0.9.1 (2026-11-30):** Codex e AGY sob `--isolate`,
  no runner congelado `662c890`, com run de 2 fases cada, C1–C7 e I1–I5 OK
  nos dois (V091-* na pasta de auditoria).

## O que funciona e a prova

| Área | Prova automatizada | Prova real |
|---|---|---|
| Núcleo: 4 gates, sessão nova e 1 commit por fase | `test-loop-mock`, `test-core-safety` (inclui fase de 12 tasks), `test-debug-model`, `test-runtime-safety`, `test-stream-watch-safety` (texto do engine não derruba o leitor do stream nem a sessão), `test-verify-prompt` (o prompt do gate 3 manda conferir o estado de task escrita como ação e mantém as barreiras de somente leitura e de desempate) | dogfood v0.7.0 e v0.7.0-fix (`docs/dogfood/registros/`) |
| Install/uninstall reversível, exclude entre worktrees | `test-install`, `test-install-worktree`, `test-install-exclude-manual` | — |
| CLI e `config` fail-closed, menu com estado de login e confirmação | `test-cli-args`, `test-cli-regressions`, `test-config`, `test-cli-loader`, `test-cli-provider-facts`, `test-config-wizard`, `test-cli-tty` | `doctor`, `status`, `version` |
| Adapters (codex, claude, agy, opencode) no contrato comum | `test-adapters-codex-claude`, `test-adapter-agy`, `test-agy-preflight`, `test-adapter-opencode`, `test-provider-*` | runs de 2 fases com os quatro (Etapa 2 e 22/11) |
| MCP e conectores desligados por padrão | `test-adapters-mcp` (5 mutantes) | aceite A1 nos quatro providers |
| Fallback, vigia por provider e cota (429) | `test-fallback`, `test-usage-limit` | fallback real Codex → AGY por travamento-sem-progresso (2026-12-05, v0.10.4) |
| Retomada, lock, pausa, Debug Sistemático | `test-recovery-pause`, `test-resume-provider` | pausa pela CLI e resume com Codex no dogfood v0.10.5 |
| Supervisor e relatório | `test-supervisor-report` (a trava silenciosa tem que matar a tentativa), `test-supervisor-term-grace` (espera o checkpoint antes do `KILL`; retomada recusada encerra com `recovery_required`), `test-report-isolate`, `test-report-resume` (preserva os gates registrados de fase concluída e mantém pendentes quando o registro falta ou o título diverge), `test-report-attempts` (ciclos, duração e esperas de todas as execuções), `test-session-accounting` (custo do verificador e da sessão interrompida, `LOOP-UNVERIFIED`), `test-report-tokens` (tokens só do formato de cada provider; texto impresso pelo engine fica de fora), `test-log-model` e `test-report-opencode-model` (modelo só do anúncio da CLI), `test-term` | supervisor fez 3 retomadas num run real do codex |
| Caixa-preta (`trace`) e capturas do gate 2 | `test-blackbox` | `trace` sobre a cópia de um run real; engine real, ainda não |
| Tempo por etapa no relatório e comparação entre runs (`history`), ainda não lançados | `test-run-times`, `test-report-attempts` (reprovação, retomada e cota com o loop em mock), `test-closing-check` | lidos os diários de 5 runs reais do `gacpac-ti` (19 fases, 14h02, 34% de retrabalho) |
| Painel (`watch`) | `test-watch-gates`, `test-watch-isolate`, `test-snapshots` (frames com e sem ANSI), `test-stream-markers` (só o que o agente diz move as tasks), `test-watch-heartbeat` (frame do painel real no meio de uma sessão com mock, run saído de uma subpasta: `processo ativo`), `test-watch-engine-box` (modelo, esforço, verificador e modelo observado) | — |
| `--isolate` (bwrap): sessões de Codex, AGY, Claude e OpenCode, gate 2 e Git do motor no sandbox | `test-isolate`, `test-isolate-sockets`, `test-isolate-run`, `test-isolate-state`, `test-isolate-state-metadata`, `test-cli-isolate-alert` | A2/A3 nos quatro. A4 aprovado para Codex e AGY no runner `4574f5c`, refeito na v0.9.1 e na v0.10.4; run real isolado aprovado nos quatro na v0.12.0. |
| Estado sob `--isolate` (`state_layout` medido com `strace` nos quatro providers, promoção condicionada da credencial) | `test-isolate-state`, `test-isolate-run` §7–8, `test-isolate-claude` e `test-isolate-opencode` (escritas descartadas e arquivos do host preservados) | Sondas L1–L3 e A4 em Codex e AGY, A5 (logins preservados). Claude e OpenCode: medição e sondas de 2026-12-06 e run real isolado na v0.12.0 com o login preservado. |
| Compatibilidade de providers (`layout_version`, avisos e medição de escritas recusadas) | `test-provider-version`, `test-isolate-drift-hint` e `test-measure-layout` (fixtures de trace e run isolado com `strace` e Codex mockado) | — |
| Juiz, hook auditor e registrador do dogfood | `test-dogfood-judge`, `test-dogfood-audit`, `test-dogfood-evidence` | run v0.7.0-fix aprovado (C1–C7, R1–R5) |
| Suíte hermética e desacoplamento do upstream | `test-hermetic*`, `test-syntax` | suíte completa e as 64 suítes rodadas direto com `CLAUDE_MODEL` envenenado (2026-12-10) |

As evidências dos aceites reais da v0.9.0 ficam fora do repo, lacradas, em
`~/projects/loop-enginner-audit/aceites-isolamento-20261129/evidencia/`.
Para conferir: `DOGFOOD_EVIDENCE_DIR=<essa pasta> <essa pasta>/registrar.sh --verificar`.

## Não provado ou fora da proteção

- A conferência do modelo e do esforço do AGY no preflight prova o que a CLI
  resolve, e não que o servidor aceita. Sem rede, a CLI dá a mesma mensagem
  de seleção inválida até para uma combinação válida; o aviso manda conferir
  também a rede. O Codex, o Claude e o OpenCode não têm essa conferência. Com
  `--isolate`, ela roda no host, fora do `bwrap`; um executável do AGY que
  esteja no worktree ou no git-dir não roda, e a combinação fica sem
  conferência, com aviso.
- Um `KILL` que chega antes do checkpoint (`on_exit` acima da tolerância
  do supervisor, OOM, `kill -9`, queda da máquina) ainda deixa a sessão sem
  checkpoint. A retomada recusa, e o supervisor encerra com
  `recovery_required`. O custo do checkpoint em repo real só foi medido sem
  carga e sem engine real.
- O `--isolate` mascara sockets de arquivo vivos visíveis na montagem, inclusive sob `~`. Rede, loopback do host e sockets UNIX abstratos ficam fora da proteção. A medição de IPC e rede anterior à máscara em `~` está no [inventário](arquivo/IPC-INVENTARIO-2026-12.md).
- O layout do Claude foi medido sem `CLAUDE_CONFIG_DIR`. Com ele definido,
  o `.claude.json` fica dentro do diretório de configuração, e esse caso não
  foi medido nem exercitado com o provider real.
- Sockets de arquivo vivos sob a `$HOME` recebem a mesma máscara que os
  demais sockets visíveis. A suíte `test-isolate-home-sockets` compara a
  resposta do mesmo daemon no host e no sandbox.
- Sockets criados depois da montagem (o hook, o
  `git` do motor e o gate 2 usam a montagem refeita ao fim da última
  sessão ou do último gate 2)
  e sockets de outro namespace de rede sem variável apontando para eles
  continuam alcançáveis no sandbox. Na medição, o kernel resolveu a
  referência ao keyring de sessão, com zero registros visíveis em
  `/proc/keys`. O isolamento não protege confidencialidade, e a integridade
  só vale contra escrita direta e contra os daemons com socket de arquivo
  que foi mascarado na montagem.
- Até a v0.9.0, os sockets de arquivo do host eram alcançáveis: o Docker
  respondia de dentro do sandbox. Corrigido na v0.9.1. Até a v0.10.0, um
  `XDG_RUNTIME_DIR` que fosse symlink ficava sem máscara, e os sockets fora
  dos diretórios de runtime (por exemplo em `/var/tmp`) respondiam.
  Corrigido na v0.10.1 (`test-isolate-sockets`, 10 mutantes pegos). As
  versões v0.10.1 a v0.10.3 não tiveram run real próprio; a verificação
  real seguinte foi a da v0.10.4 (2026-12-05).
- A regra do gate 3 para task escrita como ação tem prova real só com o
  Codex 0.172.0 (gpt-6.2-sol, esforço none). O A/B pré-registrado teve 9
  sessões do verify, rodadas pela função do adapter sem bwrap:
  - prompt antigo: 3 de 3 INCOMPLETE, sem nenhum comando;
  - prompt novo com `ola.txt`: 3 de 3 DONE, cada um com uma leitura do
    arquivo;
  - prompt novo sem `ola.txt` e com os logs intactos: 3 de 3 INCOMPLETE.

  Evidência em `~/projects/loop-enginner-audit/ab-prompt-verify-7bd9355`.
  Claude, AGY e OpenCode recebem o mesmo prompt, mas não têm prova real.
- A contagem de tokens do relatório foi comparada, antes e depois da
  correção, nos 169 logs reais da auditoria (cycle e verify). 134 ficaram
  iguais, inclusive os 4 do Claude. Cada uma das 35 diferenças é uma leitura
  falsa que sumiu:
  - 21 verify do Codex com o rodapé `[codex]` contado;
  - 10 logs que somavam rodapés de logs antigos impressos;
  - 2 com uma fixture impressa no lugar do rodapé real;
  - 2 sessões interrompidas sem rodapé, que mostravam a fixture e agora dão
    `n/d`.

  Evidência em `~/projects/loop-enginner-audit/defeitos-v0.13.1/`. AGY e
  OpenCode não informam tokens, e o texto deles não conta.
- O estado final das tasks do painel foi comparado, antes e depois da
  correção, nas 96 sessões impl reais da auditoria. Ficaram iguais as 54 em
  texto puro, as 4 do Claude e 31 das 38 do Codex. Nessas 31 estão os 8
  marcadores do agente do run `482dfff`. As 7 diferenças do Codex eram
  marcadores ou listas de tarefas impressos dentro de blocos `exec` ou
  `apply patch`. Evidência em `~/projects/loop-enginner-audit/defeitos-v0.13.1/`.
  Limite conhecido: no Codex, uma linha de saída de comando que seja
  exatamente `codex` abre um bloco do agente até a próxima linha de papel.
- A rodada de Debug Sistemático sobre um vermelho natural (não plantado)
  com causa no código ou na especificação não foi provada com engine real.
  Com cenário plantado, ela foi provada no Claude sonnet na v0.13.3 (item
  acima); Codex, AGY e OpenCode não têm prova real da rodada. A mecânica
  também foi provada no run 2 do debug real no clone do `spadaer` (Claude
  haiku), mas o gatilho foi o falso negativo do verificador, corrigido na
  v0.13.2. Nos
  runs 1 e 3, e no dogfood v0.13.0-debug, nenhuma fase esgotou os ciclos.
  Na tentativa 1 do dogfood v0.13.2-verify, a rodada abriu sobre um
  vermelho de ambiente (o `CLAUDE_MODEL` herdado) e gravou a causa certa,
  mas ele não estava no código nem na especificação.
  No run 4 do `spadaer` (sonnet/medium, verify em `high`), o ciclo 1 passou
  e a rodada não abriu.
- Lançado de dentro de uma sessão do Claude Code, o loop descarta na entrada
  as oito variáveis que a documentação oficial descreve como definidas pelo
  próprio Claude Code: `CLAUDECODE`, `CLAUDE_EFFORT`, `CLAUDE_PID` e, com o
  prefixo `CLAUDE_CODE_`, `SESSION_ID`, `CHILD_SESSION`,
  `BRIDGE_SESSION_ID`, `MESSAGING_SOCKET` e `MESSAGING_TOKEN`. Prova com
  mock: `test-session-env` grava os nomes que chegam às sessões dos quatro
  providers, ao gate 2, ao hook do loop, ao do supervisor e a um hook de git
  do projeto, e ao impl e ao gate 2 sob `--isolate`. Antes da correção
  (`4898930`), 232 vazamentos em 29 observadores; depois, nenhum, e as
  configurações do usuário (`CLAUDE_CONFIG_DIR`, `CLAUDE_CODE_TMPDIR`) e
  nomes desconhecidos continuam chegando. O endereço do socket fica nos
  processos do loop, sem export: sob `--isolate`, só ele revela à máscara um
  socket que escuta em outro network namespace. O teste cobre esse caso
  pelos cinco caminhos que levam ao loop, com controle de que o socket
  responde no host. Os 17 mutantes (nomes fora da lista, entradas sem a
  remoção, e o socket exportado, apagado, fora da máscara ou sem repasse)
  foram pegos por ele ou pelo `test-cli-provider-facts`. Limites:
  - as variáveis não documentadas da sessão continuam passando;
  - é não entregar, e não uma barreira: sem `--isolate`, um processo do
    mesmo usuário ainda pode ler o ambiente de quem lançou em `/proc` e
    achar o socket;
  - com engine real, só há o par do Claude da v0.13.4 (2.1.346, sonnet,
    2026-12-15, uma sessão de cada lado, sem `--isolate`): com o adapter
    `505dbc7`, o registro da sessão filha tem 1 linha `derived-from` com o
    id de quem a lançou; com o `5803d61`, nenhuma. Os runs reais seguem
    lançados sem as variáveis.

  Evidência em `~/projects/loop-enginner-audit/v0.13.4-derived-from/` e, da
  primeira medição, em
  `~/projects/loop-enginner-audit/v0.13.3-medicao-ambiente/`.
- O prompt do gate 3 é o mesmo nos quatro providers e permite comandos
  rápidos e síncronos. Desde a v0.13.3, o verify do Claude não tem shell:
  uma task que só se confirma rodando algo além do log do gate 2 e do
  arquivo de mudanças tende a sair INCOMPLETE (falha fechada). Isso não foi
  observado em run real.
- Renovação real de token sob isolamento não foi observada (UNKNOWN).
- Até a v0.13.0, o painel mostrava sempre `heartbeat parado`, e texto
  impresso pelo engine com `LOOP-TASK` ou `TodoWrite` mexia nas tasks. O
  `report.md` contava tokens de texto impresso, e o verificador reprovava
  task escrita como ação sem conferir o estado. Corrigido na v0.13.1.
- Bypass do sandbox do AGY (`BypassSandbox=true`): sem `--isolate`, um
  comando do verify saiu do sandbox do AGY sem pedir aprovação (1.5.18,
  2026-11-28; pela saída do modelo, sem observador externo de rede). A
  escrita fora do repo com bypass não foi testada, nem as versões
  seguintes. Sob `--isolate`, o `bwrap` fica por fora do sandbox do AGY e
  deveria conter a escrita, mas não a rede; a sonda de 2026-11-29 ficou
  inconclusiva (o modelo não executou o comando). Registros no
  [EXECUTION arquivado](arquivo/EXECUTION.md).

## Decisões fechadas (não reabrir sem o humano)

1. Núcleo = fork completo no repo, sem dependência de instalação externa.
2. Instalação em projeto = clone global + install reversível por manifest.
3. Engines = `codex|claude|agy|opencode`, cada um num arquivo de `adapters/`.
4. Nome = `loop-enginner` (grafia do dono); banner "Loop Engineer".
5. Sob `--isolate`, histórico, bancos e memórias do provider são descartados;
   a credencial volta ao host só por promoção condicionada.
6. Só roda isolado o provider com layout medido por trace.
