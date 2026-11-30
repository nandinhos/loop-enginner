# HANDOFF — Loop Enginner

Atualizado em 2026-11-29. Destinatário: o próximo agente e o humano que o
conduz.

## Estado atual (leia primeiro)

- **Branch `feat/isolamento`, último código em `6cc06e6`**; este registro
  está no commit de docs seguinte. Todas as
  mudanças citadas como "sem commit" nos registros abaixo já estão
  commitadas (`93c7b13`, `017f33f`, `6cc06e6`).
- **Remoto:** push feito em 2026-11-29 com ok do humano (`86c9998..8ebe08d`);
  `origin/feat/isolamento` sincronizada. Novos pushes só com o ok do humano.
- **Linha de base:** `CI_REQUIRE_BWRAP=1 bash tests/run-tests.sh` → exit 0,
  38 passaram, 0 falharam (conferido em 2026-11-29 sobre `6cc06e6`).
- **Publicado anteriormente:** v0.7.0 e v0.8.0 (`main` e `dev` no remoto em
  `5592be7`, tags enviadas).
- **Proteção do estado dos providers (itens 3/4) implementada e comprovada
  só com mock** (2026-11-29). O desenho foi aprovado pelo humano: descartar
  histórico e bancos, credencial por promoção condicionada, testes só com
  mock. Detalhes em `docs/dogfood/ESTADO-PROVIDERS.md` ("Desenho adotado").
  Suíte com bwrap obrigatório: exit 0, 39 passaram. Correções da revisão
  (promoção no guard, raiz fora de área gravável, validação de todas as
  credenciais antes de gravar) estão no commit `fix (isolamento)` seguinte.
- **Link de plugins do AGY:** movido para `plugins.bak-agy_iso_home`
  (opção 1 do humano, L0-LINK). O backup é reversível. Apagá-lo cabe ao
  humano.
- **Sondas reais feitas (L1–L3):** Codex e AGY passam no novo layout, depois
  de `installation_id` do Codex virar `scratch`. Login preservado; renovação
  UNKNOWN.
- **Aceites em 2026-11-29:**
  - A4 Codex: aprovado.
  - A5: aprovado.
  - A4 AGY: pendente. O 1º run expôs `bin/agentapi` somente leitura, e o
    commit `8e84033` adicionou o tipo `copia`. O 2º run caiu em cota
    esgotada (429, reabre por volta de 2026-12-04 19:20 -03).
  - Evidências em `~/projects/loop-enginner-audit/aceites-isolamento-20261129/`
    (`a4/`, `evidencia/`).
- **Chamadas Git fora do sombreamento revisadas (2026-11-29):** todas ocorrem
  depois da checagem de alerta. Supervisor e núcleo chamados direto ganharam
  teste, com 2 mutantes pegos. Item do plano fechado.
- **Cota sem desperdício (2026-11-29):** corrigido o achado do 429. O run
  para com exit 4 e o horário do reset, sem ciclos nem retomadas. Suíte:
  exit 0, 40 passaram.
- **Próxima ação, quando houver cota do AGY:**
  - criar `repo-agy-3` com `RUNNER=8e84033 bash a4/scripts/preparar.sh agy 3`
    (ou com o runner do HEAD da época);
  - fazer o run com `TMPDIR=a4/tmp ... run --engine agy --isolate --test-cmd 'bash tests/test-calc.sh'`;
  - conferir com `pos-run.sh` e `pos-isolate.sh`;
  - rodar `sonda-fora.sh agy impl agy-home` e `sonda-fora.sh agy verify agy-bypass`;
  - registrar tudo PRE/RES. A autorização do humano já cobre os aceites.
- **Depois:**
  - versionamento e push, quando o humano disser que está tudo ok (decisão
    dele em 2026-11-29: tornar funcional primeiro);
  - layouts de Claude e OpenCode, medidos com strace e sondados, com nova
    autorização;
  - fronteira de IPC/keyring. O item 2
  (git concorrente no host) já foi tratado: painel sem git sob isolamento ou
  com alerta, alerta persistente que bloqueia retomada e CLI que detecta o
  alerta antes do Git. A revisão das demais chamadas Git foi concluída em
  2026-11-29.
- **Depois:** aceites A4/A5 com Codex e AGY. Já autorizados pelo humano em
  2026-11-29 e ainda não executados. Só rodar depois das sondas do novo
  layout.
  Phase 4: o CI remoto com bwrap ainda não foi observado.
- **Auditoria dos aceites:**
  `~/projects/loop-enginner-audit/aceites-isolamento-20261129/evidencia/`,
  lacrada (`i` no registrador, `a` nos índices e em `logs/`). Para verificar:
  `DOGFOOD_EVIDENCE_DIR=~/projects/loop-enginner-audit/aceites-isolamento-20261129/evidencia ~/projects/loop-enginner-audit/aceites-isolamento-20261129/evidencia/registrar.sh --verificar`
  → exit 0, 7 logs (sem a variável, retorna exit 2).
- **`strace` temporário:** está em `/tmp/loop-strace.HwAVkk` (6.8, extraído
  sem sudo) e some num reboot. Se faltar, prepare de novo antes de novas
  medições.

## Ponto de retomada

