# Evidências da auditoria

Data 2026-11-21. Base `67d21fb`. Os achados citam linhas dos arquivos dessa base. Probes executados pelo investigador CLI foram revisados pelo coordenador por leitura de logs e estado das fixtures; não foram repetidos para obter outro resultado.

## Baseline

COMMAND: `bash tests/run-tests.sh`

EXIT CODE: 0. STATUS: PASS.

Saída final observada:

```text
PASS test-adapter-agy.sh
PASS test-adapter-opencode.sh
PASS test-config.sh
PASS test-fallback.sh
PASS test-install.sh
PASS test-loop-mock.sh
PASS test-recovery-pause.sh
PASS test-supervisor-report.sh
PASS test-syntax.sh
PASS test-watch-gates.sh
RESULT: 10 passaram, 0 falharam
```

A saída também confirmou `bash -n`, parsing Python da ferramenta de fork, `shellcheck -S error` e guarda de desacoplamento. Número é de suítes/arquivos, não de assertions individuais.

Inspeções `git status --short`, `git branch --show-current` e `git log --oneline -12`: exit 0; árvore inicialmente limpa, branch dev e HEAD 67d21fb. Sem fetch: estado remoto UNKNOWN.

## Probes CLI — executados

Harness temporário: Python stdlib com subprocess/tempfile/pathlib, exit 0. Não é teste incorporado ao projeto. O primeiro probe não persistiu stdout; resultados foram retornados pela ferramenta do investigador. Fixture: `/tmp/le-audit-cli-3hk3w7od`.

| Comando/cenário | Exit observado | Resultado |
|---|---|---|
| git worktree add -qb audit em fixture; bash bin/loop-enginner install --target worktree | 0 | git status --porcelain retornou ?? .loop-enginner/ |
| git rev-parse --git-path info/exclude na worktree | 0 | Path efetivo diferente do arquivo escrito por install |
| config --engine codex sem modelo | 0 | Gravou LOOP_ENGINNER_CODEX_MODEL com default Gemini do agy |
| config completo e depois config --effort high | 0 em ambos | Cadeia vazia e TEST_CMD removido |
| config com test-cmd contendo aspas legítimas | 0 no config | Source emitiu world: command not found; valor esperado não preservado |

Exemplo de corrupção observada:

```text
Entrada: printf '%s' "hello world"
Gravado: LOOP_ENGINNER_TEST_CMD="printf '%s' "hello world""
```

O exit específico do source não foi registrado separadamente: não inferir seu sucesso pelo exit 0 do harness/config.

## Probes céticos — executados com mock Codex

Harness temporário Python stdlib: exit 0. Não executou Codex real. Base comum dos comandos:

```text
bash <CLI> run --target <repo-caso> --engine codex --no-supervise \
  --test-cmd true --max-cycles 1 [flags do caso] PHASES.md
```

PATH começou pelo mock, FALLBACK_CHAIN vazio e REPORT_SKIP=1. Mock consome stdin, escreve feature.txt no impl e no verify emite linhas/exit controlados por variáveis.

| Caso | Variação | Exit do run | Estado observado | Veredito do probe |
|---|---|---|---|---|
| commit-rejected | --no-verify, hook pre-commit retorna 1 | 0 | finished, feature staged; rev-list count HEAD=1, só base | FAIL de contrato, F03 |
| verify-exit7 | TASK 1 DONE e exit 7 no verify | 0 | finished, commit de fase criado | FAIL de contrato, F04 |
| verify-duplicate | 2 tasks, duas linhas TASK 1 DONE | 0 | Gate 3 anunciou 2/2; commit criado | FAIL de contrato, F04 |
| verify-range | 1 task, linha TASK 99 DONE | 0 | Gate 3 anunciou 1/1; commit criado | FAIL de contrato, F04 |
| codex-flags | --model requested-model --effort low --no-verify | 0 | args só exec --sandbox danger-full-access - | FAIL de repasse explícito, F08 |
| manifest | entrada file=.loop-enginner/../sentinel.discardable em manifest válido de fixture | 0 no uninstall | Log de remoção do path e sentinela ausente | FAIL de contenção, F05 |

Exit 0 nesses cenários é o comportamento defeituoso observado, não prova de contrato satisfeito.

Artefatos temporários da sessão: `/tmp/le-audit-skeptic-x201wu2x/`, com mock `bin/codex`, `args.log`, `manifest.log` e logs nomeados por caso. Coordenador leu logs, mock, run.tsv e confirmou status Git da fixture commit-rejected. A entrega não depende de esses caminhos temporários persistirem; as condições/resultados relevantes estão transcritos acima.

Trechos observados:

```text
TASK 1: DONE
TASK 1: DONE
Gate 3 — 2/2 tasks confirmadas no codigo
Commit criado: feat(phase-1): Probe

TASK 99: DONE
Gate 3 — 1/1 tasks confirmadas no codigo

commit-rejected: META status finished; PHASE 1 done; A  feature.txt
manifest: removido: .loop-enginner/../sentinel.discardable
```

## NOT RUN e limites

- Novos probes de recuperação/concorrência foram bloqueados antes de executar pelo hook CEH (classificação conservadora PRODUCTION/sintaxe complexa com subshell). Não houve contorno. O relatório usa análise estática para F01/F02/F13.
- A tentativa de probe em lote da frente núcleo também foi bloqueada; não é contada como teste executado. Os resultados céticos acima vêm de investigação independente já em andamento; não são reexecução por outro canal de ação negada.
- Engines reais, quota real, instalação global, push/promoção, CI remoto, TUI interativa e matriz de sistemas: NOT RUN.
- Não houve correção de comportamento; baseline não foi repetida após documentação.

## Revisão da entrega

Revisor independente da síntese conferiu documentos contra os probes de sua frente:
APPROVED com limites, sem claim material incorreto encontrado. Não refez a investigação
runtime; F01/F02/F13–F16 permanecem sustentados por leitura/revisão e efeitos inferidos.

Checagens finais: `git diff --check` exit 0; contagem de headings de achado em
`docs/deep-analysis/areas` retornou 18 e contagem dos P0 retornou 4. Busca de espaços
ao fim de linha e marcadores de conflito nos documentos novos não encontrou resultados.
Não houve nova execução de testes após alterações exclusivamente documentais.

## Documentação externa consultada

Context7: resolve Git para `/git/htmldocs`, depois query sobre worktrees e --git-path info/exclude. [Git worktree oficial](https://github.com/git/htmldocs/blob/gh-pages/git-worktree.html) sustenta resolução via Git em vez de supor GIT_DIR/COMMON_DIR. A falha local F09 também teve probe; não depende apenas de referência externa.
