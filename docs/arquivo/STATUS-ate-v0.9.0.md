# STATUS — Loop Enginner

**v0.9.0 preparada para revisão** (`VERSION` 0.9.0 e seção no CHANGELOG):
sem tag, sem merge na `main` e sem push até o ok do humano.

Estado em 2026-11-29, fim da sessão: branch `feat/isolamento`, último código
`602bbd4`, árvore limpa, 10 commits à frente do remoto (sem push até o
versionamento, por decisão do humano). Suíte com bwrap obrigatório: exit 0,
40 passaram.
- **Proteção do estado dos providers:** implementada.
- **Aceites:** no runner `4574f5c`, A4 Codex e A4 AGY aprovados (C1–C7,
  I1–I5, sonda da HOME); A5 aprovado. A sonda de bypass do AGY ficou
  inconclusiva: o modelo não executou o comando e o hook do CEH barrou o
  plano.
- **Recusados sob `--isolate`:** Claude e OpenCode (layout não medido).
- **Ainda sem prova:** fronteira de
  IPC/keyring e CI remoto.

Os parágrafos abaixo são registros cronológicos, do mais recente para o mais
antigo.

Cota esgotada agora para o run com exit 4 e o horário do reset, sem gastar
ciclos nem retomadas do supervisor. Um reset curto espera e repete a mesma
fase. `tests/test-usage-limit.sh` falhou no código antigo nos três cenários.
Suíte: exit 0, 40 passaram.

Aceites em 2026-11-29:
- **A4 Codex:** aprovado sob `--isolate`. C1–C7, I1–I5 e a sonda da HOME
  (tentativa vista no trace e negada com `EROFS`).
- **A4 AGY:** pendente. O 1º run falhou porque `bin/agentapi` era somente
  leitura; o tipo `copia` corrige isso, com teste vermelho antes. O 2º run
  esbarrou em cota esgotada (429, reabre em cerca de 5 dias).
- **A5:** aprovado (Codex e Claude autenticados).

Sondas reais no layout protegido (L1–L3):
- **Codex:** falhou na 1ª sonda por `installation_id` somente leitura. Com a
  entrada declarada descartável, passou (exit 0, `TASK 1: DONE`, login
  preservado).
- **AGY:** passou, e o rename da credencial funcionou sobre a cópia privada.
- **Renovação de token:** UNKNOWN.
- **Claude e OpenCode:** não exercitados.
- **Suíte:** exit 0, 39 passaram.

Proteção do estado dos providers implementada e comprovada só com mock.
Entradas existentes ficam somente leitura sobre uma raiz privada, entradas
novas e descartáveis (`state_layout`) somem com a sessão, e a credencial
volta ao host por promoção condicionada. Conflito para o run com alerta.
`tests/test-isolate-state.sh` falhou no código antigo
(`config-ESCRITO`, `bin-ESCRITO`); a seção 7 de `test-isolate-run.sh` também
(`config do provider adulterada persistiu`). Três mutantes foram pegos. Suíte
com bwrap obrigatório: exit 0, 39 passaram. Correções da revisão: a
promoção roda no guard, também com sessão morta pelo vigia; raiz privada em
caminho gravável é recusada; as credenciais são validadas todas antes de
gravar. Três mutantes adicionais foram pegos. Não houve sessão real no novo
layout; Claude e OpenCode não foram medidos; a fronteira de IPC/keyring
continua aberta.

Adapter indisponível agora causa falha ao obter `state_dirs` ou `env_vars`;
teste específico retornou 1 antes da correção e 0 depois. A suíte com bwrap
obrigatório retornou 0, 38 passaram; após incluir uma asserção sobre o início
do sandbox, teste específico e ShellCheck também retornaram 0. A proteção do
conteúdo dos diretórios de estado ainda não foi implementada.

Medições reais `verify` sob bwrap e strace: Codex e AGY retornaram 0 e
`TASK 1: DONE`, com PRE/RES e hashes dos traces. Codex abriu `auth.json` para
leitura; AGY abriu `antigravity-oauth-token` e substituiu com sucesso o arquivo
`credential-user-scope`. Não se conclui que houve rotação de token. O login do
Codex respondeu autenticado após a sonda. A proteção do estado e A4/A5 seguem
pendentes. Suíte com bwrap obrigatório: exit 0, 38 passaram.

