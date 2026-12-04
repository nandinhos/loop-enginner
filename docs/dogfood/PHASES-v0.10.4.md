# v0.10.4 — Pendências do isolamento que o próprio loop resolve

Plano em formato de fases do Loop Enginner (`## Phase N:` + `- [ ]`), para
rodar em dogfood (runner lacrado, juiz como gate 2, hook auditor). O roteiro
do operador, com a ordem das etapas, está em `PLANO-v0.10.4.md`.

Regras comuns (cada fase roda em sessão nova — releia):

- Siga o `AGENTS.md`: shell estrito, fail-closed, documentação junto com o
  código, nada de nome de projeto, de usuário ou de máquina na lib, nos
  testes ou nos documentos.
- Teste nunca chama engine real: mock no PATH.
- Não altere gates, formato de fases, prompts do motor nem mensagens de
  commit do motor.
- O juiz (gate 2) bloqueia mudança em arquivo de `tests/` já consolidado,
  salvo a autorização da fase em `AUTHORIZATIONS-v0.10.4.tsv`. Teste novo
  tem que falhar no código de base e passar com a mudança.
- Registre cada mudança de comportamento em `CHANGELOG.md`, na seção
  `## Não lançado`.
- Nunca conecte em socket do host, nunca leia conteúdo de credencial e
  nunca imprima valor de variável de ambiente: só caminhos e metadados.

## Phase 1: Prova do alias de socket no CI, sem bwrap aninhado

Leia antes as "Regras comuns" no topo de `docs/dogfood/PHASES-v0.10.4.md`
(este texto não as repete todas). O juiz (gate 2) bloqueia mudança em
arquivo de `tests/` já consolidado, salvo a autorização desta fase em
`docs/dogfood/AUTHORIZATIONS-v0.10.4.tsv`, e rejeita teste novo que passe
no código de base.

Contexto: a v0.10.3 mascara os outros caminhos de um socket por bind mount
(`_isolate_mount_aliases` sobre o `mountinfo`). O cálculo tem teste sobre um
`mountinfo` sintético, mas a ligação do cálculo com a máscara só é provada
de ponta a ponta com bwrap aninhado, que o runner do CI não permite: lá o
trecho é pulado com aviso, e o mutante que desliga a ligação sobrevive.

- [ ] Em `lib/isolate.sh`, fazer `_isolate_mask_socket_files` ler o mountinfo de uma variável interna `_ISOLATE_MOUNTINFO`, atribuída no carregamento da lib com `/proc/self/mountinfo` (nunca lida do ambiente). O comportamento padrão não muda
- [ ] Criar `tests/test-isolate-alias.sh` (usa `require_isolation`, sem bwrap aninhado): (a) um daemon no network namespace do host escuta em `/var/tmp/<dir>/alvo/s.sock`; (b) o "alias" é outro socket em `/var/tmp/<dir>/alias/s.sock`, servido por um daemon em **outro** network namespace (`bwrap --die-with-parent --unshare-net …`, como o caso 6f de `test-isolate-sockets.sh`), sem nenhuma variável de ambiente apontando para ele, com controle de que ele **não** aparece em `/proc/net/unix` e de que responde no host; (c) um `mountinfo` sintético declara `/var/tmp/<dir>/alias` como bind mount de `/var/tmp/<dir>/alvo` (mesmo dispositivo, raiz no diretório `alvo`); (d) com `_ISOLATE_MOUNTINFO` apontando para o sintético, a sonda dentro do sandbox de `isolate_args impl` recebe o alias bloqueado. No código de base o alias responde (só a ligação nova o mascara): é isso que torna o teste válido para o juiz
- [ ] Incluir `test-isolate-alias.sh` na lista de suítes de isolamento de `tests/test-ci-isolation.sh` (o CI recusa a suíte pulada)
- [ ] Registrar no `CHANGELOG.md` que a ligação do alias com a máscara passa a ser provada também no CI

## Phase 2: Esperas por condição com limite folgado em `test-isolate-run`

Leia antes as "Regras comuns" no topo de `docs/dogfood/PHASES-v0.10.4.md`
(este texto não as repete todas). O juiz (gate 2) bloqueia mudança em
arquivo de `tests/` já consolidado, salvo a autorização desta fase em
`docs/dogfood/AUTHORIZATIONS-v0.10.4.tsv`, e rejeita teste novo que passe
no código de base.

Contexto: com a máquina sobrecarregada (carga 158 em 20 núcleos),
`test-isolate-run` falhou porque a sessão demorou mais que os limites curtos
de 10 s: no caso 7b (o teste espera a marca `rotacionou`, e o mock espera
`host-mudou`) e na prova de interrupção (espera `provider-iniciado`). O caso
7c já trata a lentidão. As verificações não podem ficar mais fracas.

- [ ] Em `tests/test-isolate-run.sh`, trocar os limites de 10 s do caso 7b (nos dois lados: teste e mock `conflito`) e da prova de interrupção por uma função de espera por condição com limite folgado (120 s) e mensagem que diga o que não aconteceu e em quanto tempo; nenhum `sleep` fixo novo
- [ ] Manter todas as asserções dos casos alterados, com o mesmo critério de sucesso; o tempo do caso no caminho normal não pode aumentar (a espera sai assim que a condição vale)
- [ ] Atualizar a linha do `docs/STATUS.md` que descreve a falha sob carga, dizendo o que mudou

## Phase 3: Inventário da fronteira de IPC, keyring, sockets abstratos e rede

Leia antes as "Regras comuns" no topo de `docs/dogfood/PHASES-v0.10.4.md`
(este texto não as repete todas). O juiz (gate 2) bloqueia mudança em
arquivo de `tests/` já consolidado, salvo a autorização desta fase em
`docs/dogfood/AUTHORIZATIONS-v0.10.4.tsv`, e rejeita teste novo que passe
no código de base.

Regras de privacidade desta fase, obrigatórias: nunca conecte em socket ou
porta, nunca leia conteúdo de credencial ou de keyring, nunca imprima valor
de variável de ambiente; registre só caminhos normalizados, nomes, contagens
e metadados. Nenhum nome de usuário, de projeto ou de máquina no documento.

Contexto: a decisão sobre essa fronteira é do humano (ROADMAP, Isolamento) e
precisa de dados medidos. O que conta é o que a sessão alcança **dentro** do
sandbox montado por `isolate_args impl`. Fase só de medição e documento: não
mude código.

- [ ] Medir, dentro do sandbox de `isolate_args impl` (rodando `bwrap "${ISOLATE_ARGS[@]}"` sobre um repo temporário), sem conectar em nada: sockets de arquivo sob a `$HOME` (`find -type s`, só caminhos), sockets abstratos listados em `/proc/net/unix` (só nomes), portas TCP e UDP escutando em loopback (`ss -ltnu` ou `/proc/net/tcp*`), presença de keyring de sessão (`/proc/keys`, só contagem) e variáveis de ambiente que restam com endereço (só nomes)
- [ ] Escrever `docs/arquivo/IPC-INVENTARIO-2026-12.md`: método (comandos exatos), tabelas agregadas por categoria com contagens, sem nomes de usuário, de projeto ou de máquina (a `$HOME` como `~`, caminhos pessoais normalizados), o que cada categoria permite a uma sessão e de duas a três opções de fronteira com custo e efeito sobre os providers (Codex e AGY precisam da rede e do estado na `$HOME`)
- [ ] Citar o inventário no item "Fronteira de IPC/keyring" de `docs/ROADMAP.md`, sem decidir a opção
