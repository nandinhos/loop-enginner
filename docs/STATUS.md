# STATUS — Loop Enginner

Handoff transversal disponível para [varredura e correção de segredos](HANDOFF-VARREDURA-SEGREDOS.md).
Os servidores e projetos ainda não foram varridos por essa iniciativa.

Reconciliação inicial F01–F18 e limites de cobertura estão em
[EXECUTION.md](EXECUTION.md). F12 foi reproduzido e corrigido: provider único
não espera por texto de quota em resposta bem-sucedida; o erro estruturado do
Claude continua detectado. Os itens marcados como parciais exigem evidência
adicional antes de serem considerados concluídos.
F08: a matriz de mocks cobre os quatro providers e o isolamento das opções no
fallback; a divergência de metadado de esforço do Claude foi corrigida.

Prova real OpenCode Go em 22/11/2026: uma fase descartável concluída, gates
0–3 aprovados e commit `36297cd`. O plugin global `ctx-hook`, responsável pelo
erro de shell anterior, foi corrigido e testado. O Gate 2 agora registra seu
exit code. Detalhes e limites em [EXECUTION.md](EXECUTION.md).

A árvore de trabalho baseada em `49da058` passou em `bash tests/run-tests.sh`
com exit 0 e 17 suítes aprovadas. Confira o Git para o estado atual e consulte
os próximos passos no [ponto de retomada](HANDOFF.md).

Guia para adoção em outros projetos: [checklist e contrato portátil](GUIA-USO-PORTATIL.md).
Em desenvolvimento: descoberta de catalogos sem lista fixa e diagnóstico de
autenticação de Codex/Claude e verificação opcional da combinação no menu ou
com `config --check`.
Seleção de esforço e variantes por provider em integração; níveis suportados
dependem do modelo e não são inferidos a partir da presença da CLI.
O catálogo interativo do OpenCode usa o OpenCode Go, com prova real registrada
em [EXECUTION.md](EXECUTION.md).

Atualizado em 2026-11-19 · Versão: **0.6.0** (`VERSION`) · Branches: `main` / `dev`

Auditoria em 2026-11-21 sobre `67d21fb`: baseline local com exit 0,
10 suítes passaram e 0 falharam; 18 achados abertos, incluindo 4 P0.
Não houve correção de comportamento. Ver [relatório e limites](deep-analysis/README.md)
e [prioridades](deep-analysis/roadmap.md). Os registros históricos abaixo não
substituem essa avaliação dos caminhos de falha.

## Feito e provado (evidência: `bash tests/run-tests.sh` → 10/10)

| Área | Estado | Prova |
|---|---|---|
| Núcleo `lib/loop.sh` (fork agnóstico) | ✅ | `tests/test-loop-mock.sh`: run mock gera commit por fase |
| Adapter Antigravity (`agy`) | ✅ | `tests/test-adapter-agy.sh` + run real validado pelo usuário em `/tmp/loop-enginner-demo` (2 fases, commits `b21898d`, `fb48416`, `606c78e`, `ea12835`) |
| Adapter OpenCode (`opencode`) | ✅ | `tests/test-adapter-opencode.sh` (impl + verify read-only + batch + doctor/status) |
| Cadeia de fallback configurável (`lib/fallback.sh`) | ✅ | `tests/test-fallback.sh` (troca por quota, guarda `exit 0`, vigia por provider, `auto` e fail-closed) |
| Painel dividido, enquadramento responsivo e barras nos gates | ✅ | `tests/test-watch-gates.sh`: W=120, W=100, W=96, W=80, W=140x41 e `--once` |
| Debug Sistemático, `resume`, lock e `pause` (`lib/recovery.sh`) | ✅ | `tests/test-recovery-pause.sh`: limpeza segura restrita à fase incompleta, fail-closed externo, `run.lock`, pausa graciosa e `SIGTERM` |
| Supervisor ativo + Relatório pós-conclusão (`lib/supervisor.sh`, `lib/report.sh`) | ✅ | `tests/test-supervisor-report.sh`: até 3 retomadas, trava silenciosa, `recovery_required`, respeito a pausa e relatório `.md`/terminal com tokens factuais |
| Configuração prévia, modelos/esforço e `config.env` (`bin/loop-enginner config`) | ✅ | `tests/test-config.sh`: geração de config.env, status, run com flags de modelo/esforço e preservação no uninstall |
| CLI install/uninstall reversível | ✅ | `tests/test-install.sh`: árvore limpa antes/depois |
| CLI completa (`install`/`uninstall`/`config`/`new`/`run`/`resume`/`pause`/`supervise`/`report`/`watch`/`status`/`doctor`) | ✅ | `doctor`, `status`, `version`, `config` e `run --help` executados |
| Sintaxe + shellcheck + desacoplamento | ✅ | `tests/test-syntax.sh` (grep anti-resíduo em `lib/` e `adapters/`) |
| Fork reproduzível | ✅ | `tools/fork-from-upstream.py` regerou a lib com hashes idênticos |
| Install global (symlink) | ✅ provado em prefixo descartável | `PREFIX=/tmp/le-prefix ./install-global.sh` + doctor + `--uninstall` |
| Repositório remoto (GitHub) | ✅ | `https://github.com/nandinhos/loop-enginner` (público, `main` e `dev`) |

## Não provado / não feito

- **Run real completo** com `codex`/`claude` e validação em vivo do painel/supervisor v0.5.0: não comprovados pela prova descartável de OpenCode Go.
- **Install global nesta máquina:** o symlink em `~/.local/bin` ainda não foi criado (`./install-global.sh` após revisão final).

## Decisões fechadas (não reabrir sem o humano)

1. Núcleo = **fork completo** no repo (não depende de instalação externa).
2. Instalação em projeto = **clone global + install reversível** por
   manifest; nada copiado para dentro do projeto-alvo além de exemplos.
3. Engines atuais = **`codex|claude|agy|opencode`** (com seam em `adapters/*.sh`).
4. Nome/pasta = **`loop-enginner`** (grafia do dono); o banner visual
   continua “Loop Engineer”.
