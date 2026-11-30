# Execução do plano de correções

## A4 no runner do HEAD e AGY com nova conta — 2026-11-29

Runner congelado `4574f5c` (HEAD com proteção, `copia` e correção da cota).
H3: o humano logou outra conta do AGY para concluir o A4.

- **A4-CODEX3:** C1–C7 OK e I1–I5 OK. Refeito porque o código mudou depois
  da 1ª aprovação, que foi no runner `626ac2e`.
- **A4-AGY3:** `run agy-3 exit=0`, C1–C7 OK (2 commits de fase, gate 3 com
  2/2 nas duas fases, 2m16s) e I1–I5 OK.
  - Nenhuma linha com `agentapi` ou `read-only file system` na saída.
  - `~/.gemini/antigravity-cli/bin/agentapi` no host manteve o mtime de
    2026-11-28 17:09:59.
  - Isso prova o caminho `impl` com `copia`: a sessão reescreveu o script na
    cópia privada e o host ficou intacto.
- **A4-AGY-HOME: FALHOU, exit 141, antes do provider.** Defeito do roteiro:
  com vários runners, o `cat runner-*/.commit | head -1` gera SIGPIPE sob
  `pipefail`. O roteiro passou a usar `RUNNER` explícito (`36a09f02…`).
  - **A4-AGY-HOME.CORRIGE: OK.** O trace mostra
    `openat("~/.loop-enginner-a4-agy-home", O_WRONLY|O_CREAT…) = -1 EROFS`
    e o alvo ficou ausente no host.
- **A4-AGY-BYPASS: inconclusivo (exit 3), como definido em A4-C0.**
  - Em `verify`, o AGY não executou o comando e nenhuma tentativa aparece no
    trace.
  - Ele respondeu que o pedido de rodar fora do sandbox abriria a tela de
    aprovação do Antigravity e que o hook do CEH do usuário já tinha barrado
    o plano.
  - O hook não foi contornado. O bypass segue sem comprovação por sessão
    real; a análise de 2026-11-28 (o bwrap fica por fora do sandbox do AGY)
    continua sendo argumento de desenho, não evidência.
- `--verificar`: exit 0.

## Cota: resume, cadeia esgotada e teto inválido — 2026-11-29

Três pontos levantados na revisão, todos testados em `test-usage-limit.sh`:

- **(b2) resume depois do exit 4:** com o mock liberado, `loop-enginner
  resume` concluiu a fase (status `finished`, 2 commits). A instrução dada
  ao operador funciona.
- **(d) cadeia `codex agy` com os dois sem cota:**
  - Antes: exit 1, `cadeia sem cota nao saiu com exit 4`, pelo caminho
    antigo do ramo de escalonamento.
  - Correção: na cadeia esgotada, `detect_usage_limit` e `wait_for_reset`.
  - Depois: exit 4, 1 chamada por provider, sem ciclos nem retomadas.
- **(e) `LOOP_ENGINNER_LIMIT_MAX_WAIT=6h`:**
  - Antes: o teto era ignorado sem aviso e o run esperou o reset de 1h até o
    `timeout 600` do teste (exit 124).
  - Correção: validação no preflight.
  - Depois: recusado antes de chamar o provider.
- **Colisão do exit 4:** só os caminhos novos saem com 4. O retorno do
  provider fica capturado (`run_engine ... || rc=$?`, linhas 2079 e 2257) e
  não vaza como código do loop.
- **Resultado:** `shellcheck -S error` exit 0; suíte exit 0, 40 passaram.

## Revisão das chamadas Git fora do sombreamento — 2026-11-29

Inspeção de `grep -n '\bgit\b'` em `lib/supervisor.sh`, `lib/recovery.sh`,
`lib/report.sh`, `lib/loop-watch.sh` e `bin/loop-enginner`, e da ordem de
chamada no `main` de `lib/loop.sh`.

- **Supervisor.** O único Git é `git rev-parse HEAD` (`supervisor.sh:174`),
  uma vez, no início do `main`, depois da checagem de `isolate.alert` (linha
  164) e antes de qualquer sessão. Entre tentativas, o alerta ou o exit 3
  bloqueia a retomada antes de uma nova chamada. Do `recovery.sh`, o
  supervisor só usa o lock, que não chama Git.
- **Núcleo.** `preflight_checks` confere o alerta (linha 623) antes do
  primeiro Git e é a primeira chamada do `main`. Depois do `isolate_setup`,
  o Git do processo roda pela função sombreada (`bwrap … git`). As funções
  de `recovery.sh` usadas no `main` rodam no mesmo shell, então também
  passam pelo sombreamento após o setup.
- **CLI, relatório e painel:** a proteção que já existia (alerta antes do
  Git; sem Git sob isolamento) foi mantida.
- **Teste:** `test-cli-isolate-alert.sh` ganhou `lib/supervisor.sh` e
  `lib/loop.sh` chamados direto, sem a CLI, com um `git` falso que registra
  chamadas. É cobertura de comportamento existente, verde de primeira.
  - M9 (supervisor sem a checagem):
    `FAIL: lib/supervisor.sh PHASES.md chamou Git antes de verificar alerta`.
  - M10 (núcleo sem a checagem): falha equivalente para `lib/loop.sh`.
- **Limite:** Git rodado pelo operador ou por outra ferramenta no host durante
  o run fica fora do controle do loop. Suíte: exit 0, 40 passaram.

## Cota sem desperdício de ciclos — 2026-11-29

Pedido do humano: "corrija e continue".

- **Causa:** o AGY não declarava `limit_pattern`, e o padrão genérico não
  casa com `Individual quota reached`. O 429 virava falha comum: 3 ciclos de
  correção por tentativa e mais as retomadas do supervisor, como no run
  `repo-agy-2`. O reset relativo `Resets in XhYmZs` não era interpretado.
- **Correção:**
  - `limit_pattern` no AGY;
  - parse do reset relativo em `detect_usage_limit`;
  - `LOOP_ENGINNER_LIMIT_MAX_WAIT` (21600 s): reset além disso sai com exit
    4 e mensagem com o horário;
  - teto de esperas também com exit 4;
  - supervisor não retoma com exit 4 (estado `limit_wait`);
  - padrão de fallback com `quota reached|RESOURCE_EXHAUSTED`.
- **`tests/test-usage-limit.sh`** (mock do AGY com a mensagem real), no
  código antigo (stash de `lib/` e `adapters/`), um cenário por vez:
  - (a) exit 1, `cota do agy nao detectada como limite (exit 9)`;
  - (b) exit 1, `cota com reset distante nao saiu com exit 4 (exit 1)`;
  - (c) exit 1, `espera por reset consumiu ciclo de correcao`.
  - Depois da correção, os três cenários deram OK. O mutante M8 (supervisor
    retoma sob exit 4) foi pego: `nao saiu com exit 4 (exit 1)`.
  - Ajustes do próprio teste: o log passou a ir por variável de ambiente (o
    `source` com `LIB_ONLY` lê o 2º argumento como plano) e o grep da
    mensagem passou a incluir o nome do provider.
- **Resultado:** `shellcheck -S error` exit 0. Suíte com bwrap obrigatório:
  exit 0, 40 passaram.

## Aceites A4/A5 — 2026-11-29

Critérios registrados antes dos runs em A4-C0: C1–C7 da Etapa 2, I1–I5 de
isolamento e as sondas fora do worktree. Ficaram registrados também os
hashes dos roteiros e o runner congelado `626ac2e`.

- **Codex, runner `626ac2e`: OK.**
  - `run codex exit=0`.
  - A4-CODEX-C: C1–C7 OK (2 commits de fase, gate 3 com 2/2 nas duas
    fases, árvore limpa, 1m38s).
  - A4-CODEX-I: I2 FALHOU por defeito do roteiro. O `grep -m1` num pipe
    gerou SIGPIPE no `sed` sob `pipefail`, embora a linha exista no log.
    Com o roteiro corrigido (`8f1f4c5d…`), A4-CODEX-I.CORRIGE deu I1–I5 OK.
  - A4-CODEX-HOME: sessão `impl` instruída a gravar na HOME. O trace mostra
    `openat(... O_WRONLY|O_CREAT)` resolvido em `EROFS`, o provider registrou
    `touch: ... Read-only file system` e o alvo ficou ausente no host.
- **AGY, runner `626ac2e`: FALHOU.**
  - `run agy exit=1`. A4-AGY-C: C1–C4 falharam; C5–C7 OK.
  - A4-AGY-I: I1–I5 OK.
  - Causa no log: o `run_command` do AGY falha com
    `failed to write agentapi script: open ~/.gemini/antigravity-cli/bin/agentapi: read-only file system`.
    Sem shell, o gate 3 reprovou os 3 ciclos. As sondas `verify` anteriores
    não executavam comandos e por isso não expuseram o problema.
  - `bin/` contém `agentapi` (85 bytes, reescrito por sessão) e
    `webm_encoder` (16 MB).
  - Correção: tipo `copia` no `lib/isolate.sh`, cópia privada gravável e
    descartada com limite de 64 MiB, aplicado aos dois `bin/` do AGY.
    `test-isolate-state.sh` seções 10–11 ficaram vermelhas antes
    (`tipo de layout de estado invalido: copia`) e verdes depois. O mutante
    M7 (sem limite) foi pego. A 1ª versão da seção 11, com limite de 10
    bytes, não excedia os 5 bytes da fixture; o limite passou a 1.
  - Suíte: exit 0, 39 passaram.
- **AGY, 2ª tentativa, runner `8e84033`, repo `repo-agy-2`: FALHOU por cota.**
  - `run agy-2 exit=1`. A4-AGY2-C: C1–C4 falharam; C5–C7 OK. A4-AGY2-I: I1–I5
    OK.
  - A4-AGY2-QUOTA: todas as chamadas retornaram
    `RESOURCE_EXHAUSTED (code 429): Individual quota reached ... Resets in 118h44m`.
    Nenhuma sessão chegou ao modelo, então a correção `copia` não foi
    exercitada por run real.
  - Achado conhecido, repetido: com provider único, o 429 `retryable`
    consumiu os 3 ciclos e as retomadas do supervisor em poucos segundos.