Nova base com bwrap obrigatório: exit 0, 38 passaram. Context7 confirmou que
`--tmp-overlay` usa camada temporária; essa opção não está disponível no
executável local observado anteriormente e não comprova renovação de tokens.
Não houve implementação adicional nem nova sessão real nesta retomada.

Auditoria dos aceites lacrada e conferida: `i` no registrador, `a` nos índices
e em `logs/`; PRE/RES P0 confirmou inicialização do bwrap, e a verificação de
um log retornou 0. Suíte de base novamente aprovada: exit 0, 38 passaram.

Usuário autorizou novas sessões reais controladas de Codex e AGY para A4/A5;
nenhuma foi executada nesta retomada. A base com bwrap obrigatório retornou
exit 0, 38 passaram. Auditoria nova preparada e lacrada. A proteção do
conteúdo do estado continua pendente.

Consulta `opencode auth list` sob bwrap com raiz somente leitura encerrou com
código 1 segundo o trace e tentou abrir seu log para escrita, recebendo EROFS.
A causa definitiva e o estado do login não foram comprovados; não houve sessão
de modelo. A proteção do conteúdo do estado e os aceites reais seguem pendentes.

Falha de metadados `env_vars` também impede o início do sandbox; teste
reproduziu a falha e passou após correção. Suíte com bwrap obrigatório:
exit 0, 38 passaram. `strace` 6.8 temporário foi preparado sem sudo e observou
`codex login status` lendo os arquivos de autenticação e configuração; o
comando retornou 0 sob raiz somente leitura. Renovação não foi testada.

O primeiro teste de metadados simulava o helper intermediário e não detectou
que ele ignorava falha do adapter. Um novo teste reproduziu o erro real; a
correção propagou o retorno e a suíte completa passou: exit 0, 38 suítes.

Falha ao obter `state_dirs` impede iniciar o provider isolado; lista vazia
legítima continua aceita. `tests/test-isolate-state-metadata.sh` falhou antes
e passou depois; suíte completa com bwrap obrigatório: exit 0, 38 passaram,
0 falharam. A integridade dos diretórios de estado ainda não está protegida.

Após autorização específica, uma sessão `verify` do Claude sob bwrap retornou
`exit=0` e `TASK 1: DONE`. Sem PRE/RES ou `strace`, não comprova leitura,
estado mínimo, renovação ou integridade dos diretórios de autenticação.

Em 2026-11-29, com autorização para uma sessão por provider, Codex, AGY e
OpenCode retornaram `exit=0` e `TASK 1: DONE` em `verify` sob bwrap com o
estado amplo atual. A saída foi observada na sessão, sem registro PRE/RES;
não demonstra arquivos mínimos, renovação, integridade do estado ou A4/A5.
Claude não foi executado nessa rodada.

Consulta ao PATH não encontrou `strace`, `perf`, `inotifywait`, `bpftrace`
ou `ltrace`; não se concluiu que estejam ausentes em outros caminhos.

O plano de fases distingue tarefas já implementadas de A2 parcial, proteção
do estado pendente, revisão de Git fora do processo principal e CI remoto
ainda não comprovado.

O `bwrap --help` local lista tmpfs e cópia por descritor, sem opções de overlay;
a documentação upstream situa overlays a partir de 0.11.0. Nenhuma solução de
estado temporário ou persistência de tokens foi validada com essas opções.

Verificação de existência encontrou os caminhos padrão de auth do Codex e de
auth e banco do OpenCode; conteúdo não foi lido e backend ativo não foi
identificado. O socket `/run/user/1000/bus` não foi encontrado como socket.

Relatório solicitado de subdiretório localiza estado ancestral sem consultar
Git e respeita a fronteira de repositório aninhado. Teste específico falhou
antes e passou depois; suíte com bwrap obrigatório: exit 0, 37 passaram.

Revisão upstream do Git associa `fsmonitor` à atualização do índice; o trecho
consultado de `rev-parse --absolute-git-dir` resolve o caminho. Não há prova
completa contra execução indireta nem versão local observada nesta revisão.

O levantamento das alternativas e critérios pendentes para o estado dos
providers está em `docs/dogfood/ESTADO-PROVIDERS.md`; não é desenho aceito nem
comprovação de proteção ou de renovação de autenticação.

