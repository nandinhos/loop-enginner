# Painel e relatório

Há merge de run/live, rodapé de gates, dimensões responsivas e relatório Markdown. Testes --once passaram, mas isolamento por repo/plano/run não está completo.

## F14 — medium / P1 — Saúde usa processos de outros repositórios

✅ Confirmado por leitura independente do coordenador; cenário multi-repo não executado. `watch_process_count` em `lib/loop-watch.sh:91` enumera ps global e reconhece qualquer loop/provider descendente sem filtrar repo/cwd/PID da execução observada. `watch_health:133` retorna active se contagem >0 antes de considerar recovery_required. Um run ativo em A pode mascarar falha em B.

Aceite: associar saúde ao PID e identidade do run alvo, testar dois repos e estados de falha independentes.

## F15 — medium / P1 — Histórico antigo contamina novo plano

✅ Confirmado por leitura e revisão do coordenador; cenário não executado. O progresso é invalidado por hash, mas history.tsv é append-only sem identidade de plano/run em `lib/loop.sh:762`. O painel carrega todo histórico por número de fase em `lib/loop-watch.sh:256` e transforma skipped em done em `:524`. Relatório carrega phase_commit sem limite de run em `lib/report.sh:139`–`:153` e exibe commit/diffstat em `:396`. Um plano novo reutilizando IDs pode herdar conclusão/commit antigo.

Aceite: identidade de plano/run nos eventos e filtros consistentes; preservar retomada do mesmo plano sem misturar outro; teste de plano alterado com IDs reutilizados.

## F16 — medium / P1 — Logs e consumo não isolam tentativas/runs

✅ Confirmado por leitura e revisão do coordenador; valores de consumo divergentes não reproduzidos. `lib/loop.sh:1992` nomeia log por fase/ciclo. Retry do supervisor reinicia ciclo em 1 e tee trunca o mesmo nome em `:1675`. Arquivos anteriores deixam de estar disponíveis para somar tokens e diagnosticar tentativas. Em `lib/report.sh:191`, ausência de logs no filtro temporal causa reaproveitamento de todos os logs antigos.

Aceite: identidade run/attempt/provider nos artefatos, agregação explícita e ausência de consumo de outro run; testes de retomada e run sem sessão nova. Não apresentar soma parcial como custo total.

### Hipótese refutada

❌ ~~Fallback sempre perde o log do provider anterior.~~ `lib/loop.sh:1698` copia para .fallback-provider.log e o glob de `lib/report.sh:181` inclui essa cópia. Essa hipótese foi removida do roadmap. Permanece a sobrescrita quando nomes são reutilizados entre retomadas/runs.

## Gaps e oportunidades

- TUI interativa em PTY: tecla p, rolagem, resize, restauração de cursor/tela e sinais. --once não comprova isso.
- O cenário H=41 em `tests/test-watch-gates.sh:182` verifica largura/conteúdo/indicadores, mas não conta linhas contra altura. A mensagem de sucesso é mais ampla que a asserção.
- Escapar pipes e caracteres de controle em saída Markdown/terminal; verificar ANSI/OSC. Nenhum exploit foi demonstrado.
- Atomicidade do relatório final já usa temporário e rename: `lib/report.sh:354`, `:429`; preservar.
