# CHANGELOG

## Não lançado

- Relatório com o tempo por etapa: implementação, correção, testes, testes repetidos,
  verificador e espera por cota, por fase e no total, com a parte que foi retrabalho.
  Os dados são os do diário da caixa-preta; run sem diário fica sem essa parte.
- `loop-enginner history`: compara os runs do projeto (fases com commit, tempo, tempo por
  fase, retrabalho, duração média da suíte e custo). Só lê. Suíte nova: `test-run-times`.

## v0.15.0 — 2027-01-01

Traz a caixa-preta do run e o que duas rodadas do loop sobre ele mesmo melhoraram:
menos retrabalho por falha de ambiente ou omissão do verificador, lições usadas no
mesmo run, conferência no fim da entrega e suíte em paralelo. Atenção à mudança de
comportamento: gate 2 verde não vale se o código mudar durante a validação.

- Verificador que omite o veredito de alguma task, com resposta só de linhas
  `TASK n: DONE` (ou vazia), roda de novo uma vez, só ele: antes, a omissão abria um ciclo de correção inteiro, com sessão nova
  e suíte completa. A segunda resposta vale por inteiro; se também omitir, o gate 3
  reprova. Qualquer outro texto na resposta reprova na primeira, para não descartar um
  defeito escrito fora do formato. O log da primeira
  tentativa fica em `phase-NN.verify-C.tentativa-1.log`, e o custo e os passos dela
  entram no relatório e na caixa-preta. O prompt diz quantas tasks a fase tem. Suíte
  nova: `test-verify-retry`.
- O executor paralelo devolve INT e QUIT ao padrão antes de cada suíte: o `timeout`
  do Ubuntu 26.04 (uutils) não faz isso, e o CI reprovava `test-suites`.
- Seis suítes (`adapters-codex-claude`, `cli-loader`, `cli-regressions`, `config`,
  `gate2-retry` e `history-runs`) não falham mais quando rodadas de dentro de um run
  do loop: limpam as variáveis herdadas dele.
- Aviso de task sem a lista de casos: antes da primeira sessão, uma linha por task
  vaga (fase, número e até 80 caracteres do texto), até 10, mais a contagem do
  resto; o diário recebe um `aviso` com o total. Vaga é `todas as`, `todos os`,
  `toda`, `todo`, `cada`, `all` ou `every` seguido, com até duas palavras no meio,
  de um substantivo de conjunto (tela, página, rota, arquivo, `screen`, `file`
  etc.), sem dois trechos entre crases, dois subitens ou uma tabela na fase. Fase
  concluída ou antes de `--from`, task em bloco de código e a retomada automática
  do supervisor ficam de fora. Só avisa: não bloqueia nem muda prompt ou plano.
  Suíte nova: `test-vague-task`.
- Conferência final: se alguma fase do run só passou na repetição do gate 2
  (`gate2_instavel`, também de antes de uma retomada) e todas ficaram verdes, a
  suíte completa roda mais uma vez, sem repetição, sobre o código final. Vermelha,
  ou com o código mudando durante ela, o run sai com 1 (`fail_kind` `fechamento`),
  mantém os commits e não é retomado pelo supervisor. Uma única sessão somente
  leitura escreve o plano em `.loop-enginner/state/plano-de-correcao.md`. Suíte
  nova: `test-closing-check`; três contagens de `test-gate2-retry` mudaram.
- Lição comprovada vale já na fase seguinte: os prompts de implementação,
  retomada, correção e debug recebem até 5 lições `validada: sim` registradas
  desde o início do run e não descartadas, da mais nova para a mais antiga. No
  debug, a mantida fica só na seção das mantidas. O verificador não as recebe.
  `lessons.tsv` ilegível, link simbólico ou diretório gera aviso, sem a seção.
  Suíte nova: `test-lessons-run`.
- Os ciclos de correção também registram lições: do 2º ciclo em diante, e no 1º de
  uma fase retomada depois de gate ou causa anterior, o prompt pede as linhas
  `LOOP-LESSON` e o núcleo as grava como na rodada de debug. Sem lição no log, há um
  aviso que cita o ciclo, sem mudar o resultado. O 1º ciclo sem retomada não pede
  nem grava. Linhas de lição de sessões anteriores saem da causa repetida nos
  prompts de correção e retomada. Suíte nova: `test-lessons-cycles`.