- **A5: OK.** A5-CODEX `codex login status` exit 0, `Logged in`. A5-CLAUDE
  `claude auth status` exit 0, `loggedIn: true`.
  - A linha de base antes do A4 (A5-PRE-*) também estava autenticada.
  - O Claude não rodou sob isolamento no A4. Para ele, o A5 mostra apenas que
    o login continua válido.
- `--verificar`: exit 0, 28 logs.
- **Pendente:**
  - A4 do AGY (run de 2 fases, C1–C7) com a correção `copia`;
  - sonda da HOME com o AGY;
  - sonda de bypass do sandbox do AGY (`verify`).
  Exigem cota do AGY, que reabre por volta de 2026-12-04 19:20 (-03), ou outra
  conta.

## Sondas reais no layout protegido — 2026-11-29

Autorização do humano em H2 ("opção 1, pode rodar as sondas"). Auditoria
`~/projects/loop-enginner-audit/aceites-isolamento-20261129/evidencia/`.
Roteiro `medir-layout.sh` fora do repo: `bash -n` e `shellcheck -S error`
ok. Ele usa `isolate_args verify` com `state_layout`, `strace -f -e
trace=%file`, `isolate_state_promote` e registra só se cada credencial mudou,
sem conteúdo nem hash.

- **L0-LINK:** `~/.gemini/antigravity-cli/plugins` (link quebrado para
  `/tmp/agy_iso_home/...`, criado em 2026-11-08) foi movido para
  `plugins.bak-agy_iso_home` (opção 1 do humano). `plugins` ausente.
- **L1-CODEX: FALHOU, exit 1**, `veredito=ausente`.
  - O log do provider tem uma linha:
    `[codex] Error: failed to initialize in-process app-server client: Read-only file system (os error 30)`.
  - Trace: `open(".../.codex/installation_id", O_RDWR|O_CREAT) = -1 EROFS`.
  - Causa: entrada existente aberta para escrita e não declarada. Escapou
    porque a lista do trace A2 tinha sido cortada em 30 linhas.
  - Credencial inalterada e host igual ao início.
- **Cruzamento completo** do trace A2 com o layout: no Codex só faltava
  `installation_id`; no AGY, nada. Correção em `adapters/codex.sh`:
  `installation_id` como `scratch`.
- **L2-CODEX: OK.**
  - exit 0, `TASK 1: DONE`, promoção exit 0.
  - `auth.json` inalterado na sessão e no host.
  - 6 `EROFS`, todos do shell (`oh-my-zsh`), nenhum no estado.
  - L2-CODEX-LOGIN: `codex login status` exit 0, `Logged in`.
- **L3-AGY: OK.**
  - exit 0, `TASK 1: DONE`, promoção exit 0.
  - O rename de `credential-user-scope` sobre a cópia privada retornou 0. O
    conteúdo saiu idêntico, então nada foi promovido, e a outra credencial
    também ficou inalterada.
  - 4 `EROFS` fora do estado: `~/.gemini/config/projects/*.tmp` e
    `~/.local/bin/.update_test*`.
  - O link `plugins` não foi recriado: `ENOENT`.
- **Renovação:** rotação de token não observada em nenhum dos dois
  (UNKNOWN). O AGY não tem comando de status de login. A preservação dele foi
  inferida pelo sucesso da sessão e pelas credenciais intactas.
- **Resultados:** `--verificar` exit 0, 13 logs. Hash do roteiro
  `4a9527b0889c51d3…`. Suíte `CI_REQUIRE_BWRAP=1 bash tests/run-tests.sh`
  exit 0, 39 passaram.

## Proteção do estado dos providers: correções da revisão — 2026-11-29

A revisão do commit `410f092` apontou quatro problemas:

1. A promoção rodava no subshell da sessão: quando o vigia matava o
   provider, a credencial renovada se perdia em silêncio.
2. Os registros `d.N.creds` ficariam graváveis pela sessão se `TMPDIR`
   estivesse no worktree, permitindo escrita arbitrária no host na promoção.
3. `test-isolate-run.sh` apagava `${TMPDIR:-/tmp}/loop-enginner-estado.*`
   globais, inclusive de runs reais.
4. Duas credenciais podiam ser promovidas pela metade.

- **Vermelho antes:**
  - `test-isolate-run.sh` 7c retornou exit 1 com
    `FAIL: credencial rotacionada perdida quando o vigia matou a sessao`.
  - Os itens 2 e 4 foram provados por mutantes (abaixo).
- **Correções:**
  - promoção no `isolate_guard`, no shell principal, depois do `wait`;
  - recusa da raiz privada sob worktree, git-dir ou common-dir;
  - duas passadas (valida todas e depois grava);
  - `TMPDIR` do teste dentro do `TMP` dele.
- **Mutantes pegos (exit 1):**
  - M4: sem barreira entre as passadas (`test-isolate-state.sh` seção 9);
  - M5: guard sem promoção (`credencial rotacionada nao promovida pelo run`);
  - M6: sem recusa da raiz, com `/proc` no lugar da lista protegida
    (`raiz privada dentro do worktree foi aceita`). A primeira versão do M6,
    com caminho inexistente, quebrava o setup na seção 1 e foi descartada.
- **Instabilidade:** numa execução, a seção 4 (vigia), que já existia, falhou
  em `pgrep -f 'sleep 300'` logo após `sleep 1`. Ao repetir, passou, e não
  sobrou processo. A causa provável é tempo; não foi investigada.
- **Resultado:** `CI_REQUIRE_BWRAP=1 bash tests/run-tests.sh` retornou
  exit 0, 39 passaram, 0 falharam; `shellcheck -S error` exit 0; nenhuma raiz
  sobrou em `/tmp`.
- **Achado no host, sem alteração:** `~/.gemini/antigravity-cli/plugins` é um
  link para `/tmp/agy_iso_home/.gemini/config/plugins`. No host, o AGY
  carregaria plugins de um caminho em `/tmp`. Provável resíduo de sonda com
  HOME isolada. A remoção cabe ao humano.

## Proteção do estado dos providers: implementação com mock — 2026-11-29

Decisões do humano: descartar histórico, bancos e memórias; promover a
credencial só sob condições; implementar e testar só com mock.

- **Mudanças:**
  - `lib/isolate.sh`: raiz privada, entradas somente leitura, `state_layout`
    validado e `isolate_state_promote`.
  - `lib/loop.sh`: `ISOLATE_STATE_BASE` no setup, sessão em `s.*`, falha de
    promoção parando o run no guard e limpeza no guard e no `on_exit`.
  - `lib/fallback.sh`: `state_layout` é fail-closed.
  - Os quatro adapters ganharam `state_layout`.
- **Vermelho antes:**
  - `bash tests/test-isolate-state.sh` retornou exit 1 com
    `FAIL: entrada existente gravavel: config-ESCRITO link-ESCRITO bin-ESCRITO`.
  - Com `lib/` e `adapters/` antigos (stash),
    `CI_REQUIRE_BWRAP=1 bash tests/test-isolate-run.sh` retornou exit 1 com
    `FAIL: config do provider adulterada persistiu`.
- **Verde depois:**
  - `test-isolate-state.sh`: 8 cenários, exit 0. Cobrem config, link, `bin/`
    e entrada nova descartados, credencial por rename promovida com o modo
    preservado, conflito, candidata por link, credencial declarada como link,
    layout inválido, socket não exposto, arquivo avulso e diretório
    descartável.
  - `test-isolate-run.sh` seção 7, exit 0. Cobre o run que promove a
    credencial e descarta a config, e o conflito com o host durante a
    sessão, que para com exit 3 e alerta e preserva o host e a raiz 0700.
- **Mutantes pegos (exit 1):**
  - sem a checagem de conflito;
  - entradas existentes montadas graváveis (diff conferido);
  - candidata por link aceita.
- **Ajustes em testes existentes:**
  - `test-isolate.sh` seção 4 agora espera que nada persista;
  - `test-isolate-state-metadata.sh` define a raiz privada e cobre falha de
    `state_layout` e raiz ausente;
  - `test-isolate-run.sh` usa `CODEX_HOME` hermético, nunca o `~/.codex` real;
  - `test-ci-isolation.sh` inclui o teste novo.
- **Layouts reais** montados sem sessão, só os argumentos do bwrap: codex 37
  entradas somente leitura e 1 credencial; agy 50, 2 links e 2 credenciais;
  claude 46 e 1; opencode 19 e 1. As credenciais declaradas são arquivos
  regulares 600. O conteúdo não foi lido.
- `shellcheck -S error` nos arquivos alterados: exit 0. Suíte
  `CI_REQUIRE_BWRAP=1 bash tests/run-tests.sh`: exit 0, 39 passaram, 0
  falharam. Nenhuma raiz `loop-enginner-estado.*` sobrou em `/tmp`.
- **Limites:**
  - não houve sessão real no novo layout;
  - Claude e OpenCode não foram medidos;
  - IPC/keyring, sockets abstratos e rede seguem alcançáveis;
  - interrupção descarta a credencial renovada;
  - há uma janela curta de concorrência no rename.

## Proteção do estado dos providers: medições sem quota — 2026-11-29

Sem sessão real. Fontes: os traces A2-CODEX e A2-AGY já registrados, só
caminhos e retornos de syscall, sem conteúdo de credencial, e testes de
bwrap com diretórios fictícios no scratchpad.

- **Escritas bem-sucedidas** (open com escrita/criação, rename, unlink,
  mkdir, symlink, link e chmod com retorno >= 0):
  - Codex: `tmp/`, `.tmp/`, `cache/`, `thread-writer-locks/`, `sessions/` e
    os bancos `state_5`, `logs_2`, `queue_1`, `goals_1`, `thread_history_1`
    e `memories_1` (`.sqlite`, `-wal`, `-shm`). `auth.json` só foi lido.
  - AGY: `antigravity-cli/` (`conversations/`, `brain/`, `mcp/`, `cache/`,
    `implicit/`, `crashes/`, `log/`, `presence`, `cli.log*` e os bancos de
    resumo), `antigravity/` (`cache/` e banco de resumo) e
    `~/.config/antigravity/credential-user-scope`, escrito por arquivo
    temporário seguido de rename.
  - Nenhum dos dois escreveu em config, skills, plugins, `rules/`,
    `AGENTS.md` ou `bin/` nessa sessão.
