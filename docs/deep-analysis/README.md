# Auditoria do Loop Enginner — 2026-11-21

Base analisada: `67d21fb`, versão 0.6.0, branch local `dev`.
Este é um retrato histórico: para o estado posterior dos achados e evidências,
consulte [EXECUTION.md](../EXECUTION.md).

- [Resumo executivo](00-executive-summary.md): conclusão, prioridades e pontos fortes.
- [Metodologia e limites](01-methodology.md): alcance, revisão e critérios de evidência.
- [Roadmap](roadmap.md): correções sugeridas com critérios verificáveis.
- [Fluxos](flows.md): comportamento ponta a ponta.
- [Perguntas de contrato](questions.md): decisões necessárias para corrigir sem ambiguidade.
- [Evidências](evidence.md): comandos, resultados e probes.
- Áreas: [CLI/configuração](areas/01-cli-config.md), [documentação](areas/02-docs.md), [núcleo/gates](areas/03-core.md), [providers](areas/04-providers.md), [recuperação](areas/05-recovery.md), [painel/relatório](areas/06-observability.md), [testes/CI](areas/07-tests.md).

Para atualizar, repetir a auditoria com a skill `maestro:deep-analysis`, registrar o commit novo, executar a baseline e revisar cada achado contra o código atual. Esta auditoria não implementa correções. Os números de linha referem-se à base acima.