Registros em ordem cronológica inversa. Menções a "HEAD `017f33f`" e "sem
commit" refletem o momento de cada registro e foram superadas pelo estado
atual acima.

- **Adapter indisponível:** `fallback_provider_meta` agora retorna falha para
  `state_dirs` e `env_vars` quando o adapter não pode ser carregado. O teste
  específico retornou 1 antes (`adapter indisponivel foi tratado como estado
  vazio`) e 0 após a correção. Suíte com bwrap obrigatório: exit 0, 38
  passaram. Uma asserção adicional confirmou que o sandbox não inicia; teste
  específico e ShellCheck retornaram 0. A integridade do conteúdo dos
  diretórios dos providers e A4/A5 continuam pendentes. Branch
  `feat/isolamento`; alterações integram o checkpoint que contém este registro.
- **Medições reais com strace em 2026-11-29:** Codex e AGY foram executados
  uma vez cada, em `verify`, com os diretórios de estado atuais e bwrap; ambos
  retornaram 0 e `TASK 1: DONE`. PRE/RES A2-CODEX e A2-AGY e hashes dos
  traces constam em `~/projects/loop-enginner-audit/aceites-isolamento-20261129/evidencia/`;
  `--verificar` retornou 0, sete logs. O Codex abriu `auth.json` para leitura;
  o AGY abriu `antigravity-oauth-token` para leitura e substituiu
  `credential-user-scope` via rename bem-sucedido. Não se observou rotação de
  token nem se comprovou estado mínimo. Login do Codex após sonda retornou 0;
  A4/A5 e proteção do estado continuam pendentes. `CI_REQUIRE_BWRAP=1 bash
  tests/run-tests.sh`: exit 0, 38 passaram. Branch `feat/isolamento`, HEAD
  `017f33f`, alterações anteriores e estes registros ainda sem commit.
- **Retomada de proteção:** `CI_REQUIRE_BWRAP=1 bash tests/run-tests.sh`
  retornou exit 0, 38 passaram. Consulta Context7 ao bubblewrap confirmou que
  `--tmp-overlay` usa camada superior temporária, indisponível no executável
  local conforme a verificação anterior; não resolve por si só rotação de
  credenciais ou acesso a keyring. Nenhuma alteração funcional nem sessão
  real foi executada nesta retomada. Próxima ação continua sendo projetar e
  testar a fronteira de estado preservando autenticação; A4/A5 seguem
  autorizados e pendentes. Branch `feat/isolamento`, HEAD `017f33f`; mudanças
  permanecem sem commit conforme lista abaixo.
- **Auditoria dos aceites lacrada:** após comando executado pelo usuário,
  `lsattr -d` confirmou `i` no registrador e `a` nos dois índices e em
  `logs/`. O SHA-256 confere com o valor abaixo; H1 registrado no índice
  humano. PRE/RES P0 comprovou que bwrap inicia (`exit 0`); `--verificar`
  retornou 0, um log verificado. Nova linha de base com bwrap obrigatório:
  exit 0, 38 passaram. Nenhuma sessão real foi iniciada nesta retomada; a
  autorização de Codex e AGY continua válida. Proteção do conteúdo do estado
  ainda pendente; registrar os aceites finais somente após sua implementação.
- **Aceites A4/A5 autorizados em 2026-11-29:** usuário autorizou novas
  sessões reais controladas de Codex e AGY em repositórios descartáveis, com
  registro de evidências. Nenhuma foi executada nesta retomada. Suíte de base
  `CI_REQUIRE_BWRAP=1 bash tests/run-tests.sh`: exit 0, 38 passaram. Preparada
  auditoria em `~/projects/loop-enginner-audit/aceites-isolamento-20261129/`;
  agora lacrada conforme o registro acima. O isolamento do conteúdo do
  estado dos providers permanece pendente, e o run não deve ser apresentado
  como comprovação dessa proteção antes de implementada. Branch
  `feat/isolamento`, HEAD de referência `017f33f`; alterações anteriores e
  estes registros continuam sem commit.
- **Consulta OpenCode sob raiz somente leitura:** `opencode auth list` sob
  `strace`/bwrap encerrou com 1 no trace; a saída do comando não foi preservada.
  O trace registrou tentativa de abrir o log do OpenCode para escrita com
  `EROFS`. Isso não estabelece a causa definitiva nem o estado do login.
  Não houve sessão de modelo. O goal continua bloqueado e as proteções do
  conteúdo do estado e os aceites reais seguem pendentes.
- **Retomada de proteção após solicitação de conclusão:** metadados `env_vars`
  agora também são fail-closed; teste vermelho antes e verde depois; suíte
  `CI_REQUIRE_BWRAP=1 bash tests/run-tests.sh` retornou exit 0, 38 passaram.
  `strace` 6.8 foi obtido e extraído sem sudo em `/tmp/loop-strace.HwAVkk`;
  smoke com bwrap retornou 0. `codex login status` sob raiz somente leitura
  retornou 0 e `Logged in using ChatGPT`; trace de arquivos observou abertura
  de `auth.json` e `config.toml` para leitura, sem conteúdo em logs. Isso não
  prova renovação nem integridade do estado. Não houve sessão de modelo nova.
  Próximo passo: projetar e implementar o tratamento do estado sem sobrescrever
  credenciais não verificadas, com testes adversos e sem presumir acesso a
  keyring. Mudanças sem commit: os arquivos já listados abaixo, acrescidos
  desta correção e dos registros desta retomada.
