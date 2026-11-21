# Roadmap de correções

A suíte verde comprova caminhos já cobertos. Os P0 impedem recomendar autonomia irrestrita: aceitação de fase precisa ser factual e recuperação precisa preservar trabalho antes de descartá-lo. Este documento propõe correções; nada aqui foi implementado.

Esforço relativo: S = localizado; M = alguns caminhos e testes; L = mudança de contrato persistido; XL = transversal. Estimativas são INFERRED, não compromisso de prazo. Nenhuma correção requer novo framework.

## P0 — Antes de ampliar uso autônomo

| ID | Item | Severidade | Esforço | Por que / aceite |
|---|---|---|---|---|
| F01 | Backup integral e fronteira de autoria na recuperação | high | L | Retomada pode remover conteúdo que não consegue restaurar integralmente. Provar round-trip de texto longo/binário e abortar diante de proveniência desconhecida ou falha de backup |
| F02 | Aquisição exclusiva do lock | high | M | Dois escritores podem executar Git/limpeza simultaneamente. Teste sincronizado deve permitir exatamente um dono |
| F03 | Propagar erro de commit | high | S | Hook rejeitado ainda gera finished. Commit falho deve bloquear done/progress e preservar a árvore para diagnóstico |
| F04 | Validar término e conjunto de tarefas do Gate 3 | high | M | Verificação incompleta ou processo falho pode aprovar fase. Exigir sucesso e IDs únicos exatamente 1..N |

## P1 — Próxima rodada

| ID | Item | Área | Severidade | Esforço | Por que / aceite |
|---|---|---|---|---|---|
| F05 | Conter paths do manifest | CLI | medium | S | Manifest malformado pode remover arquivo externo. Rejeitar traversal e escapes antes de remover |
| F06 | Serializar config literalmente | CLI | high | M | Aspas/variáveis alteram comando legítimo. Provar round-trip literal e escrita atômica |
| F07 | Preservar campos e defaults por provider | CLI | medium | M | Reconfigurar esforço pode remover Gate 2/cadeia. Atualizar somente opções informadas |
| F08 | Aplicar modelo/esforço de fato | Providers | medium | M | Invocação pode divergir da seleção/metadata. Matriz dos quatro mocks |
| F09 | Corrigir paths Git/worktrees | Instalação | high | M | Install afirma sucesso com runtime não ignorado. Testar árvore limpa e propriedade do exclude compartilhado |
| F10 | Rejeitar fase duplicada | Núcleo | medium | S | Plano inválido omite conteúdo silenciosamente. Reprovar antes de chamar provider |
| F12 | Exigir falha antes de reagir a quota | Providers | medium | S | Texto de sucesso pode causar espera/reexecução. Cobrir provider único |
| F13 | Proteger estado do supervisor | Recuperação | medium | M | Invocação recusada pode sobrescrever estado ativo. Testar segundo supervisor |
| F14 | Vincular saúde ao run/repo alvo | Painel | medium | M | Processo de outro repo pode mascarar falha local. Teste multi-repo |
| F15 | Identificar plano/run no histórico | Observabilidade | medium | L | Novo plano pode herdar commit/conclusão antiga. Migração compatível ou invalidação explícita |
| F16 | Preservar logs por tentativa e delimitar consumo | Relatório | medium | L | Retries sobrescrevem logs e filtro reutiliza antigos. Agregar por identidade verificável |
| F17 | Tornar teste de config hermético | Testes | medium | S | Sucesso aparente pode ocultar run falho/dependência do host. Mock completo, exit e estado obrigatórios |

## P2 — Contratos e polimento

| ID | Item | Severidade | Esforço | Por que |
|---|---|---|---|---|
| F11 | Alinhar --from com contrato de IDs | medium | S | IDs esparsos aceitos pelo parser são recusados pelo seletor |
| F18 | Alinhar handoff/status/roadmap/changelog/templates | low | S | Estado e provas históricas ambíguos induzem continuação errada |

## Ganhos rápidos candidatos a menos de uma hora

Estimativa de tempo não validada; cada item continua exigindo teste apropriado.

| Item | Origem | Esforço | Resultado esperado |
|---|---|---|---|
| Guardas explícitas em commit_phase | F03 | S | Falha não pode terminar como sucesso |
| Rejeição de IDs duplicados | F10 | S | Nenhuma fase sobrescrita silenciosamente |
| Atualizar headings e baseline documental | F18 | S | Handoff e releases coerentes |
| Remover tolerância irrestrita no positivo de config | F17 | S | Teste positivo falha quando run falha |

## Gaps fora da contagem dos 18 achados

1. Contrato de config.env para controles do supervisor (pai não recebe source do filho), esforço M.
2. Proibição/detecção de autocommit e troca de branch pelo engine, esforço M.
3. PTY interativo e asserção real de altura; não exigir Playwright para TUI, esforço M.
4. Matriz manual autorizada de compatibilidade/read-only dos providers, esforço M.
5. Sistemas/versões mínimas suportados, documentação e matriz CI, esforço M.
6. Escaping de Markdown/controle de terminal e formatos de títulos, esforço M.

Detalhes e limites constam nas [áreas](README.md). Refutação sobre perda automática de todo log de fallback foi excluída das prioridades.