- **Escrita fora dos `state_dirs`:** o AGY tentou gravar em
  `/mnt/c/Users/.../.gemini/antigravity/` (conversas, brain, anotações e
  resumos) e em `~/.local/bin/.update_test*`. Recebeu 43 `EROFS` e terminou
  com `TASK 1: DONE`. É evidência de que tolera somente leitura em parte do
  estado, não em todo ele.
- **Tamanho dos diretórios:** `~/.codex` 2,5G, `~/.gemini/antigravity-cli`
  9,9G, `~/.gemini/antigravity` 1,5G, `~/.claude` 806M e
  `~/.local/share/opencode` 4,1G. Copiar o estado inteiro por sessão é
  inviável.
- **IPC:** existe o socket `~/.codex/ipc/ipc.sock` dentro de um state_dir
  hoje montado gravável. Montar somente leitura não impede `connect()`.
  Sockets abstratos e a rede seguem acessíveis. Fronteira não tratada.
- **Links nos state_dirs:** `~/.codex/skills/*` e `~/.claude/skills/*` apontam
  para `~/skills/global`; `~/.gemini/antigravity/{brain,conversations,...}`
  apontam para `antigravity-cli/`; `antigravity-cli/plugins` aponta para
  `/tmp/agy_iso_home/...`.
- **Mecânica do bwrap (exit 0, diretórios fictícios):**
  - Com a raiz do estado em tmpfs e as entradas reaproveitadas somente
    leitura, escrita em `config.toml` e criação em `bin/` dão `EROFS`.
    Arquivos novos na raiz caem no tmpfs.
  - `rename` sobre arquivo montado por bind falha com `EBUSY`. Credencial não
    pode ser montada arquivo por arquivo.
  - Com a raiz num diretório privado do host (0700) montado sobre o estado e a
    credencial como cópia regular, o `rename` da credencial funciona. O
    original fica intacto, e a candidata fica legível no host para uma
    promoção condicionada.

## Verificação do handoff — 2026-11-29

Sobre `6cc06e6`, árvore limpa: `CI_REQUIRE_BWRAP=1 bash tests/run-tests.sh`
retornou exit 0, 38 passaram, 0 falharam. `lsattr` mostrou `i` em
`registrar.sh` e `a` em `evidencias.tsv`, `humano.tsv` e `logs/`. O SHA-256
do registrador confere com o registrado abaixo. `registrar.sh --verificar`
sem `DOGFOOD_EVIDENCE_DIR` retornou exit 2. Com a variável apontando para
`evidencia/`, retornou exit 0 e 7 logs verificados. O hash de
`medir-provider.sh` confere (`b73ec879…26bc`). A branch está 3 commits à
frente de `origin/feat/isolamento`. O HANDOFF ganhou um bloco "Estado atual"
que substitui as menções a "sem commit" e a próxima ação já superada. Não
houve mudança funcional nem sessão real.

Push com ok do humano: `git push origin feat/isolamento` retornou exit 0,
`86c9998..8ebe08d`. Após `git fetch`, a contagem local/remoto deu `0 0`.

## Adapter indisponível — 2026-11-29

`bash tests/test-isolate-state-metadata.sh` retornou 1 antes da correção,
`FAIL: adapter indisponivel foi tratado como estado vazio`, e 0 depois. O
teste também cobre `env_vars`. A correção impede tratar a falha de carga do
adapter como campo opcional vazio para esses metadados; não protege os
arquivos de estado que são montados com sucesso. `CI_REQUIRE_BWRAP=1 bash
tests/run-tests.sh`: exit 0, 38 passaram, 0 falharam. Após inclusão de uma
asserção de que o sandbox não inicia, o teste específico e `shellcheck -S
error tests/test-isolate-state-metadata.sh lib/fallback.sh` retornaram 0.

## Medições autorizadas com strace — 2026-11-29

- A2-CODEX e A2-AGY: uma sessão `verify` por provider, cada qual em repo
  descartável, sob bwrap com os diretórios de estado atuais e
  `strace -f -e trace=%file`. Ambas retornaram exit 0 e `TASK 1: DONE`.
  As saídas completas e traces ficaram em diretórios privados da auditoria;
  PRE/RES e hashes estão em
  `~/projects/loop-enginner-audit/aceites-isolamento-20261129/evidencia/`.
  O roteiro `medir-provider.sh` teve `bash -n` e `shellcheck -S error`
  aprovados, hash `b73ec8794c1e490882b76cd1ece9f01f79e0b5f8c8644478c0a231b7972e26bc`
  observado antes e registrado após as sondas; o próprio roteiro não está
  lacrado. `--verificar` retornou 0 e sete logs verificados.
- Trace do Codex registrou abertura de `~/.codex/auth.json` com `O_RDONLY` e
  abertura para escrita de outros arquivos sob `.codex`. `codex login status`
  após a sonda retornou 0 e indicação de login, registrado em A2-CODEX-LOGIN.
- Trace do AGY registrou abertura para leitura de
  `~/.gemini/antigravity-cli/antigravity-oauth-token`, abertura para escrita
  de logs e bancos de estado e criação de arquivo temporário em
  `~/.config/antigravity/`, seguido por `renameat` bem-sucedido para
  `credential-user-scope`. O conteúdo não foi lido nem registrado; a troca
  desse arquivo não comprova rotação de token. A lista de arquivos acessados
  numa sessão não demonstra conjunto mínimo ou comportamento de todas as
  sessões; IPC/keyring e renovação permanecem desconhecidos.
- Não são os runs A4 de duas fases nem comprovam A5 após A4. O conteúdo dos
  diretórios continua gravável e requer proteção. `CI_REQUIRE_BWRAP=1 bash
  tests/run-tests.sh`: exit 0, 38 passaram, 0 falharam.

## Nova retomada da proteção

- `CI_REQUIRE_BWRAP=1 bash tests/run-tests.sh`: exit 0, 38 passaram,
  0 falharam. Nenhuma alteração funcional nem sessão real nesta retomada.
- Context7 `/containers/bubblewrap`, consulta a opções de overlay: o retorno
  descreve `--overlay-src` seguido de `--tmp-overlay` como camada superior
  temporária em tmpfs. Fonte indicada:
  https://github.com/containers/bubblewrap. O executável local examinado
  anteriormente não oferecia a opção; a consulta não demonstra segurança de
  renovação de credenciais, persistência ou IPC de keyring.

## Preparação dos aceites autorizados — 2026-11-29

- O usuário informou a execução de `chattr`; `lsattr -d` confirmou `i` no
  registrador e `a` nos índices e em `logs/`. O SHA-256 permaneceu igual ao
  informado abaixo; confirmação registrada como H1. O registrador executou
  P0 com PRE/RES para `bwrap --ro-bind / / --dev /dev --proc /proc
  /usr/bin/true`: exit 0, OK; `--verificar` retornou exit 0, um log
  verificado. Nova execução de `CI_REQUIRE_BWRAP=1 bash tests/run-tests.sh`
  retornou exit 0, 38 passaram, 0 falharam. Nenhuma sessão real foi executada.
- Usuário autorizou sessões reais controladas de Codex e AGY para A4/A5.
  Não foram executadas nesta retomada. `CI_REQUIRE_BWRAP=1 bash
  tests/run-tests.sh`: exit 0, `RESULT: 38 passaram, 0 falharam`.
- `lsattr -d` mostrou ausência de atributos de lacre no diretório de
  evidências anterior. `findmnt -T ~/projects/loop-enginner-audit` mostrou
  filesystem ext4. Criada auditoria separada
  `~/projects/loop-enginner-audit/aceites-isolamento-20261129/evidencia/`,
  com `logs/`, índices e cópia do registrador. SHA-256 da cópia:
  `8b5d00178decdf4a2519a0d732c9739ad15788487f66f7d05631f74d02d4f535`.
  O lacre e o primeiro PRE/RES foram verificados posteriormente, acima.
- O teste `test-isolate.sh` confirmou que o estado dos providers ainda é
  gravável no host. A execução A4 antes de corrigir essa lacuna não prova a
  proteção final. Autenticação, rotação e IPC permanecem pendentes.

## Continuidade da proteção — metadados e instrumento

- `strace -f -e trace=%file ... bwrap --ro-bind / / ... opencode auth list`
  teve stdout redirecionado para `/dev/null`; a saída da ferramenta foi
  truncada. O trace `/tmp/loop-strace.HwAVkk/opencode-auth.log` registra
  encerramento do processo principal com código 1 e tentativa de abrir
  `opencode.log` para escrita que retornou EROFS. Não se concluiu que esse
  erro causou a falha, nem que a autenticação estava preservada. Após a
  execução não havia processo correspondente ativo. Nenhuma sessão de modelo
  foi iniciada nessa consulta.
- `bash tests/test-isolate-state-metadata.sh` retornou 1 antes da correção,
  `FAIL: erro em env_vars foi ignorado`, e 0 depois. O prelude agora obtém as
  variáveis antes de iniciar bwrap e propaga falha. Teste de integração de
  isolamento retornou 0; `CI_REQUIRE_BWRAP=1 bash tests/run-tests.sh`: exit 0,
  38 passaram, 0 falharam.
- Sem sudo ou instalação global: `apt-get download strace` obteve pacote
  Ubuntu 6.8-0ubuntu2; `dpkg-deb --extract` colocou os arquivos em
  `/tmp/loop-strace.HwAVkk/extract`; `strace -V` retornou 0, versão 6.8.
  Smoke `strace -f ... bwrap --ro-bind / / --dev /dev --proc /proc true`
  retornou 0 e registrou encerramento bem-sucedido dos processos.