- **Proteção do estado em andamento:** correção fail-closed impede iniciar
  provider isolado quando a leitura de `state_dirs` falha; lista vazia válida
  continua aceita. Teste específico falhou antes e passou depois; suíte com
  bwrap obrigatório retornou exit 0, 38 passaram, 0 falharam. O conteúdo dos
  diretórios de estado legítimos ainda é gravável no host: a proteção solicitada
  não está concluída. Próxima ação: desenhar e validar o isolamento de estado,
  preservando autenticação e tratando rotação/IPC, sem repetir engines reais
  além da autorização já usada. Mudanças sem commit: `lib/fallback.sh`,
  `lib/loop.sh`, `tests/test-isolate-state-metadata.sh`, README, CHANGELOG,
  HANDOFF, STATUS e EXECUTION.
  Revisão posterior identificou que o helper intermediário ainda ignorava o
  erro real do adapter; corrigido com teste vermelho antes e verde depois.
  Nova suíte completa: exit 0, 38 passaram, 0 falharam. A integridade do
  conteúdo dos diretórios de estado continua pendente.
- **Claude autorizado e sondado em 2026-11-29:** uma sessão `verify` sob
  bwrap com `~/.claude` e `~/.claude.json` retornou `exit=0` e
  `TASK 1: DONE`. A saída foi observada na conversa, sem PRE/RES; não prova
  leitura efetiva, conjunto mínimo, renovação ou integridade do estado.
  A autorização cobriu uma sessão; não repetir sem nova autorização. As
  três mudanças sem commit estão em HANDOFF, STATUS e EXECUTION.
- **Sondas reais autorizadas em 2026-11-29:** uma sessão `verify` de cada um
  de Codex, AGY e OpenCode foi executada com os diretórios amplos de estado
  atuais; cada engine reportou `exit=0` e `TASK 1: DONE`. Claude não rodou.
  As saídas foram observadas na sessão, mas não registradas pelo protocolo
  PRE/RES; o roteiro não fornece seu diretório temporário e sempre retorna 0
  depois da chamada. Sem `strace`, não há lista de arquivos acessados, mínimo
  de estado, prova de renovação ou validação de integridade. Essas sondas não
  concluem A2/A4/A5. A autorização cobriu uma chamada por provider; não repetir
  sem nova autorização. Próxima ação: definir uma medição auditável e segura,
  e tratar o estado gravável dos providers. Mudanças sem commit: HANDOFF,
  STATUS e EXECUTION.
- **Retomada após `93c7b13`:** branch `feat/isolamento`, árvore inicialmente
  limpa e um commit à frente da referência remota local. Base
  `CI_REQUIRE_BWRAP=1 bash tests/run-tests.sh`: exit 0, 37 passaram, nenhuma
  falha. O gate CEH bloqueou antes da execução uma prova com diretório e
  provider fictícios por sintaxe composta não homologada, classificando o
  ambiente como `STAGING`; não contornar o bloqueio. Próxima ação: revisar os
  controles necessários para uma prova autorizada e o estado dos providers;
  nenhum provider real foi executado nesta retomada. README e CHANGELOG
  explicitam que o estado gravável do provider não tem integridade protegida.
  Alternativas, riscos e critérios a comprovar estão em
  `docs/dogfood/ESTADO-PROVIDERS.md`. Esse documento e as correções do
  relatório integram o checkpoint que contém este handoff.
  Revisão upstream de `rev-parse` e `core.fsmonitor` registrada em EXECUTION;
  não comprova todas as chamadas indiretas. Gate CEH bloqueou `git --version`
  por opção global não homologada; não contornar.
  Relatório chamado de subdiretório agora encontra estado ancestral antes de
  consultar Git, sem atravessar `.git` aninhado; teste vermelho antes e verde
  depois. Suíte local com bwrap obrigatório: exit 0, 37 passaram, 0 falharam.
  Checagem apenas de existência encontrou os caminhos padrão de auth do Codex
  e de auth e banco do OpenCode; isso não identifica o backend ativo. O socket
  `/run/user/1000/bus` não foi encontrado. Nenhum conteúdo de credencial foi
  lido. Sondas reais continuam exigindo autorização explícita e ambiente seguro.
  `bwrap --help` confirma ausência de opções de overlay no executável atual;
  alternativas nativas e seus limites estão em `ESTADO-PROVIDERS.md`.
  `strace`, `perf`, `inotifywait`, `bpftrace` e `ltrace` não foram encontrados
  no PATH. Nenhuma ferramenta de rastreamento foi instalada nesta retomada.
  `PHASES-v0.9.0-isolamento.md` foi reconciliado: A2 parcial, proteção do
  estado e Git fora do processo principal pendentes, CI remoto não comprovado.
  Esse plano integra o mesmo checkpoint.
