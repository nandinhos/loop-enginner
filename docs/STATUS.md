# STATUS — Loop Enginner

Sessão encerrada por solicitação do responsável. A próxima frente é a revisão
do contrato portátil e a preparação de adoção acompanhada em projeto autorizado;
detalhes e sequência no [HANDOFF.md](HANDOFF.md). A investigação do OpenCode /
Context Mode foi adiada e não deve ser retomada automaticamente.

Investigação adiada da integração OpenCode/Context Mode em
[PLANO-CONTEXT-MODE.md](PLANO-CONTEXT-MODE.md): inventário e diagnóstico em
andamento; o servidor Context Mode 2.2.1 indexou e recuperou texto sintético
com Node 24.22.3 em isolamento. Integração global e prova final ainda pendentes.
O candidato 2.2.1 carregou na CLI 1.18.33 em projeto temporário, mas a sessão
não comprovou uso das ferramentas e há nomes duplicados com o hook legado.
O candidato 2.2.1 no OpenCode 1.18.33 executa sob Bun com Node 24.3.0, abaixo
do mínimo 24.15.0 exigido pelo pacote. Por escolha do usuário, o cache específico
foi atualizado para 1.0.169; shell, indexação e busca passaram em fixture.
Uma fase real do Loop com os quatro gates também passou na fixture. Após o
operador alterar o comando global, o MCP foi visto como conectado; uso das
ferramentas globais de indexação e busca ainda não foi comprovado.
Com configuração de projeto usando o mesmo nome, a busca sintética funcionou;
sem ela no mesmo diretório, as ferramentas MCP permaneceram indisponíveis.

Handoff transversal disponível para [varredura e correção de segredos](HANDOFF-VARREDURA-SEGREDOS.md).
Os servidores e projetos ainda não foram varridos por essa iniciativa.

Reconciliação inicial F01–F18 e limites de cobertura estão em
[EXECUTION.md](EXECUTION.md). F12 foi reproduzido e corrigido: provider único
não espera por texto de quota em resposta bem-sucedida; o erro estruturado do
Claude continua detectado. Os itens marcados como parciais exigem evidência
adicional antes de serem considerados concluídos.
F08: a matriz de mocks cobre os quatro providers e o isolamento das opções no
fallback; a divergência de metadado de esforço do Claude foi corrigida.
Testes adicionais passaram para worktree, isolamento entre repositórios e
planos, logs em retomada e configuração com teste vermelho. A retomada também
foi comprovada com OpenCode Go real após corrigir a persistência de modelo.
O clone local do Context Mode foi identificado; seu plugin oficial já lê os
argumentos no parâmetro correto. A fonte versionada da implementação global
distinta `ctx-hook` segue não identificada; detalhes em [EXECUTION.md](EXECUTION.md).

Prova real OpenCode Go em 22/11/2026: uma fase descartável concluída, gates
0–3 aprovados e commit `36297cd`. O plugin global `ctx-hook`, responsável pelo
erro de shell anterior, foi corrigido e testado. O Gate 2 agora registra seu
exit code. Detalhes e limites em [EXECUTION.md](EXECUTION.md).

A árvore após as correções passou em `bash tests/run-tests.sh`
com exit 0 e 20 suítes aprovadas. Confira o Git para o estado atual e consulte
os próximos passos no [ponto de retomada](HANDOFF.md).

Guia para adoção em outros projetos: [checklist e contrato portátil](GUIA-USO-PORTATIL.md).
Em desenvolvimento: descoberta de catalogos sem lista fixa e diagnóstico de
autenticação de Codex/Claude e verificação opcional da combinação no menu ou
com `config --check`.
Seleção de esforço e variantes por provider em integração; níveis suportados
dependem do modelo e não são inferidos a partir da presença da CLI.
O catálogo interativo do OpenCode usa o OpenCode Go, com prova real registrada
em [EXECUTION.md](EXECUTION.md).

Atualizado em 2026-11-22 · Versão: **0.6.0** (`VERSION`) · Branch de trabalho: `dev`

Auditoria em 2026-11-21 sobre `67d21fb`: baseline local com exit 0,
10 suítes passaram e 0 falharam; foram identificados 18 achados, incluindo 4 P0.
A auditoria é histórica; a situação posterior está na reconciliação em
[EXECUTION.md](EXECUTION.md). Ver [relatório original](deep-analysis/README.md).

## Histórico de capacidades e provas anteriores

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
| Fork original | Histórico | O script de sincronização existe; hashes idênticos da lib atual não foram revalidados e o script pode sobrescrever extensões posteriores |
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