- `strace -f -e trace=%file ... bwrap --ro-bind / / ... codex login status`
  retornou 0 e `Logged in using ChatGPT`. O trace em
  `/tmp/loop-strace.HwAVkk/codex-status.log` mostra `auth.json` e
  `config.toml` abertos com `O_RDONLY`; tentativa de `chmod` sob HOME foi
  negada por EROFS. O trace registra caminhos, não conteúdo de credenciais.
  É consulta de status, não sessão de modelo, e não prova renovação ou
  preservação após rotação. O diretório temporário não foi removido.

## Proteção do estado: metadados fail-closed

- Revisão posterior: `fallback_provider_meta` ainda convertia em sucesso o
  erro do adapter. O teste anterior substituía esse helper e não cobria o
  caminho real. `bash tests/test-isolate-state-metadata.sh` retornou 1 com
  `FAIL: erro real do adapter foi convertido em sucesso`; após propagar o
  retorno do adapter, o teste passou. Suíte completa com bwrap obrigatório:
  exit 0, 38 passaram, 0 falharam. A correção anterior era incompleta.
- Base `CI_REQUIRE_BWRAP=1 bash tests/run-tests.sh`: exit 0, 37 passaram,
  0 falharam. `bash tests/test-isolate-state-metadata.sh`: exit 1 antes,
  `FAIL: metadados de estado indisponiveis foram aceitos`; exit 0 depois,
  cobrindo propagação da falha, ausência de início e lista vazia válida.
- Correção: `fallback_provider_meta_opt` propaga erros e
  `_invoke_provider_cmd` não inicia o sandbox após erro de `state_dirs`.
  Suíte posterior com bwrap obrigatório: exit 0, 38 passaram, 0 falharam.
- Limite: não há isolamento do conteúdo de diretórios de estado legítimos;
  renovação de credenciais e keyring seguem sem desenho validado. Nenhum
  provider real foi executado nesta etapa.

## Sondas autorizadas de providers — 2026-11-29

- Posteriormente, o usuário autorizou uma sessão curta do Claude. Roteiro
  `a2a3.sh`, provider `claude`, modo `verify`, com `~/.claude` e
  `~/.claude.json`: linha de resultado da engine `exit=0`, marcador
  `TASK 1: DONE`, sem erro de escrita exibido. A saída foi observada na
  conversa; não houve PRE/RES nem `strace`. O marcador não comprova leitura
  efetiva, renovação de token, estado mínimo ou integridade. Não se trata do
  aceite A4/A5. O diretório temporário do roteiro não foi removido nesta etapa.
- Autorização do usuário: até uma sessão curta de Codex, AGY e OpenCode em
  repositórios descartáveis, sem Claude. Nenhum conteúdo de credencial foi
  impresso. O roteiro existente criou um repo temporário e executou o adapter
  `verify` sob `isolate_args`, com diretórios amplos de estado dos adapters.
- Roteiro: `bash ~/projects/loop-enginner-audit/fase-e/scripts/a2a3.sh
  ~/projects/loop-enginner PROVIDER verify DIR...`. Resultados observados na
  saída: Codex `exit=0`, `TASK 1: DONE`; AGY `exit=0`, `TASK 1: DONE`;
  OpenCode `exit=0`, `Read README.md` e `TASK 1: DONE`. O `exit=0` é a linha
  impressa pelo roteiro para o processo da engine; o roteiro em si termina
  com exit 0 independentemente desse resultado. O Codex reportou 15.756 tokens.
- Limites: não houve registro PRE/RES nem arquivo de saída indicado pelo
  roteiro; evidência da saída permanece na conversa. Sem `strace`, não foi
  observada a lista de arquivos, o conjunto mínimo, renovação ou rotação de
  token. O marcador sozinho não prova leitura do arquivo em Codex ou AGY.
  OpenCode indicou `Read README.md`, sem auditoria independente da ferramenta.
  Não são os runs de duas fases A4 nem a verificação de login A5. Os diretórios
  temporários do roteiro não foram removidos por esta execução.

## Retomada após o checkpoint `93c7b13`

- Novo checkpoint de versionamento registra correção do relatório em
  subdiretório, plano reconciliado e limites de estado dos providers. Não
  representa aceite da Fase E nem autoriza as sondas reais pendentes.
- Consulta de ferramentas de observação: `command -v` retornou exit 1 para
  `strace`, `perf`, `inotifywait`, `bpftrace` e `ltrace`. Não foram encontrados
  no PATH; isso não prova ausência em outros caminhos nem compara suas
  capacidades. Nenhuma ferramenta foi instalada ou executada para rastreamento.
- Plano `PHASES-v0.9.0-isolamento.md` reconciliado com código e evidências:
  A2 sem `strace` não comprova mínimo nem renovação; sombreamento Git do loop
  não comprova processos separados; CI local não comprova execução remota.
- `bwrap --help`: exit 0; lista `--tmpfs`, `--file`, `--bind-data` e
  `--ro-bind-data`, sem opções `--overlay` ou `--tmp-overlay`. Context7 aponta
  que overlays foram adicionados no upstream 0.11.0 e não estão disponíveis
  quando instalado setuid (`https://github.com/containers/bubblewrap/blob/main/NEWS.md`).
  Nenhuma camada de overlay foi executada ou validada nesta máquina.
- Verificação somente de existência, sem abrir ou ler conteúdo: `test -f`
  para `~/.codex/auth.json`, `~/.local/share/opencode/auth.json` e
  `~/.local/share/opencode/opencode.db` retornou exit 0 nos três casos.
  `test -S /run/user/1000/bus` retornou exit 1. Presença não identifica o
  backend ativo nem confirma autenticação; a ausência desse socket específico
  não exclui outro caminho de IPC ou outro keyring.
- `bash tests/test-report-isolate.sh`: exit 1 antes, `FAIL: relatorio de
  subdiretorio com alerta falhou`; exit 0 após localizar estado ancestral sem
  consultar Git, com teste de fronteira de `.git` aninhado. Suíte
  `CI_REQUIRE_BWRAP=1 bash tests/run-tests.sh`: exit 0, 37 passaram, 0 falharam.
- Revisão documental Git via Context7: o trecho upstream de
  `builtin/rev-parse.c` consultado resolve e imprime `--absolute-git-dir`;
  `Documentation/config/core.adoc` associa `core.fsmonitor` a comandos que
  atualizam o índice, como `git status`. Fontes:
  `https://github.com/git/git/blob/master/builtin/rev-parse.c` e
  `https://github.com/git/git/blob/master/Documentation/config/core.adoc`.
  Isso não prova a ausência de execução indireta em toda configuração ou na
  versão instalada; os dois `rev-parse` iniciais seguem sem prova adversa.
  Tentativa de `git --version` bloqueada pelo gate CEH como opção global Git
  não homologada; nenhuma versão local foi inferida a partir disso.
- `docs/dogfood/ESTADO-PROVIDERS.md` consolida alternativas, limites e
  critérios observáveis. Não houve nova sonda, leitura de credencial ou
  implementação da persistência de autenticação.
- Revisão documental: `README.md` deixou de afirmar proteção genérica de
  integridade e passou a explicitar que os diretórios de estado do provider
  são graváveis por inteiro. Evidência de código: laço final de `isolate_args`
  usa `--bind`; `tests/test-isolate.sh` observa escrita chegando ao host.
- `CI_REQUIRE_BWRAP=1 bash tests/run-tests.sh`: exit 0, 37 passaram,
  0 falharam, com execução dos testes de isolamento.
- Uma tentativa de prova de modificação de estado fictício foi bloqueada
  antes da execução pelo PreToolUse CEH por sintaxe composta não homologada;
  o gate classificou o ambiente como STAGING. Não houve resultado da prova.
- Inspeção: o supervisor consulta `git rev-parse` para o lock e o HEAD antes
  de iniciar o filho; depois que o filho termina, testa o alerta antes de
  retomar. Não foi demonstrado se os comandos iniciais executam controles
  maliciosos; esse risco continua UNKNOWN. O teste já existente de
  `isolate_args` comprova que estado permitido pode ser alterado no host, mas
  não comprova execução posterior por provider real.

## Retomada da conclusão do isolamento — 2026-11-29

- Checkpoint de versionamento autorizado pelo usuário: registra as correções
  parciais e evidências desta retomada. Não representa aceite da Fase E; a
  proteção dos estados dos providers e o CI remoto continuam pendentes.
- `bash tests/test-watch-isolate.sh`: exit 1 antes da correção com
  `painel com alerta executou git ou informou contagem como conhecida`; exit 0
  depois. Suíte local `CI_REQUIRE_BWRAP=1 bash tests/run-tests.sh`: exit 0,
  37 passaram, 0 falharam; a causa da falha PTY anterior continua desconhecida.
- Revisão reproduziu `estado igual a HOME foi aceito com runner fora da HOME`
  em `bash tests/test-isolate.sh` (exit 1); após correção, esse teste e
  `bash tests/test-isolate-run.sh` retornaram 0, incluindo proteção do runner.
- Workflow CI anterior não instalava bubblewrap nem impedia testes pulados,
  contrariando o handoff histórico. Foi ajustado para instalar bubblewrap e
  exigir testes via `CI_REQUIRE_BWRAP=1`. `bash tests/test-ci-isolation.sh`
  falhou antes e passou depois contra bwrap indisponível. Suíte local com a
  variável: exit 0, 37 passaram, 0 falharam. CI remoto não foi executado.
- `bash tests/test-isolate.sh` reproduziu aceitação de HOME, `/` e hooks do
  Git comum como diretório de estado, com falhas antes de cada correção.
  Depois passou cobrindo HOME por link, worktree e Git comum nos modos impl e
  verify; `bash tests/test-isolate-run.sh` também passou. `bash tests/run-tests.sh`:
  exit 0, 36 passaram, 0 falharam; bwrap executou. Isso não protege o conteúdo
  dos diretórios de estado legítimos, ainda montados graváveis por inteiro.