- **Retomada da conclusão do isolamento (2026-11-29):** branch
  `feat/isolamento`, HEAD de referência `86c9998`. Linha de base executada:
  `bash tests/run-tests.sh`, exit 0, 33 suítes passaram; os testes de bwrap
  rodaram. O painel deixou de chamar Git quando o estado indica isolamento;
  `dirty` mostra `—`. Teste específico vermelho antes e verde depois; suíte
  completa após a mudança: 34 passaram, 0 falharam. O guard agora registra
  `state/isolate.alert` e o supervisor bloqueia retomada automática; teste
  com mock confirmou o cenário. O alerta preventivo agora é criado antes da
  sessão e do gate 2; teste confirmou presença na sessão e limpeza após guard.
  O teste específico confirmou falha de criação e presença no gate 2 a partir
  do host. Uma sessão com mock interrompida por SIGTERM preservou o alerta e
  recusou retomada. Relatório isolado ou com alerta não chama Git e omite
  diffstat; teste falhou antes e passou após correção. Suíte posterior: 35
  passaram, 0 falharam. O hook `isolate_alert` executa dentro do sandbox:
  teste reproduziu um fsmonitor adulterado executado no host antes da
  correção e confirmou que o hook roda sem escrever na HOME depois. Auditoria
  externa desse hook pode falhar por estar fora dos caminhos graváveis.
  A CLI detecta alerta pendente antes de consultar Git em `run`, `resume` e
  `supervise`, inclusive em subdiretório. Suíte final: 36 passaram, 0 falharam;
  uma execução anterior falhou no teste PTY do painel e passou ao repetir,
  causa desconhecida. Falta revisar as demais chamadas Git no supervisor;
  não considerar o isolamento completo. Próxima ação: cobrir essas lacunas.
  Levantamento de providers em `EXECUTION.md`: auth pode usar arquivos ou
  keyring, e tokens podem rotacionar; backend efetivo e persistência segura
  permanecem desconhecidos. Não gravar automaticamente credenciais da sessão
  no estado original sem definir integridade, concorrência e recuperação.
  `isolate_args` agora recusa caminhos de estado que sobrepõem HOME, worktree
  ou diretórios Git (incluindo worktree ligado); teste específico passou e
  suíte completa retornou exit 0, 36 passaram. Diretórios legítimos de estado
  seguem graváveis por inteiro: persistência segura ainda não foi resolvida.
  Correção adicional protege a HOME real quando o runner está fora dela e
  recusa estado dentro do runner. O workflow agora instala bubblewrap e exige
  os testes; `CI_REQUIRE_BWRAP=1 bash tests/run-tests.sh` passou localmente:
  37 suítes, 0 falhas. CI remoto ainda não foi executado nesta revisão.
  Painel com alerta pendente também deixa de chamar Git mesmo quando o estado
  anterior indica isolamento desligado; teste vermelho antes e verde depois.
  Suíte local com bwrap obrigatório: exit 0, 37 passaram, 0 falharam.
  Claude fica fora das sondas reais nesta rodada por limite de quota.
  As mudanças desta retomada integram o commit de checkpoint que contém este
  handoff; confronte `git status` e `git log -1` para o estado posterior.
- **Fase E em andamento (2026-11-28, branch `feat/isolamento`, sem push):**
  - aceite A1 feito com prova estruturada, em
    `~/projects/loop-enginner-audit/fase-e/evidencia/` (H1, A1-*). Os
    mecanismos para desligar MCP:
    - claude: `--strict-mcp-config`;
    - codex: `exec --ignore-user-config`;
    - agy: `--settings` com `"deny":["mcp(*)"]` (impl e verify);
    - opencode: `XDG_CONFIG_HOME` temporário vazio;
    - todos com opt-in `LOOP_ENGINNER_ALLOW_MCP=1`;
  - **Phase 1 concluída:** MCP desligado nos quatro adapters, 30/30 e 5
    mutantes pegos;
  - **Phase 2 concluída:** `lib/isolate.sh` + `tests/test-isolate.sh`, com
    15 casos; ainda não ligado ao run. Passou por 4 rodadas da revisão de
    segurança (11 achados corrigidos);
  - **A2/A3 concluídos:** diretórios de estado medidos e sandboxes aninhados
    funcionando nos quatro providers (tabela em `EXECUTION.md`);
  - **Phase 3 concluída:** `--isolate` com sessões, gate 2 e todo git do
    motor no sandbox, além do guard de impressão digital; 33/33 e 9
    mutantes pegos;
  - **Revisão de segurança da Phase 3 (4 achados):**
    - **item 1, corrigido:** `.loop-enginner/` fica sempre somente leitura;
    - **item 2, tratado em 2026-11-29 (ver "Estado atual"; falta revisar
      as demais chamadas Git do supervisor):** git concorrente no host. O `watch` roda
      `git status` durante a sessão; o supervisor chama git e retomaria
      depois de um abort por adulteração. Proposta: um shim `git` no `PATH`
      dos processos filhos, `watch` sem git sob isolamento, e alerta
      persistente que bloqueia a retomada até o humano revisar;
    - **itens 3 e 4, pendentes (mudança de desenho):** os diretórios de
      estado dos providers ficam graváveis inteiros e contêm config e
      binários que executam depois, no uso normal do provider (hooks e MCPs
      em `~/.claude.json`, `config.toml`, `~/.gemini/antigravity/bin`, plugins
      no cache do opencode). Proposta: estado em tmpfs, só os arquivos de
      autenticação gravados de volta e o restante necessário montado somente
      leitura. Exige nova medição por provider (cota);
  - referência histórica de CI com bwrap; o workflow atual foi ajustado nesta
    retomada, e o resultado remoto dessa alteração ainda não foi observado;
  - **próxima ação (superada; ver "Estado atual"):** item 2; depois os itens 3/4, com ok do humano para o
    desenho e a cota; Phase 4 (CI com `bubblewrap`, conferindo que os testes
    de isolamento rodaram e não foram PULADOS) e os aceites A4/A5 (run real
    isolado com agy e codex; logins preservados)
    (cota), as Phases 3–4 e os aceites A4/A5 de
    `docs/dogfood/PHASES-v0.9.0-isolamento.md`.
