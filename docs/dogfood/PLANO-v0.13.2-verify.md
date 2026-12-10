# Plano v0.13.2-verify — esforço do verificador, painel e run 4 no `spadaer`

Roteiro do operador. As fases estão em `PHASES-v0.13.2-verify.md`
(autorizações em `AUTHORIZATIONS-v0.13.2-verify.tsv`); o protocolo está no
[README do dogfood](README.md). Continua o [plano da v0.13.2](../arquivo/PLANO-v0.13.2.md):
as duas mudanças entram na v0.13.2, que ainda não foi publicada.

## Pedido do humano (palavras dele, 2026-12-09)

- "com o claude iremos usar sonnet medium e o verificador o sonnet do high
  (pois aparentemente com haiku não está sendo efetivo"
- "percebi que no desenvolvimento.... no dashboard realmente não fica
  mostrando o modelo e o esforço que estão sendo usados somente o provider"
- "faça o plano de implementação para eu aprovar... e vamos rodar com o
  nosso proprio loop enginner"

Aprovação do humano em 2026-12-10, palavras dele: "aprovo".

Cota: este plano pede **dois runs reais novos** (o dogfood e o run 4) e
**uma remedição** do Claude, além dos três runs já gastos na etapa A da
v0.13.2. Nada disso roda antes da aprovação deste plano pelo humano.
Limites da aprovação:
- `VEREDITO: REPROVADO` no `ciclo.sh`, ou MUDANÇAS PEDIDAS na revisão,
  param a onda. O operador reporta, e um run de correção
  (`PHASES-v0.13.2-verify-fix.md`) precisa de um ok novo.
- O run 4 só começa com o dogfood integrado na `dev`.

Publicação (push, `main`, tag): confirmação numa linha antes do push, como
antes.

## Fatos conferidos em 2026-12-09 (sem cota)

- `--model` e `--effort` do `run` valem só para a sessão de implementação.
  O modelo do verificador vem de `LOOP_ENGINNER_VERIFY_MODEL` (default
  `sonnet` no Claude, declarado em `verify_default_model`). Não existe
  variável de esforço do verificador.
- Esforço que o verify recebe hoje: Claude e Codex, nenhum (o ramo
  `verify` dos adapters passa só `--model`); AGY e OpenCode, o mesmo da
  implementação, porque o flag é acrescentado depois do `case`, nos dois
  modos. Só trocar o ramo `verify` deles daria dois flags de esforço, e
  as suítes atuais só conferem se cada argumento está presente: a fase
  pede um único flag.
- O juiz protege o corpo de `gate0`–`gate3`, `build_verify_prompt`,
  `task_protocol_block` e `adapter_*_gate0`. A mudança cabe nos ramos
  `verify` de `adapter_*_run`, no preflight, em `state_init` e em
  `state_sync_provider`, que não são protegidos.
- `loop_config_load` exporta toda variável do `config.env`, então
  `LOOP_ENGINNER_VERIFY_EFFORT` funciona por ambiente e por `config.env`,
  como `LOOP_ENGINNER_VERIFY_MODEL`, sem opção nova no `run` e sem mudar o
  `config`. Sob `--isolate`, o bwrap só remove variáveis de uma lista fixa,
  e a variável chega à sessão.
- A ajuda do `run` imprime as linhas 2 a 90 de `lib/loop.sh`. A variável
  nova é documentada depois da linha 90, e nenhum snapshot muda na Phase 1.
- O painel já tem `Configurado:` e `Esforço:` na caixa ENGINE, mas mostra
  `—` quando o usuário não passa `--model` e `--effort`. Foi o que
  aconteceu nos runs do `spadaer`: run 1 (Codex) com `—` nos dois; runs 2
  e 3 com `haiku` e `—`. O verificador (`verify_model sonnet` no
  `run.tsv`) nunca aparece no painel. O `run.tsv` de fixture dos
  snapshots não tem as chaves do verificador.
- O Claude Code se atualizou sozinho de novo, para 2.1.341 (2026-12-10).
  O `doctor` mostra `layout verificado em 2.1.340 (meça: ...)`. Na release,
  a v0.13.2 diria que o layout do Claude está verificado, e não está:
  entra uma remedição `r6`.
- Claude como engine do dogfood é novidade: os ciclos anteriores rodaram
  com Codex ou AGY. A suíte completa leva cerca de 8,5 min, e o juiz soma
  o J3. A ferramenta Bash do Claude Code tem limite por chamada (o
  binário 2.1.341 lê `BASH_DEFAULT_TIMEOUT_MS` e `BASH_MAX_TIMEOUT_MS`).
  Por isso as fases mandam rodar só as suítes citadas e deixar a completa
  para o gate 2. O supervisor só declara trava depois de 1800 s sem
  atualização em logs ou estado. O vigia de inatividade de 300 s do
  provider só liga com cadeia de fallback de dois ou mais providers, e a
  cadeia padrão é só o engine.
- O vermelho do run 2 não foi culpa do haiku. O verificador já era o
  sonnet, e a causa foi o caminho do log do gate 2, corrigido em
  `c77ccdf`. No run 3, o haiku corrigiu o defeito do `spadaer` em 2m11s.
  A fraqueza observada do haiku foi a qualidade da lição de debug.

## Decisões (propostas; o humano aprova o plano)

- `LOOP_ENGINNER_VERIFY_EFFORT` para os quatro providers, com o valor na
  forma de cada um (tabela no `PHASES`). Vazia, nada muda. Valor inválido
  para o engine ou para qualquer provider da cadeia de fallback aborta
  antes da primeira sessão.
- O `run.tsv` registra o modelo e o esforço que o verify recebe de fato
  (`verify_model`, `verify_effort`), e o modo do gate 3 (`verify_mode`).
- O painel mantém as cinco linhas da caixa ENGINE. `Configurado:` vira
  `Modelo:`, `—` vira `padrão`, o profile vai para a linha do modelo
  quando existe, e a quinta linha passa a ser `Verificador:`.
- Duas fases, cada uma com o seu commit e o seu teste novo. Só a Phase 2
  muda snapshots (os três do painel, autorizados).
- O dogfood roda com Claude `sonnet` e esforço `medium`. O verificador do
  dogfood é `sonnet` no **esforço padrão**, porque o runner lacrado é a
  `dev` de antes desta mudança. O verificador em `high` só roda no run 4.

## Fases

1. Esforço próprio para a sessão verificadora: variável, argumentos dos
   quatro adapters, conferência no preflight, `run.tsv`, teste novo e
   documentação.
2. Painel mostra o modelo e o esforço em uso, do implementador e do
   verificador: `verify_mode` no `run.tsv`, caixa ENGINE, três snapshots,
   teste novo e documentação.

## Etapas

| # | Etapa | Quem | Cota |
|---|---|---|---|
| 0 | Commit deste plano, das fases, das autorizações e do `docs/HANDOFF.md` reescrito apontando para cá, na `dev` (depois da aprovação). O `ciclo.sh` confere que o HANDOFF do worktree é igual ao da base. | operador | não |
| 1 | `CICLO=v0.13.2-verify ENGINE=claude bash ~/projects/loop-enginner-audit/operador/prepara.sh`: suíte, runner lacrado, worktree, linha de base do juiz e ensaio com mock | humano (pede `sudo`) | não |
| 2 | `CICLO=v0.13.2-verify ENGINE=claude MODEL=sonnet EFFORT=medium bash ~/projects/loop-enginner-audit/operador/ciclo.sh` | operador | **sim** |
| 3 | Revisão R1–R5, commit a commit, e suíte local completa | operador | não |
| 4 | Integração na `dev` por fast-forward do `dogfood/v0.13.2-verify` | operador | não |
| 5 | Run 4 no clone do `spadaer` com o código integrado | operador | **sim** |
| 6 | Remedição `r6` do Claude 2.1.341 (`mede.sh r6 claude`, cerca de 2 min) e `layout_version` atualizado, com `tests/test-provider-version.sh` vermelho antes e verde depois | operador | **sim** |
| 7 | Release v0.13.2 (CHANGELOG, STATUS, suíte, `doctor` com `ok` nos quatro) e confirmação da publicação | operador e humano | não |

Painel do dogfood, em outro terminal:
`until [ -d ~/projects/loop-enginner-dogfood/.loop-enginner/state ]; do sleep 2; done; /tmp/le-runner-<sha>/bin/loop-enginner watch ~/projects/loop-enginner-dogfood`
(o `<sha>` sai do `prepara.sh`).

### Etapa 2: ajuste do `ciclo.sh` (ferramenta do operador, fora do repo)

O `ciclo.sh` passa `--engine` e nada mais. Antes do run, ele ganha um
repasse opcional de `MODEL` e `EFFORT`, montado num vetor protegido para
`set -u`. O ambiente do run ganha `LOOP_ENGINNER_FALLBACK_CHAIN=''`,
`BASH_DEFAULT_TIMEOUT_MS=900000` e `BASH_MAX_TIMEOUT_MS=1800000`, para o
caso de a sessão rodar algo longo apesar da regra das fases:

```bash
extra=()
[ -z "${MODEL:-}" ] || extra+=(--model "$MODEL")
[ -z "${EFFORT:-}" ] || extra+=(--effort "$EFFORT")
# ... run --engine "$ENGINE" "${extra[@]}" --test-cmd "$JUDGE" "$PHASES"
```

Critério extra depois do run: o `run.tsv` do worktree tem `META model
sonnet` e `META reasoning_effort medium`.

Teto de cota do dogfood: 2 fases × (até 3 ciclos + 1 rodada de debug), ou
seja, até 8 sessões de implementação com Claude sonnet/medium, mais as
verificações em sonnet. Ao vivo, o operador acompanha `events.tsv` e
`alerts.tsv`. Diante de um alerta, o hook já pediu pausa: investigar antes
de qualquer `resume`.

### Etapa 5: run 4 no clone do `spadaer`

O objetivo é provar ponta a ponta, num projeto real, a configuração que o
humano vai usar: implementador sonnet/medium e verificador sonnet/high.
Se o ciclo 1 ficar vermelho por causa no código ou na especificação, o
critério A4 do [plano da v0.13.2](../arquivo/PLANO-v0.13.2.md) fica provado de
quebra. Se passar, o A4 fica registrado como não provado com engine real,
sem trocar de defeito nem enfraquecer o modelo para forçar um vermelho.

**Preparação (sem cota).** O clone tem o commit do run 3 (`73d133b`) e o
`.loop-enginner/` do run 3.
- `git -C ~/projects/le-debug-spadaer reset --hard 9d2f7df` e
  `git clean -fd`, sem `-x`. Isso mantém `vendor/`, `.env`,
  `public/build` e o `docker-compose.override.yml` excluído.
- Remover todo o `.loop-enginner/` (`uninstall --purge`) e reinstalar com
  o `bin/loop-enginner` da `dev` integrada. Copiar o `PHASES.md` da etapa
  A2 do plano da v0.13.2, sem mudança.
- Critério: `git log -1` é `9d2f7df`, `git status --short` está vazio, e
  não existe `.loop-enginner/lessons.md`.
- `vendor/bin/sail up -d`, esperar o MySQL ficar saudável, e
  `vendor/bin/sail test` precisa dar a linha de base verde (95 testes)
  antes de gastar cota.

**Prova pelo caminho real.** `META verify_effort` é escrito pelo loop a
partir do ambiente e não prova que o flag chegou à CLI. A prova é um
`claude` de fachada no PATH, em
`~/projects/loop-enginner-audit/debug-real-spadaer/run4/fachada/claude`. A
cada chamada, ele grava numa linha o horário, o papel e só os valores de
`--model` e `--effort`. O papel é `verify` se houver `--allowedTools`,
`impl` se houver `stream-json`, e `outro` nos demais casos. Depois, ele
faz `exec` do binário real. Ele nunca grava o texto do `-p`. O run 4 é
sem `--isolate` (o Sail é recusado sob isolamento), então a fachada fica
no caminho real de resolução.

**Comando** (no clone):

```bash
PATH="$HOME/projects/loop-enginner-audit/debug-real-spadaer/run4/fachada:$PATH" \
LOOP_ENGINNER_FALLBACK_CHAIN='' LOOP_ENGINNER_VERIFY_EFFORT=high \
  ~/projects/loop-enginner/bin/loop-enginner run --engine claude \
  --model sonnet --effort medium --max-cycles 1 --debug-rounds 1 PHASES.md
```

Painel para o humano:
`until [ -d ~/projects/le-debug-spadaer/.loop-enginner/state ]; do sleep 2; done; ~/projects/loop-enginner/bin/loop-enginner watch ~/projects/le-debug-spadaer`.
Com as fases integradas, o painel mostra `Modelo: sonnet`,
`Esforço: medium` e `Verificador: sonnet, esforço high`.

**Critérios.**
- Na fachada, toda chamada `impl` tem `sonnet` e `medium`, e toda chamada
  `verify` tem `sonnet` e `high`.
- O log de cada verify tem um veredito `TASK`, o que mostra que a CLI
  aceitou o flag.
- O `run.tsv` tem `model sonnet`, `reasoning_effort medium`,
  `verify_model sonnet`, `verify_effort high` e `verify_mode always`.
- Se a rodada abrir, vale o checklist A4 do plano da v0.13.2.

**Evidência e limpeza.** Como na etapa A5 do plano da v0.13.2:
- copiar a evidência para `debug-real-spadaer/run4/`, sem `.env` e sem
  `vendor/`;
- `conta-env.sh` tem que dar 0 nas chaves sensíveis antes de citar
  qualquer log;
- regerar o `SHA256SUMS`;
- `vendor/bin/sail down -v` no clone;
- conferir que a linha de base do `spadaer` original não mudou;
- registrar a ampliação de orçamento no `RESULTADO.md`.

## Tentativa 1 do dogfood (2026-12-10): vermelho de ambiente

- Run com Claude `sonnet`/`medium` sobre a base `0cc85cb`. O operador
  lançou o `ciclo.sh` sem as variáveis da própria sessão do Claude Code
  (`CLAUDECODE`, `CLAUDE_EFFORT`, `CLAUDE_PID` e as `CLAUDE_CODE_*` da
  sessão). Ficou a `CLAUDE_CODE_EXPERIMENTAL_CODE_MODE`, que vem do
  `.zshrc` do humano.
- `VEREDITO: REPROVADO` em 39m18s. A Phase 1 reprovou no gate 2 nos 3
  ciclos e na rodada de debug. Gasto: 4 sessões de implementação e nenhuma
  de verificação, porque o gate 3 não chegou a rodar.
- Causa: o `CLAUDE_MODEL=sonnet` que o adapter exporta com `--model`
  vazava para a suíte. O juiz final do `ciclo.sh` aprovou o mesmo código da
  fase, com 65 suítes verdes. A prova está no STATUS.
- A correção entra na `dev`, fora das fases (`fix (tests)`), com o ok do
  humano em 2026-12-10, palavras dele: "utilize o /systematic-debugging
  para corrigir e dar sequencia... isso deve estar no escopo das
  resoluções".
- Regra de lançamento, daqui em diante, para todo run real desta onda
  (etapas 2, 5 e 6): sem as variáveis da sessão do Claude Code do operador,
  calculadas na hora:
  `env $(env | cut -d= -f1 | grep '^CLAUDE' | grep -vx CLAUDE_CODE_EXPERIMENTAL_CODE_MODE | sed 's/^/-u /') <comando>`. Sem isso, um `CLAUDE_EFFORT` herdado contaminaria a
  prova do esforço do verify no run 4, sem aparecer na fachada, e as
  `CLAUDE_CODE_*` da sessão sujariam a medição `r6`.
- Sequência: as etapas 1 e 2 se repetem sobre a nova base, com o mesmo
  `PHASES` e o mesmo teto de cota. O worktree e a branch da tentativa 1
  saem antes do `prepara.sh`. A evidência fica em
  `~/projects/loop-enginner-audit/v0.13.2-verify-0cc85cb/tentativa-1/`.

## Critérios de integração e release

- `ciclo.sh` com `VEREDITO: APROVADO`; revisão R1–R5 sem bloqueio; suíte
  local verde com `CI_REQUIRE_BWRAP=1`.
- No release, as entradas de `## Não lançado` das duas fases sobem para a
  seção `## v0.13.2` do `CHANGELOG.md`. O STATUS registra o dogfood, o
  run 4 e o resultado do A4.
- Publicação só depois da confirmação do humano numa linha: push da
  `dev`, CI verde, `main` por fast-forward, tag `v0.13.2` e commit de
  pós-publicação.

## O que o painel vai mostrar (e o que não)

Com `--model` e `--effort`, o painel mostra os valores, como já mostrava
`Configurado: haiku` nos runs 2 e 3. A Phase 2 resolve duas coisas:
- o caso sem configuração, que passa de `—` para `padrão`;
- o verificador, que passa a aparecer.

Sem configuração, o painel mostra `padrão`, e não o nome do modelo que o
provider escolheu. Isso fica para a v0.13.3 (primeiro item abaixo).

## Fora desta onda

- Modelo observado ao vivo no painel. Só o Claude informa o modelo no
  início da sessão. A leitura do modelo do Codex em modo texto é o defeito
  do relatório ainda aberto, e o AGY e o OpenCode não informam nada. Fica
  para a v0.13.3, junto com aquele defeito.
- Verificador no relatório final (`report.md` e relatório no terminal):
  mexe em outros snapshots e fica para depois.
- Opção `--verify-effort` no `run` e a escolha do esforço no menu do
  `config`.
- OpenCode com o provider conectado hoje: checagem de modelo sem run de
  debug, quando o humano disser qual é.
- AGY no debug real: já tem runs reais isolados aprovados e a remedição
  de hoje.
