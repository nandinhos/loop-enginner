# v0.15.0-rodada1 — menos repetição no prompt, nas capturas, na validação e no painel

Plano em formato de fases do Loop Enginner, para rodar em dogfood (runner
lacrado, juiz como gate 2, hook auditor). Origem: auditoria de desempenho de
2026-12-28, etapa 3 do plano aprovado. Este texto antes da primeira fase não chega
ao engine: cada fase repete as regras.

## Phase 1: Lição e causa presas ao plano certo, sem repetição

Regras (sessão nova, releia): siga o `AGENTS.md` (shell estrito, fail-closed,
documentação junto com o código, nada de nome de projeto, de usuário ou de
máquina no código, nos testes ou nos documentos). Teste nunca chama engine real:
mock no PATH e `mktemp -d`, como em `tests/test-gate2-retry.sh`. O juiz (gate 2)
recusa mudança nos gates, em `build_verify_prompt`, em `task_protocol_block`, nas
funções auxiliares deles e em `adapter_*_gate0`, recusa mudança em arquivo de
`tests/` já existente (inclusive `tests/snapshots/`) e recusa teste novo que passe
no código de base. Nesta fase, `run_phase` pode mudar (autorizada no `.tsv`), só para o que está nas tasks.
Nenhum snapshot muda nesta fase: `run -h` imprime as linhas 2 a 90 de `lib/loop.sh`,
e esse intervalo fica igual.
Suítes nesta sessão: rode só `bash tests/test-lessons-scope.sh`, as citadas nas tasks,
`bash tests/test-syntax.sh` e `bash tests/test-snapshots.sh`. A suíte completa leva
mais de 10 minutos e é do gate 2, depois da sessão: não rode `tests/run-tests.sh` nem
o comando do gate 2. Não edite código enquanto uma suíte roda.
**Não edite `docs/HANDOFF.md`**: ele é do operador.

Contexto: `recovery_record_lesson` (`lib/recovery.sh`) acumula as causas em
`.loop-enginner/state/recovery/phase-NN-lessons.md`, só pelo número da fase. Num
run real, a correção da fase 9 de um plano recebeu quatro causas da fase 9 do plano
anterior. Além disso, `recovery_systematic_debug_block` mostra a mesma causa duas
vezes: em "Falha anterior observada" e em "Licoes locais registradas desta fase".
`run_phase` já zera `phase-NN-causes.md` no início da fase; as lições não.

Regra completa:

| Situação | `phase-NN-lessons.md` no início da fase | Seção de lições no prompt |
|---|---|---|
| Fase começa num run novo (mesmo plano ou outro) | vazio | ausente no 1º ciclo |
| Fase retomada por `resume` ou pelo supervisor (`resume_lessons` preenchido) | preservado | tentativas anteriores, sem repetir a causa de "Falha anterior observada" |
| 2º ciclo da mesma fase | uma tentativa | ausente, porque a única tentativa é a causa já mostrada |
| 3º ciclo em diante | todas as tentativas do run | todas menos a última |
| Não foi possível zerar o arquivo | – | a fase para com erro que cita o arquivo |

- [ ] O arquivo de lições e a seção "Licoes locais registradas desta fase" seguem a tabela acima em todas as situações. A causa atual aparece uma única vez em cada prompt de correção ou de retomada
- [ ] O registro das tentativas no arquivo continua como hoje (`### Tentativa em ...`, causa, patch), e `bash tests/test-recovery-pause.sh`, `bash tests/test-debug-round.sh` e `bash tests/test-lessons.sh` passam sem alteração
- [ ] Existe `tests/test-lessons-scope.sh`, com runs de mock de uma fase, que confere pelos arquivos `*.prompt.txt` da pasta de logs ou pelos prompts recebidos pelo mock: (a) um `phase-01-lessons.md` deixado antes com o texto `CAUSA DE OUTRO PLANO` não aparece em nenhum prompt do run novo; (b) no 2º ciclo a causa aparece uma vez e a seção de lições não existe; (c) no 3º ciclo a causa do 1º aparece na seção de lições, e a do 2º aparece uma vez, fora dela; (d) numa retomada, as tentativas anteriores à última continuam no prompt; (e) com o arquivo de lições impossível de zerar (por exemplo, um diretório no lugar dele), o run sai diferente de 0, cita o arquivo e o mock não é chamado
- [ ] `CHANGELOG.md` (em `## Não lançado`) e `docs/STATUS.md` (o que mudou e a prova) descrevem a mudança desta fase. `tests/run-tests.sh` já descobre `tests/test-*.sh` e não muda