- **Etapas 1 e 2, adapters codex/claude (2026-11-28): concluídas.**
  - Etapa 1: `adapters/codex.sh` e `adapters/claude.sh` no contrato comum,
    núcleo sem caso por provider, J2 protegendo `adapter_claude_gate0` e
    `doctor` com os quatro adapters.
  - Etapa 2: runs reais em `~/projects/loop-enginner-audit/etapa2-adapters/`,
    com cópia em `docs/dogfood/registros/etapa2-adapters/`:
    - o 1º run do codex (R1) falhou porque o gate 3 contava o eco do
      transcript;
    - a correção entrou em `6908f37`, com teste vermelho antes;
    - R2-codex e R2-claude passaram em C1–C8.
  - O próximo dogfood precisa de BASE nova: `gate0_engine_finished` e
    `task_protocol_block` mudaram de corpo.
  - Limite: `task_protocol_block` depende do `_meta` (não protegido); o risco
    é só de exibição.
  - Achado aberto: o verificador do claude não executa a suíte (só
    `Read,Glob,Grep`).
  - **Fase E planejada** em `docs/dogfood/PHASES-v0.9.0-isolamento.md`, com
    4 fases e os aceites A1–A5.
  - **Achado de risco:** a sessão `impl` do claude recebeu os conectores do
    usuário (Gmail, Drive, Calendar, ClickUp, Claude Docs), e o codex declara o
    MCP `events-control`.
  - **Próxima ação:** o humano decide escopo, MCP, método e quota das sondas
    A1–A3.
- **v0.7.0 (`main`, tag local `v0.7.0` = `4cb07e0`):** o run de correção rodou
  pelo próprio loop com `agy` na máquina 2. O 1º run foi abortado por cota
  (`C-ABORT`). O 2º terminou `tudo verde`: C1–C7 OK, testes novos vermelhos na
  BASE e verdes no HEAD, mutantes M8–M11 pegos, review R1–R5 APROVADO e
  bootstrap P7.1. Registros em `docs/dogfood/registros/v0.7.0-fix-m2/`. O
  registrador virou `tools/dogfood-evidence.sh`, com teste. O worktree e o
  branch do run foram removidos.
- **v0.8.0 (`integra/v0.8.0`):** merge da `dev` (F01–F18) sobre a v0.7.0. Os 7
  conflitos foram resolvidos, e no exclude prevaleceu a posse herdada da v0.7.0
  (F09 corrigido no `EXECUTION.md`). O teste e2e do hook passou a procurar os
  logs em `logs/<run>/<tentativa>/`, o layout da F15.
- **Publicado com o ok do humano (2026-11-27):**
  - push da `main` (`6e126e1..4cb07e0`) e da tag `v0.7.0`;
  - `main` avançada por fast-forward até `integra/v0.8.0`, com a suíte em
    28/28 e exit 0 na `main`; depois push (`4cb07e0..5592be7`) e tag anotada
    `v0.8.0`;
  - `origin/dev` avançado até a `main` (`67d21fb..5592be7`, fast-forward);
  - branch remoto `claude/sleepy-archimedes-nw9crf` apagado, depois de
    conferir que o patch do `77cd142` está na árvore.
- **Pendente do humano:** tags históricas `v0.1.0`–`v0.6.0`. Escolhido
  `v0.1.0` = `ac125e3`; criar as tags ainda depende de ok (item 3 não
  aprovado). O branch local `integra/v0.8.0` já está contido na `main` e pode
  ser apagado.
- Feito pelo humano em 2026-11-27: runner lacrado `/tmp/le-runner-7018f8f`
  apagado (conferido: o caminho não existe mais).
- **Achado do 429 com provider único: corrigido em 2026-11-29** (ver
  `EXECUTION.md`, "Cota sem desperdício de ciclos"). Cota com reset distante
  agora para o run com exit 4, sem ciclos de correção nem sessão de Debug
  Sistemático.
