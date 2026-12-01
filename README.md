# Loop Enginner

Loops estruturados e autônomos sobre qualquer repositório Git: você escreve
um documento de fases, o loop alimenta cada fase a uma sessão nova da engine
(`codex`, `claude`, `agy` ou `opencode`), valida o resultado por **4 gates mecânicos** e faz
**1 commit por fase concluída** — sem perguntas do início ao fim e sem tocar
em nenhum arquivo rastreado do seu projeto além do código que a própria
sessão escreve.

Fork agnóstico (MIT) do ralph-loop do bc-harness + painel de terminal
“Loop Engineer” — origem e créditos no [NOTICE](NOTICE).

> **Autonomia é perigosa por desenho.** As sessões rodam sem sandbox de
> escrita (`codex --sandbox danger-full-access` /
> `claude --dangerously-skip-permissions` /
> `agy --dangerously-skip-permissions` /
> `opencode run --auto`). Exceção: o verificador do gate 3 com `agy` roda em
> `--mode plan --sandbox` (árvore do repo somente leitura) com permissão de
> terminal só da sessão (`--settings`, `command(*)`), para não ser negado em headless.
> Rode em repo confiável, numa
> **branch descartável**, com a árvore limpa. Um commit por fase significa
> que `git revert`/`git reset` sempre volta atrás.

## Instalação (via GitHub)

Na máquina, uma vez:

```bash
git clone https://github.com/nandinhos/loop-enginner.git
cd loop-enginner
./install-global.sh        # symlink ~/.local/bin/loop-enginner -> este repo
loop-enginner doctor       # checa bash, git e engine no PATH
```

O `doctor` informa a autenticacao declarada pelas CLIs Codex e Claude quando
disponivel; presenca no PATH e catalogo de modelos nao comprovam acesso ou
quota. A selecao interativa mostra apenas modelos retornados pela CLI e permite
entrada manual quando nao ha catalogo. A validacao de um modelo exige chamada
real autorizada e pode deixar de valer se quota ou disponibilidade mudarem.
Na configuração, selecione provider, modelo e esforço. Os níveis mostrados
para AGY, Codex e Claude são opções de configuração, não uma garantia de que o
modelo os aceita. No OpenCode, informe a variante disponível para o modelo;
quando não houver catálogo consultável, o identificador pode ser informado
manualmente. O menu oferece uma chamada curta opcional antes de salvar.
No OpenCode, o menu lista o catálogo do OpenCode Go (`opencode-go/…`).
Também é possível usar `config --engine agy --model MODELO --effort high --check`.
A chamada pode consumir quota. Se falhar ou não retornar a resposta esperada,
a configuração anterior é preservada. A confirmação vale para a combinação
selecionada no momento da chamada.

Atualizar é `git pull` (o comando é um symlink, nada é copiado).
Tirar da máquina: `./install-global.sh --uninstall`.