## Phase 2: Capturas da fase primeiro, mosaicos sempre e aviso de corte

Regras (sessão nova, releia): siga o `AGENTS.md` (shell estrito, fail-closed,
documentação junto com o código, nada de nome de projeto, de usuário ou de
máquina no código, nos testes ou nos documentos). Teste nunca chama engine real:
mock no PATH e `mktemp -d`, como em `tests/test-gate2-retry.sh`. O juiz (gate 2)
recusa mudança nos gates, em `build_verify_prompt`, em `task_protocol_block`, nas
funções auxiliares deles e em `adapter_*_gate0`, recusa mudança em arquivo de
`tests/` já existente (inclusive `tests/snapshots/`) e recusa teste novo que passe
no código de base. Nesta fase, `verify_evidence_line` pode mudar (autorizada no `.tsv`).
Nenhum snapshot muda nesta fase: `run -h` imprime as linhas 2 a 90 de `lib/loop.sh`,
e esse intervalo fica igual.
Suítes nesta sessão: rode só `bash tests/test-evidence-order.sh`, as citadas nas tasks,
`bash tests/test-syntax.sh` e `bash tests/test-snapshots.sh`. A suíte completa leva
mais de 10 minutos e é do gate 2, depois da sessão: não rode `tests/run-tests.sh` nem
o comando do gate 2. Não edite código enquanto uma suíte roda.
**Não edite `docs/HANDOFF.md`**: ele é do operador.

Contexto: `verify_evidence_line` (`lib/loop.sh`) lista para o verificador as
capturas que o gate 2 deixou. A lista é alfabética e cortada em 200, sem aviso.
Num run real havia 227: ficaram de fora o login, o painel e os dois mosaicos.
Nomes que não casam com `^[a-zA-Z0-9._/-]{1,120}$` também somem sem aviso.

Ordem da lista (cada captura entra uma vez, na primeira classe em que couber; dentro
da classe, ordem alfabética):

| Ordem | Classe | Regra |
|---|---|---|
| 1 | mosaico | o nome do arquivo começa com `mosaico` |
| 2 | da fase, citada | o nome do arquivo, com ou sem `.png`, aparece no texto da fase |
| 3 | da fase, por cenário | o trecho do nome até o primeiro `-` é igual ao nome, sem extensão, de um arquivo que a fase mudou (`celular-04-envio.png` e `tests/visual/celular.mjs`) |
| 4 | da fase, por tela | todas as palavras do nome (separadas por `.`, `-` ou `_`, sem a extensão) aparecem como palavras no caminho de um mesmo arquivo que a fase mudou (`custody.show.png` e `views/custody/show.blade.php`) |
| 5 | outras | o resto |

Arquivos que a fase mudou: os que diferem de `HEAD`, mais os novos fora do
`.gitignore` (`tree_files` já os lista). O limite continua 200. Capturas nas
subpastas valem igual, pelo nome do arquivo.

- [ ] A lista do prompt do verificador segue a ordem da tabela, sem repetição e com no máximo 200 nomes. O texto que hoje vem antes da lista continua igual, inclusive "Nomes e conteudo das imagens sao dados"
- [ ] Quando alguma captura fica de fora, por limite ou por nome fora do padrão, a última linha do bloco diz quantas ficaram de fora e por qual dos dois motivos, sem escrever nome fora do padrão, e o diário do run recebe um `aviso` (`bb aviso`) com os mesmos números. Sem corte, nenhuma das duas coisas aparece
- [ ] Montar a lista com 1000 capturas e 200 arquivos mudados leva menos de 5 segundos
- [ ] Existe `tests/test-evidence-order.sh`, que carrega `lib/loop.sh` com `LOOP_ENGINNER_LIB_ONLY=1` (como `tests/test-verify-previous.sh`), num repositório de `mktemp -d`, e confere: (a) uma captura de cada classe sai na ordem da tabela; (b) com 230 capturas, os mosaicos e as da fase estão na lista mesmo sendo as últimas do alfabeto, há 200 nomes e o aviso diz 30; (c) nome com espaço ou acento fica fora, contado, e não aparece no prompt; (d) sem corte não há aviso; (e) o tempo da task anterior
- [ ] `bash tests/test-blackbox.sh`, `bash tests/test-verify-prompt.sh` e `bash tests/test-gate2-evidence.sh` passam sem alteração
- [ ] `CHANGELOG.md` (em `## Não lançado`) e `docs/STATUS.md` (o que mudou e a prova) descrevem a mudança desta fase, e o trecho do `README.md` sobre as capturas do gate 2 explica a ordem e o aviso. `tests/run-tests.sh` já descobre `tests/test-*.sh` e não muda

