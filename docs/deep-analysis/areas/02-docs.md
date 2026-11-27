# Documentação e reprodutibilidade

README, handoff, status e changelog documentam a evolução e as restrições do projeto. Há divergências internas que dificultam escolher a próxima tarefa e distinguir evidência histórica de prova atual.

## F18 — low / P2 — Estado documental inconsistente

✅ Confirmado por leitura.

| Âncora | Inconsistência | Ajuste recomendado |
|---|---|---|
| `AGENTS.md:10` | Baseline descrita como 3 suítes; runner atual executou 10 | Atualizar número ou evitar número fixo |
| `docs/HANDOFF.md:42` | Próxima tarefa ainda é Fase A, já marcada como concluída nas seções seguintes | Reescrever próximo trabalho a partir dos achados atuais |
| `docs/ROADMAP.md:14` | Faixa v0.2–v0.4 contém v0.5; omite pacote v0.6 | Separar concluído/futuro e alinhar versões |
| `CHANGELOG.md:26` | Conteúdo Fase B/v0.5 aparece sob v0.6 sem heading próprio | Restaurar seção v0.5 |
| `templates/config.env.example:3` | Orienta só export/wrapper, sem explicar persistência config.env recém-adicionada | Documentar cópia/geração, precedência e escopo |
| `lib/loop-watch.sh:8` e `:1425` | “Leitor puro” conflita com tecla p escrevendo pedido de pausa | Registrar exceção deliberada |
| `docs/STATUS.md:20`, `tools/fork-from-upstream.py:140` | Prova histórica de hashes idênticos não foi renovada para lib evoluída | Identificar commit/fontes/hashes da evidência original; não presumir reprodução atual |

A ferramenta de fork sobrescreve os dois scripts canônicos e aplica transformações de origem; não representa todas as extensões atuais por si só. Não foi executada nesta auditoria, conforme a regra de preservar a lib. Não afirmamos que “o fork atual foi reproduzido” nem que é impossível reproduzi-lo: falta snapshot upstream pinado e comparação atual.

## Gaps

- Evidências históricas de run real, remoto e instalação global não foram revalidadas. Devem manter data/versão e não ser tratadas como prova do runtime atual.
- Read-only de providers está documentado como comportamento; mocks comprovam argumentos construídos, não isolamento efetivo da CLI externa.
- README/STATUS descrevem limpeza restrita e preservação externa de forma mais ampla que as guardas observadas; ver F01.
- Oportunidade: índice enxuto de contratos (estado TSV, adapter, plano e hooks), com exemplos e compatibilidade mínima de Bash/ferramentas. Preservar organização existente, sem exigir nova hierarquia documental extensa.
