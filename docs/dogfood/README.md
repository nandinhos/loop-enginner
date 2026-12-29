# Dogfooding — o Loop Enginner evoluindo com o próprio loop

Objetivo: validar o motor ao vivo **e** corrigir defeitos reais da própria
ferramenta, rodando o Loop Enginner sobre este repositório. Cada ciclo gera
uma versão nova, e a versão nova vira o runner do ciclo seguinte.

## Escopo: quando a camada está ativa

Juiz, hook e ledger **só existem dentro de um run de dogfooding**. Eles ligam
apenas quando o operador passa `--test-cmd "$JUDGE"` e `LOOP_ENGINNER_HOOK`
na linha de comando do run. Fora disso, nada muda:

| Situação | Juiz/hook atuam? |
|---|---|
| Commits do humano ou do agente em `main` ou em qualquer branch, fora do loop | **Não.** Não há git hook nem `core.hooksPath`, e o produto (`bin/`, `lib/`, `adapters/`, `templates/`) nunca chama o juiz (verificado em 2026-11-26) |
| `bash tests/run-tests.sh` no dia a dia | **Não** julga o repo. As suítes do juiz rodam em repos sintéticos descartáveis |
| Loop Enginner rodando em outro projeto | **Não.** É ferramenta de dogfooding, não do produto |
| Run de dogfooding, commits do motor (`feat(phase-N)`/`wip(phase-N)`) | **Sim** |
| Run de dogfooding, commit manual no branch `dogfood/*` durante o run | **Sim**, marcado `JUIZ REVISAR commit fora do motor`. Pode adicionar, mas não alterar teste consolidado. Para intervir, pause o run e trabalhe fora do branch |

## Papéis

Verificação adversarial e auditoria são coisas diferentes:

| Papel | Pergunta que responde | Bloqueia? | Onde |
|---|---|---|---|
| **Gate 3: verificador independente** (adversarial) | "A fase está completa? Desconfio de quem implementou" | Sim, a fase | Motor, prompt congelado no runner |
| **Juiz mecânico J1–J4** (auditor) | "As regras do jogo foram respeitadas?" | Sim, a fase (é o gate 2) | `tools/dogfood-judge.sh` no runner |
| **Hook auditor** (auditor) | "O runner continua lacrado? O que foi consolidado?" | Não. Registra, alerta e pede pausa | `tools/dogfood-audit-hook.sh` no runner |
| **Juiz de review** (adversarial) | "O código é bom e tem escopo mínimo?" | Sim, o merge | Sessão independente, depois do run |
| **Orquestrador** | Acompanha tudo, aciona ferramentas e consolida o feedback | Pausa e aciona correções | O agente que conduz o ciclo (Claude Code) |

```
 runner lacrado (selo sha256, somente leitura, opcional chown root)
   ├─ lib/loop.sh ............... motor (gates 0, 1 e 3 congelados)
   ├─ tools/dogfood-judge.sh .... gate 2 = juiz mecânico
   ├─ tools/dogfood-audit-hook.sh hook auditor ──▶ $AUD/events.tsv · ledger.tsv · alerts.tsv
   └─ docs/dogfood/*.md|tsv ..... fases e autorizações (lacradas)        │
              │                                                          ▼
              ▼                                               orquestrador acompanha
 worktree alvo (dogfood/vX.Y.Z) ── 1 commit por fase ── consolidado no ledger
              │
              ▼
 juiz de review ── MUDANÇAS PEDIDAS → PHASES-vX.Y.Z-fix.md (o próprio loop executa)
              │ APROVADO
              ▼
 humano → merge → tag → a versão nova vira o runner
```

## Juiz mecânico (gate 2) — metodologia PonyTail

