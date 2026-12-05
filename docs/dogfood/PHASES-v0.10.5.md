# v0.10.5 — Estabilidade da suíte e assistente do `config`

Plano em formato de fases do Loop Enginner (`## Phase N:` + `- [ ]`), para
rodar em dogfood (runner lacrado, juiz como gate 2, hook auditor). O roteiro
do operador, com as etapas que consomem cota e a pausa obrigatória, está em
`PLANO-v0.10.5.md`. Este texto antes da primeira fase não chega ao engine:
cada fase repete as regras.

## Phase 1: Espera folgada no teste de pseudoterminal do painel

Regras (sessão nova, releia): siga o `AGENTS.md` (shell estrito,
fail-closed, documentação junto com o código, nada de nome de projeto, de
usuário ou de máquina no código, nos testes ou nos documentos). Teste nunca
chama engine real. Não altere gates, formato de fases, prompts do motor nem
mensagens de commit do motor. O juiz (gate 2) bloqueia mudança em arquivo
de `tests/` já consolidado, salvo a autorização desta fase em
`docs/dogfood/AUTHORIZATIONS-v0.10.5.tsv`. Mudança de comportamento entra
no `CHANGELOG.md`, em `## Não lançado`.

Contexto: no dogfood da v0.10.4, com outra suíte rodando na mesma máquina,
`tests/test-watch-pty.py` (chamado por `tests/test-observability-safety.sh`)
falhou com `AssertionError: tecla p nao cancelou pausa` e passou na
repetição sem mudança de código. `await_condition` espera no máximo 5 s
fixos, o mesmo padrão que a v0.10.4 corrigiu em `test-isolate-run`. Esta
fase não cria teste novo (não há teste vermelho no base a provar): o
critério é não enfraquecer nenhuma verificação.

- [ ] Em `tests/test-watch-pty.py`, levar o limite de `await_condition` para 60 s (constante com nome), com retorno assim que a condição vale e mensagem de falha que diga o que não aconteceu e o tempo esperado; nenhum `sleep` fixo novo e nenhuma asserção removida ou afrouxada
- [ ] Conferir em `lib/loop-watch.sh` se a segunda tecla `p` pode se perder quando chega logo depois da primeira (leitura de tecla, redesenho, teste do arquivo `pause.request`). Se puder, corrigir no painel e descrever a causa no `CHANGELOG.md`; se não puder, registrar no `CHANGELOG.md` só a espera folgada
- [ ] Rodar `bash tests/test-observability-safety.sh` cinco vezes seguidas e registrar no `docs/STATUS.md` o comando, o exit code de cada execução e o tempo total

## Phase 2: Suítes de isolamento não rodam ao mesmo tempo

Regras (sessão nova, releia): siga o `AGENTS.md` (shell estrito,
fail-closed, documentação junto com o código, nada de nome de projeto, de
usuário ou de máquina no código, nos testes ou nos documentos). Teste nunca
chama engine real. Não altere gates, formato de fases, prompts do motor nem
mensagens de commit do motor. O juiz (gate 2) bloqueia mudança em arquivo
de `tests/` já consolidado, salvo a autorização desta fase em
`docs/dogfood/AUTHORIZATIONS-v0.10.5.tsv`, e rejeita teste novo
(`tests/test-*.sh`) que passe no código de base. Mudança de comportamento
entra no `CHANGELOG.md`, em `## Não lançado`.

Contexto: as suítes de isolamento criam sockets no namespace de rede do
host (por exemplo `relativo.sock`, de caminho relativo). O `--isolate`
recusa, por desenho (fail-closed), qualquer socket do host que não consiga
mascarar. Com duas suítes rodando juntas na mesma máquina, a de uma
derruba a outra: houve `FAIL test-isolate-sockets.sh` com "socket do host
com caminho relativo (relativo.sock)" enquanto outra cópia da suíte rodava,
e o engine roda a suíte por conta própria enquanto o gate 2 também roda.
A recusa no `lib/isolate.sh` está certa e não muda.