Pré-requisitos: `bash`, `git` e ao menos uma engine no PATH —
[Codex](https://github.com/openai/codex),
[Claude Code](https://claude.com/product/claude-code),
Antigravity (`agy`) ou OpenCode (`opencode`) — já logada.
O ambiente exercitado pela suíte e pelo CI é Linux, com `/proc`, `flock`,
`realpath`, `sha256sum` e utilitários GNU disponíveis; a suíte usa também
Python 3 e ShellCheck quando instalado. Compatibilidade com macOS, Windows e
outras versões mínimas de ferramentas ainda não foi comprovada.

## Uso num projeto

Para avaliar um projeto existente e preparar um plano utilizável com ou sem o
wrapper, consulte o [guia portátil e checklist para agentes](docs/GUIA-USO-PORTATIL.md).
Um plano já existente pode ser passado pelo caminho, sem copiá-lo para o runtime.

```bash
cd meu-projeto
loop-enginner install   # escreve so .loop-enginner/ + info/exclude (comum em worktree)
loop-enginner config    # menu interativo ou flags (veja: loop-enginner config --help)
loop-enginner new       # cria .loop-enginner/PHASES.md do template; edite-o
loop-enginner run       # arvore limpa, branch descartavel (supervisor ativo por padrao)
loop-enginner pause     # pausa graciosamente ao fim da fase/ciclo atual
loop-enginner resume    # retoma run pausado/falho limpando so a fase incompleta
loop-enginner report    # exibe e salva relatorio detalhado pos-execucao
loop-enginner watch     # (outro terminal) painel ao vivo com visor de gates e progresso
```

Opções úteis do `run`: `--engine agy` (ou `opencode`/`codex`/`claude`), `--model <nome>`,
`--effort <low|medium|high|xhigh|max>`, `--menu` (configuração interativa antes de iniciar),
`--fallback-chain auto` (ou `"agy opencode codex"`), `--from 3`, `--max-cycles 5`,
`--test-cmd "npm test"`, `--dashboard` (painel embutido), `--resume`,
`--no-supervise` (desliga retomada automática pós-falha), `--no-verify`.
A lista completa: `loop-enginner run --help`.

### Configuração prévia e persistida (`loop-enginner config`)

O comando `loop-enginner config` abre um assistente interativo em 5 passos para definir engine, modelo, esforço de raciocínio, fallback e comando de teste, salvando as opções em `.loop-enginner/config.env`. Também pode ser executado de forma não-interativa ou consultado:

```bash
loop-enginner config --engine agy --model gemini-3.8-flash-high --effort high
loop-enginner config --help   # exibe opções e exemplos sem criar arquivos
```

### Continuidade, Debug Sistemático, Retomada Segura e Pausa Graciosa

- **Supervisor padrão ativo (`lib/supervisor.sh`):** o `loop-enginner run`
  monitora o loop contra falhas e travas silenciosas (`LOOP_ENGINNER_SUPERVISOR_STALL_TIMEOUT`,
  default `1800s`), acionando retomada automática segura em até **3 tentativas**
  (`LOOP_ENGINNER_MAX_RECOVERIES=3`). Desligue pontualmente com `--no-supervise`
  ou `LOOP_ENGINNER_SUPERVISE=off`.
- **Debug Sistemático e retomada segura (`lib/recovery.sh`):** em ciclos de
  correção e retomadas pós-falha, o prompt injeta protocolo de Debug Sistemático
  com consulta oficial via Context7 (quando disponível) e memória opcional não
  bloqueante. Com `loop-enginner resume` (ou `run --resume`), se uma fase
  incompleta deixou a árvore suja sobre o mesmo `base_head`, o diff parcial é
  arquivado em `.loop-enginner/state/recovery/` e apenas essa fase é reiniciada
  do zero — preservando fases já commitadas e abortando em modo fail-closed diante
  de alterações externas.
- **Pausa graciosa:** `loop-enginner pause` (ou tecla `p` no painel `--dashboard`
  / `watch`) encerra ao fim da fase concluída ou do ciclo vermelho corrente,
  salvando o estado em `.loop-enginner/state/session.tsv` (`status=paused`) sem
  despertar reinício automático do supervisor.

### Cadeia de fallback configurável

Sem `LOOP_ENGINNER_FALLBACK_CHAIN` (ou `--fallback-chain`), o loop executa apenas
a engine pedida em `--engine`. Para habilitar fallback:

- `--fallback-chain auto` / `LOOP_ENGINNER_FALLBACK_CHAIN=auto`: começa em
  `--engine` e encadeia automaticamente as demais engines disponíveis no `PATH`.
- `--fallback-chain "codex agy opencode"`: cadeia explícita (fail-closed no
  preflight se qualquer degrau estiver ausente ou inválido).

A troca de provider só acontece **após falha real** (`rc != 0`, limite/quota,
autenticação, indisponibilidade ou travamento sem progresso), nunca por texto
que apenas ecoe no log de uma sessão bem-sucedida. O vigia de inatividade usa
timeout **por provider** (`streaming` vs `batch`, configurável em
[templates/config.env.example](templates/config.env.example)).
Com provider único, a espera por quota também exige falha: no Claude, um
resultado estruturado `is_error=true` conta como falha mesmo com exit 0.
O estado registra o esforço configurado também para o Claude. Modelo e esforço
informados na CLI aplicam-se ao provider primário; um fallback usa suas próprias
configurações.
Ao retomar uma sessão criada após essa correção, a seleção explícita de modelo
e esforço do provider primário é preservada. Novas flags `--model` e `--effort`
em `resume` substituem as escolhas anteriores. Sessões antigas podem não ter
esses campos: informe as opções novamente quando necessário.

Sem argumento de entrada, o loop resolve nesta ordem:
`.loop-enginner/PHASES.md` → `PHASES.md` na raiz → layouts legados
`.spec/init/project-phases.md` / `.spec/project-phases.md`.
Um caminho explícito também vale: `loop-enginner run docs/PHASES.md`.

## O documento de fases

```markdown
## Phase 1: Fundacao

- [ ] Primeira task verificavel
- [ ] Segunda task, com teste

## Phase 2: Evolucao

- [ ] ...
```

Contrato: heading `## Phase N: <titulo>`; `### Phase N.M:` é sub-fase;
qualquer outro `## ` encerra a fase; com o gate 3 ligado, toda fase precisa
de ao menos uma task `- [ ]`. Cada fase roda em sessão **nova**: o texto
precisa ser auto-contido (contexto, aceite, como testar). Modelo completo
em [templates/PHASES.example.md](templates/PHASES.example.md).

## Os 4 gates (por fase)

| Gate | Pergunta | Quem decide |
|---|---|---|
| 0 | A engine terminou de verdade? | exit code / JSON da sessão |
| 1 | A sessão escreveu código? | sinal, não veredito |
| 2 | A suíte do projeto passa? | o loop, fora da sessão |
| 3 | As tasks foram cumpridas? | sessão verificadora independente, read-only |

Gate vermelho → ciclo de correção com a causa (default: 3). Limite de uso
da engine → espera o reset e re-executa a **mesma** fase, sem consumir
ciclo. O reset pode vir como horário, epoch ou duração (`Resets in
118h44m9s`). Se ele estiver além de `LOOP_ENGINNER_LIMIT_MAX_WAIT` (default:
6h), o run para na hora com exit 4 e o horário previsto, e o supervisor não
retoma: depois do reset, use `loop-enginner resume`. O mesmo vale quando a
cadeia de fallback inteira esgota por cota. Valor não numérico em
`LOOP_ENGINNER_LIMIT_MAX_WAIT` é recusado no preflight. Tudo verde → commit `feat(phase-N): <titulo>`; falha final →
`wip(phase-N): incomplete` (formato herdado do loop original).

O gate 2 detecta o comando pelo manifest (Sail, composer, artisan,
package.json, pytest, go, cargo) ou usa `--test-cmd` /
`LOOP_ENGINNER_TEST_CMD`. Referência completa de variáveis em
[templates/config.env.example](templates/config.env.example).
O log do Gate 2 registra o exit code mesmo quando o comando não produz saída.

## O que vive no seu projeto (e como sai)

Tudo fica em `.loop-enginner/`, ignorado via `.git/info/exclude`
(ou exclude comum em `git worktree`, **nunca** no seu `.gitignore`):

```text
.loop-enginner/
  install.manifest    registro do que o install criou
  PHASES.md           seu plano (criado por voce ou pelo 'new')
  hook.sh             seu hook de eventos (opcional, chmod +x)
  *.example.*         referencias copiadas pelo install
  run/ state/ logs/ prompts/   runtime dos runs (descartavel)
```

Desinstalar a qualquer momento:

```bash
loop-enginner uninstall            # remove o nosso + runtime; preserva o seu
loop-enginner uninstall --purge    # remove .loop-enginner/ inteiro
```

O uninstall é fail-closed: sem `install.manifest` ele não apaga nada no
escuro (exceto com `--purge` explícito), e só remove a linha do
exclude comum se ela foi adicionada pelo install (preservando linha manual do
usuário em qualquer ordem entre worktrees) e nenhum outro worktree ainda contiver
`.loop-enginner/`. Depois de desinstalar, `git status` volta exatamente ao que era antes do install.

## Painel e hook

`loop-enginner watch` desenha o painel “Loop Engineer” a partir de
`.loop-enginner/state/` (pode rodar em outro terminal ou embutido via
`run --dashboard`), com rodapé dividido entre **LOGS RECENTES** e
visor detalhado dos **GATES (G0..G3)** e atalho **`p`** para pausa graciosa. O
estado é publicado em todo run, com ou sem painel. Sob locale POSIX/C (container,
cron, ssh sem `LANG`) o painel escolhe sozinho um `LC_CTYPE` UTF-8 disponível
(`C.UTF-8`, `en_US.UTF-8`, …) para manter o alinhamento das colunas.
A tecla `p` grava ou remove o pedido de pausa em `.loop-enginner/state/`.

Ao concluir, pausar ou esgotar retomadas, `lib/report.sh` salva
`.loop-enginner/state/report.md` e apresenta relatório estilizado no terminal
com duração, commits, diffstat por fase, provider/modelo efetivo e tokens
observados (`n/d (modo text)` quando o provider em modo texto não informa).

Eventos do run (`run_start`, `phase_done`, `gate_fail`, `limit_wait`,
`provider_fallback`, `supervisor_retry`, `run_paused`, …)
podem chamar `.loop-enginner/hook.sh` — modelo em
[templates/hook.example.sh](templates/hook.example.sh).

## Segurança e modelo de ameaça

O loop executa código escrito por um modelo, sem humano no meio. Trate a
máquina como exposta a tudo que o modelo decidir fazer.

- **Sessão `impl`** (implementa a fase): tem acesso total, por desenho. A agy
  roda com `--dangerously-skip-permissions`, o opencode com `--auto`. Ela
  escreve em qualquer lugar que o seu usuário escreve e acessa a rede.
- **Sessão `verify`** (gate 3): na agy roda com `--mode plan --sandbox` e
  libera terminal com `command(*)`. Uma sonda real (2026-11-28, agy 1.5.18)
  mostrou:
  - o repo e a `$HOME` ficam somente leitura;
  - a rede é recusada pelo proxy do sandbox;
  - `/tmp` continua gravável.

  Mas um comando com `BypassSandbox=true` é aprovado sozinho e sai do
  sandbox. Detalhes em [docs/arquivo/EXECUTION.md](docs/arquivo/EXECUTION.md).
- **MCP e conectores do usuário ficam desligados** nas sessões do loop, nos
  dois modos. Num run real de 2026-11-28, a sessão `impl` do claude recebeu
  Gmail, Drive e ClickUp. Como cada provider desliga:

  | Provider | Como desliga |
  |---|---|
  | claude | `--strict-mcp-config`, sem nenhum `--mcp-config` |
  | codex | `exec --ignore-user-config` (a autenticação continua) |
  | agy | `--settings` com `"deny":["mcp(*)"]` |
  | opencode | `XDG_CONFIG_HOME` próprio e vazio (a config do projeto continua) |

  - Efeito colateral: o codex e o opencode não leem mais a sua configuração
    pessoal nessas sessões. Defina o modelo em `.loop-enginner/config.env` ou
    com `--model`.
  - `LOOP_ENGINNER_ALLOW_MCP=1` volta ao comportamento anterior.
- **Na prática:**
  - rode em branch descartável (ou num `git worktree`);
  - não deixe credenciais que o modelo não deva ver no alcance do seu
    usuário;
  - revise o diff antes do merge.

  Para isolar o run, use `--isolate`, ou `LOOP_ENGINNER_ISOLATE=bwrap`; ele exige o
  `bubblewrap`.
  - Sessões, gate 2 e todo git do motor rodam num sandbox. A raiz fica somente
    leitura e o `/tmp` é privado.
  - Só o worktree e o git-dir ficam graváveis no host. O estado do provider
    é protegido: a raiz de cada diretório de estado vira um diretório privado
    (0700, removido ao fim). As entradas existentes (config, skills, plugins,
    executáveis) ficam somente leitura, e entradas novas somem com a sessão.
    O adapter declara em `state_layout` as entradas descartáveis (bancos,
    cache, sessões, logs), que começam vazias, as entradas que ele reescreve
    a cada sessão (`copia`: cópia privada gravável, descartada, até 64 MiB;
    ex.: `bin/` do AGY) e o arquivo de credencial.
    Links são recriados com o mesmo alvo. Sockets do estado não são expostos.
  - Credenciais renovadas na sessão voltam ao host juntas, e só se cada uma
    for arquivo regular
    (não link) de até 1 MiB e o original não tiver mudado desde o início da
    sessão. Se uma delas falhar, nenhuma é gravada. A troca é feita por
    rename atômico no mesmo diretório, com o modo
    original, e o conteúdo nunca vai para o log. Em conflito ou com candidata
    inválida, o host fica intacto e o run para com `isolate.alert`. A
    candidata fica na raiz privada para revisão.
  - Histórico, bancos e memórias do provider gerados na sessão isolada são
    descartados.
  - Só roda isolado o provider cujo layout foi medido por trace (Codex e
    AGY). Claude e OpenCode são recusados no preflight, como engine ou na
    cadeia de fallback explícita, antes de qualquer sessão; a cadeia `auto`
    apenas os deixa de fora, com aviso no log.
    Se a leitura dos caminhos de estado, do layout ou das variáveis
    declaradas pelo adapter falhar, ou se o adapter não puder ser carregado,
    a sessão isolada não inicia.
  - Caminhos de estado que sobrepõem a HOME, o worktree ou diretórios Git
    protegidos são recusados, inclusive quando resolvidos por links simbólicos.
    O diretório do runner também é protegido, mesmo fora da HOME.
  - `.loop-enginner/`, config e hooks do git ficam somente leitura.
  - Se a sessão alterar os controles do git, o run para e registra
    `.loop-enginner/state/isolate.alert`. O supervisor não retoma automaticamente.
    Revise os controles Git e remova o alerta apenas depois da revisão.
    `run`, `resume` e `supervise` recusam o alerta antes de consultar Git,
    inclusive quando chamados de um subdiretório do repositório.
    O alerta também permanece após interrupção durante uma sessão isolada ou
    durante o gate 2, exigindo a mesma revisão antes da retomada.
    O hook do evento `isolate_alert` roda no sandbox: não pode gravar fora
    dos caminhos liberados e pode falhar se depender de uma auditoria externa.
  - No painel de runs isolados ou com alerta pendente, a contagem `dirty` fica indisponível (`—`),
    pois consultar o Git no host pode executar controles adulterados.
  - No relatório de um run isolado ou com alerta pendente, o diffstat fica
    indisponível; o relatório usa os metadados já registrados pelo motor,
    inclusive quando solicitado a partir de um subdiretório.
  - Limites:
    - os layouts de Codex e AGY vêm de uma sessão medida com strace e foram
      exercitados por uma sessão `verify` real cada, no novo layout. Um provider que
      precise gravar numa entrada existente não declarada falha: o Codex
      falhou assim com `installation_id` até ele ser declarado descartável;
    - os sockets de arquivo do host em `/run`, `/var/run`, `/mnt/wsl`,
      `/mnt/wslg` e `$XDG_RUNTIME_DIR` ficam mascarados, e as variáveis que
      apontam para sockets saem do ambiente (v0.9.1). Sockets dentro da
      `$HOME`, sockets abstratos (inclusive X11), a rede e o keyring por
      IPC continuam alcançáveis;
    - a promoção roda no processo principal depois da sessão, inclusive
      quando o vigia mata o provider. Um sinal no próprio loop durante a
      sessão descarta a credencial renovada, e o alerta fica pendente;
    - `TMPDIR` dentro do worktree, do git-dir ou do common-dir é recusado,
      porque a raiz privada guarda os registros da promoção;
    - entre a última conferência do original e o rename existe uma janela
      curta de concorrência com outro processo do host.
    A `$HOME` continua legível e a rede, aberta; não há proteção de
    confidencialidade. O worktree não pode ter repositório aninhado que não
    seja submódulo.

## Desenvolvimento

```bash
bash tests/run-tests.sh   # sintaxe+shellcheck, install/uninstall, watch, recovery, supervisor/report
```

- `lib/loop.sh`, `lib/fallback.sh`, `lib/duration.sh`, `lib/proc.sh`,
  `lib/term.sh`, `lib/recovery.sh`, `lib/supervisor.sh`, `lib/report.sh` e
  `lib/loop-watch.sh` são a fonte
  canônica;
  `tools/fork-from-upstream.py` reproduz o fork a partir dos scripts
  originais quando eles evoluírem (falha alto se um padrão sumir).
- `adapters/` concentra os adapters de provider por contrato de sessão, um
  arquivo por `--engine` (`codex.sh`, `claude.sh`, `agy.sh`, `opencode.sh`).
  - Obrigatórias: `adapter_<nome>_check`, `_meta`, `_run`, `_set_model`,
    `_set_effort` e `_probe_args` (a chamada do `config --check`, em
    `ADAPTER_ARGS`), além dos campos `bin`, `model_var`, `effort_var` e
    `effort_kind` (`levels` ou `variant`) do `_meta`, que a CLI lê em
    `config`, `status` e `doctor`.
  - Opcionais: `_gate0`, `_result_failed`, `_escalate`, `_models` (catálogo
    do menu do `config`), `_auth_args` (autenticação no `doctor`), além dos
    campos `verify_default_model`, `task_protocol` e `limit_pattern` do
    `_meta`.
  - Nem o núcleo nem a CLI têm caso por provider. A CLI guarda só listas de
    ordem (`CLI_PROVIDERS`, menu do `config`, autenticação do `doctor`) e
    textos de ajuda e de menu que citam providers. `test-cli-provider-facts`
    cobra o contrato de todo arquivo em `adapters/`.
- CI no GitHub Actions roda a mesma suíte.
- Agentes (Antigravity e outros): comecem por [AGENTS.md](AGENTS.md) e
  [docs/HANDOFF.md](docs/HANDOFF.md); estado atual em
  [docs/STATUS.md](docs/STATUS.md), histórico em
  [CHANGELOG.md](CHANGELOG.md) e [docs/ROADMAP.md](docs/ROADMAP.md).

## Licença

MIT — ver [LICENSE](LICENSE) e [NOTICE](NOTICE).
