# v0.9.0 — Isolamento das sessões do loop (Fase E)

Plano em formato de fases do Loop Enginner (`## Phase N:` + `- [ ]`).
O humano decidiu concluir diretamente os achados atuais de isolamento e,
depois, preparar o ciclo seguinte para o próprio loop, com BASE nova, selo e
juiz. Os critérios de aceite com engine real exigem ok explícito de quota.

Por que esta fase existe (evidências de 2026-11-28, `docs/arquivo/EXECUTION.md`):

- a sonda do agy mostrou que `BypassSandbox=true` escapa do sandbox do
  verificador. A sessão `impl` de todos os providers roda sem sandbox;
- o run real do claude (Etapa 2) recebeu na sessão `impl` os conectores do
  usuário (Gmail, Google Drive, Google Calendar, ClickUp, Claude Docs) e MCPs
  de plugins. O `~/.codex/config.toml` declara o MCP `events-control`. Uma
  sessão autônoma com permissões puladas pode enviar e-mail ou escrever num
  sistema de produção. O bwrap não impede isso, porque a rede fica aberta;
- `bubblewrap 0.9.0` roda sem privilégio nesta máquina, mas não tem
  `--overlay`.

Limite declarado: com `--isolate`, o worktree não pode ter repositório git
aninhado que não seja submódulo (gitdir em `<common-dir>/modules/`); a
impressão digital falha e o run aborta.

Limite declarado: com `--ro-bind / /`, a `$HOME` continua **legível**
(`~/.ssh`, settings, outros projetos). A Fase E não protege confidencialidade.
Os diretórios de estado dos providers ficam graváveis por inteiro, de modo que
sua integridade ainda não está protegida; veja `docs/arquivo/ESTADO-PROVIDERS.md`. Mascarar
a `$HOME` inteira é um nível 2, fora deste plano.

Regras comuns (cada fase roda em sessão nova — releia):

- Siga o `AGENTS.md`: shell estrito, fail-closed, documentação junto com o
  código, nada de nome de projeto ou máquina na lib.
- Teste nunca chama engine real: mock no PATH. As sondas reais ficam nos
  critérios de aceite, fora das fases.
- Não altere gates, formato de fases nem mensagens de commit do motor. O
  isolamento envolve a chamada do provider, não muda o contrato do loop.
- Registre cada mudança de comportamento em `CHANGELOG.md`, na seção
  `## Não lançado`.

## Phase 1: Sessões do loop sem MCP e conectores do usuário (concluída)

Contexto: os adapters herdam toda a configuração global do usuário. Sem
humano no meio, conectores de e-mail, drive e sistemas de produção não
deveriam estar disponíveis por padrão. A opção exata de cada CLI precisa ser
confirmada por sonda antes da fase (critério A1).

- [x] Em cada adapter que suportar, desligar MCP e conectores nas sessões `impl` e `verify` por padrão (ex.: claude com `--strict-mcp-config` e configuração vazia; codex sem `mcp_servers`), com opt-in explícito `LOOP_ENGINNER_ALLOW_MCP=1`; o provider sem opção para isso fica registrado no `README.md` como risco conhecido
- [x] Criar `tests/test-adapters-mcp.sh`: com mock no PATH, sem a variável os argumentos desligam MCP; com `LOOP_ENGINNER_ALLOW_MCP=1` os argumentos ficam como antes
- [x] Registrar em `CHANGELOG.md` e na seção "Segurança e modelo de ameaça" do `README.md`

## Phase 2: Helper de isolamento com bwrap e fail-closed

Contexto: o isolamento é opt-in (`--isolate` / `LOOP_ENGINNER_ISOLATE=bwrap`).
Com o isolamento pedido e o bwrap indisponível, o run aborta explicando. A
disponibilidade só conta por sonda real (`bwrap --ro-bind / / true`), porque o
AppArmor do Ubuntu 24.04+ pode bloquear user namespace com o binário presente.

- [x] Criar `lib/isolate.sh` com `isolate_check` (sonda real, mensagem fail-closed) e `isolate_args MODO RAIZ DIR...` que monta: `--ro-bind / /`, `--dev /dev`, `--proc /proc`, `/tmp` privado, `--die-with-parent`, `--unshare-pid`, rede compartilhada; em `impl` o worktree, o git-dir e o git-common-dir (via `git rev-parse`) graváveis e `.loop-enginner/` somente leitura por cima; em `verify` o worktree somente leitura; mais os diretórios extras recebidos
- [x] Criar `tests/test-isolate.sh`: um mock, rodando via `isolate_args`, escreve no worktree (ok), não escreve na `$HOME`, fora do worktree nem em `.loop-enginner/`; em `verify` não escreve no worktree; sem `bwrap` no PATH, o `isolate_check` falha com a mensagem esperada; sem suporte a user namespace, o teste se declara PULADO de forma explícita, nunca verde em silêncio

## Phase 3: Integração no run e diretórios de estado por provider

Contexto: o ponto único é `_invoke_provider_cmd` (`lib/loop.sh`). Com o
isolamento ligado, ele relança `adapter_<nome>_run` dentro do bwrap, sem
mudar os adapters. Os diretórios que o provider precisa gravar (sessões,
cache, renovação de login) vêm de um campo novo `state_dirs` no `_meta` do
adapter.