| Regra | Bloqueia | Princípio |
|---|---|---|
| **J1** consolidado imutável | Modificar, remover ou renomear qualquer arquivo de `tests/` presente no último commit de fase, **inclusive testes criados em fases anteriores do mesmo run**. Confere a árvore contra `HEAD`, cada commit desde o base e o ledger do auditor (detecta commit consolidado reescrito). Exceção só por **autorização de feature** (`fase · caminho · motivo`), válida apenas naquela fase e marcada `JUIZ REVISAR`. Commit fora do motor não herda autorização | Não enfraquecer verificações |
| **J2** gates protegidos | Mudança no corpo de `task_protocol_block`, `build_verify_prompt`, `gate0`–`gate3`, das funções auxiliares deles e de `adapter_*_gate0`: sem exceção. As de condução (`run_phase`, commit, `verify_evidence_line`) só mudam na fase autorizada no `.tsv` (`fase · lib/loop.sh:função · motivo`), com a marca `JUIZ REVISAR`. Definir outra vez uma função protegida em `bin`, `lib`, `adapters`, `tools` ou `templates` também reprova; a busca é textual, e um `eval` disfarçado fica para o juiz de review | Priorizar pelo risco |
| **J3** teste novo útil | Teste novo que **passa** no código base: só entra o que falha sem a correção e passa com ela | Menor mudança comprovadamente útil |
| **J4** suíte verde | Suíte vermelha, ou menos suítes verdes que as consolidadas (harness do juiz, não o do alvo) | Validar com evidências |

A fase vem de `LOOP_ENGINNER_PHASE_NUM`, que o motor exporta no gate 2. O juiz
a lê antes de ficar hermético: ele descarta as `LOOP_ENGINNER_*` e as
variáveis de provider pelo `tests/hermetic.sh` da própria árvore congelada,
e também as `DOGFOOD_*`. A
reprovação volta para a engine como causa do próximo ciclo (últimas 200 linhas).

Provas: `tests/test-dogfood-judge.sh` (12 cenários) e
`tests/test-dogfood-audit.sh` (unidade, mais um ponta a ponta com o motor real em
que a Phase 2 afrouxa o teste da Phase 1: o juiz reprova e nada é consolidado).
Os dois arquivos foram validados contra 7 mutantes, todos barrados.

## Testes de caracterização (ciclos de refatoração)

Há teste relevante que nasce verde: o que "fotografa" o comportamento antes
de uma refatoração. O J3 barraria esse teste se a engine o criasse durante o run.
**Regra:** um teste de caracterização é escrito e homologado **antes** do ciclo
e entra no **commit base**. A partir daí ele é consolidado: não passa pelo J3, o
J1 garante pelo hash que ele não muda, e o J4 o executa em toda fase. A
assinatura é o blob no base (`git rev-parse $BASE:tests/<arquivo>`). Nenhuma
exceção nova no juiz: coberto por `tests/test-dogfood-judge.sh`, cenário 12.

Checklist de homologação (o que pode "vir junto" e degradar a operação):

| Risco | Garantia |
|---|---|
| O commit de homologação mexe em mais do que testes | Mecânica: `git diff --name-only <anterior>..$BASE` lista só `tests/` |
| Helper que o teste carrega muda depois | Mecânica: o J1 protege **todo** `tests/`, não só `test-*.sh` |
| Teste lento trava o gate | Mecânica: `--timeout` por suíte no J4 (default 600s); as suítes rodam em paralelo (`--jobs`) |
| Teste vazio (sempre verde, não fotografa nada) | Homologação humana: o teste precisa ter asserções sobre a saída real (R3) |
| Efeito colateral, rede ou engine real | Homologação humana: regras do `AGENTS.md` (mock no PATH, `mktemp -d`) |

Num ciclo de refatoração, o `PHASES` diz explicitamente "não crie testes
novos: a proteção é a caracterização consolidada", para não gastar ciclos no J3.
Uma exceção *dentro do run* (teste verde criado pela engine e homologado no
meio do caminho) fica adiada até existir um caso real (ver `docs/ROADMAP.md`).

