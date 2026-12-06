# v0.10.6 — Pendências pequenas da v0.10.5

Plano em formato de fases do Loop Enginner (`## Phase N:` + `- [ ]`), para
rodar em dogfood (runner lacrado, juiz como gate 2, hook auditor). O roteiro
do operador está em `PLANO-v0.10.6.md`. Este texto antes da primeira fase
não chega ao engine: cada fase repete as regras.

## Phase 1: Daemons de teste em outro namespace de rede não sobrevivem à suíte

Regras (sessão nova, releia): siga o `AGENTS.md` (shell estrito,
fail-closed, nada de nome de projeto, de usuário ou de máquina no código,
nos testes ou nos documentos). Teste nunca chama engine real. Não altere
gates, formato de fases, prompts do motor nem mensagens de commit do motor.
O juiz (gate 2) bloqueia mudança em arquivo de `tests/` já consolidado,
salvo a autorização desta fase em `docs/dogfood/AUTHORIZATIONS-v0.10.6.tsv`.
Mudança de comportamento entra no `CHANGELOG.md`, em `## Não lançado`.
**Não edite `docs/HANDOFF.md`**: quem cuida dele é o operador.

Contexto: no CI (GitHub Actions), o runner encerra três processos `python3`
órfãos ao fim do job, nos runs da v0.10.4 e da v0.10.5. São três os daemons
que as suítes sobem em outro namespace de rede com `bwrap --die-with-parent
--unshare-net …`: um em `tests/test-isolate-alias.sh` e dois em
`tests/test-isolate-sockets.sh`. A limpeza mata o pid do `bwrap` e confia no
`--die-with-parent`; no CI o `python3` de dentro sobrevive. Na máquina local
o defeito não aparece, então esta fase não cria teste novo (não há teste
vermelho no base). A prova final é o log do próximo CI sem as linhas
`Terminate orphan process`, conferida pelo operador.

- [ ] Nas limpezas de `tests/test-isolate-alias.sh` e `tests/test-isolate-sockets.sh`, além de matar os pids guardados, encerrar todo processo cujo comando contenha o diretório temporário exclusivo da suíte (`pkill -f --` sobre esse caminho, primeiro `TERM` e, se sobrar, `KILL`), antes de apagar o diretório. Nunca um padrão genérico que possa casar processos de fora da suíte
- [ ] Ao fim do caminho de sucesso de cada uma das duas suítes, conferir que nenhum processo com o diretório da suíte no comando continua vivo depois da limpeza dos daemons, falhando com mensagem clara se continuar
- [ ] Registrar no `CHANGELOG.md` a limpeza dos daemons e por quê

## Phase 2: Menu do `config` distingue login não verificável

Regras (sessão nova, releia): siga o `AGENTS.md` (shell estrito,
fail-closed, documentação junto com o código, nada de nome de projeto, de
usuário ou de máquina no código, nos testes ou nos documentos). Teste nunca
chama engine real: engines falsas no PATH. Não altere gates, formato de
fases, prompts do motor nem mensagens de commit do motor. O juiz (gate 2)
bloqueia mudança em arquivo de `tests/` já consolidado, salvo a autorização
desta fase em `docs/dogfood/AUTHORIZATIONS-v0.10.6.tsv`. Mudança de
comportamento entra no `CHANGELOG.md`, em `## Não lançado`, e no
`README.md` (seção do `config`). **Não edite `docs/HANDOFF.md`**: quem cuida
dele é o operador.

Contexto: no passo `[1/5]` do `loop-enginner config` (função
`config_engine_menu` em `bin/loop-enginner`), uma engine instalada cujo
adapter não tem consulta de login (`adapter_<nome>_auth_args` ausente, hoje
AGY e OpenCode) aparece como `login não confirmado`, o mesmo texto de quem
tem consulta e falhou. Para o operador, parece que o login está quebrado.

- [ ] Em `config_engine_menu`, engine instalada sem `adapter_<nome>_auth_args` mostra `login não verificável`; `login confirmado` e `login não confirmado` ficam só para quem tem consulta. As colunas continuam alinhadas com `pad_v`. O `doctor` não muda
- [ ] Em `tests/test-config-wizard.sh`, a linha da engine sem consulta de login passa a exigir `login não verificável`, e continua exigindo `login não confirmado` para a engine com consulta que falha; em `tests/test-cli-provider-facts.sh` (caso 5), só a expressão das linhas de engine do menu muda para aceitar os três estados, sem remover verificação
- [ ] Atualizar a seção do `config` no `README.md` e o `CHANGELOG.md`

## Phase 3: Relatório mantém os gates de fase concluída antes de um resume

Regras (sessão nova, releia): siga o `AGENTS.md` (shell estrito,
fail-closed, documentação junto com o código, nada de nome de projeto, de
usuário ou de máquina no código, nos testes ou nos documentos). Teste nunca
chama engine real: mock no PATH (ver `tests/test-recovery-pause.sh`). Não
altere gates, formato de fases, prompts do motor nem mensagens de commit do
motor. O juiz (gate 2) bloqueia mudança em arquivo de `tests/` já
consolidado e rejeita teste novo (`tests/test-*.sh`) que passe no código de
base. Mudança de comportamento entra no `CHANGELOG.md`, em `## Não
lançado`. **Não edite `docs/HANDOFF.md`**: quem cuida dele é o operador.

Contexto: no dogfood da v0.10.5, o run pausou ao fim da Phase 1 e o
`resume` concluiu as Phases 2 e 3. No relatório final, a Phase 1 apareceu
com `G0· G1· G2· G3·` em vez de `G0✓ G1✓ G2✓ G3✓`. Na inicialização do
estado em `lib/loop.sh` (laço sobre `manifest_entries`), toda fase recebe
`PH_GATES` igual a `pending pending pending pending`, inclusive a já
concluída, e o `run.tsv` é reescrito: os gates gravados pelo run anterior
se perdem. As linhas `PHASE` do `run.tsv` guardam os gates (função que
grava o estado, por volta de `printf 'PHASE\t…'`).

- [ ] Antes de reescrever o estado, ler os gates das linhas `PHASE` do `run.tsv` anterior e, para fase já concluída (`prior_done`) com o mesmo número e o mesmo título, manter esses gates. Sem registro anterior compatível, manter `pending`: nunca inventar `pass`
- [ ] Criar `tests/test-report-resume.sh` com mock no PATH: run de 2 fases pausado ao fim da Phase 1 (pedido de pausa, como em `tests/test-recovery-pause.sh`), depois `resume`; o `run.tsv` final e o `report.md` mostram os gates da Phase 1 como `pass` / `G0✓ G1✓ G2✓ G3✓`. No código de base a Phase 1 sai `pending` (é isso que o torna válido para o juiz). Incluir também o caso sem `run.tsv` anterior (fase marcada concluída sem registro): os gates ficam `pending`
- [ ] Registrar no `CHANGELOG.md` e na linha do `docs/STATUS.md` que trata de relatório