- [ ] Em `tests/lib.sh`, fazer `require_isolation`, quando o isolamento estiver disponível, tomar uma trava exclusiva (`flock` num descritor que fica aberto até o fim do processo) num arquivo de trava fixo e comum a todas as suítes da máquina, em diretório temporário do sistema; esperar no máximo 900 s e, sem a trava, falhar com mensagem que diga que outra suíte de isolamento está rodando e qual é o arquivo de trava. Sem `flock` disponível, falhar com mensagem clara (nunca seguir sem a trava)
- [ ] Criar `tests/test-isolate-lock.sh`: dois processos que chamam `require_isolation` (com `tests/lib.sh` carregado) e marcam início e fim num arquivo; o segundo só pode marcar início depois do fim do primeiro. No código de base os dois se sobrepõem, então o teste falha no base (é isso que o torna válido para o juiz). Sem bwrap disponível, `require_isolation` já pula a suíte, como nas outras
- [ ] Incluir `test-isolate-lock.sh` na lista de `tests/test-ci-isolation.sh` (o CI recusa a suíte pulada)
- [ ] Registrar no `CHANGELOG.md` e no `docs/STATUS.md` que as suítes de isolamento se serializam na máquina, e por quê

## Phase 3: Assistente do `config` mostra o estado das engines e confirma antes de salvar

Regras (sessão nova, releia): siga o `AGENTS.md` (shell estrito,
fail-closed, documentação junto com o código, nada de nome de projeto, de
usuário ou de máquina no código, nos testes ou nos documentos). Teste nunca
chama engine real: engines falsas no PATH. Não altere gates, formato de
fases, prompts do motor nem mensagens de commit do motor. O juiz (gate 2)
bloqueia mudança em arquivo de `tests/` já consolidado, salvo a autorização
desta fase em `docs/dogfood/AUTHORIZATIONS-v0.10.5.tsv`, e rejeita teste
novo (`tests/test-*.sh`) que passe no código de base. Mudança de
comportamento entra no `CHANGELOG.md`, em `## Não lançado`, e no
`README.md` (seção do `config`).

Contexto: o menu interativo do `loop-enginner config` (função
`cmd_config` em `bin/loop-enginner`) lê as respostas da entrada padrão.
Hoje ele (a) só marca `(detectado)` ao lado da engine, sem dizer se o login
foi confirmado; (b) aceita qualquer texto como engine e só reclama no fim,
perdendo as respostas já dadas; (c) grava o `config.env` sem mostrar o que
vai gravar nem pedir confirmação. Escopo fechado nestes três itens: nada de
biblioteca nova de interface, nada de mudar as flags não interativas.
Os textos das perguntas (`Escolha [1-N, padrao: X]: ` e os demais)
ficam como estão. Em `tests/test-cli-provider-facts.sh` (caso 5), só a
expressão que confere as linhas de engine do menu pode mudar, para as novas
colunas, sem remover verificação; nenhum outro teste consolidado muda.

- [ ] Em `[1/5]`, cada engine numa linha com colunas alinhadas (número, nome, instalação, login): `instalada`/`não instalada` e, para as instaladas, o login consultado pela mesma função do `doctor` (`doctor_auth_check`, sem terminal de controle e com limite) como `login confirmado`/`login não confirmado`. O alinhamento usa as funções de `lib/term.sh` (`pad_v`), para acentos contarem como uma coluna
- [ ] Resposta inválida em qualquer passo (número fora da faixa, engine desconhecida ou não instalada, esforço fora da lista) repete a pergunta com a mensagem do motivo, até 3 vezes; na terceira, aborta preservando o `config.env` anterior byte a byte. Fim da entrada padrão continua usando o padrão (o `run --menu </dev/null` de `tests/test-cli-tty.sh` tem que continuar passando)
- [ ] Antes de gravar, mostrar o resumo das cinco escolhas e o caminho do arquivo, e perguntar `Salvar? [S/n]`; `n` não grava nada (arquivo anterior byte a byte) e diz isso; Enter ou fim da entrada grava e diz onde gravou
- [ ] Criar `tests/test-config-wizard.sh`, num pseudoterminal (`script`, como `tests/test-cli-tty.sh`) e com engines falsas no PATH (uma delas com login que falha): (a) o menu mostra as colunas de instalação e login certas para cada engine falsa; (b) uma engine inválida seguida de uma válida grava a válida; (c) `n` na confirmação deixa o `config.env` igual ao anterior; (d) três respostas inválidas abortam sem gravar. No código de base o teste falha (é isso que o torna válido para o juiz)
- [ ] Atualizar a seção do `config` no `README.md` com o estado das engines, a repetição da pergunta e a confirmação