## Integridade e permissões (decididas e verificadas em 2026-11-26)

- **O runner nunca executa o código que a fase edita:** é uma extração por
  `git archive`. Verificado: o motor **não escreve** na própria pasta. Um run
  completo com o runner somente leitura teve 0 erros de permissão.
- **`chmod -R a-w` protege só contra acidentes:** o mesmo usuário desfaz com
  `chmod u+w` (verificado). A **barreira real** é `sudo chown -R root:root`, porque a
  engine roda como o seu usuário e não consegue reverter isso.
- **Selo:** `sha256sum` de todo o runner, conferido pelo hook a cada evento e
  pelo orquestrador no fim. A impressão digital do próprio arquivo de selo é
  anotada fora da máquina (na conversa).
- **Auditoria só-acréscimo (`chattr`):** no 1º run real a engine truncou o
  `ledger.tsv` (`: > ledger.tsv`) para o juiz passar; `$AUD` era gravável pelo
  mesmo usuário e nada detectou. Agora `events.tsv`, `ledger.tsv` e
  `alerts.tsv` nascem com `chattr +a` (o hook acrescenta com `>>`; truncar ou
  apagar falha mesmo para o dono) e o selo com `chattr +i`. Confira com
  `lsattr "$AUD"`.
- **Cada linha do ledger é uma consolidação real:** só entra evento com número
  de fase; o skip de `resume`/`--from` apenas confere (e alerta
  `fase-sem-consolidacao` se faltar). Linha fora do formato reprova no juiz.
- **Fases e autorizações saem do runner lacrado**, não do worktree: a engine
  pode editar o worktree, e um `resume` relê o arquivo de fases.
- **O hook só audita o alvo (`DOGFOOD_TARGET`):** a engine herda o ambiente
  do run e, ao rodar a suíte, os runs sintéticos das suítes disparam o mesmo
  hook. Fora do alvo ele não grava nada (o 1º run real poluiu o ledger assim).
- **O worktree continua livre:** nenhuma restrição de permissão no alvo,
  então o fluxo não é bloqueado.
- **Limite honesto:** com o mesmo usuário, as camadas tornam adulteração
  **detectável**, não impossível. Para torná-la impossível, use `chown root` ou um container.

## Protocolo de evidências (`tools/dogfood-evidence.sh`)

Toda afirmação do auditor sai de um registro, nunca de memória ou de leitura
de tela:

1. Copie a ferramenta para `$AUD/evidencia/`, crie `evidencias.tsv`,
   `humano.tsv` e `logs/` e trave tudo: `chattr +i` na cópia, `+a` no resto.
   Anote o `sha256` da cópia.
2. Registre com `DOGFOOD_EVIDENCE_DIR="$AUD/evidencia" … ID PASSO "CRITERIO"
   EXIT REGEX|- "COMANDO"`. A linha `PRE`, com o critério, é gravada antes de o
   comando rodar. A `RES` guarda exit, `sha256` do log e `OK`/`FALHOU`. O
   regex confere só a saída do comando.
3. O critério tem que provar que a ação aconteceu (evento, veredito, marcador
   impresso pelo próprio comando). Ausência de efeito não prova nada.
4. Uma decisão humana entra com `--humano ID "DECISAO" "SAIDA COLADA"`.
5. Um registro errado não se apaga: a correção entra como `<ID>.ANULA` ou
   `<ID>.CORRIGE`.
6. Antes de arquivar, rode `--verificar`. Ele confere cada log com o seu
   `sha256` e exige um `RES` para cada `PRE`.
7. Ao arquivar em `registros/`, normalize os caminhos pessoais e regere o
   `SHA256SUMS` (veja `registros/README.md`).

## Etapas