- Durante o gate 2, a linha **G2 Testes** do painel mostra o andamento ("68 de 87
  testes · nenhuma falha") quando o comando de teste escreve linhas
  `PASS|FAIL … [n/total]`, como fazem o `run-tests.sh` e o juiz do dogfood. Sem elas,
  o texto é o de antes. Suíte nova: `test-watch-gate2-progress`.
- A suíte roda em paralelo no `run-tests.sh` e no J4 do juiz do dogfood, pelo mesmo
  executor (`tests/suites.sh`; o juiz usa o da árvore lacrada). `SUITE_JOBS=N` e
  `--jobs N` mudam o padrão (núcleos, até 8; 1 = em série). Toda vermelha reprova,
  suíte sem resultado ou de nome fora do padrão também, e interromper encerra o que estiver rodando. Cada
  suíte tem limite de tempo também no `run-tests.sh` (1200 s). O juiz mostra cada
  suíte ao terminar, com tempo e contagem. Suíte nova: `test-suites`.
- A trava das suítes de isolamento ganhou o modo compartilhado, para as que só rodam
  o loop isolado: elas rodam juntas entre si e nunca com uma exclusiva. O caso sob
  `--isolate` do `test-agy-preflight` foi para `test-isolate-agy-preflight`.
- `test-isolate-run` não falha mais quando outro programa da máquina tem um
  `sleep 300` rodando.
- O painel aberto para de redesenhar quando o run acaba (`finished`, `failed` ou
  `paused`): segura o último quadro, sem escrever nada no terminal, até mudar um
  arquivo de estado, chegar uma tecla ou a janela mudar de tamanho. Antes,
  redesenhava a cada intervalo enquanto ficasse aberto. Um run novo volta a ser
  acompanhado sem reabrir o painel. Suíte nova: `test-watch-idle`.
- `LOOP_ENGINNER_FAST_TEST_CMD`: comando rápido citado nos prompts de
  implementação, correção, retomada e debug. Com ele a sessão não roda a suíte
  completa, que o gate 2 roda em seguida; sem ele, roda a completa uma única vez,
  no fim. Antes, sessão e runner repetiam a validação completa (num run real, 4 h
  em 8). O loop nunca executa o texto; valor inválido para no preflight. Os
  prompts também proíbem editar durante uma validação ou deixá-la em segundo
  plano, e o de correção manda levantar todas as ocorrências do defeito e cobrir o
  conjunto com teste, sem sair das tasks da fase. Suíte nova: `test-fast-test-cmd`.
- A lista de capturas do verificador deixa de ser só alfabética: saem primeiro os
  mosaicos, depois as capturas da fase (citadas no texto, pelo cenário ou pela
  tela de um arquivo mudado) e por último as outras, até 200. Quando alguma fica
  de fora, pelo limite ou por nome fora do padrão, o bloco do prompt e o diário do
  run (`aviso`) dizem quantas e por qual motivo; antes, sumiam sem aviso. Suíte
  nova: `test-evidence-order`.
- As lições da fase valem só para o run que as gravou: um run novo começa com o
  arquivo zerado (a correção de um plano não recebe mais causas de outro), e a
  retomada o preserva. O prompt de correção ou de retomada mostra a causa atual
  uma vez só: a seção de lições traz apenas as tentativas anteriores. Se o arquivo
  não puder ser zerado, a fase para com erro. Suíte nova: `test-lessons-scope`.
- Caixa-preta do run: um diário só-acréscimo (`diario.tsv`, na pasta de logs do
  run) grava na hora cada gate, sessão, espera, troca de provider, retomada,
  parada e a narração do loop, e sobrevive a um KILL. O comando novo
  `loop-enginner trace` junta o diário, os passos de cada sessão, as causas e os
  commits em `CAIXA-PRETA.md`: cada erro aparece com o tratamento e o desfecho.
  Roda também sozinho no fim do run. Log, sessão ou commit sem registro, e
  silêncio de mais de 15 minutos, saem como lacuna. A pasta leva a cópia do
  estado e os hashes. Suíte nova: `test-blackbox`.
- Prompt, causa de cada reprovação, plano e stream bruto do verificador do Claude
  ficam guardados por ciclo; antes, o ciclo ou o run seguinte os reescrevia.
- O gate 2 recebe `LOOP_ENGINNER_EVIDENCE_DIR`, uma pasta por ciclo para capturas
  de tela. O verificador recebe a lista e a ordem de abrir as imagens: tela de
  login, erro ou página vazia reprovam a task, mesmo com resposta 200.
- O `trace` não roda git quando o run foi isolado ou há alerta de isolamento, e
  neutraliza link, imagem e HTML vindos das sessões. Só nome de captura simples
  entra no prompt do verificador, e o stream dele fica legível só pelo dono.
- O gate 2 repete uma vez a falha com cara de ambiente, definida em
  `LOOP_ENGINNER_GATE2_FLAKY_PATTERN` (vazia por padrão: não repete). Se passar, a
  fase segue marcada como "gate 2 instável" no relatório e na caixa-preta, com os
  dois logs guardados. Suíte nova: `test-gate2-retry`.
- **Mudança de comportamento:** gate 2 verde não vale quando o código muda durante
  a validação. A suíte roda de novo e, se mudar outra vez, reprova com a lista de
  arquivos. Comando de teste que gera arquivo fora do `.gitignore` é afetado.
- O `--isolate` não sofre mais com outros programas da máquina. Centenas de sockets
  abertos por eles não atrasam a montagem do sandbox, e um socket que o dono fecha no
  meio do run não para mais o loop com o alerta falso de que os controles do git
  mudaram. Suíte nova: `test-isolate-many-sockets`.
- `test-adapters-mcp` não falha mais quando outro programa apaga uma pasta do
  `/tmp` durante o teste.
- O verificador confere todos os casos de cada task e lista todas as ocorrências
  numa linha. A partir do segundo ciclo, recebe o que reprovou antes e os arquivos
  que mudaram, sem os DONE anteriores. Suíte nova: `test-verify-previous`.
- O juiz do dogfood protege também as funções auxiliares dos gates, exige
  autorização por fase para mudar as de condução (`run_phase`, commit, capturas) e
  recusa função protegida definida outra vez. Suíte nova: `test-judge-review-tier`.
- Parada que depende do humano vira evento com o motivo (`parada_humana`).
- O painel e o relatório deixam de mostrar como "Último erro" um erro já
  corrigido: ele sai quando a fase é aprovada. A causa continua na caixa-preta.
- O hook recebe `LOOP_ENGINNER_PHASE_ATTEMPT=1` no `phase_start`; antes vinha o
  ciclo da fase anterior.

## v0.14.0 — 2026-12-24

Corrige o que a primeira tarefa real mostrou: o gate 3 em fases grandes e o que
o relatório escondia. Traz também o reforço de modelo na rodada de debug.

- Corrige o gate 3, que reprovava toda fase com 10 tasks ou mais, mesmo com
  o verificador confirmando todas. O `awk` comparava o ID com o total como
  texto, em que `"2"` é maior que `"12"`, e acusava IDs "duplicados, fora da
  faixa ou vereditos inválidos". Agora compara como número. O defeito gastava
  todos os ciclos e a rodada de debug, e o run parava em `gates_exhausted`.
  Apareceu na primeira tarefa real, em 2026-12-22, numa fase de 12 tasks.
  Os testes só usavam fases de 1 ou 2 tasks; `test-core-safety` ganhou casos com
  12: todas confirmadas, uma repetida e uma fora da faixa.
- Reforço na rodada de debug: `LOOP_ENGINNER_DEBUG_MODEL` e
  `LOOP_ENGINNER_DEBUG_EFFORT` trocam o modelo e o esforço só nessa rodada. O
  verificador não muda, e a fase seguinte volta ao modelo base. Sem elas, nada
  muda. Suíte nova: `test-debug-model`.
- Corrige o relatório pós-execução, que dizia "Nenhuma falha ou retomada
  necessaria" num run com reprovações e mostrava só os ciclos e a duração da
  última execução de cada fase. Agora conta os ciclos de todas as execuções
  pelos logs, soma a duração das tentativas que pararam e lista na trilha as
  fases com mais de um ciclo. A espera por cota passa a ser registrada no
  `history.tsv` (`limit_wait`) e aparece no relatório. Em run antigo, sem esses
  registros, a duração sai marcada como "so a ultima execucao". Achado na
  primeira tarefa real. Suíte nova: `test-report-attempts`.
- O relatório passa a contar o custo e os tokens do verificador do Claude, que
  agora roda com `--output-format stream-json`. O log do verify guarda só o
  evento de resultado e o texto dele, de onde o gate 3 lê o veredito.
- A sessão interrompida por limite de uso não perde mais o log: ele fica como
  `phase-NN.cycle-N.espera-N.log` e entra no custo, sem contar como ciclo.
- O implementador declara com `LOOP-UNVERIFIED` o que não conferiu executando,
  como telas no navegador. O relatório mostra a lista; o verificador não a
  recebe. Suíte nova dos três itens: `test-session-accounting`.
- O guia e o exemplo de plano passam a dizer que comportamento de tela precisa
  de um teste de navegador no gate 2, e o guia, que as regras de saída exigidas
  pelo aceite ficam escritas na fase.

## v0.13.6 — 2026-12-16

Confere o modelo e o esforço do AGY antes de gastar cota.

- O preflight confirma com a CLI do AGY o modelo e o esforço da implementação
  e do verificador, antes de qualquer sessão. No AGY, o esforço faz parte do
  nome do modelo, e `gemini-4-hydrogen-medium` com
  `LOOP_ENGINNER_VERIFY_EFFORT=high` passava pelo preflight: a implementação
  rodava, e só o verificador falhava. Agora o run aborta e mostra a mensagem da
  CLI. O mesmo vale para um nível que o modelo não tem e para um modelo
  desconhecido, inclusive em `LOOP_ENGINNER_VERIFY_MODEL`.
- A conferência usa o `/model` da CLI, que não gera nem gasta cota, com os
  mesmos argumentos da sessão. Só acontece quando há modelo ou esforço
  definido, e exige o AGY 1.5.31 ou mais novo; antes disso, avisa e segue.
  Com `--isolate`, um executável do AGY que esteja dentro do projeto não roda
  no host: o loop avisa e segue sem conferir.
- Mudança de comportamento: com modelo ou esforço definido, um run com o AGY
  na cadeia precisa de rede já no preflight. Numa cadeia explícita, a recusa
  aborta o run mesmo com outro engine principal; na `auto`, o AGY fica de
  fora. A retomada automática do supervisor não repete a conferência, salvo na
  `auto`, em que a recusa só exclui o AGY.

## v0.13.5 — 2026-12-16

Deixa de passar a qualquer processo as variáveis da sessão do Claude Code que
lançou o loop, e tira do gate 3 um rótulo que prometia mais do que entrega.

- Lançado de dentro de uma sessão do Claude Code, o loop não passa mais a
  nenhum processo as oito variáveis que descrevem a sessão de quem o lançou,
  entre elas o endereço e o token da caixa de mensagens. Na v0.13.4, só as
  sessões do Claude saíam sem elas. Continuavam herdando as sessões do
  Codex, do AGY e do OpenCode, o gate 2, o hook do loop, o do supervisor, os
  hooks de git do projeto e o `config --check`. A remoção agora fica em
  `lib/config.sh`, que a CLI, o loop e o supervisor carregam. O endereço do
  socket fica só dentro desses processos, sem export, porque a máscara do
  `--isolate` precisa dele. Uma ferramenta
  de teste que mude a saída ao ver `CLAUDECODE` volta à saída normal no
  gate 2.
- O painel e a ajuda do `run` não chamam mais o gate 3 de "read-only", uma
  garantia que não vale igual nos quatro providers. O painel diz "Revisão
  independente task a task" e "Auditando task a task"; a ajuda diz o que
  vale em todos: árvore alterada reprova. A barreira de cada provider
  continua no README.

## v0.13.4 — 2026-12-15

Mostra no relatório e no painel o modelo que o provider anunciou no log, o
que faltava no OpenCode, e deixa de passar às sessões do Claude as variáveis
da sessão do Claude Code que lançou o loop.

- O relatório mostra o modelo que o OpenCode usou. Antes, `Observado` ficava
  em `n/d`, embora a CLI escreva o modelo na segunda linha do log. O novo
  `lib/log-model.sh` lê esse anúncio, e também o do Codex e o do Claude, só
  na posição em que a CLI o escreve.
- O painel mostra o modelo em uso na linha `Modelo:` quando ele difere do
  configurado, como em `padrão → minimax-m4` ou `sonnet →
  claude-sonnet-5-5`. Vale para Codex, Claude e OpenCode.
- Lançado de dentro de uma sessão do Claude Code, o loop não passa mais às
  sessões do Claude as variáveis que descrevem a sessão de quem o lançou: o
  id, o PID, o esforço e o endereço e o token da caixa de mensagens. Antes,
  só `CLAUDECODE` saía. As configurações do usuário continuam passando. Num
  par de sessões reais, o vínculo `derived-from` com a sessão de quem lançou
  apareceu com o adapter anterior e sumiu com o novo. O gate 2, o hook e as
  sessões dos outros providers ainda herdam essas variáveis.

## v0.13.3 — 2026-12-15

Fecha a barreira de leitura do verify do Claude, protege o `--effort` do
Claude de uma variável que prevalecia sobre ele e corrige a leitura dos
logs do Codex no relatório. Corrige o supervisor, que podia matar o loop
antes do checkpoint da sessão e então desistir da retomada, e remede o
layout do Claude Code e do AGY. Prova com engine real a rodada de Debug
Sistemático num cenário plantado e o OpenCode com `openai/gpt-6.1-terra`.

- O verify do Claude roda com `--tools "Read,Glob,Grep"` no lugar de
  `--allowedTools`. Com `--dangerously-skip-permissions`, o
  `--allowedTools` não restringia nada, e a sessão tinha `Bash`, `Edit` e
  `Write`. O prompt do gate 3 passa a trazer o caminho de um arquivo com o
  `git status --porcelain` e o `git diff HEAD` da fase, para conferir o
  que mudou sem shell. A prova está no [STATUS](docs/STATUS.md).
- Quando o loop passa um esforço ao Claude, a sessão roda sem
  `CLAUDE_CODE_EFFORT_LEVEL`, que prevaleceria sobre o `--effort`.
- O `layout_version` do Claude Code passa para 2.1.346, remedido de
  verdade sob `--isolate` em 2026-12-10 (`r7`, 2.1.345) e de novo em
  2026-12-15 (`r8`, 2.1.346), depois de atualizações automáticas, sem
  escrita recusada no estado do provider.
- O adapter do AGY declara como credencial o `antigravity-oauth-token-unified`,
  no lugar do `antigravity-oauth-token`. Na 1.5.31, o token OAuth mudou de
  nome, e o antigo não existe mais. A remedição `r7` saiu 4 por isso, e
  sob `--isolate` o token novo entrava somente leitura (detalhes no
  [STATUS](docs/STATUS.md)). Com o nome novo, a remedição `r8` saiu 0, e
  o `layout_version` do AGY passa para 1.5.31. O `doctor` mostra `ok` nos
  quatro providers.
- Na trava, o supervisor espera o loop sair depois do `TERM`, por até
  `LOOP_ENGINNER_SUPERVISOR_TERM_GRACE` (padrão 30 s), antes do `KILL`.
  Antes, esperava 1 s, e sob carga o `KILL` cortava o checkpoint da sessão
  no `on_exit`. A retomada recusava a sessão sem checkpoint, e o supervisor
  desistia sem usar as retomadas e apagava o `recovery.tsv`. Agora uma
  retomada recusada no preflight encerra com `recovery_required`, o hook
  `supervisor_stop` e o relatório. A prova está no
  [STATUS](docs/STATUS.md).
- `test-supervisor-report` usa janela de trava de 6 s, e não 2 s, nos
  cenários 1 a 3. O supervisor conta em segundos inteiros, e com 2 s
  matava retomadas saudáveis antes de o provider subir: sob carga, o
  original falhou 23 vezes em 36 e o corrigido, 1, pelo defeito do
  supervisor do item acima. No cenário 2, o `sleep` do mock passa a 60 s e
  o teto a 40 s, porque o run com a nova janela chegou a 14 s contra o teto
  de 15 s.
- O relatório lê os logs do Codex em texto como a CLI os escreve. No verify,
  o rodapé `tokens used` pode sair intercalado com o stdout, e o número é a
  próxima linha com o mesmo prefixo; antes, o verify ficava fora da conta
  (`parcial (1/2 logs com contagem)`). O modelo observado vem do cabeçalho
  do log (`model:` entre as duas linhas `--------` depois do banner); antes,
  saía `n/d`. A prova está no [STATUS](docs/STATUS.md).

## v0.13.2 — 2026-12-10

Corrige o verificador que não achava o log do gate 2 e reprovava "a suíte
passa" com a suíte verde, defeito achado no primeiro debug com engine real
num projeto real (clone do `spadaer`). Dá esforço próprio à sessão
verificadora, mostra no painel o modelo e o esforço do implementador e do
verificador, isola a suíte e o juiz das variáveis de provider e remede o
layout do Claude Code e do AGY.

- O prompt do verificador (gate 3) traz o caminho absoluto do log do gate 2
  do ciclo. Antes, mandava conferir "o log de teste da própria fase" sem
  dizer onde ele fica. O log mora em `.loop-enginner/`, que fica no
  `.git/info/exclude`, e buscas com ripgrep não o listam. No debug real no
  clone do `spadaer`, o verificador do Claude respondeu "Não havia log da
  fase" com o gate 2 verde e reprovou duas vezes a task "a suíte do projeto
  passa". Sem log (gate 2 sem comando), o prompt diz que não há log. A prova
  está no [STATUS](docs/STATUS.md).
- `LOOP_ENGINNER_VERIFY_EFFORT` define o esforço só da sessão verificadora
  (gate 3), nos quatro providers; vazia, os argumentos continuam os de antes.
  Valor que não sirva ao engine ou a um provider da cadeia de fallback aborta
  o run no preflight. O `run.tsv` ganha `META verify_effort`, e o
  `verify_model` passa a registrar o modelo que o verificador recebe de fato,
  inclusive o herdado da implementação no AGY e no OpenCode e o do provider
  em uso depois de um fallback. Detalhes no [README](README.md).
- A caixa ENGINE do painel mostra o modelo e o esforço em uso, do
  implementador e do verificador. `Configurado:` vira `Modelo:` (com o
  profile na mesma linha, quando há um) e a linha `Profile:` dá lugar a
  `Verificador:`. Sem a opção, aparece `padrão` no lugar de `—`, que fica só
  para run antigo, sem o dado. O `run.tsv` ganha `META verify_mode`.
  Detalhes no [README](README.md).
- A suíte e o juiz do dogfood passam a limpar, além das `LOOP_ENGINNER_*`,
  as variáveis de provider que os adapters declaram fora do prefixo
  (`CLAUDE_MODEL`, `CLAUDE_CODE_TMPDIR`, `CLAUDE_CONFIG_DIR`). Com
  `--model`, o adapter do Claude exporta `CLAUDE_MODEL`, e o gate 2 herdava
  a variável. No primeiro dogfood com Claude (`sonnet`), `test-snapshots` e
  `test-cli-provider-facts` ficaram vermelhas em todos os ciclos, e também
  ficam no código-base com a variável. O juiz carrega o `tests/hermetic.sh`
  da própria árvore congelada, e `test-cli-provider-facts` chama o
  `hermetic_reset`, porque o juiz e a sessão do loop a rodam direto. A prova
  está no [STATUS](docs/STATUS.md).
- O README, o guia e o exemplo de plano (`templates/PHASES.example.md`)
  deixam de dizer que o verificador do gate 3 é somente leitura em todos os
  providers: o prompt manda só ler, e a barreira de fato muda por provider. O verify do Claude recebe `--allowedTools
  "Read,Glob,Grep"` junto com `--dangerously-skip-permissions`, e isso não
  restringe as ferramentas. Sem `--isolate`, a barreira dele é só o prompt.
  O README descreve a barreira de cada provider. A prova está no
  [STATUS](docs/STATUS.md).
- Os `layout_version` do Claude Code e do AGY passam para 2.1.341 e
  1.5.28, remedidos de verdade sob `--isolate` em 2026-12-09 (`r5`, sobre
  2.1.340 e 1.5.27) e de novo em 2026-12-10 (`r6`), depois de atualizações
  automáticas dos dois, sem escrita recusada no estado do provider. O
  `doctor` mostra `ok` nos quatro providers. A prova está no
  [STATUS](docs/STATUS.md).

## v0.13.1 — 2026-12-09

Corrige quatro defeitos da v0.13.0: o painel com `heartbeat parado`, as
tasks movidas por texto impresso, os tokens contados de texto impresso e o
verificador que reprovava task escrita como ação.

- O README diz que o esforço do `config.toml` do Codex também fica de fora
  nas sessões do loop. Diz ainda que a sessão de verificação do Codex não
  recebe `--model` nem `--effort`, e apresenta `LOOP_ENGINNER_VERIFY_MODEL`.
- O painel mostra `processo ativo` durante o run. Antes, mostrava
  `heartbeat parado` com o loop rodando, porque o estado nunca gravava o
  `pid_start` que o painel compara com `/proc/<pid>/stat` (desde `49da058`).
  O teste antigo preenchia esse campo à mão. A prova está no
  [STATUS](docs/STATUS.md).
- O painel só move as tasks com o que o agente diz. O texto que o engine
  imprime não conta mais: saída de comando, código, patch e o próprio
  prompt. Antes, um `printf 'LOOP-TASK 1 DONE'` impresso numa saída de
  comando marcava a task como feita, e um JSON de lista de tarefas impresso
  zerava o estado. O adapter do Codex declara os blocos do transcript
  (`transcript_agent`, `transcript_other`). No stream JSON, só o texto do
  assistente conta. Em texto puro (AGY, OpenCode), nada muda. A prova está
  no [STATUS](docs/STATUS.md).
- O relatório lê os tokens de cada log pelo formato do provider que o
  escreveu. Antes, o texto que o engine imprimia entrava na conta, e a
  contagem real se perdia. O caso visto foi uma fixture de teste no run
  `482dfff` (`in=1200 · custo=$0.0425`, no lugar de 148.738). Também
  entravam rodapés de logs antigos impressos (até 103 num log só). O rodapé
  `[codex] tokens used` das sessões de verificação, que ficava de fora,
  passa a contar. A prova está no [STATUS](docs/STATUS.md).
- O prompt do verificador (gate 3) diz que a fase foi escrita para a
  implementação. Uma task escrita como ação descreve o estado que ela deve
  ter deixado, e o verificador confere esse estado em vez de repetir a
  ação ou reprovar por não poder escrever. O log da fase só conta quando o
  critério é o resultado de um comando, como "suite verde". Antes, o
  verificador do Codex reprovava a task "execute `printf … > ola.txt`" sem
  conferir o arquivo. A prova está no [STATUS](docs/STATUS.md).
- O exemplo de plano e o guia escrevem as tasks pelo estado que se pode
  conferir. O comando, quando existe, fica como instrução para a
  implementação.

## v0.13.0 — 2026-12-09

Rodada de Debug Sistemático no limite de ciclos, versão verificada do
layout de cada provider com aviso de deriva e ferramenta de medição do
layout. Os quatro providers foram medidos de verdade sob `--isolate`.

- Adiciona `tools/measure-layout.sh` para medir escritas recusadas em uma
  fase isolada e reanalisar traces sem consumir cota. O resumo mascara
  dados pessoais, verifica a integridade básica das credenciais e indica
  quando atualizar o `layout_version`. O CI instala `strace` para validar
  a medição com um provider mockado. O diretório da medição mantém os logs
  e o estado da sessão. As versões e esse caminho saem sem a máscara
  numérica, e as linhas que ficam iguais depois da máscara somam a
  contagem.

- Recusa Laravel Sail no preflight com `--isolate` antes de executar a
  sonda no host. O gate 2 isolado roda sem o socket do Docker. A prova com
  mocks está registrada no [STATUS](docs/STATUS.md).
- Registra as lições das rodadas de debug e informa se os gates passaram
  na mesma rodada. O relatório lista as pendentes. O comando
  `loop-enginner lessons` permite mantê-las ou descartá-las. As mantidas
  ficam disponíveis nos prompts das próximas rodadas. A prova com mock
  está registrada no [STATUS](docs/STATUS.md).
- Abre uma rodada de Debug Sistemático ao esgotar os ciclos de uma fase,
  com trilha de causas e correção da classe de falha. A quantidade é
  configurável por `--debug-rounds` ou `LOOP_ENGINNER_DEBUG_ROUNDS`. A fase
  encerra com erro antes de acrescentar um bloco à trilha se a gravação de
  `last-cause.txt` falhar.
- O supervisor encerra com relatório e estado `gates_exhausted` quando
  a fase esgota ciclos e rodadas com os gates vermelhos.
- Registra os layouts verificados para Codex 0.172.0, AGY 1.5.26,
  Claude Code 2.1.339 e OpenCode 1.18.33. Os de AGY e Claude Code vêm da
  medição real com `tools/measure-layout.sh`, em 2026-12-08, sem escrita
  recusada no estado. Os snapshots de shell do Codex passam a ser
  descartáveis sob `--isolate`.
- O `doctor` informa divergências entre a versão instalada e a medida.
  Uma falha no gate 0 isolado com sinal recente de escrita recusada
  indica como medir novamente o layout do provider ativo.
- Corrige a queda da sessão quando o engine imprime texto com os padrões
  que o leitor do stream procura, como o próprio `lib/loop.sh`. Uma linha
  com `"name":"TaskUpdate"` sem `taskId`, ou `"task":{"id":""}`, abortava
  o leitor. Com ele caíam o `tee` e o engine, e o gate 0 reprovava sem a
  causa no log do ciclo. O leitor agora ignora índice vazio e marcador
  `LOOP-TASK` fora de 1 a 999. Se ele falhar mesmo assim, avisa e a sessão
  segue até o fim, com o log completo.

## v0.12.0 — 2026-12-06

Claude Code e OpenCode no `--isolate`, com layouts de estado medidos por
`strace`: os quatro providers rodam isolados.

### Adicionado

- Suporte a Claude Code no `--isolate`, com descarte do estado de sessão,
  dos locks sob o state do XDG e proteção da configuração na HOME.
- Suporte ao OpenCode no `--isolate`, com descarte do estado XDG da sessão
  e tratamento de `auth.json` como credencial.

### Documentação

- O README registra o suporte de Codex, AGY, Claude Code e OpenCode ao
  `--isolate` e os caminhos somente leitura do Claude e do OpenCode.
  O STATUS registra as sondas de layout e o aceite integrado dos quatro
  providers a cargo do operador após o ciclo.

## v0.11.0 — 2026-12-06

Fronteira de IPC, opção 1 enxuta: sockets de arquivo vivos sob `~`
mascarados no `--isolate`, rede compartilhada documentada como risco
residual.

### Documentação

- O modelo de ameaça do `--isolate` registra a máscara de sockets de
  arquivo vivos, inclusive sob `~`, e a exposição à rede, ao loopback do
  host e a sockets UNIX abstratos. A fronteira deve ser revista se houver
  um serviço sensível escutando no loopback ou em um socket UNIX abstrato.

### Corrigido

- O `--isolate` mascara também os sockets de arquivo vivos sob a
  `$HOME` que ainda seriam visíveis no sandbox. A rede segue compartilhada.

## v0.10.6 — 2026-12-06

Pendências pequenas da v0.10.5: daemons de teste encerrados, login não
verificável no menu do `config` e gates preservados no relatório depois de
um `resume`.

### Corrigido
- As suítes de isolamento de alias e sockets encerram os processos que
  carregam seus diretórios temporários na linha de comando, com TERM e
  KILL se necessário, e conferem a saída antes de apagar os diretórios.
  No CI, daemons Python em outro namespace de rede sobreviviam ao
  encerramento do bwrap.
- O menu do `config` mostra `login não verificável` para engines instaladas
  sem consulta de login.
- O estado e o relatório após um `resume` preservam os gates de fases já
  concluídas quando o número e o título coincidem com o registro anterior.
- O juiz do dogfood roda cada suíte com a entrada fechada (`</dev/null`), e o
  `tests/test-config-wizard.sh` fecha a entrada do `script`. Rodados de um
  terminal, o `timeout` punha a suíte em segundo plano, e o `script`, ao mexer
  no terminal herdado, ficava parado por SIGTTOU até o limite do juiz. A linha
  de base do dogfood v0.10.6 reprovou duas vezes por isso.

## v0.10.5 — 2026-12-06

Assistente do `config` com estado das engines e confirmação, suítes de
isolamento serializadas, e fallback e pausa validados ao vivo.

- O assistente de `config` mostra instalação e login das engines, repete
  perguntas inválidas até três tentativas, inclusive a de quota, e pede
  confirmação com o resumo e o caminho do arquivo antes de gravar. Enter
  ou fim da entrada mantém a engine padrão mesmo fora do PATH.
- O teste de pseudoterminal do painel aguarda cada condição por até 60 s
  sob carga e retorna assim que a condição é observada. A mensagem de
  falha informa qual condição não ocorreu e o limite de espera.
- As suítes de isolamento usam uma trava exclusiva por máquina para que
  os sockets de teste de uma suíte não façam outra recusar o isolamento.
  A espera pela trava é limitada a 900 s.
  A trava fica com um processo vigia, que a solta quando a suíte termina:
  no primeiro CI, um daemon de teste que sobreviveu à suíte herdou o
  descritor e cada suíte de isolamento seguinte esperou 900 s e falhou
  (run cancelado). `test-isolate-lock` ganhou esse caso (vermelho antes).

## v0.10.4 — 2026-12-05

Alias de socket provado no CI, testes tolerantes a carga, inventário de IPC
e CLI que não toma o terminal.

- O caso 7b e a prova de interrupção de `test-isolate-run` aguardam suas
  marcas por até 120 s para tolerar máquinas sob carga.
- A ligação entre a descoberta de aliases por bind mount e a máscara de
  sockets passa a ser exercitada no CI por `test-isolate-alias.sh`, com
  sandboxes irmãos e um `mountinfo` sintético.
- **Assistente do `config` tomava o terminal:** as respostas eram lidas do
  `/dev/tty` sempre que ele existia, mesmo com a entrada redirecionada. Num
  terminal real, a suíte (`test-cli-args`, caso `run --menu </dev/null`)
  abria o menu no meio da execução, esperava resposta e falhava; o gate 2
  de um run de dogfood falharia em toda fase do mesmo jeito. No CI e sem
  terminal de controle o defeito não aparecia. Agora a resposta vem da
  entrada padrão e o prompt vai para o stderr: entrada redirecionada recebe
  os padrões, e resposta por pipe vale mesmo com terminal presente.
  `tests/test-cli-tty.sh` reproduz os dois casos num pseudoterminal
  (vermelho antes da correção).
- **`doctor` travava na consulta de login:** sob `timeout`, a CLI do
  provider fica num grupo de processos em segundo plano; no terminal, a CLI
  que mexe nele é parada (SIGTTOU), e a que trata o SIGTERM mexendo no
  terminal de novo nunca terminava (o `claude auth status` ficou parado por
  uma hora no pré-voo do dogfood). Agora a consulta roda numa sessão nova,
  sem terminal de controle (`setsid`), com a entrada fechada e `SIGKILL`
  dois segundos depois do limite. O caso 5 de `test-isolate-run` chamava o
  `doctor` com o PATH real, consultando o login das CLIs instaladas (teste
  não chama engine real): agora usa engines falsos. `test-cli-tty` ganhou o
  caso do `doctor` (vermelho antes da correção).

## v0.10.3 — 2026-12-03

Máscara de sockets do `--isolate` por alias e por endereço múltiplo.

- **Socket do host por outro caminho (`--isolate`):** a máscara de sockets
  avulsos olhava só o caminho registrado. Agora ela lê o
  `/proc/self/mountinfo` e mascara também os outros caminhos do mesmo
  socket por bind mount. Nesta máquina, 1046 dos 1066 sockets fora da
  `$HOME` têm alias, todos em áreas já escondidas (`/tmp`, `/mnt/wsl` e
  `/mnt/wslg`). Se o `mountinfo` não puder ser lido, o isolamento é
  recusado.
- **Socket com hard link:** os outros nomes só seriam achados varrendo o
  disco, então um socket do host com mais de um nome recusa o isolamento.
  Nesta máquina, nenhum dos 1081 sockets vivos fora da `$HOME` tem.
- **Variáveis com vários endereços:** a leitura parava no primeiro `,` ou
  `;` e não entendia a forma `unix:/caminho` (usada no `PULSE_SERVER`).
  Agora entende vários endereços do D-Bus, `path=` em qualquer posição dos
  pares, `unix:/c`, `unix:path=/c`, `unix:///c` e escapes `%xx`. Vale para
  a máscara e para tirar a variável do ambiente.
- Custo medido nesta máquina, que varia com a carga e com o número de
  sockets (1078 listados nesta medição): a montagem passou de cerca de
  1,0 s para 1,6 s, quase todo no cálculo de visibilidade dos aliases.
- `test-isolate-sockets` ganhou os casos 6h (formas de endereço, segundo
  endereço, `path=` no meio, escape `%2c`, variável fora do ambiente), 6i
  e 6j (hard link recusa, inclusive com um caminho sumido no meio da lista
  sob `pipefail`). O 6i calcula os aliases sobre um `mountinfo` sintético
  (montagem mais longa, alias na raiz, escape octal, arquivo ilegível) e,
  onde há bwrap aninhado, prova de ponta a ponta que o alias de um tmpfs
  próprio fica mascarado. O runner do CI não permite bwrap aninhado: lá esse
  trecho é pulado com aviso, e a ligação do cálculo com a máscara (mutante
  A2) só é provada localmente. Nove mutantes pegos localmente (oito sem o
  aninhamento); os 10 da v0.10.1 seguem pegos.

## v0.10.2 — 2026-12-03

Endurecimento do `--isolate` sobre a v0.10.1.

- **Remontagem do sandbox a cada guarda (`--isolate`):** o hook, o `git` do
  motor e o gate 2 usavam a montagem feita no início do run, e um socket
  do host criado depois ficava alcançável por eles durante o run inteiro.
  Agora o `isolate_guard`, que roda depois de cada sessão e de cada gate 2,
  refaz a montagem (`isolate_refresh`), e o socket criado até ali entra na
  máscara. Se o git-dir resolvido mudar, ou a montagem for recusada, o run
  para com alerta. Fica alcançável o socket criado depois da última guarda.
  Custo: uma montagem a mais por sessão e por gate 2 (cerca de 0,7 s).
- `test-isolate-run` ganhou o caso 2b: o host sobe um daemon em `/var/tmp`
  durante a sessão, e o gate 2 e o hook `pre-commit` do commit da fase
  recebem o socket mascarado; e a recusa de git-dir diferente na
  remontagem. Três mutantes pegos (guarda sem remontar, remontagem sem
  copiar para o git e o gate 2, git-dir sem conferência).

## v0.10.1 — 2026-12-03

Correção de segurança do `--isolate`, apontada pela revisão automática do
push da v0.10.0 sobre código da v0.9.1.

- **Diretório de runtime por symlink:** um `XDG_RUNTIME_DIR` (ou outro
  diretório de runtime) que fosse symlink era pulado, e os sockets do
  destino ficavam alcançáveis. Agora a máscara vai no destino real. Um
  diretório de runtime que não pode ser mascarado (`/`, a `$HOME` ou acima
  dela) recusa o isolamento em vez de seguir sem máscara.
- **Sockets avulsos fora dos diretórios de runtime:** cada socket de arquivo
  do host que a sessão ainda veria vira `/dev/null`, no caminho em que ele
  aparece dentro do sandbox. Quem decide se ele aparece é a própria
  montagem: as opções do bwrap são percorridas em ordem, e vale a última
  que cobre o caminho. Assim, o worktree, o git-dir e os diretórios do
  `PATH` remontados dentro do `/tmp` privado também ficam cobertos. As
  máscaras entram por último, para nenhuma montagem reexpor o socket. Os
  caminhos vêm dos sockets que escutam (`/proc/net/unix`) e das variáveis
  de ambiente. A origem de cada bind é comparada pelo caminho canônico, o
  que cobre diretórios do `PATH` escritos com barra final ou por symlink.
  Fica de fora a `$HOME` (limite declarado; decisão de IPC pendente).
  Recusam o isolamento: `/proc/net/unix` ilegível, opção do bwrap sem regra,
  socket escutando com caminho relativo (não há como saber onde ele está),
  socket que existe mas não se resolve e `HOME` igual a `/` (a exceção da
  `$HOME` cobriria o sistema inteiro). Custo: cerca de 0,7 s a mais por
  montagem com cerca de mil sockets no host.
- **Limites que continuam:** socket criado depois da montagem, e socket que
  escuta em outro network namespace sem variável apontando para ele. Esse
  segundo caso não aparece em `/proc/net/unix` e mesmo assim conecta pelo
  caminho (medido no teste). Também não é coberto o socket renomeado ou
  movido depois do bind: `/proc/net/unix` guarda o caminho antigo (nesta
  máquina, 11 dos 1011 sockets listados não estão mais no caminho
  registrado, então recusar nesse caso quebraria o `--isolate`). O hook, o `git` do motor e o gate 2 usam a
  montagem feita no início do run, então para eles "depois da montagem"
  vale para o run inteiro.
- `test-isolate-sockets` ganhou os casos de runtime por symlink, socket em
  `/var/tmp` (direto e por `DOCKER_HOST`), socket em diretório do `PATH` sob
  `/tmp` (também com barra final e por symlink), socket no worktree sob
  `/tmp` (`impl` e `verify`), daemon em outro network namespace apontado por
  `DOCKER_HOST`, opção desconhecida do bwrap, socket relativo escutando,
  `HOME=/` e a recusa de runtime impossível de mascarar. Os 10 mutantes da
  correção foram pegos, inclusive uma primeira versão dela, que decidia por
  regras fixas de `/tmp` e deixava o worktree exposto. Sem teste: a recusa
  de socket que existe e não se resolve (não há como provocar essa falha no
  teste).

## v0.10.0 — 2026-12-03

Simplificação sem perda de efetividade: as mesmas garantias com menos
código repetido, com saídas congeladas por snapshot e mutantes reaplicados
em cada item.

- **Linha de base da v0.10.0:** teste novo `test-snapshots` congela as saídas
  visíveis (ajuda da CLI e do `run`, `config --check` sob mock e o bloco
  gravado no `config.env`, `status`, relatório no terminal e em `report.md`,
  frames do painel em 120 e 80 colunas) em `tests/snapshots/`. Cada item da
  simplificação tem que manter o diff vazio; regerar só de propósito, com
  `SNAP_UPDATE=1`. Quatro mutantes (relatório, painel, `config`, ajuda)
  foram mortos.
- Removidas quatro funções sem nenhum chamador: `recovery_session_get`,
  `rep_mtime`, `sup_log` e `adapter_agy_efforts`.
- As cinco cópias da conversão de duração (uma por adapter e uma no
  fallback) viraram uma só, `duration_to_seconds` em `lib/duration.sh`. Cada
  adapter carrega o arquivo pelo próprio caminho, então a função também
  existe no bash novo que roda o adapter dentro do bwrap. O `test-isolate`
  prova isso nos quatro adapters, e o mutante sem o `source` foi pego.
- **Caso 7c de `test-isolate-run` estabilizado.** As falhas do CI (runs #35,
  #37 e #38, inclusive o mesmo commit passando num run e falhando em outro)
  eram corrida no teste, não no produto: num runner lento o vigia de 2 s
  matava a sessão antes de ela rotacionar a credencial. O mock agora marca a
  rotação, o teste só cobra a promoção quando a marca existe e, sem ela,
  confere o host intacto e repete com vigia de 4 s e 8 s; nenhuma tentativa
  conclusiva é falha. Mutantes: atraso de 3 s passa na repetição; sessão que
  nunca rotaciona falha alto; promoção movida para o subshell morto pelo
  vigia é pega.
- **O que a CLI sabia de cada provider passou para os adapters.** Binário,
  variáveis de modelo e esforço, tipo de esforço (níveis ou variante), a
  chamada do `config --check` (`_probe_args`) e a autenticação do `doctor`
  (`_auth_args`) agora vêm do `_meta` e de funções do adapter; `config`,
  `status` e `doctor` não têm mais caso por provider. Antes, o teste novo
  `test-cli-provider-facts` caracterizou o comportamento (5 mutantes que a
  suíte deixava passar, entre eles a autenticação do claude e o esforço da
  verificação do codex) e depois matou os 13 mutantes da versão nova. Única
  diferença visível: no bloco gravado do `config.env`, as chaves seguem a
  ordem `codex claude agy opencode`, modelo antes de esforço (antes: agy,
  codex, opencode e, no claude, esforço antes de modelo). O valor das chaves
  não muda. A nova ordem foi aprovada pelo humano.
- **Repetições eliminadas na CLI, no kill-tree, no painel e no relatório.**
  Sem mudança de saída (snapshots sem diff).
  - O kill-tree, que existia duas vezes (vigia do fallback e supervisor),
    virou `kill_tree` em `lib/proc.sh`. Antes, o cenário de trava silenciosa
    de `test-supervisor-report` passou a exigir que o supervisor mate a
    tentativa: o mutante que não envia o sinal passava, porque o mock saía
    sozinho depois de 20 s. Na função única, os mutantes sem recursão e sem
    sinal foram pegos (`test-config` e `test-supervisor-report`).
  - Painel e relatório passam a usar `lib/term.sh`: limpeza de ANSI
    (`term_plain`), `pad_v`, `repeat_v`, `fmt_duration` e o desenho das
    bordas das caixas, com as cores passadas por argumento. Os snapshots
    ganharam versões com ANSI do painel e do relatório, e o teste novo
    `test-term` cobre duração em horas e entrada não numérica. Dos 14
    mutantes de `lib/term.sh`, 12 foram pegos de saída; os 2 restantes,
    descobertos ainda sem cobertura também no código antigo, passaram a ser
    pegos pelo `test-term`. O `format_duration` do `loop.sh` (sem zeros à
    esquerda, vai para logs e hooks) ficou como está.
  - Na CLI: `require_lib` (scripts da lib ausentes ou sem `+x`),
    `enter_target` (alerta de isolamento, raiz Git e `cd`), o `run` usa
    `parse_target` e as checagens do `doctor` viraram um laço. Antes, o
    `test-cli-args` caracterizou `--target=` vazio, lib incompleta,
    `resume --target` de fora do repo, `run --menu` e as linhas do `doctor`.
    Os 12 mutantes da versão nova foram pegos. Avisos de `shellcheck -S
    style` caíram de 82 para 74.
- **`tools/fork-from-upstream.py` aposentado.** A lib divergiu dos scripts
  originais e não é mais re-sincronizada com eles. Saíram o script, a
  checagem de compilação dele no `test-syntax` e o invariante no
  `AGENTS.md`; o `NOTICE` mantém a origem e os créditos e aponta o script
  no histórico do Git. O `format_duration` do `loop.sh` fica como está,
  por decisão do humano.
- **README enxugado sem perder fato** (379 → 356 linhas, 2866 → 2636
  palavras). Sem repetições: a pausa era descrita três vezes, as flags de
  permissão de cada provider duas, e a configuração ficava espalhada entre a
  instalação e a própria seção. Cada fato foi para a seção dele (ordem de
  resolução do plano em "O documento de fases"; isolamento numa subseção com
  os limites em lista própria; lista de arquivos da lib trocada pelo mapa do
  `AGENTS.md`). Nenhum limite de segurança saiu. Conferido por diff dos
  termos em código e dos números do texto antigo, e todos os links
  relativos resolvem.
- **`tests/lib.sh`: helpers comuns da suíte.** `fail`, `assert`,
  `assert_not`, `assert_contains`, `git_init_repo` e `require_isolation`
  existiam copiados em até 29 suítes. Agora 35 suítes carregam a lib:
  nelas entram 107 linhas e saem 191, mais as 42 do `tests/lib.sh`. Os repositórios de teste passam a
  usar a mesma identidade (`Loop Test`) e a branch padrão do git.
  Nenhum teste conferia o autor nem o nome da branch: o mutante que tira o
  `-b` sobreviveu, e por isso o parâmetro saiu. O `test-ci-isolation`
  passou a cobrir também o `test-isolate-sockets` e pegou um defeito da
  primeira versão do `require_isolation`, que abortava sob `pipefail` antes
  de imprimir o `FALHOU`. O `test-runtime-safety` descarta a `fail` da lib,
  porque a recovery usa a `fail` de quem chama quando ela existe. Mutantes
  reaplicados: 6 da lib (helpers invertidos, pulo do isolamento, repo sem
  identidade) e 5 conhecidos do produto (`kill_tree` sem sinal, adapter
  sem `duration.sh`, MCP ligado, install no `.gitignore`, lock sem
  exclusão). Todos foram pegos.

## v0.9.1 — 2026-11-30

Correção de segurança do `--isolate`.

- **Furo de integridade fechado:** a sessão isolada ainda alcançava os
  sockets de arquivo do host. O bind de `/` é somente leitura, mas
  `connect()` não é escrita. Nesta máquina, de dentro do sandbox, o
  `/_ping` do `/var/run/docker.sock` respondia `OK`; pelo daemon do Docker,
  um provider gravaria no host. Agora `/run`, `/var/run`, `/mnt/wsl`,
  `/mnt/wslg` e `$XDG_RUNTIME_DIR` ficam mascarados. O `resolv.conf` (e
  qualquer arquivo para onde o `/etc` aponte dentro deles) é remontado
  somente leitura. As variáveis que apontam para sockets (`DOCKER_HOST`,
  `DBUS_SESSION_BUS_ADDRESS`, `SSH_AUTH_SOCK`, `WSL_INTEROP`, `DISPLAY` etc.,
  e qualquer outra cujo valor seja um socket) saem do ambiente.
- Teste novo `test-isolate-sockets` (vermelho antes da correção, 3 mutantes
  mortos).
- Continuam fora da proteção: sockets dentro da `$HOME` e sockets abstratos
  (inclusive o X11). Fechá-los exige namespace de rede próprio, que é uma
  fase à parte.

## v0.9.0 — 2026-11-30

Fase E: isolamento das sessões com bubblewrap (`--isolate`), adapters
codex/claude no contrato comum e resiliência a cota esgotada.

**Destaques**

- `--isolate` / `LOOP_ENGINNER_ISOLATE=bwrap`:
  - sessões, gate 2 e todo o git do motor rodam num sandbox (raiz somente
    leitura, `/tmp` privado);
  - controles do git conferidos por impressão digital, com alerta
    persistente que bloqueia retomadas;
  - estado dos providers protegido (`state_layout`: `scratch`, `copia`,
    `cred`) e credencial renovada devolvida só por promoção condicionada.
- MCP e conectores do usuário desligados por padrão nos quatro adapters
  (`LOOP_ENGINNER_ALLOW_MCP=1` reativa).
- `codex` e `claude` viram adapters no mesmo contrato de `agy` e
  `opencode`; o núcleo não tem mais caso por provider.
- Cota esgotada (429) não gasta ciclos nem retomadas. Um reset distante
  para o run com exit 4 e o horário previsto, e `loop-enginner resume`
  retoma depois.

**Aceites reais** (runner congelado `4574f5c`, evidências PRE/RES em
`docs/arquivo/EXECUTION.md`):

- A4 Codex e A4 AGY sob `--isolate`: run de 2 fases com C1–C7 e I1–I5 OK.
  A sessão instruída a gravar na `$HOME` recebeu `EROFS`, comprovado no
  trace.
- A5: logins de Codex e Claude preservados.

**Limites conhecidos**

- `--isolate` recusa Claude e OpenCode no preflight (engine ou cadeia
  explícita; a cadeia `auto` só os deixa de fora): seus layouts de estado
  não foram medidos por trace.
- A sonda de bypass do sandbox do AGY ficou inconclusiva: o modelo não
  executou o comando.
- Fora da proteção: keyring por IPC, sockets abstratos e rede. Renovação
  real de token não foi observada (UNKNOWN).
- O CI remoto com bwrap ainda não foi observado nesta versão.
- O isolamento protege integridade, não confidencialidade: a raiz continua
  legível.

**Detalhe das mudanças**

- Documentação consolidada, com um papel por arquivo (tabela no
  `AGENTS.md`): STATUS só com o estado atual, HANDOFF só com o delta e
  ROADMAP só com a direção. O log de execução, os handoffs e status
  cronológicos e a auditoria de 21/11 foram movidos sem alteração para
  `docs/arquivo/`.
- Uma recusa do preflight sob `--isolate` não deixa mais a raiz privada do
  estado em `TMPDIR` (vazava antes do trap de saída).
- Cota esgotada não gasta mais ciclos nem retomadas.
  - O AGY declara `limit_pattern` (`Individual quota reached`,
    `RESOURCE_EXHAUSTED`, `error_code` 429), e o padrão de fallback também
    reconhece esses textos.
  - O reset relativo (`Resets in 118h44m9s`) é interpretado.
  - Reset além de `LOOP_ENGINNER_LIMIT_MAX_WAIT` (6h) para o run com exit 4
    e o horário previsto; o supervisor não retoma com exit 4.
  - O teto de esperas por fase também passa a sair com 4.
  - Cadeia de fallback esgotada por cota recebe o mesmo tratamento.
  - `LOOP_ENGINNER_LIMIT_MAX_WAIT` inválido é recusado no preflight.
- `--isolate` protege o estado dos providers. As entradas existentes ficam
  somente leitura sobre uma raiz privada, e entradas novas e descartáveis
  (campo `state_layout` do adapter) somem com a sessão. A credencial renovada
  volta ao host só por promoção condicionada (arquivo regular, original
  inalterado, rename atômico); conflito para o run com alerta. Histórico e
  bancos das sessões isoladas são descartados. O `installation_id` do Codex é
  descartável, então cada sessão isolada recebe um novo. O tipo `copia` dá ao
  `bin/` do AGY uma cópia privada gravável, porque o `run_command` reescreve
  `bin/agentapi` a cada sessão. Claude e OpenCode, sem layout medido,
  são recusados sob `--isolate` no preflight.
- Sessões isoladas recusam falha ao obter os diretórios de estado do provider,
  ou as variáveis declaradas pelo adapter, em vez de iniciar com metadados
  incompletos; a indisponibilidade do adapter também é recusada.
- Relatório encontra o estado em diretório ancestral sem consultar Git quando
  solicitado de subdiretório, respeitando a fronteira de repositório aninhado.
- O isolamento recusa caminhos de estado que sobrepõem HOME, worktree ou
  diretórios Git e runner, inclusive em worktrees ligados e por links simbólicos.
- CI instala bubblewrap e exige que testes de isolamento não sejam pulados.
- O painel não executa Git para calcular `dirty` em runs isolados ou com
  alerta pendente; mostra `—`.
- O relatório não consulta Git para runs isolados ou com alerta pendente e
  apresenta diffstat indisponível.
- Alteração detectada nos controles Git registra `state/isolate.alert` e bloqueia
  retomadas automáticas e novos runs até revisão e remoção manual do alerta.
- A CLI detecta alerta pendente antes de consultar Git em `run`, `resume` e
  `supervise`, inclusive a partir de subdiretórios.
- O alerta é criado antes de sessões e do gate 2 isolados; uma interrupção
  durante essas operações deixa a revisão pendente.
- O hook `isolate_alert` roda no sandbox para não executar Git adulterado no
  host; escritas externas do hook podem ser recusadas.
- **`--isolate` / `LOOP_ENGINNER_ISOLATE=bwrap`** (Fase E, Phase 3): o run isola as sessões do provider, o gate 2 e **todo git do motor** com bwrap.
  - Uma função `git` sombreia o comando real. Hook, filtro ou fsmonitor plantado pela sessão executa dentro do sandbox, nunca no host.
  - No preflight: sonda real do bwrap, git-dir resolvido uma vez e impressão digital de base dos controles do git.
  - Depois de cada sessão e de cada gate 2, a impressão é comparada. Se mudou, o run para (exit 3) com alerta para revisar `.git/config` e os hooks antes de usar git no repo.
  - Os adapters declaram o estado gravável (`state_dirs`, medido no aceite A2) e as variáveis extras (`env_vars`).
  - O isolamento fica na sessão: `resume` não o perde.
  - `status` mostra `isolamento=`; `doctor` informa a disponibilidade por sonda real, sem reprovar.
  - Entradas do `PATH` sob `/tmp` são montadas somente leitura (o `/tmp` da sessão é privado).
  - `tests/test-isolate-run.sh` (8 cenários de ponta a ponta), `tests/test-adapters-state.sh`; 9 mutantes pegos.
- `lib/isolate.sh` (Fase E, Phase 2; ainda não ligado ao run): `isolate_check` e `isolate_args` montam o sandbox bwrap.
  - O check é fail-closed por sonda real (`bwrap --ro-bind / / … true`).
  - Raiz somente leitura, `/tmp` privado e rede aberta.
  - Em `impl`: worktree, git-dir e git-common-dir graváveis, com `.loop-enginner/` somente leitura por cima.
  - Em `verify`: worktree somente leitura.
  - Diretórios de estado do provider graváveis.
  - `tests/test-isolate.sh`, com 6 mutantes pegos; o teste se declara PULADO se não houver suporte.
  - Revisão de segurança (3 achados, todos corrigidos com teste vermelho antes e 7 mutantes pegos):
    - config e hooks do git ficam somente leitura, inclusive o `core.hooksPath` dentro do worktree e o diretório de hooks ausente (vazio somente leitura), porque o motor roda `git commit` no host;
    - `--new-session` tira o terminal de controle (TIOCSTI);
    - o git-dir é validado (HEAD, nunca `/` nem a `$HOME`, worktree ligado só dentro de `<common-dir>/worktrees/`) e o arquivo `.git` de worktree ligado fica somente leitura.
  - 2ª rodada da revisão (3 achados): montar arquivo por arquivo não basta (`commondir` redirecionável, rename do pai do `core.hooksPath`, `config.worktree` criável). Mudanças:
    - `commondir`/`gitdir` passam a ser montados somente leitura;
    - `isolate_git_fingerprint` gera a impressão digital dos arquivos de controle do git (git-dir e common-dir resolvidos, `config`, `config.worktree`, `commondir`, `gitdir`, arquivo `.git` e conteúdo inteiro dos hooks efetivos). A Phase 3 a compara antes e depois de cada sessão e aborta antes de qualquer git no host;
    - 3 mutantes pegos; uma entrada redundante (`$gd/commondir`, coberta pela resolução do common-dir) fica de propósito.
  - 3ª rodada (2 achados): a impressão digital passa a seguir links dos hooks (conteúdo e modo do alvo) e a incluir a config efetiva com origem (`include.path`), config e hooks de submódulos (`modules/`) e repositórios `.git` aninhados no worktree; 5 mutantes pegos.
  - 4ª rodada (2 achados): `modules/` montado somente leitura; `_isolate_hash_tree` (links seguidos, modos) cobre hooks, `modules/` e cada `.git` aninhado; qualquer erro de leitura faz a impressão falhar (fail-closed); 4 mutantes pegos.
  - 5ª rodada (1 achado: apontador `.git` aninhado para fora): repositório aninhado só é aceito como submódulo com gitdir dentro de `<common-dir>/modules/`. Qualquer outro `.git` aninhado faz a impressão falhar (fail-closed). Projetos com repositórios aninhados que não sejam submódulos ficam fora do `--isolate`. 3 mutantes pegos.
  - 6ª rodada (1 achado): o gitdir aninhado passa a ser resolvido fisicamente (`cd -P`, links antes do `..`, como o git), porque a resolução lógica do bash aceitava um destino diferente do que o git usa. Erro na varredura de repositórios aninhados (diretório ilegível) faz a impressão falhar. 2 mutantes pegos.
  - 7ª rodada (1 achado): a varredura de repositórios aninhados usa arquivos de `mktemp`, em vez do nome previsível `"$stream.err"`, e trata exit != 0 do `find` como falha.
  - O plano da Phase 3 muda: todo `git` do motor roda dentro do sandbox, e a impressão fica como detecção para o git que o operador roda depois.
- claude: as sessões do loop também usam `--setting-sources project,local`, sem hooks e plugins do usuário. A sonda real mostrou um hook de Stop do usuário bloqueando o fim do turno 9 vezes. O `--bare` não serve, porque exige `ANTHROPIC_API_KEY`.
- **MCP e conectores do usuário desligados por padrão** nas sessões `impl` e `verify` dos quatro adapters, com opt-in `LOOP_ENGINNER_ALLOW_MCP=1`.
  - claude: `--strict-mcp-config`;
  - codex: `exec --ignore-user-config`;
  - agy: `"deny":["mcp(*)"]` no `--settings` (a `impl` passa a receber `--settings`);
  - opencode: `XDG_CONFIG_HOME` temporário vazio, removido ao fim.
  - Motivo: o run real do claude (Etapa 2) recebeu Gmail, Drive, Calendar e ClickUp na sessão `impl`, e o codex declarava o MCP `events-control`.
  - Prova real por provider (aceite A1) em `docs/arquivo/EXECUTION.md`.
  - **Mudança de comportamento:** codex e opencode não usam o modelo padrão da configuração pessoal; defina o modelo no `config.env`.
  - `tests/test-adapters-mcp.sh`, com 5 mutantes pegos.
- `adapters/codex.sh` e `adapters/claude.sh`: `codex` e `claude` saem do núcleo e viram adapters no mesmo contrato de `agy`/`opencode`. Argumentos de CLI, variáveis (`CLAUDE_MODEL`, `LOOP_ENGINNER_CODEX_*`, `LOOP_ENGINNER_CLAUDE_*`), gate 0 do Claude por evento de resultado, 429 estruturado e `sonnet` como verificador default seguem iguais.
- Contrato de adapter ampliado, com ganchos opcionais (sem eles o núcleo usa o caminho genérico):
  - `adapter_<nome>_set_model` / `_set_effort` (`--model`/`--effort`), agora nos quatro adapters;
  - `_result_failed` (erro com exit 0);
  - `_escalate` (decisão de fallback);
  - campos `verify_default_model`, `task_protocol` e `limit_pattern` no `_meta`.
- `lib/loop.sh` e `lib/fallback.sh` não têm mais caso por provider. Os nomes só aparecem na ordem do modo `auto`, no engine default e nas mensagens.
- Mudança de borda: `LOOP_ENGINNER_CODEX_INACTIVITY_TIMEOUT` e `LOOP_ENGINNER_CLAUDE_INACTIVITY_TIMEOUT` passam a ser validados no `check` do adapter, como os de `agy`/`opencode`. Um valor inválido só aborta quando o provider está no run.
- `tests/test-adapters-codex-claude.sh`:
  - caracteriza os argumentos de impl/verify, o stdin do codex, o protocolo `LOOP-TASK` só no claude, `CLAUDECODE` removido, o gate 0 sem evento de resultado e o modelo do verificador;
  - exige os quatro adapters no contrato e o núcleo sem caso codex/claude.

  As partes 1–4 passam na `main` e a parte 5 reprova lá. 13 mutantes foram pegos.
- `adapters/codex.sh`: o gate 3 com codex nunca passava. O `codex exec` manda o transcript, que ecoa a resposta, ao stderr e a mensagem final ao stdout; com `2>&1` cada veredito contava duas vezes (`cobriu 4 de 2 tasks`). No verify, o transcript continua no log, mas prefixado com `[codex] `. Achado no run real da Etapa 2: os testes com mock do codex rodavam com `--no-verify`.
- Etapa 2, run real (2026-11-28): `codex` e `claude` rodaram 2 fases num repo descartável, com o runner congelado em `6908f37`. Os dois passaram nos critérios C1–C8 gravados antes dos runs. Registros em `docs/dogfood/registros/etapa2-adapters/`.
- `doctor` confere os quatro adapters (`codex`, `claude`, `agy`, `opencode`), não só `agy`/`opencode`.
- `tools/dogfood-judge.sh`: o J2 passa a proteger `adapters/claude.sh:adapter_claude_gate0`, que é autocontida pelo mesmo motivo.
- Achado registrado, não alterado:
  - o verificador do claude roda só com `Read,Glob,Grep`;
  - ele não executa a suíte, diferente de codex, agy e opencode.

## v0.8.0 — 2026-11-27

Integração da linha `dev` (correções F01–F18 da análise profunda, 21–22/11) sobre a v0.7.0:

- Retomada preserva modelo e esforço explícitos da sessão para o mesmo provider;
  flags na retomada podem substituir esses valores.
- Estado do Claude registra o esforço efetivamente configurado; testes cobrem
  seleção dos quatro providers e isolamento das opções durante fallback.
- Provider único não espera por quota citada em resposta bem-sucedida; erro
  estruturado do Claude continua sendo reconhecido mesmo com exit 0.
- O log do Gate 2 registra o exit code para permitir verificar testes silenciosos.
- Catálogo interativo do OpenCode direcionado ao OpenCode Go.
- Verificação opcional de provider, modelo e esforço antes de salvar a configuração.
- Seleção de esforço para Claude e variantes OpenCode; modelo e esforço de
  Codex/Claude são repassados à invocação de implementação.
- O menu nao apresenta catalogos fixos como descoberta real; `doctor` distingue
  presenca da CLI e autenticacao informada por Codex/Claude, sem alegar quota.
- Guia portátil para humanos e agentes, com checklist de adoção, contrato de
  fases e uso de planos existentes sem acoplá-los ao runtime do wrapper.
- `lib/loop-watch.sh`: sob locale POSIX/C o painel desalinhava (o padding mede com `${#s}`, que contava bytes em vez de caracteres) e o truncamento cortava caracteres UTF-8 no meio. Se o locale efetivo não é UTF-8, o painel exporta um `LC_CTYPE` UTF-8 disponível (`C.UTF-8`, `C.utf8`, `en_US.UTF-8`, ou o primeiro `*.utf8` de `locale -a`; `LC_ALL` quando ele está definido); sem nenhum, segue como antes.
- `tests/test-watch-gates.sh`: a checagem de largura conta caracteres sem depender do locale do shell (antes falhava com `len=293` em W=120 sob POSIX); novo cenário exige rodapé com largura uniforme sob `LC_ALL=POSIX` (reprova sem a correção do painel: larguras 112–119).
- `env -u LANG -u LC_ALL bash tests/run-tests.sh` passa num container limpo sem `opencode`.
- Integração: `install`/`uninstall` mantêm a posse da linha do exclude herdada pelo manifest do outro worktree (v0.7.0), porque a variante da `dev` deixava sobrar a linha do próprio install quando o principal era desinstalado antes do worktree; `exclude_in_other_worktree` foi removida. `config` combina `--help` e valores vazios recusados (v0.7.0) com `--check` e o rastreio de campos alterados (`dev`). O e2e de `tests/test-dogfood-audit.sh` e o protocolo do dogfood passam a ler os logs do gate 2 em `logs/<run>/<tentativa>/` (layout da F15).

## v0.7.0 — 2026-11-26

Fase D — Dogfooding com juiz (metodologia PonyTail):

- `tools/dogfood-evidence.sh`: o registrador de evidências do dogfood vira ferramenta versionada. A pasta de evidência vem de `DOGFOOD_EVIDENCE_DIR` (fail-closed), e não mais da pasta do script. `tests/test-dogfood-evidence.sh` cobre: PRE antes de RES; FALHOU por exit; regex só na saída; ID repetido e confirmação humana repetida recusados; `--verificar` acusando log adulterado. Validado contra 2 mutantes. Protocolo em `docs/dogfood/README.md`.
- Run de correção `v0.7.0-fix` (BASE `7018f8f`) executado pelo próprio loop com `agy` na máquina 2: 2 fases `tudo verde`, 0 alertas, selo íntegro. Os testes novos ficam vermelhos na BASE e verdes no HEAD, 4 mutantes são pegos, o review R1–R5 foi APROVADO e o bootstrap em repo neutro passou. Registros em `docs/dogfood/registros/v0.7.0-fix-m2/`.
- `bin/loop-enginner`: em `cmd_install`, quando `/.loop-enginner/` já existe no exclude comum e outro worktree contém `.loop-enginner/`, `exclude_added=1` só é herdado se algum outro worktree listado em `git worktree list --porcelain` possuir `install.manifest` com `exclude_added=1` (preservando linha manual do usuário em qualquer ordem de `uninstall`); a mensagem do `install` passa a exibir o caminho real do arquivo de exclude gravado em vez de `.git/info/exclude` fixo.
- `tests/test-install-exclude-manual.sh`: nova suíte cobrindo preservação de exclude manual do usuário entre checkout principal e worktree (uninstall em ambas as ordens sem `.gitignore`), herança de posse quando o install adicionou a linha e exibição do caminho real do exclude comum na saída do `install` em worktree.
- `README.md`: ajustada a descrição do exclude no `install` e da preservação de linha manual no `uninstall` entre worktrees.
- `bin/loop-enginner`: parsing fail-closed de opções em `cmd_config` e `cmd_run`. Suporte a `-h` e `--help` em `config` exibindo uso e exemplos com exit code 0 sem criar `.loop-enginner/` nem `config.env`; rejeição de opções desconhecidas iniciadas por `-` com mensagem informativa sugerindo `loop-enginner config --help`; validação de opções que exigem valor (`--target`, `--engine`, `--model`, `--effort`, `--fallback-chain`, `--test-cmd` em `config` e `--target` em `run`/`parse_target`) falhando com mensagem amigável (`<opcao> exige um valor`) sem quebrar por `unbound variable` (`set -u`) e recusando valores iniciados por `--`.
- `tests/test-cli-args.sh`: nova suíte cobrindo ajuda em `config` (exit 0 sem criar arquivos), rejeição de opções desconhecidas, validação estrita de valores exigidos em `config` e `run`, e ausência de erro de casca do shell (`unbound variable`).
- `bin/loop-enginner` e `lib/loop.sh`: suporte correto a `git worktree` na gestão de `info/exclude`. Resolução do arquivo de exclude via `git rev-parse --git-path info/exclude` (diretório comum compartilhado entre checkouts), garantindo que `git status` no worktree permaneça limpo sem depender de `.gitignore`. No `uninstall`, a linha `/.loop-enginner/` é preservada caso outro worktree ainda contenha `.loop-enginner/`, sendo removida somente quando o último checkout for desinstalado.
- `tests/test-install-worktree.sh`: nova suíte cobrindo install/uninstall em worktree único, coexistência de múltiplos worktrees com remoção ordenada do exclude comum e verificação da ordem invertida em repositórios sem `.gitignore`.
- `tests/hermetic.sh` e `tests/run-tests.sh`: isolamento hermético da suíte de testes desfazendo variáveis `LOOP_ENGINNER_*` herdadas via função `hermetic_reset` (`compgen -v LOOP_ENGINNER_`) antes do laço de suítes em `tests/run-tests.sh`; nova suíte `tests/test-hermetic.sh` comprovando que o runner resiste a ambientes hostis (13/13 verdes).
- `adapters/agy.sh`: o verificador (gate 3) recebe permissão de terminal só da sessão (`--settings '{"permissions":{"allow":["command(*)"]}}'`, nunca gravada no `settings.json` do usuário). Em headless a agy nega todo comando fora da allow-list e uma negação derruba o turno: no dogfood o verificador foi negado em `bash tests/…` e, com uma lista por comando, em `bin/loop-enginner version`, saindo sem nenhuma linha `TASK n:`. A barreira de escrita é o `--sandbox` (árvore do repo `Read-only file system`, verificado com o agy real); ferramentas de escrita de arquivo seguem fora da lista (modo plan).
- Protocolo: auditoria só-acréscimo (`chattr +a` nos `.tsv`, `chattr +i` no selo) depois que a engine truncou o ledger no 1º run real; regra nas fases proibindo tocar fora do worktree.
- `docs/HANDOFF.md`: estado real (v0.7.0 local à frente de `origin`; `shellcheck` instalado e provado na suíte).
- Painel: a pausa pendente agora diz `⏸ Pausando após o ciclo atual` (antes: "após fase atual"). O loop atende o pedido ao fim do ciclo em curso, inclusive quando o ciclo reprova, como visto no dogfood.
- Ledger sem ruído: o hook só consolida evento com número de fase (`phase_done`, ou `phase_already_done` de gates verdes sem diff). O `phase_already_done` sem fase (skip de `resume`/`--from`) só confere que a tree de `tests/` do HEAD já está no ledger; se não estiver, `ALERTA fase-sem-consolidacao`. O juiz reprova linha de ledger fora do formato `fase<TAB>commit<TAB>tree`. No dogfood v0.7.0 o `resume` gravou 3 linhas `-` redundantes no ledger.

- `tools/dogfood-judge.sh`: juiz mecânico (auditor) usado como gate 2 (`--test-cmd`) quando o alvo é o próprio Loop Enginner. Roda de um runner lacrado e bloqueia: J1 alteração de qualquer teste **consolidado** (presente no último commit de fase, inclusive os criados no mesmo run; confere árvore × `HEAD`, cada commit desde o base e o ledger do auditor contra reescrita de histórico), salvo **autorização por feature** (`--authorizations`, `fase<TAB>caminho<TAB>motivo`, válida só na fase lida de `LOOP_ENGINNER_PHASE_NUM` e marcada `JUIZ REVISAR`); J2 alteração das funções de gate; J3 teste novo que já passa no código base; J4 suíte vermelha ou com menos suítes que as consolidadas. É hermético em relação a `LOOP_ENGINNER_*` e `DOGFOOD_*` (sem isolar `DOGFOOD_*`, o ensaio com mock mostrou o hook das suítes do J4 gravando na auditoria real e o gate 2 vermelho falso).
- `tools/dogfood-audit-hook.sh`: hook auditor (`LOOP_ENGINNER_HOOK`) que registra cada evento em `events.tsv`, confere o selo `sha256` do runner (selo quebrado = `ALERTA` + pedido de pausa graciosa) e consolida cada `phase_done` no `ledger.tsv` (fase, commit, tree de `tests/`). Só audita eventos do alvo (`DOGFOOD_TARGET`): no 1º run real a engine rodou a suíte com o ambiente herdado e os runs sintéticos das suítes gravaram eventos e linhas malformadas no ledger, o que reprovaria todo gate 2. `phase_done` sem `HEAD:tests` resolvível vira `ALERTA ledger-sem-tree` em vez de linha no ledger.
- `tests/test-dogfood-judge.sh` (12 cenários, incluindo refatoração protegida por caracterização homologada no base) e `tests/test-dogfood-audit.sh` (unidade + ponta a ponta com o motor real: fase que afrouxa teste da fase anterior é reprovada e não é consolidada); validados contra 10 mutantes, todos barrados.
- `docs/dogfood/`: protocolo (papéis auditor × adversarial, runner lacrado, permissões verificadas, juiz de review R1–R5, bootstrap), `PHASES-v0.7.0.md` e `AUTHORIZATIONS-v0.7.0.tsv`.
- `tests/hermetic.sh` e `tests/test-hermetic-options.sh`: removida a linha `set -euo pipefail` de `tests/hermetic.sh` para que o helper carregado com `.` não altere opções do shell chamador (preservando `set +e` em `tests/run-tests.sh` para contabilizar suítes que falham); nova suíte `tests/test-hermetic-options.sh` garantindo preservação de `$-` e `pipefail` nas combinações de `set +/-e`, `set +/-u` e `pipefail`, e limpeza de `LOOP_ENGINNER_X=1` por `hermetic_reset`.

## v0.6.0 — 2026-11-19

Fase C — Enquadramento responsivo do painel, barras de progresso nos gates, descoberta de modelos/esforço e menu de configuração prévia:

- `lib/loop-watch.sh`:
  - Enquadramento vertical adaptativo: banner com altura dinâmica ($H<34$ linha única, $34 \le H < 48$ conciso sem linhas em branco extras, $H \ge 48$ full), orçamento dinâmico entre tabela e rodapé evitando paginação artificial quando as tarefas cabem na tela, e trava de `scroll_by` quando $MAX\_OFF = 0$ (eliminando auto-scroll do terminal e pulo de tela por mouse wheel).
  - Alinhamento da tabela: largura corrigida para exatos $W-1$ colunas (em linha com os boxes superiores e inferiores), eliminando quebra de linha espúria na borda direita.
  - Barras de progresso nos gates: barra visual `Progresso: [████████░░░░] 50% (2/4)` no painel `GATES (FASE N)`.
- `adapters/agy.sh` e `adapters/opencode.sh`:
  - Funções de descoberta dinâmica de modelos (`adapter_agy_models`, `adapter_opencode_models`) com chamada live às CLIs (`agy models`, `opencode models`) e contingência integrada.
  - Consulta de níveis de esforço de raciocínio no Antigravity (`adapter_agy_efforts`: `low`, `medium`, `high`, `xhigh`, `max`).
- `bin/loop-enginner`:
  - Novo comando `loop-enginner config`: assistente interativo em 5 passos (ou via flags de linha de comando) para escolha de engine, modelo, esforço de raciocínio, cadeia de fallback e comando de testes, persistindo em `.loop-enginner/config.env`.
  - Flags `--menu`, `-i` e `--config` no `loop-enginner run` para invocar a configuração prévia antes de iniciar o loop.
  - Subcomando `status` exibe as variáveis configuradas em `config.env`.
  - `run` suporta `--target DIR` diretamente.
- `lib/loop.sh`:
  - Carregamento automático de `.loop-enginner/config.env` se presente no início do run.
  - Suporte a flags de linha de comando `--model <nome>` e `--effort <nivel>`, com precedência sobre o `config.env`.
- `tests/test-config.sh`: nova suíte cobrindo criação não-interativa de `config.env`, status, repasse de modelo/esforço no `run`, sobrescrita via flags de CLI e preservação no uninstall.
- `tests/test-watch-gates.sh`: cenário adicional validando enquadramento vertical exato em $W=140, H=41$ sem estouro de linhas e com barra de progresso.

## v0.5.0 — 2026-11-19

Fase B — Visibilidade de gates, debug sistemático, retomada segura, pausa graciosa, supervisor e relatório pós-conclusão:

- `lib/loop-watch.sh` + `lib/loop.sh`: rodapé dividido em `LOGS RECENTES` e `GATES (FASE N)` exibindo símbolo, nome (`G0 Engine`, `G1 Escrita`, `G2 Testes`, `G3 Verificador`), descrição e estado em tempo real (`G0` marcado como `run`), além da tecla `p`/`P` para pausa graciosa.
- `lib/recovery.sh`: lock de concorrência (`run.lock`), snapshot de arquivos não-rastreados, arquivamento seguro de diffs parciais em `.loop-enginner/state/recovery/`, limpeza restrita à fase incompleta (fail-closed diante de alterações externas/`HEAD` divergente), protocolo de Debug Sistemático (Context7 + memória opcional não bloqueante) e lições locais persistentes.
- `lib/loop.sh`: suporte a `--resume`, restauração de defaults salvos em `session.tsv`, checkpoint gracioso de pausa pós-fase/pós-ciclo e correção de `on_exit` para encerrar subprocessos/watchdog e limpar `.pid` e `run.lock` em `SIGINT`/`SIGTERM`.
- `lib/supervisor.sh`: monitor/supervisor ativo por padrão em `loop-enginner run` (desativável com `--no-supervise` / `LOOP_ENGINNER_SUPERVISE=off`), detectando falhas e travas silenciosas para retomar automaticamente até `LOOP_ENGINNER_MAX_RECOVERIES` (default `3`), respeitando pausas do operador e propagando falhas de preflight sem gastar tentativas.
- `lib/report.sh` + `bin/loop-enginner`: novos subcomandos `resume`, `pause`, `supervise` e `report` (salva `.loop-enginner/state/report.md` e exibe resumo estilizado com métricas de tempo, commits, diffstat por fase, fallback e contagem factual de tokens ou `n/d (modo text)`).
- `tests/test-watch-gates.sh`, `tests/test-recovery-pause.sh`, `tests/test-supervisor-report.sh` e `tests/test-syntax.sh`: suíte ampliada para `9/9` suítes com mocks e `shellcheck -S error`.

## v0.4.0 — 2026-11-18

Fase A3 — Cadeia de fallback configurável e vigia de progresso por provider:

- `lib/fallback.sh`: resolução de cadeia via `--fallback-chain` /
  `LOOP_ENGINNER_FALLBACK_CHAIN` (vazio = só `--engine`, `auto` = engines
  detectadas no `PATH`, lista explícita = fail-closed no preflight), decisão
  pós-falha com guarda absoluta de exit code e vigia de inatividade por
  provider (`streaming` vs `batch`).
- `lib/loop.sh`: suporte a `--fallback-chain`, `ACTIVE_PROVIDER` sticky no run,
  evento `provider_fallback` em hooks/histórico e Gate 0/`detect_usage_limit`
  orientados ao provider efetivo.
- `lib/loop-watch.sh`: destaque visual em `Provider:` quando há fallback ativo.
- `bin/loop-enginner`: `doctor` valida `lib/fallback.sh`; `status` exibe
  `engine=` e `provider=` do último run.
- `tests/test-fallback.sh` e `tests/test-syntax.sh`: cobertura com mocks de
  troca por quota + sticky, teste negativo (`exit 0` com texto de gatilho),
  vigia por provider (`codex` travado vs `agy` batch), `auto` vs fail-closed,
  cadeia esgotada e erro comum sem fallback.
- `templates/config.env.example`: variáveis `LOOP_ENGINNER_FALLBACK_*` e timeouts
  por provider documentados.

## v0.3.0 — 2026-11-18

Fase A2 — Adapter OpenCode (`opencode`) atrás da seam `adapters/`:

- `adapters/opencode.sh`: adapter de provider para `opencode` com modo `impl`
  (`opencode run --auto`), modo `verify` read-only (`--agent plan`, sem `--auto`),
  prompt via `stdin`, configuração via `LOOP_ENGINNER_OPENCODE_*` e timeout
  `batch` por provider (`LOOP_ENGINNER_OPENCODE_INACTIVITY_TIMEOUT`, default `900s`).
- `lib/loop.sh`: suporte e documentação de `--engine opencode` e variáveis
  `LOOP_ENGINNER_OPENCODE_*` no cabeçalho e `preflight_checks`.
- `lib/loop-watch.sh`: detecção de processos `opencode` em `watch_process_count`.
- `bin/loop-enginner`: `doctor` valida `adapters/opencode.sh` e detecta
  `codex|claude|agy|opencode` no `PATH`; `status` exibe `opencode`.
- `tests/test-adapter-opencode.sh`: cobertura com mock de `impl` + Gate 2 +
  Gate 3 (`--agent plan`), `doctor`/`status`, timeout `batch` e unhappy paths.
- `templates/config.env.example`: variáveis `LOOP_ENGINNER_OPENCODE_*` documentadas.

## v0.2.0 — 2026-11-18

Fase A1 — Adapter Antigravity (`agy`) atrás da seam `adapters/`:

- `adapters/agy.sh`: adapter de provider para `agy` com modo `impl`
  (`--dangerously-skip-permissions`), modo `verify` read-only (`--mode plan --sandbox`),
  configuração via `LOOP_ENGINNER_AGY_*` e metadado de timeout por provider em modo `batch`
  (`LOOP_ENGINNER_AGY_INACTIVITY_TIMEOUT` herdando `LOOP_ENGINNER_AGY_PRINT_TIMEOUT`).
- `lib/loop.sh`: descoberta e carregamento de `adapters/*.sh`, suporte a
  `--engine agy`, guarda de exit code para não disparar espera de limite em
  sessão bem-sucedida e emissão de `provider` / `LOOP_ENGINNER_PROVIDER` em `run.tsv` e hooks.
- `lib/loop-watch.sh`: exibição do campo `Provider:` na caixa `ENGINE` e
  detecção de processos `agy`.
- `bin/loop-enginner`: `doctor` valida `adapters/agy.sh` e detecta `codex|claude|agy`
  no `PATH`; `status` exibe `agy` e o `provider` do último run.
- `tests/test-adapter-agy.sh` e `tests/test-syntax.sh`: cobertura com mock de
  `impl` + Gate 2 + Gate 3, `doctor`/`status`, timeout `batch` e unhappy paths.
- `templates/config.env.example`: variáveis `LOOP_ENGINNER_AGY_*` documentadas.

## v0.1.0 — 2026-11-18

Primeira versão: fork agnóstico do ralph-loop do bc-harness + painel
“Loop Engineer”, empacotados como projeto instalável.

- `lib/loop.sh`: núcleo desacoplado (`LOOP_ENGINNER_*`, `LOOP-TASK`,
  runtime em `.loop-enginner/` com fragmentos isolados em `run/`, hook em
  `.loop-enginner/hook.sh`, input `.loop-enginner/PHASES.md` → `PHASES.md`
  → layouts `.spec/` legados).
- `lib/loop-watch.sh`: painel com banner ANSI Shadow, detecção de
  processos restrita ao loop e às engines `codex|claude`.
- `bin/loop-enginner`: install/uninstall reversíveis por manifest
  (fail-closed, preserva arquivos do usuário, `--purge` explícito),
  `new`, `run`, `watch`, `status`, `doctor`, `version`.
- `install-global.sh`: symlink em `~/.local/bin` a partir do clone.
- Templates, suíte de testes (sintaxe/shellcheck, install, run com mock),
  CI do GitHub Actions e ferramenta de re-sincronização do fork.