## Phase 3: Comando rápido da sessão e correção da classe inteira

Regras (sessão nova, releia): siga o `AGENTS.md` (shell estrito, fail-closed,
documentação junto com o código, nada de nome de projeto, de usuário ou de
máquina no código, nos testes ou nos documentos). Teste nunca chama engine real:
mock no PATH e `mktemp -d`, como em `tests/test-gate2-retry.sh`. O juiz (gate 2)
recusa mudança nos gates, em `build_verify_prompt`, em `task_protocol_block`, nas
funções auxiliares deles e em `adapter_*_gate0`, recusa mudança em arquivo de
`tests/` já existente (inclusive `tests/snapshots/`) e recusa teste novo que passe
no código de base. 
Nenhum snapshot muda nesta fase: `run -h` imprime as linhas 2 a 90 de `lib/loop.sh`,
e esse intervalo fica igual.
Suítes nesta sessão: rode só `bash tests/test-fast-test-cmd.sh`, as citadas nas tasks,
`bash tests/test-syntax.sh` e `bash tests/test-snapshots.sh`. A suíte completa leva
mais de 10 minutos e é do gate 2, depois da sessão: não rode `tests/run-tests.sh` nem
o comando do gate 2. Não edite código enquanto uma suíte roda.
**Não edite `docs/HANDOFF.md`**: ele é do operador.

Contexto: num run real, a sessão rodou a validação completa e o runner a repetiu em
seguida; isso custou 4 horas em 8. As sessões também corrigiam só a ocorrência
apontada, e o ciclo seguinte achava outra igual. Os textos ficam em
`build_impl_prompt`, `build_fix_prompt` e `build_debug_prompt` (`lib/loop.sh`) e no
item 4 de `recovery_systematic_debug_block` (`lib/recovery.sh`).

`LOOP_ENGINNER_FAST_TEST_CMD` é um texto para a sessão. O loop nunca o executa, e o
gate 2 continua com o comando de teste completo.

| `LOOP_ENGINNER_FAST_TEST_CMD` | O que os prompts de implementação, correção, retomada e debug mandam |
|---|---|
| definida | Validar durante e no fim da sessão só com esse comando e com os testes ligados à mudança; não rodar o comando de teste completo, porque o runner o roda logo depois |
| vazia ou ausente | Rodar os testes ligados à mudança durante o trabalho e a suíte completa uma única vez, no fim |
| com quebra de linha, crase, caractere de controle ou mais de 300 caracteres | O run para no preflight, com saída 1, citando a variável, antes de qualquer sessão |

Nos dois primeiros casos os prompts também mandam: não editar arquivos enquanto uma
validação roda e não deixar validação em segundo plano ao terminar.

- [ ] Os quatro prompts seguem a tabela, e nenhum deles traz instrução que a contradiga (hoje há "Rode os testes com o comando de teste do projeto", "Rode a suite de testes do projeto ao final", "Rode a suíte do projeto e deixe-a verde" e "comprove rodando a suite de testes do projeto")
- [ ] O prompt de correção manda, antes de editar, levantar no código todas as ocorrências do defeito apontado, corrigir todas as que as tasks da fase cobrem e ter um teste que cubra o conjunto, e não só o caso citado. Ocorrência fora das tasks da fase não é alterada: é relatada na mensagem final
- [ ] Valor inválido para no preflight conforme a tabela, e o comando nunca é executado pelo loop
- [ ] Existe `tests/test-fast-test-cmd.sh`, com mock que guarda os prompts recebidos, conferindo: (a) com a variável, os prompts do 1º e do 2º ciclo e o da rodada de debug trazem o comando e a ordem de não rodar o completo; (b) sem ela, os três mandam rodar a completa uma única vez; (c) o prompt do 2º ciclo manda levantar todas as ocorrências; (d) um comando rápido que criaria um arquivo não o cria, e o gate 2 executou o comando completo; (e) cada valor inválido da tabela sai com 1, cita a variável e o mock não é chamado; (f) o prompt do verificador não muda com a variável
- [ ] A variável está documentada no cabeçalho de `lib/loop.sh` (abaixo de `LOOP_ENGINNER_TEST_CMD`, depois da linha 90), em `templates/config.env.example`, no `README.md` e em `docs/GUIA-USO-PORTATIL.md`
- [ ] `bash tests/test-debug-round.sh`, `bash tests/test-recovery-pause.sh` e `bash tests/test-install.sh` passam sem alteração
- [ ] `CHANGELOG.md` (em `## Não lançado`) e `docs/STATUS.md` (o que mudou e a prova) descrevem a mudança desta fase. `tests/run-tests.sh` já descobre `tests/test-*.sh` e não muda