- [x] Em `lib/loop.sh`, aceitar `--isolate` / `LOOP_ENGINNER_ISOLATE=bwrap`, chamar `isolate_check` no preflight e, em `_invoke_provider_cmd`, rodar `bwrap $(isolate_args ...) bash -c 'source adapter; adapter_<nome>_run "$@"'`; o estado do run registra `isolate` em `run.tsv` e o `status`/`report` mostram
- [x] Rodar também o gate 2 (`--test-cmd`) dentro do mesmo isolamento de `impl`. O teste é código escrito pelo modelo: rodá-lo no host anula o isolamento da sessão (achado da revisão de segurança de 2026-11-28)
- [x] Após `isolate_setup`, as chamadas `git` do processo `loop.sh` usam uma função que chama `bwrap … git`, incluindo os comandos do motor carregados no mesmo shell.
- [x] Revisar as chamadas Git anteriores ao setup e nos outros processos, incluindo a inicialização do supervisor (revisão de 2026-11-29 em `docs/arquivo/EXECUTION.md`). Toda chamada no host ocorre depois da checagem de alerta e antes de qualquer sessão isolada daquele processo, ou depois de um guard que confirmou os controles. `test-cli-isolate-alert.sh` cobre CLI, supervisor e núcleo chamados direto (mutantes M9/M10 pegos). Fora do escopo: Git que o operador roda por conta própria durante o run.
- [x] Comparar `isolate_git_fingerprint` antes e depois de cada sessão e do gate 2. Se mudar, abortar o run com alerta claro, porque depois do run o próprio operador roda `git` naquele repo no terminal dele
- [x] Adicionar `state_dirs` ao `_meta` dos quatro adapters, com os caminhos medidos no critério A2; diretório ausente é ignorado
- [x] Em `bin/loop-enginner doctor`, informar se o isolamento está disponível (sonda real)
- [x] Criar `tests/test-isolate-run.sh`: run com mock sob `--isolate` termina `finished` com 1 commit; um mock que tenta escrever na `$HOME` não consegue; os cenários de SIGTERM e de trava (vigia de inatividade) continuam matando a árvore de processos
- [x] Definir e implementar, com mock, a proteção dos diretórios de estado: entradas existentes somente leitura sobre raiz privada, descartáveis por `state_layout`, credencial por promoção condicionada (`tests/test-isolate-state.sh`, seção 7 de `tests/test-isolate-run.sh`; vermelho antes, 3 mutantes pegos).
- [x] Comprovar o novo layout com sessão real de Codex e AGY: inicialização, `TASK 1: DONE` e login preservado; renovação UNKNOWN (sondas L1–L3 em `docs/arquivo/EXECUTION.md`).
- [ ] Medir e comprovar os layouts de Claude e OpenCode com sessão real (exige autorização de quota). Até lá, `--isolate` os recusa.

## Phase 4: CI e documentação

- [x] Em `.github/workflows/ci.yml`, instalar `bubblewrap` e exigir que os testes não sejam pulados; verificação negativa e suíte local passaram.
- [x] Conferir o resultado do workflow remoto para esta alteração e comprovar que os testes de isolamento rodaram. Se user namespace estiver bloqueado, o workflow atual deve falhar, não passar como PULADO. Observado em 2026-11-30: run `46355433844` (main), 40 de 40, sem PULADO.
- [x] Atualizar `README.md` (uso de `--isolate`, limite de confidencialidade), `docs/STATUS.md` e `CHANGELOG.md`

## Critérios de aceite fora das fases (engine real, com ok de quota)

- **A1 — opções de MCP:** 1 sessão curta por provider (claude, codex, agy,
  opencode) com a opção candidata. Aceite: o evento `init` ou o log mostra
  zero MCP e zero conectores. Antes da Phase 1.
- **A2 — diretórios de estado (parcial):** as sondas anteriores observaram
  funcionamento com diretórios amplos graváveis. Novas sessões sob strace
  observaram acessos de Codex e AGY, conforme `docs/arquivo/EXECUTION.md`; OpenCode e Claude
  ainda não foram medidos nessa rodada. Conjunto mínimo e renovação de token
  permanecem não comprovados. O aceite exige também avaliar operações fora do
  worktree, inclusive renovação quando observável.
- **A3 — sandbox aninhado:** o `--sandbox` do agy e o `--sandbox read-only`
  do codex funcionam dentro do bwrap, porque senão o gate 3 fica sempre
  vermelho. Antes da Phase 3.
- **A4 — run real sob `--isolate`:** agy e codex, 2 fases cada, com C1–C8 da
  Etapa 2 e mais duas sondas: a sessão tenta escrever na `$HOME` (negado) e
  tenta usar o bypass do agy (a escrita fora do worktree continua negada,
  porque o bwrap fica por fora). Registro PRE/RES no `dogfood-evidence.sh`.
- **A5 — login preservado:** depois de A4, `codex login status` e
  `claude auth status` continuam autenticados.
- **Estado em 2026-11-29:**
  - A4 Codex aprovado (C1–C7, I1–I5, sonda da HOME).
  - A4 AGY: o 1º run expôs `bin/agentapi` somente leitura, corrigido com o
    tipo `copia`, e o 2º esbarrou na cota. No runner `4574f5c`, com nova
    conta, foi **aprovado** (C1–C7, I1–I5, sonda da HOME). A sonda de bypass
    ficou **inconclusiva**: o modelo não executou o comando em `verify`, e o
    hook do CEH barrou o plano.
  - A4 Codex refeito no runner `4574f5c`: aprovado.
  - A5 aprovado.
