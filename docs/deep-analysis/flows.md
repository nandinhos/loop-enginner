# Mapa de fluxos

“Completo” abaixo significa caminho implementado com cobertura na baseline, não garantia para todas as entradas. Esta ferramenta é CLI/TUI, sem callbacks HTTP.

| Fluxo | Status | Trigger | Chamadas | Callbacks/hooks | Estado | Eventos/evidência |
|---|---|---|---|---|---|---|
| Install convencional | ✅ completo no escopo testado | install | resolver Git, copiar exemplos, manifest, exclude | nenhum | .loop-enginner e info/exclude | `tests/test-install.sh` PASS |
| Install em worktree | 🔴 flawed | install em linked worktree | mesmo caminho administrativo | nenhum | runtime não ignorado | F09; probe mostrou ?? .loop-enginner/ |
| Config/run | 🔴 flawed | config e run | serializar, source, escolher provider | run_start | config.env, session/run TSV | F06/F07/F08/F17 |
| Execução por fase | 🔴 flawed | run | preflight, split, impl, gates, commit | phase_start, gate_fail, phase_done | progress, session/run/history | F03/F04; probes de falso sucesso |
| Correção após gate vermelho | 🟡 parcial | gate falha | causa/lição, prompt novo, sessão nova | cycle_start, gate_fail | failed ou próxima tentativa | baseline adapters/recovery; negativos Gate 3 ausentes |
| Fallback em cadeia | ✅ completo no escopo testado | falha elegível | guardar log, avançar provider, mesmo prompt | provider_fallback | provider/índice sticky e histórico | `tests/test-fallback.sh` PASS; compatibilidade real UNKNOWN |
| Quota em provider único | 🔴 flawed | texto de quota | detector, espera, repetição | limit_wait | waiting e contador | F12; falta guarda de sucesso Codex/Claude |
| Resume sujo | 🔴 flawed | resume ou retry | lock, sessão, HEAD, arquivo de recuperação, restauração/remoção | retomada e lições | session e recovery | F01/F02; consequência destrutiva não executada |
| Pause | ✅ completo no escopo testado | comando/tecla p | pedido, fronteira de fase/ciclo | run_paused | paused e pedido removido | baseline recovery/supervisor PASS; tecla real não provada |
| Supervisor | 🟡 parcial | run padrão/supervise | monitoring, child, detectar falha/stall, resume limitado | supervisor_retry/exhausted | recovery.tsv, history | F13; limites/config por arquivo precisam contrato |
| Watch | 🟡 parcial | watch/--dashboard | TSV/live/history/log/ps, frame | tecla p solicita pausa | leitura e pedido de pausa | F14/F15; PTY não testado |
| Report | 🔴 flawed | fim ou report | TSV/histórico/logs/Git, Markdown e terminal | nenhum | report.md | F15/F16; tokens do caso simples cobertos |
| Uninstall | 🟡 parcial | uninstall | validar manifest, remover gerenciados/runtime, exclude | nenhum | preservação nominal do usuário | caminho normal PASS; traversal condicionado F05 |

A correção dos fluxos deve preservar runtime isolado, sessões novas, providers mockados nos testes, fail-closed e publicação factual do estado.