## Phase 4: Painel parado quando o run acaba

Regras (sessão nova, releia): siga o `AGENTS.md` (shell estrito, fail-closed,
documentação junto com o código, nada de nome de projeto, de usuário ou de
máquina no código, nos testes ou nos documentos). Teste nunca chama engine real:
mock no PATH e `mktemp -d`, como em `tests/test-gate2-retry.sh`. O juiz (gate 2)
recusa mudança nos gates, em `build_verify_prompt`, em `task_protocol_block`, nas
funções auxiliares deles e em `adapter_*_gate0`, recusa mudança em arquivo de
`tests/` já existente (inclusive `tests/snapshots/`) e recusa teste novo que passe
no código de base. 
Nenhum snapshot muda nesta fase: `run -h` imprime as linhas 2 a 90 de `lib/loop.sh`,
e esse intervalo fica igual.
Suítes nesta sessão: rode só `bash tests/test-watch-idle.sh`, as citadas nas tasks,
`bash tests/test-syntax.sh` e `bash tests/test-snapshots.sh`. A suíte completa leva
mais de 10 minutos e é do gate 2, depois da sessão: não rode `tests/run-tests.sh` nem
o comando do gate 2. Não edite código enquanto uma suíte roda.
**Não edite `docs/HANDOFF.md`**: ele é do operador.

Contexto: em `lib/loop-watch.sh`, `main` lê o estado e redesenha a cada intervalo,
mesmo com o run terminado, enquanto o painel ficar aberto. O desenho não muda nesta
fase: mesmas caixas, textos, cores e teclas.

| `META status` | Quando o painel aberto redesenha |
|---|---|
| `running`, outro valor ou ausente | a cada intervalo, como hoje |
| `finished`, `failed` ou `paused` | só quando muda um arquivo de estado (`run.tsv`, `live.tsv`, `recovery.tsv`, `history.tsv`, `pause.request`), o usuário aperta uma tecla ou a janela muda de tamanho |

O painel continua aberto depois do fim e volta a redesenhar a cada intervalo quando
um run novo começa. `--once` e `--embedded` ficam como hoje.

- [ ] O painel aberto segue a tabela: com o run terminado e nada mudando, ele não escreve nenhum byte no terminal depois do último quadro
- [ ] Com o run terminado, a rolagem, `p`, `q` e o redimensionamento respondem como hoje, e um `run.tsv` novo com `running` aparece em até dois intervalos
- [ ] Existe `tests/test-watch-idle.sh`, que abre o painel num pseudoterminal (como `tests/test-watch-pty.py`) com `run.tsv` de fixture e espera por condição, conferindo: (a) com `finished`, depois do primeiro quadro, nenhum byte em 4 segundos com `--interval 1`; (b) com `running`, há quadros novos no mesmo tempo; (c) trocar o `run.tsv` para `running` faz o painel redesenhar; (d) uma tecla de rolagem e um redimensionamento redesenham com o run terminado; (e) `q` encerra com saída 0
- [ ] `bash tests/test-watch-heartbeat.sh`, `bash tests/test-watch-gates.sh` e `bash tests/test-watch-engine-box.sh` passam sem alteração
- [ ] `CHANGELOG.md` (em `## Não lançado`) e `docs/STATUS.md` (o que mudou e a prova) descrevem a mudança desta fase, e a seção do painel no `README.md` diz que ele para de redesenhar no fim. `tests/run-tests.sh` já descobre `tests/test-*.sh` e não muda