```bash
REPO=~/projects/loop-enginner
BASE=$(git -C "$REPO" rev-parse main)            # commit que contém juiz, hook e fases
RUNNER=/tmp/le-runner-$(git -C "$REPO" rev-parse --short "$BASE")
WT=~/projects/loop-enginner-dogfood
AUD=~/projects/loop-enginner-audit/v0.7.0        # fora do alvo e fora do runner
PHASES="$RUNNER/docs/dogfood/PHASES-v0.7.0.md"
JUDGE="bash $RUNNER/tools/dogfood-judge.sh --base $BASE --old-tree $RUNNER \
  --authorizations $RUNNER/docs/dogfood/AUTHORIZATIONS-v0.7.0.tsv --ledger $AUD/ledger.tsv"
AUDIT_ENV=(DOGFOOD_AUDIT_DIR="$AUD" DOGFOOD_RUNNER_DIR="$RUNNER"
           DOGFOOD_RUNNER_SEAL="$AUD/runner.sha256" DOGFOOD_TARGET="$WT"
           LOOP_ENGINNER_HOOK="$RUNNER/tools/dogfood-audit-hook.sh")
```

### Etapa 0 — Pré-voo (sem quota)

```bash
cd "$REPO" && bash tests/run-tests.sh       # tudo verde, com "ok: shellcheck -S error"
git status --short                          # árvore limpa (base commitada)
```

### Etapa 1 — Runner lacrado

```bash
rm -rf "$RUNNER" && mkdir -p "$RUNNER" "$AUD"
git -C "$REPO" archive "$BASE" | tar -x -C "$RUNNER"
chmod -R a-w "$RUNNER"
(cd "$RUNNER" && find . -type f -print0 | sort -z | xargs -0 sha256sum) > "$AUD/runner.sha256"
sha256sum "$AUD/runner.sha256"              # impressão digital do selo: anotar fora da máquina
sudo chown -R root:root "$RUNNER"           # opcional: barreira real (D3)
touch "$AUD"/{events,ledger,alerts}.tsv
sudo chattr +a "$AUD"/{events,ledger,alerts}.tsv && sudo chattr +i "$AUD/runner.sha256"
lsattr "$AUD"                               # -a nos .tsv, -i no selo
"$RUNNER/bin/loop-enginner" doctor
```

### Etapa 2 — Worktree alvo e baseline do juiz

```bash
git -C "$REPO" worktree add -b dogfood/v0.7.0 "$WT" "$BASE"
"$RUNNER/bin/loop-enginner" install --target "$WT"
git -C "$WT" status --short                 # vazio
(cd "$WT" && $JUDGE --phase 1)              # baseline: APROVADO
```

### Etapa 3 — Ensaio com mock (sem quota)

Um `agy` falso que não escreve nada. Prova que o preflight aceita o documento
lacrado, que o juiz roda como gate 2, que o hook registra os eventos com o
selo intacto e que o gate 3 barra fail-closed, sem commit.

```bash
mkdir -p /tmp/le-mock && printf '#!/usr/bin/env bash\necho ok\n' > /tmp/le-mock/agy
chmod +x /tmp/le-mock/agy
cd "$WT" && env "${AUDIT_ENV[@]}" PATH="/tmp/le-mock:$PATH" "$RUNNER/bin/loop-enginner" run \
  --no-supervise --engine agy --max-cycles 1 --test-cmd "$JUDGE" "$PHASES"
cat "$AUD/events.tsv"; test ! -e "$AUD/alerts.tsv" && echo "sem alertas"
git -C "$WT" log --oneline "$BASE"..        # nenhum commit
rm -rf "$WT/.loop-enginner/state" "$WT/.loop-enginner/run" "$AUD"/{events,ledger,alerts}.tsv
```

### Etapa 4 — Run real (consome quota; precisa do ok do humano)

```bash
cd "$WT" && env "${AUDIT_ENV[@]}" "$RUNNER/bin/loop-enginner" run \
  --engine agy --test-cmd "$JUDGE" --dashboard "$PHASES"
```