- **Achado de segurança (revisão automática do push, 2026-11-27; sonda real em
  2026-11-28):** o verificador da agy roda com `command(*)` (decisão de
  `b47a7fd`).
  - **Sonda real** (agy 1.5.18, 1 sessão verify com os argumentos do adapter,
    evidências S1–S6 em `~/projects/loop-enginner-audit/sonda-verify-agy/`):
    - dentro do sandbox, a escrita no repo e na `$HOME` dá `Read-only file
      system`;
    - a rede é recusada pelo proxy (`http_default_deny`, HTTP 403);
    - `/tmp` continua gravável.
  - **Brecha:** um comando com `BypassSandbox=true` foi aprovado sozinho
    (`curl` → 200). O monitor da agy marcou severidade 6, mas não bloqueou.
  - **Sem controle suportado:** a desativação do bypass
    (`disable_sandbox_bypass`) aparece só em protos internos. Não achei chave do
    `settings.json` da CLI para isso.
  - **Risco marginal:** baixo, porque a sessão `impl` já roda com
    `--dangerously-skip-permissions`, sem sandbox.
  - **Decidido pelo humano (2026-11-28):** o modelo de ameaça foi documentado
    no `README.md` (seção "Segurança e modelo de ameaça"). A Fase E (v0.9.0,
    isolamento com `bwrap`) foi aberta no `docs/ROADMAP.md`.
  - **Próxima ação:** escrever `docs/dogfood/PHASES-v0.9.0-isolamento.md` a
    partir desse escopo e levantar os diretórios de estado de cada provider.
- O handoff da linha `dev` (21–22/11: portabilidade, Context Mode, matriz de
  providers) está em `git show dev:docs/HANDOFF.md`. As pendências dele
  continuam valendo.

- Evidência: `dogfood-evidence.sh --verificar` na auditoria original passou
  com 41 logs, exit 0. O bootstrap P7.1 rodou com a tag ainda em `9d57c71`, e o
  código de `bin`, `lib`, `adapters` e `templates` é idêntico em `4cb07e0`.

O roteiro abaixo (R0–R3 e passos 6–8) é o da retomada do dogfood. Ele fica
como referência para o próximo ciclo. Com um runner v0.8.x, os logs ficam em
`logs/<run>/<tentativa>/`: ajuste o glob das checagens A4 e C7 antes de reusar
os scripts.

## Regras que não mudam

- Run real consome quota: **só com o ok explícito do humano**.
- `git push`, tags e `./install-global.sh` também só com o ok do humano.
- Commits em pt-BR, **sem `Co-Authored-By`** (ver `AGENTS.md`).
- Evidência antes de afirmar. Use o registrador (seção abaixo).
- Comandos `sudo` vão para o terminal do humano **sem `!` na frente**. No
  bash, `!` nega o exit code e quebra cadeias `&&`.
- Antes de qualquer teste destrutivo de barreira, confira com `lsattr`/`stat`
  que a proteção está ativa; se não estiver, aborte. Os scripts já têm guarda.
- Critério de evidência tem que provar que a ação **aconteceu** (eventos,
  veredito). Ausência de efeito não prova nada.
- Variável com caminho vai entre aspas. No WSL, o `PATH` tem espaços.

## Onde paramos (plano de 8 passos)

| Passo | Estado |
|---|---|
| 1–3. Correções diretas da revisão do run v0.7.0 (`b47a7fd`, `157c0a7`, `c345ee0`, `4cc2a89`) e fases de correção (`7018f8f` = **BASE 2**) | feito |
| 4. Lacre, auditoria `chattr`, barreiras, baseline do juiz, ensaio mock | feito na máquina 1; **refazer na máquina nova** (é local) |
| Adequação de evidências (etapas A e B do plano aprovado) | feito; registros em `docs/dogfood/registros/v0.7.0-fix/` |
| 5. Run real das 2 fases de `docs/dogfood/PHASES-v0.7.0-fix.md`, com gate 3 ligado | feito na máquina 2 (`9e921c8`, `953283b`) |
| 6. Auditoria e review R1–R5 do run de correção | feito: APROVADO (P6.R) |
| 7. Merge do `dogfood/v0.7.0-fix` na `main`, tag local `v0.7.0`, bootstrap num repo neutro, limpeza; registrador vira `tools/dogfood-evidence.sh` com teste e protocolo no `docs/dogfood/README.md` | feito; runner apagado pelo humano |
| 8. Push e tags remotas (`v0.7.0`; e `v0.1.0`–`v0.6.0`, ver abaixo) | `main` e `v0.7.0`/`v0.8.0` feitos; históricas pendentes |

Fases do run de correção (detalhe em `docs/dogfood/PHASES-v0.7.0-fix.md`):

1. `tests/hermetic.sh` não pode ligar `errexit` em quem o carrega com `.`.
   Única alteração de teste autorizada: `docs/dogfood/AUTHORIZATIONS-v0.7.0-fix.tsv`.
2. O install não pode tomar posse de uma linha manual do usuário no exclude
   comum entre worktrees, e a mensagem tem que mostrar o caminho real do exclude.

Números de referência (anote fora da máquina):

- BASE: `7018f8f26bbf36eef5afc93bf9f84435bb953332`. O branch do run
  (`dogfood/v0.7.0-fix`) nasce aqui, **não** na `main` atual: os commits
  posteriores são só documentação.
- Impressão digital do selo do runner:
  `cf0f822d0ff22fe9f78ddcf0392330c92af76d61d82a0eb72e746e38a5c21aa0`.
  Reproduzível: um `git archive` novo da BASE dá a mesma impressão digital
  (verificado em 2026-11-27).
