# Resumo executivo

O projeto tem uma base funcional com suíte automatizada verde, separação entre núcleo e adapters e isolamento intencional do runtime. Ainda não recomendo execução autônoma sem acompanhamento em repositórios com trabalho valioso: há caminhos que declaram sucesso sem commit ou verificação válida, e a retomada automática descarta conteúdo com arquivamento incompleto.

A análise cobre sete áreas, com três investigadores e revisões cruzadas. Foram consolidados **18 achados abertos**, quatro deles P0. O caminho feliz da suíte passou; isso não cobre as falhas negativas reproduzidas nesta auditoria. Uma generalização sobre perda de logs de fallback foi refutada e removida: existe cópia antes da troca de provider.

## Prioridade imediata

| ID | Risco | Evidência |
|---|---|---|
| F01 | Recuperação arquiva só 80 linhas de arquivos novos e não distingue edição manual posterior na mesma HEAD | `lib/recovery.sh:163`, `:250`, `:263`, `:276`; confirmado por leitura, cenário destrutivo não executado |
| F02 | Duas instâncias podem adquirir o mesmo lock | `lib/recovery.sh:43`; corrida identificada por leitura, sem reprodução concorrente |
| F03 | Commit rejeitado ainda produz fase concluída | `lib/loop.sh:1904`, `:2123`; reproduzido com mock e hook rejeitando commit |
| F04 | Gate 3 aceita erro de processo, IDs duplicados e IDs fora da faixa | `lib/loop.sh:1870`; três cenários reproduzidos com mock |

As prioridades restantes incluem configuração com preservação literal de valores, propagação real de modelo/esforço, suporte correto a worktrees, limites do uninstall e isolamento de histórico/logs. O [roadmap](roadmap.md) detalha impacto, esforço e critérios de aceite.

## O que tem evidência favorável

- `bash tests/run-tests.sh`: exit 0, **10 suítes passaram, 0 falharam**, incluindo sintaxe e ShellCheck.
- Instalação/desinstalação em repositório convencional, execução com mocks, fallback por falha, pausa e retomada possuem testes comportamentais.
- O progresso é invalidado quando o hash do plano muda: `lib/loop.sh:674`.
- Há guardas úteis para árvore suja, sessão inexistente e HEAD divergente: `lib/loop.sh:646`, `lib/recovery.sh:200`, `:250`.
- A seam de adapters e o uso de bibliotecas Bash existentes permitem correções pequenas, sem introduzir framework ou serviço.

**Classificação da conclusão:** SUPPORTED para a baseline e os achados reproduzidos; os efeitos de concorrência/descarte não executados são INFERRED a partir do código observado. Confiança geral MEDIUM: não foram executados providers reais, matriz de sistemas operacionais ou sessão TUI interativa. Prontidão para autonomia irrestrita: REJECTED pelos P0; não é uma alegação de falha em todos os runs.