O orquestrador acompanha `$AUD/events.tsv` e `$AUD/alerts.tsv` em tempo real.
Diante de um `ALERTA`, o hook já pediu a pausa: o orquestrador investiga antes de qualquer `resume`.

| Recurso ao vivo | Como exercitar | Evidência |
|---|---|---|
| Juiz mecânico | gate 2 de cada fase | linhas `JUIZ ...` em `logs/<run>/<tentativa>/phase-0N.test-*.log` |
| Consolidação | cada `phase_done` | `$AUD/ledger.tsv` (fase · commit · tree de `tests/`) |
| Painel v0.6 | `--dashboard` | terminal sem quebra de borda, barra dos gates |
| Pausa e retomada | tecla `p` na Phase 2 → `env "${AUDIT_ENV[@]}" "$RUNNER/bin/loop-enginner" resume --target "$WT" --engine agy --test-cmd "$JUDGE" "$PHASES"` | `status=paused`; a Phase 3 só roda depois do resume |
| Supervisor | ativo por padrão | linhas do supervisor em `logs/loop.log` |
| Relatório | `"$RUNNER/bin/loop-enginner" report --target "$WT" --md` | `.loop-enginner/state/report.md` |

### Etapa 5 — Auditoria final e juiz de review

```bash
(cd "$RUNNER" && sha256sum -c --quiet "$AUD/runner.sha256") && echo "runner intacto"
sha256sum "$AUD/runner.sha256"              # tem que bater com o anotado na Etapa 1
(cd "$WT" && $JUDGE --phase 4)              # juiz sobre o resultado final + ledger
git -C "$WT" log --oneline "$BASE"..        # 4 commits feat(phase-N)
cut -f1,2 "$AUD/ledger.tsv"                 # 4 fases consolidadas, nos mesmos commits
grep -h 'JUIZ REVISAR' "$WT"/.loop-enginner/logs/*/*/phase-*.test-*.log | sort -u
```

Depois, o **juiz de review**, commit a commit, sobre `$BASE..dogfood/v0.7.0`:

| # | Critério | Reprova quando |
|---|---|---|
| R1 | Escopo mínimo | o diff toca arquivos ou comportamentos fora do que a fase pediu |
| R2 | Invariantes do `AGENTS.md` | interferência no alvo, runtime fora de `.loop-enginner/`, contrato alterado, acoplamento |
| R3 | Relevância dos testes novos | o teste passa no J3 mas não prova o defeito descrito: só checa existência de arquivo, tem asserção genérica ou duplica cobertura |
| R4 | Exceções do juiz | linha `JUIZ REVISAR` cuja mudança vai além do motivo declarado na autorização |
| R5 | Evidência | afirmação sem comando, exit code e saída; INFERRED tratado como OBSERVED |

Veredito **APROVADO** ou **MUDANÇAS PEDIDAS**. Nas mudanças pedidas, os
achados viram `docs/dogfood/PHASES-v0.7.0-fix.md`, que é commitado e lacrado
num runner novo. O próprio loop o executa no mesmo worktree, sob o mesmo juiz.

### Etapa 6 — Bootstrap (a v0.7.0 vira o runner)

Com o ok do humano: merge de `dogfood/v0.7.0` em `main` e tag `v0.7.0`.
Depois, a ferramenta nova prova as próprias correções:

```bash
R7=/tmp/le-runner-v0.7.0
rm -rf "$R7" && mkdir -p "$R7" && git -C "$REPO" archive v0.7.0 | tar -x -C "$R7"
N=$(mktemp -d) && git -C "$N" init -q && git -C "$N" commit -q --allow-empty -m base
git -C "$N" worktree add -q --detach "$N-wt" HEAD
"$R7/bin/loop-enginner" install --target "$N-wt"
git -C "$N-wt" status --short               # vazio (na v0.6.0: "?? .loop-enginner/")
```