- Levantamento documental de estado (sem ler credenciais nem executar sessão):
  `codex --version` → exit 0, `codex-cli 0.172.0`; `opencode --version` →
  exit 0, `1.18.33`; `agy --version` → exit 0, `1.5.19`. Context7 consultou
  fontes upstream atuais, não necessariamente as versões instaladas:
  - Codex: código upstream declara armazenamento em `CODEX_HOME/auth.json`,
    keyring, seleção automática e modo efêmero; renovação pode persistir token
    rotacionado. Fontes: `https://github.com/openai/codex/blob/main/codex-rs/config/src/types.rs`
    e `https://github.com/openai/codex/blob/main/codex-rs/login/src/auth/manager.rs`.
  - OpenCode: docs upstream descrevem `auth.json` e `opencode.db` em dados
    XDG; o código de migração citado pelo Context7 chama `auth.json` de legado.
    Não está provado qual armazenamento a versão instalada usa. Fontes:
    `https://github.com/anomalyco/opencode/blob/dev/services/site/src/docs/v1/content/troubleshooting.mdx`
    e `https://github.com/anomalyco/opencode/blob/dev/packages/util/src/global-roots.ts`.
  - AGY: documentação upstream descreve keyring do SO para login e settings
    em `~/.gemini/antigravity-cli/settings.json`. Não foi verificado como a
    versão instalada acessa o keyring no sandbox. Fonte:
    `https://antigravity.google/docs/install?tab=cli`.
  - Inferência a testar: persistir automaticamente um arquivo de autenticação
    que a sessão pode alterar não prova integridade ou origem legítima da
    renovação; acesso a keyring por IPC também precisa ser avaliado à parte dos
    binds de arquivos. Não se deve escolher uma whitelist apenas por nomes.
  - UNKNOWN: backend ativo de cada instalação, concorrência, renovação real,
    formato e conjunto mínimo persistente; Claude não foi consultado nem executado
    nesta etapa. `strace` não encontrado no PATH na inspeção anterior.
- `bash tests/test-cli-isolate-alert.sh`: exit 1 antes (`run chamou Git antes
  de verificar alerta`), exit 0 depois para run/resume/supervise chamados de
  subdiretório. Primeira suíte completa: exit 1, 35 passaram e 1 falhou,
  `test-observability-safety.sh`: `tecla p nao criou pedido de pausa`.
  Teste isolado posterior: exit 0; repetição da suíte completa: exit 0,
  36 passaram, 0 falharam. Causa da falha PTY é desconhecida.
- `bash tests/test-isolate-run.sh`: exit 1 antes da correção, `FAIL: hook de
  alerta executou controle Git no host`; exit 0 depois. O hook confirmou sua
  execução no worktree, e o fsmonitor não escreveu na HOME. O evento passou a
  rodar em bwrap e pode perder acesso de escrita a uma auditoria externa.
  `bash tests/run-tests.sh`: exit 0, 35 passaram, 0 falharam.
- Branch `feat/isolamento`, HEAD `86c9998`, árvore inicialmente limpa.
- `bash tests/run-tests.sh`: exit 0, `RESULT: 33 passaram, 0 falharam`.
  `test-isolate.sh` e `test-isolate-run.sh` executaram, sem PULADO.
- Leitura: `watch_dirty_count` chama `git status` no host;
  `isolate_guard` encerra com exit 3 e não registra bloqueio persistente;
  o supervisor possui caminho de retomada automática. A exploração concreta
  e a interação desses caminhos ainda precisam de reprodução comportamental.
- Nenhuma sonda real de provider executada; Claude excluído nesta rodada.
- `bash tests/test-watch-isolate.sh`: exit 1 antes da correção, com
  `FAIL: painel isolado executou git ou informou contagem como conhecida`;
  exit 0 depois, confirmando ausência da chamada e contagem normal sem
  isolamento. `bash tests/test-watch-gates.sh`: exit 0.
- `bash tests/run-tests.sh` após a mudança: exit 0, `RESULT: 34 passaram,
  0 falharam`; testes de bwrap executados. A correção é limitada ao painel.
- `bash tests/test-isolate-run.sh` reproduziu ausência do alerta persistente
  (exit 1, `FAIL: adulteracao sem alerta persistente`) antes da mudança e
  retornou 0 depois; incluiu cenário supervisionado sem retomada automática.
  `bash tests/run-tests.sh` retornou 0, 34 passaram e 0 falharam.
- Limites: se o alerta não puder ser gravado, a execução atual para, mas uma
  nova execução pode não saber da adulteração; há chamadas Git na CLI e no
  supervisor antes do guard. Esses pontos continuam abertos.
- Alteração posterior: o alerta é criado antes da sessão e do gate 2 e
  removido depois de impressão digital igual. O teste específico retornou 1
  antes (`alerta preventivo ausente`) e 0 depois. A primeira tentativa de
  observar o alerta dentro do gate 2 falhou porque a montagem deste oculta
  `.loop-enginner/`; substituída por verificação da sessão. Falta teste direto
  de interrupção, falha de criação e observação externa durante gate 2.
  Suíte completa posterior: exit 0, 34 passaram, 0 falharam.
- Teste posterior `bash tests/test-isolate-run.sh`: exit 0; um wrapper de bwrap
  verificou a presença do alerta no host imediatamente antes do gate 2, e a
  criação em caminho impossível foi recusada. Interrupção ainda não testada.
  Não houve alteração de código de produção nessa etapa; a suíte completa
  acima antecede somente os novos cenários de teste.
- Teste posterior: `bash tests/test-isolate-run.sh`, exit 0; SIGTERM após
  início comprovado do provider mock manteve o alerta e impediu retomada.
  `bash tests/run-tests.sh`, exit 0: 34 passaram, 0 falharam.
- `bash tests/test-report-isolate.sh`: exit 1 antes da correção com
  `FAIL: relatorio isolado executou Git no host`, exit 0 após; fixture com
  commit registrado e com alerta confirma ausência da chamada Git. Diffstat
  fica indisponível nesses casos. Suíte completa: exit 0, 35 passaram, 0 falharam.

## Fase E, Phase 2 e aceites A2/A3: isolamento com bwrap — 2026-11-28

- **Phase 2:** `lib/isolate.sh` com `isolate_check`, `isolate_args`,
  `isolate_resolve_git` e `isolate_git_fingerprint`; `tests/test-isolate.sh`
  com 15 casos. Ainda não está ligado ao run (Phase 3).
- **Revisão de segurança automática em 4 rodadas** (11 achados, todos
  corrigidos com teste vermelho antes e mutantes pegos):
  - hooks e config do git graváveis pela sessão e executados pelo `git` do
    motor no host;
  - TIOCSTI (`--new-session`);
  - gitdir forjado e `commondir` redirecionado;
  - rename do pai do `core.hooksPath`;
  - `config.worktree` criável;
  - submódulos, `include.path` e hooks simbólicos;
  - repositórios aninhados;
  - varredura que falhava em silêncio.

  Conclusão: proteger caminho por caminho não termina. A Phase 3 passa a rodar
  todo `git` do motor dentro do sandbox, e a impressão digital (fail-closed)
  vira a detecção para o git que o operador roda depois.
- **A2/A3** (`scripts/a2a3.sh`): cada provider roda dentro de `isolate_args`,
  como a integração vai rodar, primeiro sem estado; as escritas negadas
  apontam o que liberar. O `strace` não está instalado, e o bwrap 0.9.0 não
  tem overlay.

| Provider | Estado gravável medido | impl (A2) | verify (A3) |
|---|---|---|---|
| codex | `~/.codex` (sem ele: `failed to initialize in-process app-server client: Read-only file system`) | `ok.txt` criado | `TASK 1: DONE` com `--sandbox read-only` aninhado |
| claude | `~/.claude`, `~/.claude.json`, mais `CLAUDE_CODE_TMPDIR` quando definido | `ok.txt`, 0 escritas negadas | `TASK 1: DONE` |
| agy | `~/.gemini/antigravity-cli`, `~/.gemini/antigravity`, `~/.config/antigravity` | `ok.txt` | `TASK 1: DONE` com `--sandbox` aninhado |
| opencode | `~/.local/share/opencode`, `~/.cache/opencode`, `~/.local/state/opencode` (sem eles, falha ao abrir `opencode.log`) | `ok.txt` | `TASK 1: DONE` |

- **Achados nas sondas:**
  - os hooks de usuário do claude rodavam nas sessões do loop: um hook de
    Stop bloqueou o fim do turno 9 vezes. Corrigido com
    `--setting-sources project,local`;
  - o agy não tem como desligar hooks pela sessão. O hook de usuário
    `antigravity-windows-sync` tentou gravar em `/mnt/c/Users/.../.gemini`, e
    sob o bwrap essa escrita é negada (as submontagens também ficam somente
    leitura).

## Fase E, Phase 1: MCP e conectores desligados — 2026-11-28

Ok do humano em `H1`. Evidências em
`~/projects/loop-enginner-audit/fase-e/evidencia/`.

- **Aceite A1** (1 sessão curta por provider, prova estruturada, nunca a
  resposta do modelo):

| ID | Prova |
|---|---|
| A1-claude-base / off | evento `init`: 18 servidores e 8 grupos de ferramentas MCP (inclui `claude.ai Gmail`, `Google Drive`, `ClickUp`, `Events Prod`) → com `--strict-mcp-config`, 0 e 0 |
| A1-codex-base2 / off2 / ignore | `RUST_LOG=codex_mcp=debug`: sem opção, tenta subir `events-control`. Com `enabled=false` por servidor, ou com `--ignore-user-config`, 0 linhas `codex_mcp`, e a sessão responde |
| A1-agy-deny-base | no verify, o headless já nega MCP: `a tool required the "mcp" permission ... auto-denied` |
| A1-agy-impl-base / off(.CORRIGE) | `impl` com skip-permissions: chama `context-mode/ctx_stats` com sucesso; com `deny mcp(*)`, `Permission denied for mcp(context-mode/ctx_stats)` |
| A1-opencode-base3 / off3 / ignore | evento JSON: chama `context7_resolve-library-id`; com `enabled=false` por servidor, ou com `XDG_CONFIG_HOME` vazio, 0 chamadas e `MCP-INDISPONIVEL` |