O README explicita que os diretórios de estado dos providers permanecem
graváveis por inteiro e podem conter configuração ou código usado depois; a
integridade desses diretórios ainda não é protegida pelo isolamento.

Após o checkpoint `93c7b13`, a base com bwrap obrigatório retornou exit 0:
37 suítes passaram, nenhuma falhou. Uma prova com estado fictício foi
bloqueada antes da execução pelo gate CEH; a proteção do estado dos providers
continua pendente de implementação e comprovação.

Painel com alerta pendente não chama Git mesmo com estado de isolamento
desligado; teste específico falhou antes e passou depois. Suíte local com
`CI_REQUIRE_BWRAP=1`: exit 0, 37 passaram, 0 falharam.

Runner fora da HOME: teste reproduziu aceitação indevida da HOME e passou após
correção que também protege o diretório do runner. CI foi configurado para
instalar bubblewrap e falhar se os testes forem pulados. Execução local com
`CI_REQUIRE_BWRAP=1`: exit 0, 37 passaram; CI remoto ainda não observado.

O isolamento recusa estado de provider que sobreponha HOME, worktree ou
diretórios Git, inclusive via link e em worktree ligado. Testes específicos e
suíte completa: exit 0, 36 passaram, 0 falharam. Os diretórios de estado
legítimos continuam graváveis integralmente; o risco remanescente segue aberto.

Levantamento documental de autenticação: Codex pode usar arquivo ou keyring e
renovar tokens; OpenCode documenta dados em XDG com possível migração de
credenciais; AGY documenta keyring. Versões locais e fontes upstream constam em
`EXECUTION.md`; backend ativo e renovação sob isolamento permanecem desconhecidos.

`run`, `resume` e `supervise` recusam alerta antes de consultar Git; teste
com subdiretório passou após reproduzir a chamada anterior. Suíte final: exit
0, 36 passaram; execução anterior teve 1 falha PTY do painel, causa desconhecida.

O hook de `isolate_alert` roda sob bwrap; um teste confirmou sua execução e
que um fsmonitor adulterado não escreveu na HOME. Auditoria externa pode não
ser gravável nesse evento. Suíte completa: exit 0, 35 passaram, 0 falharam.

Relatório de run isolado ou com alerta usa o estado e não chama Git no host;
diffstat fica indisponível. `tests/test-report-isolate.sh` retornou 1 antes e
0 depois; suíte completa posterior: exit 0, 35 passaram, 0 falharam.

Retomada em 2026-11-29: na branch `feat/isolamento`, HEAD `86c9998`, a
linha de base retornou 33 suítes aprovadas e nenhuma falha; os testes de
isolamento rodaram. Os achados de Git concorrente e estado dos providers
continuam pendentes de correção e comprovação.

O painel de runs isolados não chama Git para calcular `dirty` e mostra `—`;
`tests/test-watch-isolate.sh` retornou 1 antes da correção e 0 depois. Após a
mudança, `bash tests/run-tests.sh` retornou 0: 34 suítes passaram, 0 falharam.
Isso cobre o painel, não o supervisor ou a proteção do estado dos providers.

O guard registra alerta persistente ao detectar adulteração e o supervisor
interrompe a retomada automática; cenário com mock passou em
`tests/test-isolate-run.sh`. Chamadas Git anteriores ao guard ainda exigem
correção e testes. Suíte completa após a
mudança: exit 0, 34 passaram, 0 falharam.

O alerta preventivo passou a ser criado antes de sessões e do gate 2 isolados;
o teste confirmou presença na sessão e remoção após verificação bem-sucedida.
O teste específico confirmou falha de criação e presença durante o início do
gate 2 no host. Interrupção por SIGTERM durante sessão com mock preservou o
alerta e bloqueou retomada. Suíte completa: exit 0, 34 passaram, 0 falharam.

Atualizado em 2026-11-29 · Versão: **0.9.0** preparada em `feat/isolamento` (aguarda revisão do humano antes de tag, merge na `main` e push) · Seções abaixo deste cabeçalho são o retrato da v0.8.x

## Feito e provado (evidência: `bash tests/run-tests.sh` → 29/29)