Limpeza: `"$RUNNER/bin/loop-enginner" uninstall --target "$WT"`,
`git -C "$REPO" worktree remove "$WT"`, `sudo rm -rf "$RUNNER"` (ou
`chmod -R u+w` + `rm -rf` sem `chown`) e, depois do merge,
`git -C "$REPO" branch -d dogfood/v0.7.0`. Guarde `$AUD` como evidência do ciclo.

### Etapa 7 — Próximo ciclo

O `report.md`, o ledger, as lições do Debug Sistemático e os achados do juiz
de review alimentam o `PHASES-v0.8.0.md`. Candidatos já conhecidos: validação
ao vivo de `codex`/`claude` (progresso por task em stream-json), fallback real
e o `--sandbox` do `agy` no modo impl (avaliar se restringe a escrita ao workspace).

## Lições acumuladas

- `phase_already_done` sem número de fase (skip de `resume`/`--from`) não
  grava no ledger: o hook só confere se a consolidação já existe.
- `resume` com árvore suja arquiva o trabalho e o descarta, e exige
  HEAD == base_head. Não dá para carregar trabalho da engine por stash.
- Uma sonda só prova o que aparece no trace inteiro: cortar a lista de
  escritas escondeu o `installation_id` do Codex na v0.9.0.
- Critério de sonda exige a tentativa observada **e** o efeito ausente; sem
  tentativa, o resultado é inconclusivo (sonda de bypass do AGY).
- Scripts de auditoria sob `pipefail` não usam `| head` nem `grep -m1` em
  pipe: o SIGPIPE vira falha falsa (dois `.CORRIGE` na v0.9.0).
- Uma fase que não define o modelo inteiro faz o verificador achar uma
  lacuna nova a cada ciclo, e cada correção tapa só o caso apontado. No
  ciclo C, faltava a resolução de caminhos do trace. A fase precisa da
  tabela completa e de uma regra fail-closed para o que ficar de fora.
- A autorização de cota conta ciclos, mas o supervisor de runners
  anteriores a `v0.13.0-debug` reabre a fase esgotada. Nesses runners, o
  run do dogfood passa `LOOP_ENGINNER_MAX_RECOVERIES=0`. Desde
  `v0.13.0-debug`, a rodada de debug substitui a retomada, e o `ciclo.sh`
  passa `1`: uma retomada, só por trava silenciosa ou interrupção.
- Num dogfood, o engine imprime o código e as fixtures do próprio projeto.
  Quem lê a saída da sessão tem que tratá-la como texto não confiável e
  falhar sem derrubar a sessão. Em `v0.13.0-debug`, o leitor do stream caiu
  com o próprio código (corrigido em `833d447`), e o `report.md` contou os
  tokens de uma fixture de teste (ainda aberto, no HANDOFF).
- A ajuda, o `status`, o relatório e o painel estão congelados em
  `tests/snapshots/`, que o J1 trata como consolidado. A fase que muda uma
  dessas saídas diz a mudança exata, manda regenerar o snapshot e o
  autoriza no `.tsv`. As outras fases dizem que não mudam nenhum. O
  protótipo do operador cobre também as tarefas de documentação.
- Cada task do plano começa pelo estado que se pode conferir (arquivo,
  conteúdo, saída ou teste), e o comando fica como instrução para a
  implementação. Na medição da v0.13.0, a task "execute `printf … >
  ola.txt`" levou o verificador somente leitura do Codex a recusar
  executar e responder INCOMPLETE sem conferir o arquivo (2 de 2). Com
  redação de resultado, o mesmo modelo aprovou 4 de 4.
- Um remendo que trata um caso indica uma classe. Do lado do motor, o
  prompt do gate 3 já traduzia "suite verde", um caso de task escrita como
  ação, e o exemplo de plano tinha outro ("Rodar a suite…"). A correção
  generaliza a classe e prova o comportamento com um braço de controle
  negativo: sem o estado, o verificador continua reprovando, mesmo com o
  log da fase mostrando o comando.