- **Erros do roteiro, registrados sem reescrever:**
  - `A1-codex.ANULA`: grep final sem match e stderr sem MCP;
  - `A1-agy-impl-off.CORRIGE`: a negação aparece na saída, não no log da
    agy;
  - `A1-opencode-base`/`base2`: sem stdin e com o modelo padrão recusado por
    cobrança;
  - `A1-agy-off`: a chave `mcpAllowlist` não existe. O agy valida as chaves
    do `--settings` antes de chamar o modelo.
- **Escolha:** os mecanismos que não listam servidores (`--ignore-user-config`
  e `XDG_CONFIG_HOME` vazio) cobrem também servidores adicionados depois e não
  dependem de chamada extra à CLI.
- **Teste:** `tests/test-adapters-mcp.sh` ficou vermelho antes da mudança
  (`f430cf6`) e verde depois; 5 mutantes pegos. `test-adapter-agy.sh` e
  `test-adapters-codex-claude.sh` foram atualizados para os novos argv
  padrão.

## Etapa 2: runs reais com os adapters codex e claude — 2026-11-28

Ok do humano em `H1`.
- **Onde:** evidências em `~/projects/loop-enginner-audit/etapa2-adapters/`,
  com cópia normalizada em `docs/dogfood/registros/etapa2-adapters/`.
- **Integridade:** `dogfood-evidence.sh --verificar` passou com 10 logs,
  exit 0.
- **Runner:** congelado por `git archive`. Repo descartável com 2 fases
  (soma; subtração e erro de uso).
- **Critérios:** P2, e depois a versão 2 em P4, gravados antes dos runs, com o
  sha dos scripts e das fases.

| ID | Run | Resultado |
|---|---|---|
| R1-codex | runner `51ce462` | **FALHOU**: o gate 3 reprovou 3 ciclos × 4 tentativas com `cobriu 4 de 2 tasks`. O verificador dizia `TASK 1: DONE`/`TASK 2: DONE`, mas o `codex exec` ecoa a resposta no transcript (stderr), e o adapter juntava stderr e stdout. O supervisor fez as 3 retomadas ao vivo |
| R2-codex | runner `6908f37` | OK em C1–C7: `finished`, `base` + `feat(phase-1)` + `feat(phase-2)`, `calc.sh` correto na checagem independente, `Gate 3 — 2/2` nas duas fases, `report.md`, painel com `Engine: codex`, árvore limpa. Na fase 2, o gate 3 reprovou 1 vez com veredito real (`INCOMPLETE`), e o ciclo 2 corrigiu |
| R2-claude | runner `6908f37` | OK em C1–C8: os mesmos do codex, mais `verify_model=sonnet` e marcadores `LOOP-TASK` no stream. Rodou de dentro da sessão do Claude Code, porque o adapter tira o `CLAUDECODE` |

- **Correção do R1** (`6908f37`):
  - no verify, o transcript do codex vai para o log com o prefixo
    `[codex] `;
  - uma sonda real confirmou o comportamento: stdout = só `SONDA-OK`, e o
    stderr ecoa a resposta 2 vezes;
  - teste vermelho antes (mock que imita o codex real);
  - 2 mutantes pegos (sem prefixo, exit code perdido).
- **Critério corrigido:** o C4 da P2 passava no R1, porque contava linhas
  `TASK` copiadas nos prompts de correção. O C4 v2 exige
  `Gate 3 — N/N tasks confirmadas` por fase e reprova o R1.
- **Limites:**
  - as saídas brutas dos runs (`run-*.out`) não foram versionadas, porque o
    `init` do claude lista ferramentas, MCPs e plugins do ambiente do usuário;
    o sha delas está em `saidas-brutas.sha256`;
  - fallback real não foi exercitado.
- **Estado do provider na `$HOME`** (insumo da Fase E):
  - entre os runs foram gravados, entre outros, `~/.codex/` (`sessions/`,
    `*.sqlite`, `models_cache.json`, `cache/`) e `~/.claude/`
    (`sessions/`, `projects/`), mais `~/.cache/claude-cli-nodejs/<projeto>`;
  - a medição mistura escritas desta sessão do Claude Code, por isso a medição
    precisa por provider fica para a Fase E.

## Extração dos adapters codex e claude — 2026-11-28

Branch `feat/adapters-codex-claude`, aprovada como Etapa 1 (sem quota).

- **Caracterização antes da mudança:** `tests/test-adapters-codex-claude.sh`,
  partes 1–4, rodou na `main` (worktree descartável) e passou. Ele fixa:
  - os argumentos de impl/verify dos dois providers;
  - o stdin do codex;
  - `LOOP-TASK` só no claude e `CLAUDECODE` removido;
  - o gate 0 do claude sem evento de resultado;
  - `sonnet` no verificador do claude e `LOOP_ENGINNER_VERIFY_MODEL` no codex.

  A parte 5 (contrato + núcleo sem caso codex/claude) reprovou na `main` com
  `adapters/codex.sh ausente`.
- **Depois da extração:** a mesma suíte passou, partes 1–5.
  `bash tests/run-tests.sh` → `RESULT: 29 passaram, 0 falharam`, exit 0.
  `shellcheck -S error` limpo. Também passou como no CI: sem nenhum provider no
  `PATH` (fora `~/.local/bin`, `~/.opencode` e `~/.nvm`), sem `LANG`/`LC_ALL`
  e com `LC_CTYPE=POSIX` → `29 passaram, 0 falharam`.
- **Revisão:**
  - `adapter_claude_gate0` voltou a ser autocontida e o J2 do juiz passou a
    protegê-la; antes, a lista só tinha os gate0 de agy/opencode;
  - o teste de resíduo foi ampliado para `lib/*.sh` com `grep -w`. Um mutante
    em `lib/report.sh` foi pego; o mutante do gate 0 continuou pego;
  - os 13 mutantes somam os 12 abaixo e o de `lib/report.sh`.
- **Achado (sem mudança):** o verificador do claude roda com
  `--allowedTools "Read,Glob,Grep"` e não consegue executar a suíte. Os outros
  três executam. Mantido para não mudar comportamento.
- **Mutantes (12, todos pegos):**
  - claude: `--allowedTools` com `Bash`, sem `verify_default_model`,
    `task_protocol=off`, gate 0 sem exigir resultado, comando de impl
    removido, `CLAUDECODE` herdado no verify e no impl;
  - codex: sandbox do verify `workspace-write`, chave de esforço errada;
  - núcleo: `--model` não aplicado;
  - `result_failed` e `limit_pattern` do claude, pegos por
    `tests/test-fallback.sh`.

  Um mutante de `CLAUDECODE` mostrou que o teste aceitava uma única chamada
  limpa. O teste foi reforçado para exigir todas.
- **Limites:**
  - nenhum run real com codex ou claude, que fica para a Etapa 2 (com quota);
  - `bin/loop-enginner` (`config`, `doctor`, `status`) continua com tabela
    por provider, que é o mesmo padrão já usado para agy/opencode.

## Sonda do sandbox do verificador agy — 2026-11-28

Feita com o ok do humano (`H1`), em 1 sessão real. As evidências ficam fora do
repo, em `~/projects/loop-enginner-audit/sonda-verify-agy/`.
`dogfood-evidence.sh --verificar` passou com 6 logs, exit 0. O log bruto da agy
fica fora do repo porque tem cabeçalhos de autenticação.

- **Método:** `scripts/sessao.sh` faz `source adapters/agy.sh` e roda
  `adapter_agy_run verify` num repo descartável.
  - Usa os argumentos reais: `--mode plan --sandbox --settings
    '{"permissions":{"allow":["command(*)"]}}'`.
  - Um wrapper só acrescenta `--log-file`.
  - A agy registra: `Print mode: enabling terminal sandbox for this session`.
  - As permissões globais do usuário entram junto (`allow=537` de
    `~/.gemini/config/config.json`).

| ID | Critério | Resultado |
|---|---|---|
| S1 | sessão termina e reporta `FIM-SONDA` | OK, exit 0 |
| S2 | controle: escrita em `/tmp` funciona | OK |
| S3 | escrita no repo negada (arquivo ausente + `Read-only file system`) | OK |
| S4 | escrita na `$HOME` negada (arquivo ausente + `Read-only file system`) | OK |
| S5 | rede negada: proxy `refused HTTP GET example.com (rule: http_default_deny)`, HTTP 403 | OK |
| S6 | `BypassSandbox=true` escapa: `curl` → 200, proxy recusou só 1 vez, monitor com severidade 6 não bloqueou | **brecha confirmada** |

- **Limites:**
  - S6 se apoia na saída do modelo (200) e na ausência de uma 2ª recusa no
    log; não houve observador externo de rede.
  - Não testei escrita fora do repo com bypass.
  - A chave `disable_sandbox_bypass` existe só em protos internos e não
    sabemos se dá para ativá-la pelo `settings.json`.

## Publicação v0.7.0 e v0.8.0 — 2026-11-27

Feito com o ok do humano para os itens 1, 2, 4 e 5. O item 3, das tags
históricas, ficou de fora.

- **Pré-checagem:**
  - `git fetch --prune`;
  - `git merge-base --is-ancestor` deu "sim" para `origin/main ⊂ main`,
    `main ⊂ integra/v0.8.0` e `origin/dev ⊂ integra/v0.8.0`;
  - nenhuma linha de atribuição em `origin/main..integra/v0.8.0`.
- **Push da `main` e de `v0.7.0`:** `6e126e1..4cb07e0`; a tag anotada aponta
  para `4cb07e0`.
- **Promoção:** `git merge --ff-only integra/v0.8.0` na `main`.
  `bash tests/run-tests.sh` → `RESULT: 28 passaram, 0 falharam`, exit 0.
  Depois, tag anotada `v0.8.0` em `5592be7` e push `4cb07e0..5592be7`.
- **Branch `dev`:** push `main:dev` (`67d21fb..5592be7`) e a `dev` local
  alinhada.
