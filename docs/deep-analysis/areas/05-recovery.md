# Recuperação, concorrência e supervisor

Sessões TSV, HEAD-base, pausa e limites de retomada existem e têm testes. O supervisor usa --resume automaticamente; por isso falhas de descarte e concorrência têm prioridade elevada.

## F01 — high / P0 — Arquivamento incompleto antes de descarte e autoria não demonstrada

✅ Confirmado por leitura do investigador e coordenador. Manifestação em runtime INFERRED; probe destrutivo NOT RUN por gate.

`lib/recovery.sh:163` salva diff de rastreados e somente primeiras 80 linhas de cada untracked em `:182`. Depois `:265`–`:282` restaura rastreados e remove os untracked elegíveis. Um arquivo novo com mais de 80 linhas não tem cópia integral; `git diff HEAD` não inclui untracked e, sem --binary em `:170`, não garante restauração de mudanças binárias.

A guarda de HEAD em `:250` detecta commits externos, mas não autoria de edições manuais posteriores à falha sem novo commit. A lista de untracked anterior em `:119` protege os nomes anteriores, não novas edições manuais. Não existe snapshot de autoria/conteúdo que permita distinguir esses casos antes do checkout/remove. Isso limita a promessa de limpeza “restrita à fase”.

Aceite: backup integral, restaurável e validado antes de descartar; falhar se arquivamento falhar; tratar conteúdo binário, links e nomes especiais; distinguir ou exigir decisão explícita para alterações de proveniência desconhecida. Testar arquivo >80 linhas e edição manual após falha com HEAD igual. Não foi constatada perda real no repositório do usuário.

## F02 — high / P0 — Aquisição do lock não é exclusiva

✅ Confirmado por leitura e revisão do coordenador. Cenário concorrente INFERRED; teste simultâneo NOT RUN.

`lib/recovery.sh:43` verifica arquivo/PID e depois `:58`–`:61` grava temporário e usa mv -f. Duas instâncias podem passar a verificação antes da gravação e ambas obter LOCK_HELD. A escrita final atômica não torna aquisição exclusiva. Caller `lib/loop.sh:637` depende dessa função. O teste existente cobre PID vivo já registrado, não contenção simultânea.

Aceite: aquisição exclusiva atômica com primitivas locais existentes, identidade de dono consistente e teste de disputa sincronizada; exatamente um run pode entrar na região protegida.

## F13 — medium / P1 — Supervisor modifica estado antes do lock

✅ Confirmado por leitura e revisão do coordenador; interleaving não executado. `lib/supervisor.sh:172` grava monitoring antes de iniciar o filho em `:182`, onde o lock será adquirido. Segundo supervisor pode modificar recovery.tsv do primeiro e restaurar snapshot antigo em `:254` após falhar por lock.

Aceite: proteger também estado do supervisor e testar duas invocações concorrentes; tentativa recusada não altera observabilidade do run ativo.

## Gaps e oportunidades

- Configuração do supervisor só no config.env é lida pelo filho, após o pai capturar opções: ver área CLI. Definir e testar o escopo, incluindo SUPERVISE=off e MAX_RECOVERIES.
- Testar falha de backup, lock órfão/PID reutilizado, snapshot ausente, binários e nomes especiais.
- Terminação com descendentes resistentes a TERM não foi provada. O stall escala a KILL em `lib/supervisor.sh:217`; handler de sinal em `:141` só manda TERM, mas o core também limpa filhos. Mantido UNKNOWN, sem afirmar bug confirmado.
