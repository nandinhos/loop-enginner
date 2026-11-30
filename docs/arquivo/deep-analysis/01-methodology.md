# Metodologia e limites

Data: 2026-11-21. Base: `67d21fb`, versão 0.6.0, branch `dev`; árvore inicialmente limpa. Ambiente observado: workspace local e fixtures descartáveis em `/tmp`. A existência da branch não comprova ambiente de produção ou autorização para descarte. Inspeção e publicação documental: LOW; ações de recuperação e concorrência avaliadas: HIGH para futura correção.

## Alcance

| Área | Arquivos principais | Responsável pela leitura |
|---|---|---|
| CLI/configuração/instalação | `bin/loop-enginner`, `install-global.sh`, templates e testes | Investigador CLI |
| Documentação/reprodutibilidade | README, CHANGELOG, AGENTS, docs, VERSION, NOTICE, ferramenta de fork | Investigador CLI |
| Núcleo/gates/planos | `lib/loop.sh` e testes | Investigador núcleo |
| Providers/fallback | `adapters/*`, `lib/fallback.sh` e testes | Investigador núcleo |
| Recuperação/supervisor | `lib/recovery.sh`, `lib/supervisor.sh` e testes | Investigador runtime |
| Painel/relatório | `lib/loop-watch.sh`, `lib/report.sh` e testes | Investigador runtime |
| Testes/CI | `tests/*`, `.github/workflows/ci.yml` | Coordenador, com contribuições das três frentes |

Três investigadores foram usados, com reutilização das mesmas sessões para ceticismo e crítica de completude. CLI revisou independentemente núcleo/gates; runtime revisou CLI; coordenador revisou recuperação, observabilidade, evidências e síntese. A síntese foi feita pelo coordenador, sem agente sintetizador separado. O número de processos foi limitado às três vagas disponíveis.

O ceticismo verificou chamadores e guardas, assumindo os candidatos refutados até encontrar evidência. Foram mantidos 18 achados consolidados; o relatório não calcula taxa de confirmação porque candidatos foram agrupados durante a investigação. Não há contagem retrospectiva confiável de hipóteses individuais. A alegação de que fallback sempre perde o log anterior foi refutada por `lib/loop.sh:1698` e permanece registrada na área de observabilidade.

## Evidência e severidade

- OBSERVED: arquivo lido ou resultado executado nesta sessão.
- INFERRED: efeito deduzido da cadeia de código, sem execução do cenário.
- UNKNOWN: comportamento externo ou cenário sem evidência suficiente.
- SUPPORTED: a âncora sustenta o alcance declarado. PARTIALLY_SUPPORTED: existe lacuna explicitada. UNSUPPORTED: não promovido ao roadmap.
- critical: perda de dados/dinheiro ou falha de segurança; high: caminho comum quebrado; medium: borda ou salvaguarda ausente; low: documentação/polimento. F01 é high pelo fluxo de recuperação, com possível perda irreversível de conteúdo; não foi provado incidente real nem comprometimento externo.
- P0: corrigir antes de ampliar uso autônomo; P1: próxima rodada; P2: contrato/bordas/polimento. Severidade e prioridade são dimensões diferentes.

## Limites explícitos

- Auditoria ampla de código e fluxos, sem garantia de exaustividade por linha ou ausência universal de bugs.
- Baseline executada uma vez; não foi rodada matriz de Bash, distribuições, macOS, Git ou ambientes CI remotos.
- Nenhuma engine real foi executada. Compatibilidade atual das flags de AGY/OpenCode/Codex/Claude e imposição real de read-only permanecem UNKNOWN.
- Context7 foi usado para o contrato de paths Git/worktrees; não houve pesquisa de catálogo/preços/modelos.
- Painel é TUI de terminal, não frontend web. Não há browser/Playwright pertinente. Testes `--once` não demonstram teclas, restauração do terminal ou SIGWINCH.
- Parte dos probes de recuperação/concorrência e núcleo foi rejeitada antes de executar pelo gate automático CEH. Não foram reempacotados para contorno. Ações negadas ficaram NOT RUN; evidências estáticas e probes independentes já autorizados foram identificados separadamente.
- A análise não inclui validação de estado remoto, promoção de branch, instalação global atual, benchmark de desempenho ou análise jurídica da licença.
- Não foram alterados scripts, testes, VERSION ou comportamento. Os únicos artefatos da entrega são documentação da auditoria e registro no STATUS/capture.

## Checagem de claims

Fundamentação: PASS, cada achado tem âncora. Contradição: PASS, alegação sobre fallback corrigida após leitura da cópia de log. Enum: PASS por revisão manual dos rótulos permitidos. Independência: PASS, refutação de fallback não eliminou evidência separada de sobrescrita em retries. Conteúdo hostil: NOT RUN, sem ensaio dedicado; fontes foram tratadas como dados. Essas checagens são revisão manual desta entrega, não testes de um classificador automatizado.