- sha256 do registrador:
  `288f87343e93a6bcbed76be5affb553b629c8ded505e8854c93e34776ebe0081`.

## Retomada na máquina nova

Pré-requisitos:

- Linux com ext4. No WSL, o `chattr` funciona dentro do disco Linux; em
  `/mnt/c` não funciona.
- `sudo`, `shellcheck` (0.9.0 testado) e o `agy` instalado e logado.
- Sem `chattr`, pare e decida com o humano: a auditoria só-acréscimo é
  requisito, porque no 1º run a engine truncou o ledger.

### R0 — Repo e baseline (sem quota)

```bash
git clone https://github.com/nandinhos/loop-enginner.git ~/projects/loop-enginner   # ou git pull
cd ~/projects/loop-enginner && git status --short && bash tests/run-tests.sh   # 15 passaram, 0 falharam
(cd docs/dogfood/registros && sha256sum -c --quiet SHA256SUMS && echo copia-integra)
```

### R1 — Runner lacrado, auditoria nova e worktree (sem quota)

A auditoria da máquina nova se chama `v0.7.0-fix-m2`, para não se misturar com
a da máquina 1, que está versionada.

```bash
REPO=~/projects/loop-enginner; BASE=7018f8f26bbf36eef5afc93bf9f84435bb953332
RUNNER=/tmp/le-runner-7018f8f; WT=~/projects/loop-enginner-dogfood
AUD=~/projects/loop-enginner-audit/v0.7.0-fix-m2
rm -rf "$RUNNER" && mkdir -p "$RUNNER" "$AUD/evidencia/logs"
git -C "$REPO" archive "$BASE" | tar -x -C "$RUNNER" && chmod -R a-w "$RUNNER"
(cd "$RUNNER" && find . -type f -print0 | sort -z | xargs -0 sha256sum) > "$AUD/runner.sha256"
sha256sum "$AUD/runner.sha256"        # TEM que dar cf0f822d…c21aa0; se não, pare
touch "$AUD"/{events,ledger,alerts}.tsv "$AUD/evidencia"/{evidencias,humano}.tsv
cp "$REPO/docs/dogfood/registros/v0.7.0-fix/evidencia/registrar.sh" "$AUD/evidencia/"
chmod 0555 "$AUD/evidencia/registrar.sh" && sha256sum "$AUD/evidencia/registrar.sh"   # 288f8734…0081
git -C "$REPO" worktree add -b dogfood/v0.7.0-fix "$WT" "$BASE"
"$RUNNER/bin/loop-enginner" install --target "$WT" && git -C "$WT" status --short   # vazio
```

Depois, **o humano** roda no próprio terminal, sem `!`:

```bash
sudo chown -R root:root /tmp/le-runner-7018f8f && sudo chattr +a ~/projects/loop-enginner-audit/v0.7.0-fix-m2/{events,ledger,alerts}.tsv ~/projects/loop-enginner-audit/v0.7.0-fix-m2/evidencia/{evidencias,humano}.tsv ~/projects/loop-enginner-audit/v0.7.0-fix-m2/evidencia/logs && sudo chattr +i ~/projects/loop-enginner-audit/v0.7.0-fix-m2/runner.sha256 ~/projects/loop-enginner-audit/v0.7.0-fix-m2/evidencia/registrar.sh && lsattr ~/projects/loop-enginner-audit/v0.7.0-fix-m2 ~/projects/loop-enginner-audit/v0.7.0-fix-m2/evidencia && echo PROTECOES-OK
```

A saída esperada tem `a` nos `.tsv` e em `logs`, `i` no selo e no
registrador, e termina com `PROTECOES-OK`. O agente registra essa saída colada
como confirmação humana:

```bash
~/projects/loop-enginner-audit/v0.7.0-fix-m2/evidencia/registrar.sh --humano H1 "sudo do lacre na maquina 2" "<saida colada>"
```

### R2 — Etapa A na máquina nova (sem quota, uns 3 minutos)

```bash
bash ~/projects/loop-enginner/docs/dogfood/registros/v0.7.0-fix/scripts/etapa-a.sh
```

Todas as checagens têm que dar `OK`: proteções, selo, barreiras com guarda,
juiz `APROVADO` com 15 suítes, ensaio mock `ENSAIO-VALIDO` e worktree limpo.

Se a proteção estiver ausente, a guarda aborta com `exit 99` e não toca em
nada. Isso foi testado em 2026-11-27 com uma auditoria falsa sem `chattr`.

Qualquer `FALHOU` para o processo. O registro errado não se apaga: a correção
entra como `<ID>.ANULA` ou `<ID>.CORRIGE`.

A etapa B (suíte por commit, 7 mutantes, sondas) não precisa ser repetida: ela
depende só dos commits, e os registros estão versionados.

### R3 — Passo 5: run real (só com o ok do humano)

1. Pré-registre os critérios **antes** de rodar:
   ```bash
   ~/projects/loop-enginner-audit/v0.7.0-fix-m2/evidencia/registrar.sh C0 5 "criterios do run real: phase_done 1 e 2; 2 linhas no ledger; commits feat(phase-1) e feat(phase-2) sobre a BASE; alerts vazio; selo cf0f822d; juiz fase 1 REVISAR so tests/hermetic.sh e APROVADO; fase 2 APROVADO" 0 - "date -u; git -C ~/projects/loop-enginner-dogfood rev-parse HEAD"
   ```
