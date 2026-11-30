# Núcleo, planos e gates

O fluxo separa implementação, teste externo, verificação e commit. O preflight protege a árvore inicial e o hash do plano invalida progresso antigo. Os principais problemas são falsos positivos nos últimos passos de aceitação.

## F03 — high / P0 — Falha de commit mascarada

✅ Confirmado por probe e revisão independente. `commit_phase` em `lib/loop.sh:1904` termina com log após `git commit` sem checar retorno. O chamador usa `if ! commit_phase` em `:2123`, contexto no qual errexit não encerra a função por esse comando interno. Um hook pre-commit que retorna 1 produziu run exit 0, status finished, feature ainda staged e apenas o commit-base existente. O código então registra progresso e hash antigo em `:2133`.

Aceite: propagação explícita de falhas de add/commit, confirmação do novo commit esperado, ausência de progress/done em erro e teste com hook rejeitando commit.

## F04 — high / P0 — Gate 3 aceita verificação inválida

✅ Confirmado por três probes e revisão independente. `lib/loop.sh:1870` descarta o exit code do verificador. `:1873`–`:1896` valida quantidade de linhas e ausência de INCOMPLETE, sem exigir o conjunto de IDs 1..N.

Casos observados: verificador emite TASK 1 DONE e sai 7; duas tasks recebem TASK 1 DONE duas vezes; uma task recebe TASK 99 DONE. Todos foram aceitos e criaram commit. Também falta delimitação estrita do fim do veredito na regex; essa variante não foi executada.

Aceite: processo verificador terminado corretamente, validação estrita de exatamente um resultado por ID esperado e testes negativos. A avaliação do conteúdo pelo LLM continua probabilística; protocolo mecânico válido é requisito mínimo separado.

## F10 — medium / P1 — IDs de fase duplicados omitem conteúdo

✅ Confirmado por leitura e revisão independente; execução NOT RUN. `validate_input_format` em `lib/loop.sh:379` não exige unicidade. `split_phases:711` usa o número no slug e `:714` sobrescreve o arquivo anterior; manifest mantém ambas as entradas. A primeira execução usa o último conteúdo e a segunda pode ser pulada pelo progresso em `:2332`. Pré-condição: plano semanticamente inválido, mas aceito pelo preflight.

Aceite: rejeitar IDs duplicados antes de produzir fragmentos ou chamar provider; cobrir aliases numéricos/zeros à esquerda.

## F11 — medium / P2 — --from mistura ID com quantidade

✅ Confirmado por leitura e revisão independente; execução NOT RUN. Plano com fases 5 e 6 satisfaz o formato, mas `lib/loop.sh:2279` rejeita --from 5 por haver só duas fases. A execução compara --from com ID em `:2291`. Aceite: escolher contrato de IDs e validar consistentemente; testar numeração esparsa.

## Gaps e oportunidades

- Proibir ou definir autocommit/troca de branch do engine. O núcleo assume responsabilidade pelo commit, mas o prompt `lib/loop.sh:1387` não explicita essa fronteira. Mudança inesperada de HEAD precisa ser detectada; não foi demonstrado incidente com engine real.
- Explicitar que tasks já marcadas [x] podem pular gates por desenho: `lib/loop.sh:741`, `:2332`. Isso é confiança em progresso/plano, não validação nova.
- Validar títulos usados como separadores em manifest/histórico: `split_phases:715` usa pipe; títulos com pipe merecem teste. Nenhuma corrupção end-to-end desse caso foi executada.
- Evitar refatoração ampla do núcleo antes de fechar os testes negativos acima.
