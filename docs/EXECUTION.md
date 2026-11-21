# Execução do plano de correções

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
resposta das combinações aprovadas nas respectivas chamadas. A execução de uma fase
completa do plano continua pendente.

Objetivo autorizado: executar o plano completo da conversa, investigar erros com
debug sistemático e retomar até cumprir seus critérios. Base inicial `67d21fb`,
branch `dev`, com relatório da auditoria ainda não commitado, preservado.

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