| Área | Estado | Prova |
|---|---|---|
| Run de correção `v0.7.0-fix` pelo próprio loop (`agy`, máquina 2) | ✅ | 2 fases `tudo verde`, C1–C7 OK, vermelho na BASE e verde no HEAD (P6.1–P6.4), mutantes M8–M11 pegos, review R1–R5 APROVADO, bootstrap P7.1; `docs/dogfood/registros/v0.7.0-fix-m2/` |
| Helper hermético sem efeito colateral (`tests/hermetic.sh`) | ✅ | `tests/test-hermetic-options.sh`: `$-` e `pipefail` do chamador intactos em 8 combinações |
| Exclude manual preservado entre worktrees (`bin/loop-enginner`) | ✅ | `tests/test-install-exclude-manual.sh`: linha manual preservada e linha do install removida nas duas ordens de uninstall; mensagem com caminho real |
| Registrador de evidências (`tools/dogfood-evidence.sh`) | ✅ | `tests/test-dogfood-evidence.sh` (7 checagens, 2 mutantes pegos) |
| CLI fail-closed em opções e ajuda (`bin/loop-enginner`) | ✅ | `tests/test-cli-args.sh`: ajuda em `config` sem criar arquivos (exit 0), rejeição de opções desconhecidas, validação de argumentos obrigatórios em `config` e `run` sem `unbound variable` |
| Suporte a `git worktree` no exclude (`bin/loop-enginner`, `lib/loop.sh`) | ✅ | `tests/test-install-worktree.sh`: resolução via `git rev-parse --git-path info/exclude`, preservação multi-worktree e árvore limpa sem `.gitignore` |
| Suíte de testes hermética (`tests/hermetic.sh`, `tests/run-tests.sh`) | ✅ | `tests/test-hermetic.sh`: isolamento de `LOOP_ENGINNER_*` herdadas do shell, `tests/run-tests.sh` hermético e reprodução hostil com 13/13 verdes |
| Núcleo `lib/loop.sh` (fork agnóstico) | ✅ | `tests/test-loop-mock.sh`: run mock gera commit por fase |
| Adapter Antigravity (`agy`) | ✅ | `tests/test-adapter-agy.sh` + run real validado pelo usuário em `/tmp/loop-enginner-demo` (2 fases, commits `b21898d`, `fb48416`, `606c78e`, `ea12835`); verificador com permissão de terminal de sessão (`--settings`, `command(*)`) sob `--sandbox` read-only, provado com o agy real e no dogfood v0.7.0 (2026-11-26); a sonda de 2026-11-28 provou repo/`$HOME` read-only e rede recusada, mas `BypassSandbox=true` escapa (ver `EXECUTION.md`) |
| Adapters Codex e Claude (`adapters/codex.sh`, `adapters/claude.sh`) | ✅ | `tests/test-adapters-codex-claude.sh`: argumentos impl/verify caracterizados na `main` e iguais após a extração, contrato dos quatro adapters, núcleo (`lib/*.sh`) sem caso por provider e gate 3 do codex sem contar o eco do transcript; 15 mutantes pegos. Run real em 2026-11-28 (`docs/dogfood/registros/etapa2-adapters/`): codex e claude com 2 fases `finished`, 1 commit por fase, `Gate 3 — 2/2` nas duas fases, `sonnet` no verificador do claude e `LOOP-TASK` no stream |
| Isolamento `--isolate` (bwrap): sessões, gate 2 e git do motor no sandbox | ✅ (mock) | `tests/test-isolate.sh` (helper), `tests/test-isolate-run.sh` (run completo; hook do commit roda isolado; adulteração dos controles do git aborta antes do commit, com e sem gates 2/3; vigia mata o provider; retomada mantém o isolamento) e `tests/test-adapters-state.sh`. Aceites A2/A3 reais nos 4 providers; o A4 (run real isolado) está pendente |
| MCP e conectores desligados nas sessões do loop (4 adapters) | ✅ | `tests/test-adapters-mcp.sh` (5 mutantes pegos) + aceite A1 real por provider: claude 18→0 servidores; codex sem tentativa de MCP; agy `Permission denied for mcp(...)`; opencode `MCP-INDISPONIVEL` |
| Adapter OpenCode (`opencode`) | ✅ | `tests/test-adapter-opencode.sh` (impl + verify read-only + batch + doctor/status) |
| Cadeia de fallback configurável (`lib/fallback.sh`) | ✅ | `tests/test-fallback.sh` (troca por quota, guarda `exit 0`, vigia por provider, `auto` e fail-closed) |
| Painel dividido, enquadramento responsivo e barras nos gates | ✅ | `tests/test-watch-gates.sh`: W=120, W=100, W=96, W=80, W=140x41, `--once` e alinhamento sob `LC_ALL=POSIX`; a suíte passa com `env -u LANG -u LC_ALL` e sem `opencode` no PATH |
| Debug Sistemático, `resume`, lock e `pause` (`lib/recovery.sh`) | ✅ | `tests/test-recovery-pause.sh`: limpeza segura restrita à fase incompleta, fail-closed externo, `run.lock`, pausa graciosa e `SIGTERM` |
| Supervisor ativo + Relatório pós-conclusão (`lib/supervisor.sh`, `lib/report.sh`) | ✅ | `tests/test-supervisor-report.sh`: até 3 retomadas, trava silenciosa, `recovery_required`, respeito a pausa e relatório `.md`/terminal com tokens factuais |
| Configuração prévia, modelos/esforço e `config.env` (`bin/loop-enginner config`) | ✅ | `tests/test-config.sh`: geração de config.env, status, run com flags de modelo/esforço e preservação no uninstall |
| Juiz do dogfooding (`tools/dogfood-judge.sh`) | ✅ | `tests/test-dogfood-judge.sh` (12 cenários): consolidado imutável inclusive entre fases, autorização por feature só na fase declarada, commit fora do motor, ledger contra reescrita, teste novo inútil, gate alterado, regressão, env herdado |
| Hook auditor (`tools/dogfood-audit-hook.sh`) | ✅ | `tests/test-dogfood-audit.sh`: eventos, ledger após o commit, selo quebrado → ALERTA + pausa; e2e com o motor real. Ensaio do protocolo completo com mock em 2026-11-26: juiz APROVADO no gate 2, gate 3 barrou, 0 commits, selo intacto |
| CLI install/uninstall reversível | ✅ | `tests/test-install.sh`: árvore limpa antes/depois |
| CLI completa (`install`/`uninstall`/`config`/`new`/`run`/`resume`/`pause`/`supervise`/`report`/`watch`/`status`/`doctor`) | ✅ | `doctor`, `status`, `version`, `config` e `run --help` executados |
| Sintaxe + shellcheck + desacoplamento | ✅ | `tests/test-syntax.sh` (grep anti-resíduo em `lib/` e `adapters/`) |
| Fork original | Histórico | O script de sincronização existe; hashes idênticos da lib atual não foram revalidados e o script pode sobrescrever extensões posteriores |
| Install global (symlink) | ✅ provado em prefixo descartável | `PREFIX=/tmp/le-prefix ./install-global.sh` + doctor + `--uninstall` |
| Repositório remoto (GitHub) | ✅ | `https://github.com/nandinhos/loop-enginner` (público, `main` e `dev`) |