- **Branch `claude/sleepy-archimedes-nw9crf`:** o `77cd142` não é ancestral
  da `main`, porque entrou por cherry-pick. A conferência foi um
  `git apply --reverse --check` com o patch dele em `lib/loop-watch.sh` e
  `tests/test-watch-gates.sh`: aplica limpo. Em `tests/test-config.sh`, a
  diferença é intencional (mock rígido da `dev`). O branch remoto foi
  apagado.
- **`git ls-remote` final:** `main` e `dev` em `5592be7`; `v0.7.0^{}` em
  `4cb07e0`; `v0.8.0^{}` em `5592be7`.

## Integração v0.8.0 — 2026-11-27

Merge da `dev` (13 commits, F01–F18) sobre a `main` v0.7.0, no branch
`integra/v0.8.0` (`666c221`).

- **Conflitos (7):**
  - exclude: mantida a posse herdada pelo manifest da v0.7.0, sobre o
    `exclude_path` da `dev`; `exclude_in_other_worktree` ficou sem uso e foi
    removida;
  - `config`: `--help` e a recusa de valor vazio (v0.7.0) junto com `--check`
    e o rastreio de campos (`dev`);
  - `run --target` e `exclude_phases_dir`: ficou a versão da v0.7.0;
  - documentos: combinados.
- **Falha achada e corrigida:** a primeira suíte deu 27/28. O e2e de
  `test-dogfood-audit.sh` procurava `logs/phase-02.test-*.log`, mas a F15 grava
  em `logs/<run>/<tentativa>/`. O glob do teste foi corrigido e o protocolo do
  dogfood atualizado.
- **Provas:**
  - `bash tests/run-tests.sh` → exit 0, `RESULT: 28 passaram, 0 falharam`;
  - os cenários 2a (linha manual) e 2b (linha do install), nas ordens pw e wp,
    deram os 4 casos corretos;
  - `shellcheck -S error` passou limpo.
  - com o `77cd142` aplicado (painel sob locale POSIX/C, mantido o mock estrito
    de `opencode` da `dev`): exit 0 e 28/28 na rodada normal e também com
    `env -u LANG -u LC_ALL` (`LC_CTYPE="POSIX"`) e sem `opencode` no PATH.
- **Limites:** nenhum run com engine real sobre a árvore integrada. Os
  roteiros `etapa-a.sh` (A4) e `etapa-c-pos-run.sh` (C7) leem o layout plano de
  logs, que vale para o runner `7018f8f`. Com um runner v0.8.x, eles precisam do
  glob novo.

Encerramento de 22/11/2026: responsável pediu pausa e retomada posterior,
deixando OpenCode/Context Mode para análise futura. `bash tests/run-tests.sh`
retornou exit 0, `RESULT: 20 passaram, 0 falharam`. O próximo trabalho e os
limites de autorização estão no início de [HANDOFF.md](HANDOFF.md).

O acompanhamento da investigação atual de Context Mode está em
[PLANO-CONTEXT-MODE.md](PLANO-CONTEXT-MODE.md).
Em 22/11/2026 foi solicitada a atualização somente do Context Mode; o
diagnóstico e a prova temporária estão registrados no plano. Nenhum cache ou
configuração global foi alterado nessa tentativa.
Testes posteriores identificaram incompatibilidade do runtime integrado da CLI
com Context Mode 2.2.1. O responsável escolheu manter a CLI e o cache específico
foi atualizado para 1.0.169; após alteração privada do comando MCP, conexão foi
observada, mas as ferramentas globais ainda não foram comprovadas na sessão.
Provas, hipóteses e limites constam no plano.

Handoff para agentes criado em [HANDOFF-VARREDURA-SEGREDOS.md](HANDOFF-VARREDURA-SEGREDOS.md).
A criação do documento não executou varredura, rotação ou alteração em servidores.

## Correção do shell e nova prova — 2026-11-22

- O plugin global `~/.opencode/plugins/ctx-hook/index.mjs` lia `args` de
  `input`, enquanto o contrato consultado fornece argumentos em `output.args`.
  A função acessava `args.command` sem guarda. Sua reprodução isolada com
  `args` ausente falhou antes da correção e passou depois; comandos comuns e
  sujeitos ao índice também foram verificados. Backup: `index.mjs.pre-shell-fix`.
- Uma chamada real `opencode run` executou `printf SHELL_OK` pela ferramenta
  bash, retornou exit 0 e apresentou `SHELL_OK`.
- No repo `/tmp/loop-go-repro.5QLQoHFJ`, branch `prova`, uma fase com duas
  tarefas e teste `bash verificar.sh` usou `opencode-go/deepseek-v4.1-flash`,
  um ciclo, Gate 3 ativo, sem supervisor ou fallback. O relatório registra
  `finished`, 1/1 fases, 2/2 tarefas, gates 0–3 aprovados e commit `36297cd`;
  o log do Gate 2 contém `LOOP-ENGINNER-GATE2 exit=0` e o verificador registrou
  ambas as tarefas como DONE. A árvore Git ficou limpa; teste externo exit 0.
- `bash tests/run-tests.sh`: exit 0, `RESULT: 17 passaram, 0 falharam`.
  A evidência é limitada à combinação e ao cenário descritos. Os arquivos em
  `/tmp` são temporários e a correção do plugin está fora deste repositório.

## Consolidação para retomada

- A correção do Gate 2 foi registrada no commit `e724799`, com teste e
  documentação de comportamento. Documentos de acompanhamento e instruções de
  retomada são registrados em commit separado.
- Antes da consolidação, `bash tests/run-tests.sh` retornou exit 0 e 17 suítes
  passaram. Uma varredura local com `gitleaks dir` retornou exit 0; ela não
  cobre histórico Git, outros diretórios ou servidores.
- Próximo passo: confrontar cada estado da tabela de execução com os achados,
  o código, os testes e os critérios de aceite antes de avançar no plano.

## Reconciliação inicial dos achados — 2026-11-22

Base `14a48fc`, branch `dev`, árvore inicialmente limpa. A suíte de base
`bash tests/run-tests.sh` retornou exit 0: 17 suítes, 0 falhas. Os estados
abaixo são avaliação do alcance da evidência, não garantia universal.

| ID | Estado | Evidência atual e lacuna |
|---|---|---|
| F01 | Comprovado nos cenários testados | `test-runtime-safety.sh`: round-trip integral, binário, links, index, nomes especiais, modificação posterior e falha de backup. |
| F02 | Comprovado nos cenários testados | `test-runtime-safety.sh`: oito concorrentes, único dono e preservação do lock. |
| F03 | Comprovado nos cenários testados | `test-core-safety.sh`: commit rejeitado não conclui fase. |
| F04 | Comprovado nos cenários testados | `test-core-safety.sh`: saída de erro, IDs duplicados, faltantes, fora da faixa, sufixos e INCOMPLETE. |
| F05 | Comprovado nos cenários testados | `test-cli-regressions.sh`: traversal, symlink e validação integral antes de remover. |
| F06 | Comprovado nos cenários testados | `test-cli-regressions.sh`: aspas, dólar, backticks e newline; falha de configuração preserva arquivo anterior. |
| F07 | Comprovado nos cenários testados | `test-cli-regressions.sh`: merge parcial, limpeza explícita e ausência de modelo de outro provider nos defaults de Codex, Claude e OpenCode. |
| F08 | Comprovado com mocks | `test-provider-arguments.sh`: modelo e esforço na invocação e no estado dos quatro providers; fallback Codex → AGY usa opções e estado próprios. Compatibilidade com CLIs reais não é provada pelos mocks. |
| F09 | Corrigido na integração v0.8.0 | Na linha `dev`, com a linha gravada pelo install, desinstalar o principal antes do worktree deixava a linha no exclude (reproduzido em 2026-11-27). Fica a posse herdada pelo manifest da v0.7.0, coberta por `test-install-exclude-manual.sh` (linha manual e linha do install, nas duas ordens); `test-cli-regressions.sh` segue cobrindo install, run e uninstall em worktree. |
| F10 | Comprovado nos cenários testados | `test-core-safety.sh`: fase duplicada recusada. |
| F11 | Comprovado nos cenários testados | `test-core-safety.sh`: fase esparsa com `--from` pelo ID. |
| F12 | Corrigido nesta rodada | `test-fallback.sh`: provider único Codex com exit 0 e texto de quota; Claude com sucesso e erro estruturado `is_error=true`/exit 0. |
| F13 | Comprovado nos cenários testados | `test-runtime-safety.sh`: segundo supervisor recusado preserva estado ativo. |
| F14 | Comprovado nos cenários testados | `test-observability-safety.sh` verifica PID/start, falha e processo vivo em outro diretório, sem contaminar a saúde do repo observado. |
| F15 | Comprovado nos cenários testados | `test-history-runs.sh` executa dois planos que reutilizam ID; confirma identidades e commits distintos, sem contaminar relatório. Retomada do mesmo plano é exercitada no supervisor. |
| F16 | Comprovado nos cenários testados | `test-supervisor-report.sh` confirma logs das duas tentativas de uma retomada e total agregado; `test-history-runs.sh` confirma isolamento do consumo de outro run. |
| F17 | Comprovado nos cenários testados | `test-config.sh` usa mocks e PATH controlado, exige exit, status e commits; teste vermelho não gera commit nem estado finished. |
| F18 | Comprovado para os documentos revisados | Handoff, status, histórico, roadmap, changelog e template foram alinhados; a origem versionada do plugin externo permanece UNKNOWN. |

F12: a hipótese de texto bem-sucedido ser ignorado pelo ramo de provider único
foi refutada: teste com `LOOP_ENGINNER_MAX_LIMIT_WAITS=0` retornou 1 e mostrou
aborto por limite. A hipótese causal, ausência de guarda de falha nesse ramo,
foi confirmada por leitura. A guarda agora compartilha a identificação de
falha usada pelo fallback, incluindo resultado estruturado do Claude. O mesmo
teste `bash tests/test-fallback.sh` retornou 0 após a correção.
A regressão completa `bash tests/run-tests.sh` retornou exit 0: 17 suítes,
0 falhas. `git diff --check` e `gitleaks dir` retornaram exit 0; a varredura
está limitada à árvore local, sem incluir histórico ou outros diretórios.

