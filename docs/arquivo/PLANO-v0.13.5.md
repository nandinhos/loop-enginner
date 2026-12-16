# Plano v0.13.5 — ambiente da sessão que lança o loop e rótulo do gate 3

Pedido do humano (2026-12-16): seguir a sequência recomendada, com as
candidatas 1 (variáveis da sessão do Claude Code) e 5 (rótulo "read-only")
do HANDOFF. Só mock, sem cota. Publicação (push, `main`, tag) só com o ok
do humano.

## Fatos conferidos

### Item 1 — variáveis da sessão

- **Reproduzido em `4898930`** com `tests/test-session-env.sh`, que envenena
  o ambiente e grava só os nomes que chegam a cada processo: 29
  observadores, 8 nomes em cada um, 232 vazamentos. Só o impl e o verify do
  Claude saem limpos.
- O vazamento é maior do que o HANDOFF dizia. Além das sessões do Codex, do
  AGY e do OpenCode, do gate 2 e do hook do loop, herdam também:
  - o hook do supervisor (`sup_emit_hook`, outro processo);
  - os hooks de git do projeto, no commit do motor sem `--isolate`;
  - o `config --check` e o `doctor`, que saem do `bin/loop-enginner`.
- Só três arquivos dão entrada a processos: `bin/loop-enginner`,
  `lib/loop.sh` e `lib/supervisor.sh`. Os três já carregam `lib/config.sh`
  antes de lançar provider, teste ou hook.
- Nada em `bin`, `lib`, `templates`, `tools` nem na documentação de uso lê
  alguma das oito. Fora do núcleo, ninguém chama a sessão de um adapter: o
  `measure-layout.sh` passa pelo `bin/loop-enginner`.

### Item 5 — rótulo

- A barreira de escrita do verify muda por provider (README, "Segurança e
  modelo de ameaça"), e o AGY tem escape conhecido (`BypassSandbox=true`).
  O que vale nos quatro é: o prompt manda só ler, e o gate 3 reprova se a
  árvore mudar.
- "read-only" aparece como garantia em dois textos do painel e em duas
  linhas da ajuda do `run`.

## Itens

| # | Item | Prova |
|---|---|---|
| 1 | `lib/config.sh` tira os oito nomes do ambiente ao ser carregado: `unset` em sete e `export -n` no endereço do socket. Sai a lista do adapter do Claude. | `test-session-env`, vermelho antes e verde depois; `test-cli-provider-facts` com `CLAUDECODE=unset` nos quatro |
| 5 | Painel: "Revisão independente task a task" e "Auditando task a task". Ajuda: o que o gate 3 garante, sem "read-only". | snapshots regerados, com o diff só nessas linhas; `test-watch-gates` |

### Regras do item 1

- Só os oito nomes documentados, o critério da v0.13.4. `CLAUDE_CONFIG_DIR`,
  `CLAUDE_CODE_TMPDIR` e um nome desconhecido continuam chegando a todos.
- O endereço do socket fica sem export, e não apagado. A revisão de
  segurança do primeiro commit (`5a8c3d7`) apontou, e a reprodução
  confirmou, que o `--isolate` o usa para mascarar um socket que escuta em
  outro network namespace, fora de `/proc/net/unix`. Com o `unset`, o gate 2
  isolado alcançava o socket; na base, não. Quem lança o loop ou o
  supervisor repassa o endereço na própria linha.
- Um dos oito escrito no `config.env` não é opção suportada: a remoção
  roda em cada entrada, e o arquivo é lido uma vez só.
- Mutantes: cada nome fora da lista, e cada uma das três entradas sem
  a remoção, deixam vermelho o `test-session-env` ou o
  `test-cli-provider-facts` (o `config --check` só passa pelo `bin`). O
  mesmo vale para o socket: exportado, apagado, fora da máscara ou sem cada
  um dos quatro repasses.
- Muda de propósito: o `test-cli-provider-facts` exigia `CLAUDECODE=1` no
  Codex, no AGY e no OpenCode.

## Fora desta onda

- Nomes não documentados (`CLAUDE_CODE_ENTRYPOINT`,
  `CLAUDE_CODE_CHILD_NOTES_DIR` e outros): continuam passando.
- Proteção contra código malicioso do mesmo usuário. Sem `--isolate`, ele
  ainda pode ler o `/proc` de quem lançou e achar o socket. O item evita
  entregar o token, não impede que o busquem.
- Candidatas 2 e 4, na onda seguinte, com cota. Candidata 3: a rodada de
  debug nos outros providers entra nela com cenário plantado; o vermelho
  natural é registrado quando surgir.

## Release

`VERSION` 0.13.5, CHANGELOG, STATUS, suíte completa com `CI_REQUIRE_BWRAP=1`,
`doctor` e CI. Push, `main` e tag só com o ok do humano.