## Linha `dev` integrada na v0.8.0 (F01–F18)

Correções da análise profunda de 21/11 (runtime, lock, retomada, providers,
observabilidade), com suítes próprias. A reconciliação por achado e os limites
de cada prova estão em [EXECUTION.md](EXECUTION.md). Na integração, o F09
(exclude compartilhado) foi substituído pela posse herdada da v0.7.0. A prova
real com OpenCode Go (22/11, commit `36297cd`) e o guia
[portátil](GUIA-USO-PORTATIL.md) vêm dessa linha. A investigação OpenCode /
Context Mode continua adiada ([plano](PLANO-CONTEXT-MODE.md)).

## Não provado / não feito

- **Fallback real** entre providers (só com mock). Os runs reais de codex/claude (Etapa 2) provaram painel (`watch --once`), relatório e supervisor: no 1º run do codex, o supervisor fez as 3 retomadas antes de parar.
- **Install global nesta máquina:** o symlink em `~/.local/bin` ainda não foi criado (`./install-global.sh` após revisão final).

## Decisões fechadas (não reabrir sem o humano)

1. Núcleo = **fork completo** no repo (não depende de instalação externa).
2. Instalação em projeto = **clone global + install reversível** por
   manifest; nada copiado para dentro do projeto-alvo além de exemplos.
3. Engines atuais = **`codex|claude|agy|opencode`** (com seam em `adapters/*.sh`).
4. Nome/pasta = **`loop-enginner`** (grafia do dono); o banner visual
   continua “Loop Engineer”.
