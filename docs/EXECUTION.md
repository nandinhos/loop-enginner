# Execução do plano de correções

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
| F07 | Comprovado nos cenários testados | `test-cli-regressions.sh`: merge parcial, limpeza explícita e defaults de Codex. Outros providers requerem matriz. |
| F08 | Comprovado com mocks | `test-provider-arguments.sh`: modelo e esforço na invocação e no estado dos quatro providers; fallback Codex → AGY usa opções e estado próprios. Compatibilidade com CLIs reais não é provada pelos mocks. |
| F09 | Parcial | `test-cli-regressions.sh` verifica install/uninstall em worktree e exclude compartilhado; falta run completo em worktree. |
| F10 | Comprovado nos cenários testados | `test-core-safety.sh`: fase duplicada recusada. |
| F11 | Comprovado nos cenários testados | `test-core-safety.sh`: fase esparsa com `--from` pelo ID. |
| F12 | Corrigido nesta rodada | `test-fallback.sh`: provider único Codex com exit 0 e texto de quota; Claude com sucesso e erro estruturado `is_error=true`/exit 0. |
| F13 | Comprovado nos cenários testados | `test-runtime-safety.sh`: segundo supervisor recusado preserva estado ativo. |
| F14 | Parcial | `test-observability-safety.sh` cobre PID/start e estado de falha; falta cenário comportamental com dois repos em execução. |
| F15 | Parcial | O mesmo teste cobre filtro de plano e histórico legado; falta executar planos distintos reutilizando IDs e retomada do mesmo plano. |
| F16 | Parcial | O mesmo teste cobre logs de duas tentativas, totais parciais e legado com fixtures; falta provar criação e agregação em retomada real. |
| F17 | Parcial | `test-config.sh` usa mocks, exige exit, status e commits; falta cenário de falha intencional isolado e PATH estritamente controlado. |
| F18 | Parcial | Documentos de estado atuais existem, mas relatórios históricos e tabela de acompanhamento ainda podem induzir leitura incorreta. |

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

F08: a matriz reproduziu divergência no Claude: o processo recebia `--effort`
mas `run.tsv` não refletia o valor. A origem observada era o ramo de metadados
em `fallback_provider_meta`, que retornava `—` para o Claude. Após a correção,
`bash tests/test-provider-arguments.sh` retornou 0 para os quatro providers e
para o fallback com configurações distintas. Os executáveis foram mocks.
A suíte completa `bash tests/run-tests.sh` retornou exit 0, 18 suítes passaram
e nenhuma falhou após adicionar a matriz.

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
| 1 | F03/F04: commit e verificador | Em implementação; reprodução vermelha registrada |
| 2 | F02/F13: exclusão mútua e supervisor | Em implementação |
| 3 | F01: checkpoint e backup restaurável | Em implementação |
| 4 | F05/F09: instalação, manifest e worktrees | Em implementação |
| 5 | F06/F07/F17: configuração e teste hermético | Em implementação |
| 6 | F08/F12: providers e quota | Pendente |
| 7 | F10/F11: planos, --from e autoria Git | Em implementação |
| 8 | F15/F16: identidade de histórico e logs | Pendente |
| 9 | F14: saúde por repo e TUI/PTY | Pendente |
| 10 | F18: docs, compatibilidade e entrega | Pendente |
| Integração real | Próprio loop em cópia isolada | Pendente; nunca no workspace principal |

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
