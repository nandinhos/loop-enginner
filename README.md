# Loop Enginner

Loops estruturados e autônomos sobre qualquer repositório Git: você escreve
um documento de fases, o loop entrega cada fase a uma sessão nova da engine
(`codex`, `claude`, `agy` ou `opencode`), valida o resultado por **4 gates
mecânicos** e faz **1 commit por fase concluída**. Não há perguntas do início
ao fim, e nenhum arquivo rastreado do seu projeto é tocado além do código que
a própria sessão escreve.

Fork agnóstico (MIT) do ralph-loop do bc-harness + painel de terminal
“Loop Engineer” — origem e créditos no [NOTICE](NOTICE).

> **Autonomia é perigosa por desenho.** As sessões rodam sem sandbox de
> escrita (detalhes em [Segurança](#segurança-e-modelo-de-ameaça)). Rode em
> repo confiável, numa **branch descartável**, com a árvore limpa. Um commit
> por fase significa que `git revert`/`git reset` sempre volta atrás.

## Instalação

```bash
git clone https://github.com/nandinhos/loop-enginner.git
cd loop-enginner
./install-global.sh        # symlink ~/.local/bin/loop-enginner -> este repo
loop-enginner doctor       # checa bash, git, lib, adapters e engines no PATH
```

Atualizar é `git pull` (o comando é um symlink, nada é copiado). Tirar da
máquina: `./install-global.sh --uninstall`.

Pré-requisitos: `bash`, `git` e ao menos uma engine no PATH, já logada:
[Codex](https://github.com/openai/codex),
[Claude Code](https://claude.com/product/claude-code), Antigravity (`agy`) ou
OpenCode (`opencode`). A suíte e o CI rodam em Linux, com `/proc`, `flock`,
`realpath`, `sha256sum` e utilitários GNU; a suíte usa também Python 3 e,
quando instalado, ShellCheck. macOS, Windows e outras versões mínimas de
ferramentas não foram comprovados.

O `doctor` mostra a autenticação declarada pelas CLIs Codex e Claude quando
disponível. Presença no PATH e catálogo de modelos não comprovam acesso nem
quota.

## Uso num projeto

Para avaliar um projeto existente e preparar um plano utilizável com ou sem o
wrapper, consulte o [guia portátil e checklist para agentes](docs/GUIA-USO-PORTATIL.md).

```bash
cd meu-projeto
loop-enginner install   # escreve só .loop-enginner/ + info/exclude (comum em worktree)
loop-enginner config    # menu interativo ou flags (loop-enginner config --help)
loop-enginner new       # cria .loop-enginner/PHASES.md do template; edite-o
loop-enginner run       # árvore limpa, branch descartável (supervisor ativo por padrão)
loop-enginner pause     # pausa ao fim da fase ou do ciclo atual
loop-enginner resume    # retoma run pausado ou falho limpando só a fase incompleta
loop-enginner report    # exibe e salva o relatório pós-execução
loop-enginner trace     # caixa-preta: a rota completa do run, com erros e lacunas
loop-enginner history   # compara os runs: tempo por fase, retrabalho, suíte e custo
loop-enginner watch     # (outro terminal) painel ao vivo com gates e progresso
```

Opções úteis do `run`: `--engine agy` (ou `opencode`/`codex`/`claude`),
`--model <nome>`, `--effort <low|medium|high|xhigh|max>`, `--menu`
(configuração interativa antes de iniciar), `--fallback-chain auto` (ou
`"agy opencode codex"`), `--from 3`, `--max-cycles 5`, `--test-cmd "npm test"`,
`--dashboard` (painel embutido), `--resume`, `--no-supervise` (desliga a
retomada automática), `--no-verify`. Lista completa: `loop-enginner run --help`.

### Configuração (`loop-enginner config`)

Um assistente em 5 passos define engine, modelo, esforço de raciocínio,
fallback e comando de teste, e salva em `.loop-enginner/config.env`. Também
roda sem menu:

```bash
loop-enginner config --engine agy --model gemini-3.8-flash-high --effort high
loop-enginner config --help   # opções e exemplos, sem criar arquivos
```

- A primeira tela mostra quais engines estão instaladas e, para cada uma,
  o estado do login. Para engines com consulta de login, o menu usa a mesma
  consulta do `doctor` e mostra `login confirmado` em caso de sucesso ou
  `login não confirmado` se a verificação falhar. Para engines sem consulta
  de login, aparece `login não verificável`.
- Uma resposta inválida exibe o motivo e repete a pergunta. Na terceira
  resposta inválida no mesmo passo, o assistente encerra e preserva o arquivo
  anterior. Enter ou fim da entrada mantém a engine padrão, mesmo quando
  ela está fora do PATH. O assistente também repete a pergunta sobre quota
  após uma resposta inválida. Enter ou fim da entrada permite seguir sem
  a chamada.
- Antes de gravar, o assistente mostra as cinco escolhas e o caminho do
  arquivo. Em `Salvar? [S/n]`, responda `n` para preservar o arquivo
  anterior. Enter ou fim da entrada confirma e o assistente informa onde
  gravou.
- O menu mostra só os modelos que a CLI devolve e aceita entrada manual
  quando não há catálogo. No OpenCode, lista o catálogo do OpenCode Go
  (`opencode-go/…`) e pede a variante disponível para o modelo.
- Os níveis de esforço mostrados para AGY, Codex e Claude são opções de
  configuração, não garantia de que o modelo os aceita. No AGY, o preflight do
  `run` confere a combinação antes de qualquer sessão.
- O menu oferece uma chamada curta opcional antes de salvar; pelas flags, use
  `--check`. A chamada pode consumir quota. Se falhar ou não devolver a
  resposta esperada, a configuração anterior é preservada. A confirmação vale
  para a combinação daquele momento: muda se a quota ou a disponibilidade
  mudarem.

### Supervisor, retomada e pausa

- **Supervisor (`lib/supervisor.sh`), ligado por padrão:** retoma interrupções
  e travas silenciosas (`LOOP_ENGINNER_SUPERVISOR_STALL_TIMEOUT`, padrão
  `1800s`) em até **3 tentativas** (`LOOP_ENGINNER_MAX_RECOVERIES=3`).
  Na trava, manda `TERM` e espera o loop sair, para que ele grave o
  checkpoint da sessão, por até `LOOP_ENGINNER_SUPERVISOR_TERM_GRACE`
  (padrão `30s`) antes do `KILL`. Se uma retomada for recusada no preflight,
  por exemplo por uma sessão sem checkpoint, o supervisor não tenta de novo:
  encerra com o estado `recovery_required` e o relatório, e a árvore fica
  como estava.
  Quando uma fase esgota os ciclos e as rodadas de debug com os gates
  vermelhos, o supervisor encerra o run com o relatório e o estado
  `gates_exhausted`. Desligue o supervisor com `--no-supervise` ou
  `LOOP_ENGINNER_SUPERVISE=off`.
- **Rodada de Debug Sistemático:** se a fase esgotar os ciclos sem passar
  pelos gates, o loop abre uma sessão nova com o fim de cada causa anterior.
  A rodada pede hipóteses falsificáveis, classificação da causa raiz e uma
  correção que cubra toda a classe de falhas. A rodada passa pelos mesmos
  gates da fase. Configure a quantidade com `--debug-rounds N` ou
  `LOOP_ENGINNER_DEBUG_ROUNDS` (padrão `1`, `0` desliga).
  Para chamar um modelo mais forte só nessa rodada, defina
  `LOOP_ENGINNER_DEBUG_MODEL` e, se quiser, `LOOP_ENGINNER_DEBUG_EFFORT`.
  Valem para o provider de `--engine`; o verificador não muda, e a fase
  seguinte volta ao modelo base. No AGY, o preflight não confere esse modelo.
  Se a última causa não puder ser gravada, a tentativa encerra a fase
  com erro antes de acrescentar um bloco à trilha.
- **Lições da rodada e curadoria:** o núcleo extrai os marcadores
  `LOOP-LESSON` do log da rodada de debug e dos ciclos de correção, que
  também registram (do 2º ciclo em diante, e no 1º de uma fase retomada depois
  de uma falha), e apresenta as lições pendentes no relatório. `validada: sim`
  indica que a fase passou pelos gates na mesma rodada ou no mesmo ciclo.
  `validada: nao` indica um diagnóstico ainda sem confirmação. Use `loop-enginner lessons` para listar e
  `loop-enginner lessons keep ID...` ou `loop-enginner lessons discard ID...`
  para decidir. Use `all` para decidir todas as pendentes.
  As lições mantidas vão para `.loop-enginner/lessons.md`. Cada rodada
  seguinte recebe as últimas 80 linhas desse arquivo no prompt.
  No mesmo run, sem esperar a curadoria, os prompts de implementação,
  retomada, correção e debug recebem as lições `validada: sim`, `pendentes`
  ou `mantidas`, registradas desde o início do run (a retomada preserva esse
  início): no máximo 5, da mais nova para a mais antiga, com fase, causa,
  correção e prevenção (até 300 caracteres por campo, sem crase nem
  caractere de controle), como informação a conferir, e não como ordem.
  Lição não validada, descartada ou de antes do run não entra; no debug, a
  mantida aparece só na seção das mantidas. O verificador nunca as recebe. Se
  `lessons.tsv` for ilegível, link simbólico ou diretório, o run avisa e
  segue sem a seção.
  O loop não escreve na memória de nenhum harness.
- **Debug Sistemático e retomada segura (`lib/recovery.sh`):** nos ciclos de
  correção e nas retomadas, o prompt injeta o protocolo de Debug Sistemático,
  com consulta à documentação oficial via Context7 (quando disponível) e
  memória opcional não bloqueante. No `resume` (ou `run --resume`), se a fase
  incompleta deixou a árvore suja sobre o mesmo `base_head`, o diff parcial é
  arquivado em `.loop-enginner/state/recovery/` e só essa fase recomeça do
  zero. Fases já commitadas ficam; alteração externa aborta (fail-closed).
- **Pausa:** `loop-enginner pause`, ou a tecla `p` no painel, grava o pedido
  em `.loop-enginner/state/`. O loop para ao fim da fase concluída ou do ciclo
  vermelho corrente, grava `status=paused` em
  `.loop-enginner/state/session.tsv`, e o supervisor não retoma.
- **Modelo e esforço na retomada:** em sessões criadas a partir desta
  versão, a seleção explícita do provider primário é preservada; `--model` e
  `--effort` no `resume` a substituem. Sessões antigas podem não ter esses
  campos: informe as opções de novo.

### Cadeia de fallback

Sem `LOOP_ENGINNER_FALLBACK_CHAIN` (ou `--fallback-chain`), o loop usa só a
engine de `--engine`. Para habilitar:

- `auto`: começa em `--engine` e encadeia as demais engines disponíveis no
  `PATH`.
- `"codex agy opencode"`: cadeia explícita, fail-closed no preflight se algum
  degrau estiver ausente ou inválido.

A troca só acontece **após falha real** (`rc != 0`, limite ou quota,
autenticação, indisponibilidade, travamento sem progresso), nunca por texto
que apenas apareça no log de uma sessão bem-sucedida. No Claude, um resultado
estruturado `is_error=true` conta como falha mesmo com exit 0, inclusive na
espera por quota com provider único. O vigia de inatividade usa timeout **por
provider** (`streaming` ou `batch`, ver
[templates/config.env.example](templates/config.env.example)). Modelo e
esforço da CLI valem para o provider primário; um fallback usa as próprias
configurações. O estado registra o esforço configurado de todos, inclusive do
Claude.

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
precisa ser autocontido (contexto, aceite, como testar). O verificador do
gate 3 tem a instrução de só ler: confere o estado que cada task descreve,
sem repetir a ação. Por isso, escreva a task pelo resultado que se pode
conferir (arquivo, conteúdo, teste). Para "a suíte passa", ele lê o log do
gate 2 do ciclo, cujo caminho absoluto vem no prompt: o diretório
`.loop-enginner/` fica no `.git/info/exclude`, e buscas com ripgrep não o
listam. O prompt também traz o caminho de um arquivo com o `git status
--porcelain` e o `git diff HEAD` da árvore antes do commit da fase, para
conferir o que mudou sem shell. Modelo completo em
[templates/PHASES.example.md](templates/PHASES.example.md). Task que vale para
um conjunto ("todas as telas") precisa dizer quais são os casos; sem isso o run
avisa antes da primeira sessão (ver o
[contrato do plano](docs/GUIA-USO-PORTATIL.md#contrato-do-plano-de-fases)).

Sem argumento, o loop procura o plano nesta ordem: `.loop-enginner/PHASES.md`
→ `PHASES.md` na raiz → layouts legados `.spec/init/project-phases.md` /
`.spec/project-phases.md`. Um caminho explícito também vale, sem copiar o
plano para o runtime: `loop-enginner run docs/PHASES.md`.

## Os 4 gates (por fase)

| Gate | Pergunta | Quem decide |
|---|---|---|
| 0 | A engine terminou de verdade? | exit code / JSON da sessão |
| 1 | A sessão escreveu código? | sinal, não veredito |
| 2 | A suíte do projeto passa? | o loop, fora da sessão |
| 3 | As tasks foram cumpridas? | sessão verificadora independente, instruída a só ler |

- Gate vermelho → ciclo de correção com a causa (default: 3 ciclos). Tudo
  verde → commit `feat(phase-N): <titulo>`; falha final →
  `wip(phase-N): incomplete` (formato herdado do loop original).
- Limite de uso da engine → espera o reset e re-executa a **mesma** fase, sem
  gastar ciclo. O reset pode vir como horário, epoch ou duração
  (`Resets in 118h44m9s`). Além de `LOOP_ENGINNER_LIMIT_MAX_WAIT` (default 6h;
  valor não numérico é recusado no preflight), o run para na hora com exit 4
  e o horário previsto, e o supervisor não retoma: depois do reset, use
  `loop-enginner resume`. O mesmo vale quando a cadeia de fallback inteira
  esgota por cota.
- O gate 2 detecta o comando pelo manifest (Sail, composer, artisan,
  package.json, pytest, go, cargo) ou usa `--test-cmd` /
  `LOOP_ENGINNER_TEST_CMD`. O log registra o exit code mesmo quando o
  comando não produz saída.
  - **Comando rápido da sessão:** `LOOP_ENGINNER_FAST_TEST_CMD` é um texto para
    os prompts de implementação, correção, retomada e debug. Definida, a sessão
    valida só com ele e com os testes ligados à mudança, sem rodar a suíte
    completa, que o gate 2 roda em seguida. Vazia, a sessão roda os testes
    ligados à mudança e a suíte completa uma vez, no fim. O loop nunca executa
    esse texto. Valor com quebra de linha, crase, caractere de controle ou mais
    de 300 caracteres para o run no preflight (saída 1). Com o gate 2
    desabilitado, a sessão continua obrigada a rodar a suíte completa.
  - **Falha de ambiente:** com `LOOP_ENGINNER_GATE2_FLAKY_PATTERN` (regex ERE),
    uma saída vermelha que case com o padrão roda mais uma vez, sobre o mesmo
    código. Se passar, a fase segue, e o relatório e a caixa-preta avisam
    "gate 2 instável". O log da primeira vez fica em
    `phase-NN.test-C.tentativa-N.log`. Sem a variável, nada se repete.
  - **Conferência final:** se o run teve "gate 2 instável" (também antes de uma
    retomada) e todas as fases ficaram verdes, a suíte completa roda mais uma vez
    no fim, sem repetição, sobre o código final (`fechamento.test.log`, na pasta
    de logs do run). Verde e com a árvore igual, o run termina com saída 0 e o
    relatório registra que a conferência passou. Vermelha, ou se o código mudar
    durante ela, o run fica `failed` com **saída 1**: os commits das fases são
    mantidos e o supervisor não retoma. Depois de gravar o resultado, o loop abre
    uma única sessão somente leitura, com o modelo do verificador, que escreve o
    **plano de correção** em `.loop-enginner/state/plano-de-correcao.md` (só as
    linhas `LOOP-FIX-PLAN` da resposta, até 100 de 500 caracteres). É texto do
    modelo: confira antes de usar. Se a sessão falhar, não responder ou mudar a
    árvore, não há plano, e o aviso cita o log da conferência. O plano é apagado
    quando um run novo começa.
  - **Código que muda durante a validação:** um resultado verde não vale se
    algum arquivo visível ao Git mudou enquanto a suíte rodava. Ela roda de novo
    e, se mudar outra vez, o gate reprova e lista os arquivos. Artefato gerado
    pela suíte deve estar no `.gitignore`.
- **Verificador que omite tasks:** se a resposta do gate 3 tiver só linhas
  `TASK n: DONE` e faltar alguma task, só o verificador roda de novo, uma vez, sem
  gastar ciclo. Qualquer outro texto na resposta reprova como antes. Se a segunda resposta também omitir, o gate reprova. O log da primeira
  fica em `phase-NN.verify-C.tentativa-1.log`.
- Todas as variáveis:
  [templates/config.env.example](templates/config.env.example).

### Modelo e esforço do verificador (gate 3)

`LOOP_ENGINNER_VERIFY_MODEL` escolhe o modelo da sessão verificadora e
`LOOP_ENGINNER_VERIFY_EFFORT` escolhe o esforço dela. A variável de esforço
não muda a sessão de implementação. Por exemplo, implementar com `sonnet` em
`medium` e verificar em `high`:

```bash
LOOP_ENGINNER_VERIFY_EFFORT=high loop-enginner run --engine claude --model sonnet --effort medium
```

| Provider | Sem `LOOP_ENGINNER_VERIFY_EFFORT` | `LOOP_ENGINNER_VERIFY_EFFORT=v` |
|---|---|---|
| claude | sem `--effort` | `--effort v` |
| codex | sem `model_reasoning_effort` | `-c model_reasoning_effort=v` |
| agy | `--effort` de `LOOP_ENGINNER_AGY_EFFORT`, se definida | `--effort v` |
| opencode | `--variant` de `LOOP_ENGINNER_OPENCODE_VARIANT`, se definida | `--variant v` |

claude, codex e agy aceitam `low`, `medium`, `high`, `xhigh` ou `max`; o
opencode aceita um nome de variante com letras, números, `.`, `_` ou `-`. O
valor precisa servir ao engine e a todos os providers da cadeia de fallback,
porque a verificação pode rodar em qualquer um deles: fora disso, o run
aborta no preflight, antes de qualquer sessão. O `run.tsv` registra em
`verify_model` e `verify_effort` o que o verificador do provider em uso
recebe (`—` quando o flag não é passado).

No agy, o esforço faz parte do nome do modelo: `gemini-4-hydrogen-medium` com
esforço `high` é recusado pela CLI. Use a família com o esforço
(`gemini-4-hydrogen` e `high`) ou o nome completo sem esforço. Quando há modelo
ou esforço definido para o impl ou para o verify, o preflight confirma cada
sessão com a própria CLI, pelo comando `/model`, que não gera nem gasta cota.
Leva alguns segundos e precisa de rede. A conferência:

- roda no host, num diretório temporário, também com `--isolate`. Nesse modo,
  se o executável do AGY estiver dentro do projeto, o loop não o roda no host:
  avisa e segue sem conferir;
- exige o AGY 1.5.31 ou mais novo; numa versão anterior, avisa e segue;
- vale para o AGY em qualquer posição da cadeia. Se ele não confirmar, o run
  aborta; na cadeia `auto`, o AGY só fica de fora, com aviso;
- não se repete na retomada automática do supervisor, para que uma queda de
  rede não a impeça. A exceção é a cadeia `auto`, que é refeita na retomada.

No claude, a variável `CLAUDE_CODE_EFFORT_LEVEL` prevalece sobre
`--effort`. Quando o loop passa um esforço (`--effort` ou
`LOOP_ENGINNER_VERIFY_EFFORT`), aquela sessão roda sem a variável; sem
esforço do loop, a escolha do usuário continua valendo.

Se você lança o loop de dentro de uma sessão do Claude Code, as variáveis
que descrevem a sua sessão (id, PID, esforço, endereço e token da caixa de
mensagens) não passam para ninguém: nem para as sessões dos quatro
providers, nem para o gate 2, os hooks ou os hooks de git do projeto. As
suas configurações, como `CLAUDE_CONFIG_DIR`, continuam valendo. Uma
ferramenta de teste que mude a saída ao ver `CLAUDECODE` usa a saída normal
no gate 2.

## O que vive no seu projeto (e como sai)

Tudo fica em `.loop-enginner/`, ignorado via `.git/info/exclude` (ou o
exclude comum em `git worktree`), **nunca** no seu `.gitignore`:

```text
.loop-enginner/
  install.manifest    registro do que o install criou
  PHASES.md           seu plano (criado por voce ou pelo 'new')
  hook.sh             seu hook de eventos (opcional, chmod +x)
  lessons.md          licoes mantidas pelo usuario
  *.example.*         referencias copiadas pelo install
  run/ state/ logs/ prompts/   runtime dos runs (descartavel)
```

```bash
loop-enginner uninstall            # remove o nosso + runtime; preserva o seu
loop-enginner uninstall --purge    # remove .loop-enginner/ inteiro
```

O uninstall é fail-closed: sem `install.manifest` não apaga nada no escuro
(exceto com `--purge` explícito). A linha do exclude comum só sai se foi o
install que a pôs (uma linha manual sua fica, em qualquer ordem entre
worktrees) e se nenhum outro worktree ainda tiver `.loop-enginner/`. Depois
do uninstall, `git status` volta exatamente ao que era antes do install.
O `uninstall` preserva `.loop-enginner/lessons.md`, que só é removido com
`uninstall --purge`.

## Painel, relatório e hook

- `loop-enginner watch` desenha o painel “Loop Engineer” a partir de
  `.loop-enginner/state/`, em outro terminal ou embutido (`run --dashboard`).
  O rodapé divide **LOGS RECENTES** e o visor dos **GATES (G0..G3)**; a
  tecla **`p`** pede ou cancela a pausa. O estado é publicado em todo run,
  com ou sem painel. Sob locale POSIX/C (container, cron, ssh sem `LANG`) o
  painel escolhe sozinho um `LC_CTYPE` UTF-8 disponível (`C.UTF-8`,
  `en_US.UTF-8`, …) para manter as colunas alinhadas.
- Durante o gate 2, a linha **G2 Testes** mostra quantos testes terminaram e quantos
  falharam, se o seu comando de teste escrever uma linha por teste no formato
  `PASS <nome> [12/80]` ou `FAIL <nome> [13/80]`, com a contagem no fim da linha.
- Com o run terminado (`finished`, `failed` ou `paused`), o painel continua
  aberto, mas para de redesenhar: o último quadro fica na tela até mudar um
  arquivo de estado (`run.tsv`, `live.tsv`, `recovery.tsv`, `history.tsv`,
  `pause.request`), você apertar uma tecla ou a janela mudar de tamanho. Quando
  um run novo começa, volta a redesenhar a cada `--interval`. O que não vem
  desses arquivos, como a contagem de arquivos alterados no git, só se atualiza
  nesses momentos.
- A caixa **ENGINE** do painel mostra o que está em uso:

  | Linha | O que mostra |
  |---|---|
  | `Engine:` | o engine pedido no run |
  | `Provider:` | o provider em uso; em cor de aviso quando um fallback trocou o engine |
  | `Modelo:` | o modelo da implementação, seguido de `→ <modelo>` quando a CLI anuncia no log do ciclo um modelo diferente do configurado (`padrão → minimax-m4`), e de `· profile <nome>` quando há profile |
  | `Esforço:` | o esforço da implementação |
  | `Verificador:` | `<modelo>, esforço <esforço>` da sessão do gate 3, ou `desligado` (`--no-verify` ou `LOOP_ENGINNER_VERIFY=off`) |

  `padrão` quer dizer que o loop não passa aquela opção, e vale o padrão do
  provider. `—` quer dizer que o `run.tsv` não registrou o dado (run de uma
  versão anterior). Texto que não cabe é cortado com `…`. O AGY não anuncia
  o modelo, e a linha dele mostra só o configurado.
- Caixa-preta: durante o run, `diario.tsv`, na pasta de logs do run, recebe na
  hora cada gate, sessão, causa de reprovação, espera, troca de provider,
  retomada e parada. No fim (ou a qualquer hora, com `loop-enginner trace`), o
  loop monta ali o `CAIXA-PRETA.md`: medidas, tabela de erros com tratamento e
  desfecho, **lacunas**, rota de cada fase com as ferramentas que as sessões
  usaram, e capturas de tela. O que não tem registro sai como lacuna.
  `SHA256SUMS` acusa mudança posterior, mas não é assinatura. O diário guarda
  comandos e mensagens das sessões: trate a pasta como log, sem publicá-la.
  Limites: só o stream JSON do Claude traz as ferramentas com horário (as dos
  outros ficam no log de cada sessão), e um run anterior ao diário é
  reconstruído dos arquivos.
- Evidência do gate 2: o comando de teste recebe em `LOOP_ENGINNER_EVIDENCE_DIR`
  uma pasta por ciclo. As imagens `.png` que ele gravar ali vão listadas no
  prompt do verificador, que deve abrir as das telas da fase. Sob `--isolate`,
  a pasta não aceita escrita, e nada disso funciona.
  A lista leva até 200 nomes, nesta ordem (na mesma classe, alfabética):
  1. mosaicos (nome começa com `mosaico`);
  2. citadas no texto da fase, com ou sem `.png`;
  3. de cenário: o nome até o primeiro `-` é o de um arquivo que a fase mudou
     (`celular-04-envio.png` e `celular.mjs`);
  4. de tela: todas as palavras do nome estão no caminho de um mesmo arquivo
     mudado (`custody.show.png` e `views/custody/show.blade.php`);
  5. as demais.

  Se alguma ficar de fora, pelo limite ou por nome fora do padrão (só letras sem
  acento, números, `.`, `_`, `-` e `/`, até 120 caracteres), a última linha da
  lista diz quantas e por quê, e o diário do run recebe um `aviso`. Para a sua
  captura entrar na frente, dê a ela o nome do cenário ou da tela.
- Ao concluir, pausar ou esgotar retomadas, `lib/report.sh` salva
  `.loop-enginner/state/report.md` e mostra o relatório no terminal: duração,
  commits, diffstat por fase, provider e modelo efetivos e tokens observados
  (`n/d (modo text)` quando o provider em modo texto não informa). Cada log é
  lido pelo formato do provider que o escreveu: do Codex conta só o último
  rodapé `tokens used`, com o número na linha seguinte de mesmo prefixo
  (no verify, o stdout pode sair intercalado); do stream JSON do Claude,
  só as linhas de evento. O modelo do Codex e do OpenCode vem só do
  cabeçalho que a CLI escreve no início do log. O OpenCode não informa ali
  o provider, e `openai/x` aparece como `x`. O AGY não anuncia o modelo, e
  o relatório mostra `n/d`.
  Texto que o engine imprime, como código, fixtures ou logs antigos, não
  entra na contagem.
  Ao retomar, uma fase já concluída mantém os gates registrados no
  `run.tsv` anterior se o número e o título coincidirem. Sem registro
  compatível, os gates dessa fase aparecem como pendentes.
  Os ciclos e a duração de cada fase somam todas as execuções do run, e a
  trilha lista as fases com mais de um ciclo e as esperas por cota. A duração
  marcada com `(so a ultima execucao)` não inclui as tentativas anteriores,
  por falta de registro.
  O tempo por etapa (implementação, correção, testes, testes repetidos,
  verificador e espera por cota) vem do diário da caixa-preta. Correção e teste
  repetido são o que veio depois de um gate vermelho na mesma fase; a suíte
  repetida por instabilidade e a conferência final também contam como teste
  repetido. A pausa entre execuções fica de fora, e uma etapa interrompida sem
  registrar o fim é avisada. Não há tempo por task: o agente costuma marcar
  várias de uma vez. `loop-enginner history` compara os runs do projeto.
  O consumo soma implementador, verificador e sessões interrompidas por cota
  (`phase-NN.cycle-N.espera-N.log`). A seção "Nao verificado pelo
  implementador" lista o que as sessões declararam com `LOOP-UNVERIFIED`: é
  declaração do modelo, e a falta dela não prova que tudo foi conferido.
- Eventos do run (`run_start`, `phase_done`, `gate_fail`, `limit_wait`,
  `provider_fallback`, `debug_start`, `supervisor_retry`, `run_paused`, …) podem chamar
  `.loop-enginner/hook.sh` — modelo em
  [templates/hook.example.sh](templates/hook.example.sh).

## Segurança e modelo de ameaça

O loop executa código escrito por um modelo, sem humano no meio. Trate a
máquina como exposta a tudo que o modelo decidir fazer.

- **Sessão `impl`** (implementa a fase): sem `--isolate`, tem acesso total —
  `codex --sandbox danger-full-access`, `claude --dangerously-skip-permissions`,
  `agy --dangerously-skip-permissions`, `opencode run --auto`. Ela escreve em
  qualquer lugar que o seu usuário escreve e acessa a rede.
- **Sessão `verify`** (gate 3): o prompt manda só ler, a barreira de fato
  muda por provider, e em todos o gate 3 reprova se a árvore mudar durante
  o verify. No codex, é o `--sandbox read-only`. No claude, o
  `--tools "Read,Glob,Grep"` deixa a sessão sem `Bash`, `Edit` nem `Write`:
  das ferramentas embutidas, só essas três. Ferramentas que a configuração
  do usuário acrescenta podem continuar disponíveis (na medição, `advisor`).
  Até a v0.13.2 era `--allowedTools`, que com
  `--dangerously-skip-permissions` não restringia nada (ver
  [STATUS](docs/STATUS.md)). Com `--isolate`, o worktree também fica somente
  leitura no sandbox. No opencode,
  o verify usa o agente `plan` (padrão de
  `LOOP_ENGINNER_OPENCODE_VERIFY_AGENT`). Na agy, roda com
  `--mode plan --sandbox` e
  libera terminal só para a sessão (`--settings`, `command(*)`), para não ser
  negada em headless. Uma sonda real (2026-11-28, agy 1.5.18) mostrou o repo
  e a `$HOME` somente leitura, a rede recusada pelo proxy do sandbox e o
  `/tmp` gravável. Mas um comando com `BypassSandbox=true` é aprovado sozinho
  e sai do sandbox. Detalhes em [docs/arquivo/EXECUTION.md](docs/arquivo/EXECUTION.md).
- **MCP e conectores do usuário ficam desligados** nas sessões do loop, nos
  dois modos (num run real de 2026-11-28, a sessão `impl` do claude recebeu
  Gmail, Drive e ClickUp):

  | Provider | Como desliga |
  |---|---|
  | claude | `--strict-mcp-config`, sem nenhum `--mcp-config` |
  | codex | `exec --ignore-user-config` (a autenticação continua) |
  | agy | `--settings` com `"deny":["mcp(*)"]` |
  | opencode | `XDG_CONFIG_HOME` próprio e vazio (a config do projeto continua) |

  Efeito colateral: codex e opencode não leem mais a sua configuração pessoal
  nessas sessões. O modelo e o esforço do `config.toml` do Codex, por
  exemplo, ficam de fora. Defina-os em `.loop-enginner/config.env` ou com
  `--model` e `--effort`, que valem para a sessão de implementação. A sessão
  de verificação do Codex não recebe nenhum dos dois: ela usa
  `LOOP_ENGINNER_VERIFY_MODEL`, se estiver definida, ou o modelo padrão do
  Codex, e o esforço de `LOOP_ENGINNER_VERIFY_EFFORT`, se estiver definida,
  ou o esforço padrão dele. `LOOP_ENGINNER_ALLOW_MCP=1` volta ao
  comportamento anterior.
- **Na prática:** rode em branch descartável (ou num `git worktree`), não
  deixe ao alcance do seu usuário credenciais que o modelo não deva ver e
  revise o diff antes do merge.

### Isolamento (`--isolate`)

`--isolate` (ou `LOOP_ENGINNER_ISOLATE=bwrap`) exige o `bubblewrap`. Sessões,
gate 2 e todo git do motor rodam num sandbox: a raiz fica somente leitura e o
`/tmp` é privado.

- **Laravel Sail:** o preflight recusa comandos de teste via Sail com
  `--isolate` e não executa o binário do worktree no host. O gate 2 isolado
  roda sem acesso ao socket do Docker. Para manter o isolamento, informe um
  `--test-cmd` que dispense o Sail.
- **Graváveis no host:** só o worktree e o git-dir. `.loop-enginner/`, config
  e hooks do git ficam somente leitura.
- **Estado do provider:** a raiz de cada diretório de estado vira um
  diretório privado (0700, removido ao fim). Entradas existentes (config,
  skills, plugins, executáveis) ficam somente leitura e entradas novas somem
  com a sessão. O adapter declara em `state_layout` as entradas descartáveis
  (bancos, cache, sessões, logs), que começam vazias; as que ele reescreve a
  cada sessão (`copia`: cópia privada gravável, descartada, até 64 MiB; ex.:
  `bin/` do AGY); e o arquivo de credencial. Links são recriados com o mesmo
  alvo; sockets do estado não são expostos. Histórico, bancos e memórias
  gerados na sessão isolada são descartados.
- **Credenciais renovadas** voltam ao host juntas, e só se cada uma for
  arquivo regular (não link) de até 1 MiB cujo original não mudou desde o
  início da sessão; se uma falhar, nenhuma é gravada. A troca é um rename
  atômico no mesmo diretório, com o modo original, e o conteúdo nunca vai
  para o log. Em conflito ou com candidata inválida, o host fica intacto, a
  candidata fica na raiz privada para revisão e o run para com
  `isolate.alert`.
- **Providers:** Codex, AGY, Claude Code e OpenCode rodam com `--isolate`.
  Os quatro adapters declaram layouts de estado medidos com `strace`.
  Veja [Compatibilidade de providers](#compatibilidade-de-providers).
  A engine selecionada e a cadeia explícita recusam
  adapters sem layout no preflight. A cadeia `auto` pula esses adapters
  com aviso no log. Se a leitura dos caminhos de estado,
  do layout ou das variáveis declaradas pelo adapter falhar, ou se o adapter
  não carregar, a sessão isolada não inicia.
- **Caminhos recusados:** de estado que sobrepõem a HOME, o worktree ou
  diretórios Git protegidos, inclusive via links simbólicos; o diretório do
  runner também é protegido, mesmo fora da HOME.
- **Alerta:** se a sessão alterar os controles do git, o run para e registra
  `.loop-enginner/state/isolate.alert`, e o supervisor não retoma. Revise os
  controles Git e só então remova o alerta. `run`, `resume` e `supervise`
  recusam o alerta antes de consultar Git, inclusive de um subdiretório do
  repositório. O alerta também fica após interrupção durante uma sessão
  isolada ou durante o gate 2. O hook do evento `isolate_alert` roda no
  sandbox: não grava fora dos caminhos liberados e pode falhar se depender de
  auditoria externa.
- **Painel e relatório** de run isolado ou com alerta pendente não consultam
  o Git no host, que poderia executar controles adulterados: a contagem
  `dirty` mostra `—` e o diffstat fica indisponível; o relatório usa os
  metadados já registrados pelo motor, inclusive pedido de um subdiretório.

Limites do isolamento:

- os layouts de Codex e AGY vêm de uma sessão medida com strace e foram
  exercitados por uma sessão `verify` real cada. Um provider que precise
  gravar numa entrada existente não declarada falha (o Codex falhou assim com
  `installation_id` até ele ser declarado descartável);
- o layout do Claude vem de medições das sessões de implementação e
  verificação. A configuração em `~/.claude.json` fica somente leitura
  durante a sessão. O sandbox bloqueia a criação do arquivo temporário
  na HOME usado para substituí-la;
- o OpenCode grava banco, logs, snapshots, cache de modelos e locks em
  estado descartável nos diretórios XDG. A credencial `auth.json` segue
  as regras de renovação acima. O cache do npm e `~/.opencode` ficam
  somente leitura durante a sessão;
- os diretórios de runtime do host (`/run`, `/var/run`, `/mnt/wsl`,
  `/mnt/wslg` e `$XDG_RUNTIME_DIR`, symlink incluído) ficam mascarados, e as
  variáveis que apontam para sockets saem do ambiente (v0.9.1). Fora deles,
  cada socket de arquivo vivo do host que a sessão ainda veria na montagem
  vira `/dev/null`, inclusive sob `~`.
  A máscara também cobre outros caminhos do mesmo socket por bind mount, e
  a leitura das variáveis entende vários endereços (`;`, `,`, `path=`,
  escapes `%xx`) (v0.10.3). Diretório de runtime que não pode ser mascarado (`/`, a `$HOME`
  ou acima dela) recusa o isolamento. Continuam alcançáveis os sockets
  criados depois da montagem (o hook, o `git` do motor e
  o gate 2 usam a montagem refeita ao fim da última sessão ou do último
  gate 2) e os de outro namespace de rede sem variável apontando para eles.
  O isolamento é recusado se um socket escuta com caminho relativo, se um
  socket do host tem hard link ou se `HOME` é `/`;
- a sessão compartilha o namespace de rede do host. A rede, o loopback do
  host e os sockets UNIX abstratos ficam fora da proteção. Reavalie essa
  fronteira se um serviço sensível passar a escutar no loopback do host ou
  em um socket UNIX abstrato na máquina. O kernel ainda resolve a referência
  ao keyring de sessão e aplica permissões às operações sobre ele;
- a promoção da credencial roda no processo principal depois da sessão,
  inclusive quando o vigia mata o provider. Um sinal no próprio loop durante
  a sessão descarta a credencial renovada, e o alerta fica pendente;
- `TMPDIR` dentro do worktree, do git-dir ou do common-dir é recusado,
  porque a raiz privada guarda os registros da promoção;
- entre a última conferência do original e o rename existe uma janela curta
  de concorrência com outro processo do host;
- a `$HOME` continua legível e a rede, aberta: não há proteção de
  confidencialidade. O worktree não pode ter repositório aninhado que não
  seja submódulo.

## Compatibilidade de providers

O `layout_version` de cada adapter registra a versão verificada do
provider. O `doctor` informa divergências entre essa versão e a instalada
no PATH. Se o gate 0 reprovar sob `--isolate` e as últimas 40 linhas do log
mostrarem escrita recusada, o run indica qual provider medir. O OpenCode
não emite esse sinal no log.

```bash
tools/measure-layout.sh PROVIDER
tools/measure-layout.sh PROVIDER --analisar DIR
```

O primeiro comando exige `strace` e isolamento com bubblewrap. Ele consome
cota ao rodar uma fase em um repositório descartável, com limite de
30 minutos. O diretório privado `medicao-layout.*`, sob
`${TMPDIR:-/tmp}`, guarda os traces, os metadados e o repositório
descartável, com os logs e o estado da sessão para diagnóstico. O resumo
exibe esse caminho e as versões só com a máscara de HOME, usuário e
máquina. As demais linhas também mascaram identificadores e números
longos, e as que ficam iguais depois da máscara somam a contagem. O
`--analisar` recusa uma `versao` fora do formato numérico. O segundo comando
reanalisa esses arquivos com a HOME do ambiente e o `layout_version` do
adapter, sem executar o provider.

- `dentro` aponta uma escrita recusada no estado e pede mudança de layout.
- `indeterminado` pede leitura do trace. Threads compartilham o diretório
  de trabalho e o arquivo de uma thread não mostra o `chdir` da outra.
- `fora` é informação pessoal de diagnóstico. Mantenha essas linhas e os
  traces brutos fora do repositório.

A saída 2 indica uma recusa ou dados insuficientes para analisar. A saída
4 indica run incompleto, sem commit, com alerta ou com problema na
credencial. A saída 3 indica que há linhas `dentro` ou `indeterminado` após
um run concluído. A saída 0 confirma a medição e indica quando atualizar o
`layout_version`.

Meça os quatro providers a cada release, com aprovação humana para o
consumo de cota. Registre no `CHANGELOG.md` as versões verificadas. A
release é patch quando só muda o `layout_version` e minor quando muda um
layout ou entra um provider. Se uma versão precisar de uma recusa
intencional dentro de um diretório de estado, acrescente um tipo explícito
somente leitura ao layout. Esse tipo ainda não existe.

## Desenvolvimento

```bash
bash tests/run-tests.sh   # suíte completa (a mesma do CI no GitHub Actions)
SUITE_JOBS=1 bash tests/run-tests.sh   # em série
```

- As suítes rodam em paralelo, uma por núcleo até 8. A saída de cada uma aparece
  quando ela termina, e as vermelhas são listadas no fim.
- As suítes de isolamento exigem `flock` quando o `bwrap` está disponível.
  Elas usam a mesma trava em `/tmp` para evitar interferência entre os
  sockets de teste criados no namespace de rede do host. A que só roda o loop
  isolado chama `require_isolation compartilhada` e roda junto com as iguais a ela.
- `lib/` é a fonte canônica; a lib divergiu dos scripts originais e não é
  mais re-sincronizada com eles (ver `NOTICE`). O mapa dos arquivos está no
  [AGENTS.md](AGENTS.md).
- `adapters/` tem um arquivo por `--engine` (`codex.sh`, `claude.sh`,
  `agy.sh`, `opencode.sh`), no mesmo contrato de sessão:
  - obrigatórias: `adapter_<nome>_check`, `_meta`, `_run`, `_set_model`,
    `_set_effort` e `_probe_args` (a chamada do `config --check`, em
    `ADAPTER_ARGS`), além dos campos `bin`, `model_var`, `effort_var` e
    `effort_kind` (`levels` ou `variant`) do `_meta`, que a CLI lê em
    `config`, `status` e `doctor`;
  - opcionais: `_gate0`, `_result_failed`, `_escalate`, `_models` (catálogo
    do menu do `config`), `_auth_args` (autenticação no `doctor`), além dos
    campos `verify_default_model`, `task_protocol`, `limit_pattern`,
    `transcript_agent` e `transcript_other` do `_meta`. Os dois últimos
    descrevem um transcript em texto com blocos abertos por uma linha de
    papel: a linha do bloco em que o agente fala e as linhas, separadas por
    `|`, dos blocos que não são dele. O painel só aceita marcador `LOOP-TASK`
    no bloco do agente;
  - nem o núcleo nem a CLI têm caso por provider. A CLI guarda só listas de
    ordem (`CLI_PROVIDERS`, menu do `config`, autenticação do `doctor`) e
    textos de ajuda e de menu que citam providers. `test-cli-provider-facts`
    cobra o contrato de todo arquivo em `adapters/`.
- Agentes: comecem por [AGENTS.md](AGENTS.md) e
  [docs/HANDOFF.md](docs/HANDOFF.md); estado atual em
  [docs/STATUS.md](docs/STATUS.md), histórico em
  [CHANGELOG.md](CHANGELOG.md) e direção em [docs/ROADMAP.md](docs/ROADMAP.md).

## Licença

MIT — ver [LICENSE](LICENSE) e [NOTICE](NOTICE).