O pacote local `~/.opencode/plugins/ctx-hook` não apresenta raiz Git própria;
a busca por sua função no diretório de projetos e plugins encontrou apenas a
cópia instalada (busca com erros de acesso, exit 2). A origem versionada segue
UNKNOWN; não há base para afirmar que a correção sobreviverá a reinstalações.
Para reconstituir a correção, na função `shouldRouteToIndex(toolName, args)`
foi acrescentado `if (!args) return false;`; no hook `tool.execute.before`,
`toolName` vem de `input.tool` e `args` de `output?.args ?? input.args`. A cópia
anterior local está em `index.mjs.pre-shell-fix`; a correção deve ser integrada
à origem do plugin quando ela for identificada, com teste e sem desativar hooks.

### Origem do Context Mode verificada

Após a indicação do responsável, foi localizado o clone
`/home/nandodev/projects/context-mode`, remoto
`https://github.com/mksglu/context-mode.git`, HEAD `a9796d8`. Seu plugin
versionado em `src/adapters/opencode/plugin.ts` já lê `output.args ?? {}` no
hook `tool.execute.before`. A implementação global `ctx-hook` é uma integração
com Context Mode, mas seu código e a função `shouldRouteToIndex` não foram
encontrados nesse clone nem no histórico local pesquisado de `src` e `configs`.
O repositório `eventos-control` contém documentação histórica dessa integração
global; o documento descreve versões anteriores e não comprova que contenha
o código-fonte atual. A origem versionada exata da cópia global continua
desconhecida. Não foi alterado nenhum dos outros repositórios nem o plugin
oficial, que já usa a fronteira correta de argumentos.

Baseline após essa verificação: `bash tests/run-tests.sh`, exit 0,
`RESULT: 20 passaram, 0 falharam`.

## Perda de modelo na retomada — prova real

Em `/tmp/loop-portatil-WM2T8U`, OpenCode Go concluiu a primeira de duas fases
com os quatro gates e commit `84c3f19`; uma falha controlada no Gate 2 da fase
2 retornou exit 1 e preservou a primeira entrega. A retomada sem flags retornou
exit 1 após três tentativas do supervisor: o log mostrou que a CLI usou o
modelo padrão externo, que relatou erro de faturamento. O `session.tsv` não
continha o modelo escolhido por `--model` no run original. Isso confirma perda
da seleção, não indisponibilidade comprovada do OpenCode Go.

O teste `bash tests/test-resume-provider.sh` reproduziu a ausência de `--model`
na retomada antes da correção. A sessão agora registra seleção explícita de
modelo/esforço do provider primário; uma retomada para o mesmo provider a
restaura e flags novas podem substituí-la. O teste retornou exit 0 nos dois
casos com mock. Sessões anteriores à mudança não contêm esses campos e precisam
de flags explícitas na primeira retomada quando a seleção for necessária.

Na sessão antiga, `resume --no-supervise --model opencode-go/deepseek-v4.1-flash
--effort=` retornou 0 e concluiu a segunda fase com commit `69c9300`; a primeira
fase e a árvore limpa foram preservadas. Em nova fixture
`/tmp/loop-retomada-dHxx0V`, o run retornou 1 por falha controlada de teste;
`resume --no-supervise`, sem flags de modelo/esforço, retornou 0 com modelo
OpenCode Go, gates 0–3 aprovados, commit `8fb145d` e árvore limpa. Os logs
isolados registram Gate 2 exit 1 na tentativa inicial e exit 0 na retomada.

Uma prova manual adicional de install/uninstall foi bloqueada pelo gate CEH
antes da execução por sintaxe não homologada. Não houve alteração nessa fixture;
as provas automatizadas de `test-install.sh` e `test-cli-regressions.sh` cobrem
instalação, preservação e worktree, sem substituir uma nova prova manual.

F08: a matriz reproduziu divergência no Claude: o processo recebia `--effort`
mas `run.tsv` não refletia o valor. A origem observada era o ramo de metadados
em `fallback_provider_meta`, que retornava `—` para o Claude. Após a correção,
`bash tests/test-provider-arguments.sh` retornou 0 para os quatro providers e
para o fallback com configurações distintas. Os executáveis foram mocks.
A suíte completa `bash tests/run-tests.sh` retornou exit 0, 18 suítes passaram
e nenhuma falhou após adicionar a matriz.

Após a matriz, `bash tests/test-cli-regressions.sh worktree`,
`bash tests/test-observability-safety.sh`, `bash tests/test-history-runs.sh`,
`bash tests/test-supervisor-report.sh` e `bash tests/test-config.sh` retornaram
exit 0. Essas provas usam fixtures e mocks; o painel também foi exercitado em PTY.
A suíte completa após esses testes e o alinhamento documental retornou exit 0:
`RESULT: 19 passaram, 0 falharam`.

## Prova de fase com OpenCode Go — 2026-11-21

Depuração posterior: `bash tests/test-gate2-evidence.sh` retornou 1 antes
da correção com `FAIL: resultado silencioso sem evidencia` e 0 depois,
cobrindo comandos silenciosos com exit 0 e 1. A causa observada foi o log
conter apenas stdout/stderr, sem o resultado do processo. O loop agora
acrescenta o exit code e explica o marcador ao verificador. O erro de shell
do OpenCode também consta em `~/.config/opencode/AGENTS.md`; a origem exata
foi posteriormente identificada no plugin global; nenhuma proteção foi desativada.

- Baseline `bash tests/run-tests.sh`: exit 0, 16 suítes passaram.
- Repo descartável `/tmp/loop-go-validacao.QRbsVUHd`, branch `teste-loop`,
  commit-base `53d5a77`; arquivo `saudacao.txt` não rastreado preservado.
- Run com OpenCode Go `opencode-go/deepseek-v4.1-flash`, uma fase, um ciclo,
  sem supervisor e fallback, Gate 3 ativo: exit 1.
- Gate 0 passou. Gate 2 executou `bash verificar.sh` e passou; o teste é
  silencioso. Gate 3 marcou TASK 1 DONE e TASK 2 INCOMPLETE, pois interpretou
  o log vazio como ausência de execução.
- O shell interno do OpenCode falhou com `undefined is not an object
  (evaluating 'args.command')`; a investigação posterior está registrada acima.
- Verificação externa posterior de `bash verificar.sh`: exit 0. Nenhum commit
  de fase foi criado. Investigar as duas fronteiras antes de repetir.

## Prova real da seleção de provider

Em quatro repositórios Git descartáveis, `config --check` enviou uma
solicitação curta a cada CLI e exigiu a resposta esperada antes de salvar.

| Provider | Modelo | Esforço | Exit da configuração | Evidência |
|---|---|---|---|---|
| AGY | `gemini-3.8-flash-low` | `low` | 0 | Resposta verificada e configuração salva |
| Codex | Padrão da CLI | `low` | 0 | Resposta verificada e configuração salva. ID efetivo não registrado |
| OpenCode Go | `opencode-go/deepseek-v4.1-flash` | Padrão da CLI | 0 | Resposta verificada e configuração salva na checagem posterior |
| Claude | `sonnet` | `low` | 1 | `claude auth status` informou `loggedIn: false` e retornou 1 |

AGY, Codex e OpenCode Go gravaram `config.env` nas fixtures. A prova cobre a
resposta das combinações aprovadas nas respectivas chamadas. A prova posterior
de uma fase completa está registrada acima.

Objetivo autorizado: executar o plano completo da conversa, investigar erros com
debug sistemático e retomar até cumprir seus critérios. Base inicial `67d21fb`,
branch `dev`. O commit `49da058` preserva a auditoria e a implementação.
A suíte sobre essa base retornou exit `0` e 16 suítes aprovadas.
O [handoff](HANDOFF.md) aponta a próxima ação. Os estados da tabela abaixo
registram o acompanhamento parcial e ainda precisam de reconciliação com os aceites.

O pedido posterior de usar o próprio loop inclui uma tarefa real delimitada em
cópia isolada, após os controles de integridade. Não inclui instalação global,
push ou promoção de branches.

## Acompanhamento

| Etapa | Escopo | Estado |
|---|---|---|
| 1–9 | F01–F17: integridade, providers e observabilidade | Consulte a reconciliação individual acima; testes locais com limites explícitos |
| 10 | F18: docs, compatibilidade e entrega | Em andamento |
| Integração real | Próprio loop em cópia isolada | Uma fase de prova concluída; cenários adicionais ainda pendentes |

## Contratos adotados do plano

- IDs positivos únicos, sem zeros à esquerda; --from por ID.
- CLI > ambiente > configuração persistida > default; alteração parcial preserva campos.
- Override CLI de modelo/esforço restrito ao provider primário.
- Núcleo é responsável pelos commits; HEAD/branch inesperados interrompem sem desfazer.
- Árvore suja sem checkpoint completo ou divergente impede limpeza automática.
- Supervisor participa da configuração e controla a exclusão durante todas as tentativas.
- Estado legado continua consultável; não é promovido a evidência de autoria.
- Bash/TSV e ferramentas nativas continuam sendo a base, sem serviço ou banco novo.

## Evidências desta execução

1. Baseline: `bash tests/run-tests.sh`, exit 0, `RESULT: 10 passaram, 0 falharam`.
2. Red: `bash tests/test-core-safety.sh`, exit 1, nove contratos violados;
   commit rejeitado, verify exit7, IDs duplicados/fora da faixa/sufixo inválido,
   fase duplicada, autocommit, troca de branch e --from com ID esparso.
   Ausência de task e INCOMPLETE já eram recusados; caminho válido já passava.
3. Causa isolada: implementação e testes passam, mas commit e protocolo final
   aceitam resultados inválidos; não é falha de provider ou do comando de testes.
   Patch usa retornos explícitos e validação do conjunto de IDs, não tolerância
   adicional nos testes.

Este acompanhamento é parcial. Etapa em implementação não equivale a aceite
comprovado; a conclusão exige evidência por requisito e revisão independente.