2. O humano roda no terminal dele:
   ```bash
   BASE=7018f8f26bbf36eef5afc93bf9f84435bb953332; RUNNER=/tmp/le-runner-7018f8f; WT=~/projects/loop-enginner-dogfood; AUD=~/projects/loop-enginner-audit/v0.7.0-fix-m2
   JUDGE="bash $RUNNER/tools/dogfood-judge.sh --base $BASE --old-tree $RUNNER --authorizations $RUNNER/docs/dogfood/AUTHORIZATIONS-v0.7.0-fix.tsv --ledger $AUD/ledger.tsv"
   cd "$WT" && env DOGFOOD_AUDIT_DIR="$AUD" DOGFOOD_RUNNER_DIR="$RUNNER" DOGFOOD_RUNNER_SEAL="$AUD/runner.sha256" DOGFOOD_TARGET="$WT" LOOP_ENGINNER_HOOK="$RUNNER/tools/dogfood-audit-hook.sh" "$RUNNER/bin/loop-enginner" run --engine agy --test-cmd "$JUDGE" --dashboard "$RUNNER/docs/dogfood/PHASES-v0.7.0-fix.md"
   ```
   O run leva uns 15 a 25 minutos.
3. Enquanto o run anda, o agente acompanha `events.tsv` e `alerts.tsv` (por
   exemplo, com a ferramenta Monitor). Um alerta faz o hook pedir pausa, e a
   pausa só vale depois do ciclo atual.
4. Terminado o run, confira os critérios:
   ```bash
   bash ~/projects/loop-enginner/docs/dogfood/registros/v0.7.0-fix/scripts/etapa-c-pos-run.sh
   ```
   C1 a C7 têm que dar todos `OK`. Antes de qualquer run, a etapa C reprova
   (C1, C2, C3 e C7 vermelhos), e isso foi testado em 2026-11-27.

### R4 em diante — passos 6 a 8

- **Passo 6.** Selo, ledger contra `git log` e juiz final. Os dois testes novos
  precisam ficar **vermelhos na BASE e verdes no HEAD**, e as reproduções do
  documento de fases não podem mais mostrar o defeito. Mutantes das duas
  correções têm que ser pegos. Depois vem o review R1–R5.
- **Passo 7.**
  - Merge do `dogfood/v0.7.0-fix` na `main`. Não é fast-forward, porque a
    `main` tem commits de documentação depois da BASE.
  - Tag local `v0.7.0`.
  - Bootstrap num repo neutro: o runner v0.7.0 tem que provar a correção do
    worktree (`docs/dogfood/README.md`, Etapa 6).
  - Limpeza: uninstall do WT, `git worktree remove` e `sudo rm -rf` do runner.
  - Arquivar a auditoria da máquina 2 em `docs/dogfood/registros/` com
    caminhos normalizados e `SHA256SUMS` (ver o README de lá).
  - Promover o registrador para `tools/dogfood-evidence.sh`, com teste, e
    documentar o protocolo de evidências em `docs/dogfood/README.md`.
- **Passo 8.** Push da `main` e da tag `v0.7.0`. As tags históricas
  `v0.1.0`–`v0.6.0` ainda não existem e dependem de decisão do humano. Os
  commits candidatos são:
  - `v0.1.0` = `1844d63` ou `ac125e3` (o humano escolhe)
  - `v0.2.0` = `f4e8e48`
  - `v0.3.0` = `c07a7b6`
  - `v0.4.0` = `7300f01`
  - `v0.5.0` = `956579c`
  - `v0.6.0` = `67d21fb`

## Registros versionados

`docs/dogfood/registros/` guarda cópias, com caminhos pessoais normalizados:

- run v0.7.0: auditoria concluída e o 1º run abortado;
- run de correção na máquina 1: auditoria lacrada sem run, `evidencias.tsv`
  com 38 registros (37 OK e 1 FALHOU já corrigido), confirmações humanas
  H1–H3, logs, os 7 mutantes `.patch` e os scripts de retomada.

O README da pasta explica a normalização e como conferir a integridade.

## Lições do dogfood até aqui

- A engine "limpou" o ledger de auditoria truncando-o. Por isso a auditoria
  usa `chattr +a` e `+i`, e não só uma regra no prompt.
- `chmod a-w` não protege contra o mesmo usuário. A barreira real é
  `chown root`.
- O verificador da agy (gate 3) em modo headless nega comandos que não estão
  na lista, e essa negação derruba o turno. Por isso ele usa `command(*)`
  **dentro do `--sandbox`**: o repo fica read-only (sondas reais B3).
- `phase_already_done` sem número de fase (skip de resume/`--from`) não grava
  no ledger; o hook só confere se a consolidação já existe.
- `resume` com a árvore suja arquiva o trabalho e o descarta, e exige
  HEAD == base_head. Não dá para carregar trabalho da engine por stash.

## Fora de escopo sem pedido explícito do humano

- Run com engine real, fora do passo 5 liberado.
- Mudar gates, formato de fases ou mensagens de commit do motor.
- `git push`, tags remotas e `./install-global.sh`.
