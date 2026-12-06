# v0.12.0 — Claude e OpenCode no `--isolate`

Plano em formato de fases do Loop Enginner (`## Phase N:` + `- [ ]`), para
rodar em dogfood (runner lacrado, juiz como gate 2, hook auditor). O roteiro
do operador está em `PLANO-v0.12.0.md`. Este texto antes da primeira fase
não chega ao engine: cada fase repete as regras.

## Phase 1: Layout de estado medido do Claude

Regras (sessão nova, releia): siga o `AGENTS.md` (shell estrito,
fail-closed, documentação junto com o código, nada de nome de projeto, de
usuário ou de máquina no código, nos testes ou nos documentos). Teste nunca
chama engine real: mock no PATH (ver `tests/test-isolate-run.sh`). Não
altere gates, formato de fases, prompts do motor nem mensagens de commit do
motor. O juiz (gate 2) bloqueia mudança em arquivo de `tests/` já
consolidado, salvo a autorização desta fase em
`docs/dogfood/AUTHORIZATIONS-v0.12.0.tsv`, e rejeita teste novo
(`tests/test-*.sh`) que passe no código de base. Mudança de comportamento
entra no `CHANGELOG.md`, em `## Não lançado`. **Não edite
`docs/HANDOFF.md`**: quem cuida dele é o operador.

Contexto: o `--isolate` recusa o Claude porque `adapters/claude.sh` não
declara `state_layout` (ver `isolate_provider_measured` em `lib/loop.sh` e
o formato do layout em `lib/isolate.sh`, acima de `_isolate_layout_check`).
Medição com `strace` (2026-12-06, sessões impl e verify reais, Claude Code
2.1.337), escritas bem-sucedidas sob a HOME:
`~/.claude/projects/<projeto>/*.jsonl`, `~/.claude/sessions/*`,
`~/.claude/plugins/store/*` (lock, temporário e rename),
`~/.local/state/claude/locks/*` (fora dos `state_dirs` atuais) e
`~/.claude.json` por temporário na própria HOME seguido de rename. A
credencial é `~/.claude/.credentials.json`, com `.credentials.lock` e
`.hybrid_oauth_refresh.lock` ao lado. Uma sonda real dentro do sandbox com o
layout abaixo concluiu a sessão (arquivo criado, saída 0); a gravação do
`~/.claude.json` foi recusada (somente leitura) e o Claude seguiu sem ela,
que é o comportamento desejado: a sessão não altera a configuração do
usuário.

- [ ] Em `adapters/claude.sh`, `state_dirs` passa a incluir `${XDG_STATE_HOME:-$HOME/.local/state}/claude` nos dois casos (com e sem `CLAUDE_CONFIG_DIR`), e `state_layout` declara, sobre o diretório de configuração em uso (`CLAUDE_CONFIG_DIR` ou `~/.claude`): `cred` para `.credentials.json`; `scratch` para `projects`, `sessions`, `plugins`, `cache`, `statsig`, `todos`, `shell-snapshots`, `session-env`, `history.jsonl`, `.credentials.lock`, `.hybrid_oauth_refresh.lock`, `*.lock` e `*.tmp.*`; e `scratch` para o próprio diretório de estado do Claude sob o state do XDG. Trocar o comentário "sem state_layout" pelo resumo da medição (data, versão, de onde vem cada entrada)
- [ ] Em `tests/test-adapters-state.sh`, as duas linhas `expect claude` passam a exigir também o diretório sob o state do XDG (com `XDG_STATE_HOME` definido e sem ele), sem remover verificação
- [ ] Criar `tests/test-isolate-claude.sh` (com `require_isolation` e mock `claude` no PATH, nos moldes de `tests/test-isolate-run.sh`): um run `--isolate --engine claude` executa a sessão (no código de base é recusado no preflight, é isso que o torna válido para o juiz); dentro do sandbox o mock escreve em `sessions`, `projects` e no diretório de locks sob o state do XDG, e tenta gravar `~/.claude.json` por temporário e rename na HOME; depois do run, nada disso aparece no host, o `~/.claude.json` do host fica igual e a credencial do host fica igual quando o mock não a altera
- [ ] Incluir `test-isolate-claude.sh` na lista de `tests/test-ci-isolation.sh`, sem mudar mais nada nele
- [ ] No caso 8 de `tests/test-isolate-run.sh`, tirar o Claude da lista de providers recusados, mantendo a recusa do OpenCode e todas as verificações do caso

## Phase 2: Layout de estado medido do OpenCode

Regras (sessão nova, releia): siga o `AGENTS.md` (shell estrito,
fail-closed, documentação junto com o código, nada de nome de projeto, de
usuário ou de máquina no código, nos testes ou nos documentos). Teste nunca
chama engine real: mock no PATH. Não altere gates, formato de fases,
prompts do motor nem mensagens de commit do motor. O juiz (gate 2) bloqueia
mudança em arquivo de `tests/` já consolidado, salvo a autorização desta
fase em `docs/dogfood/AUTHORIZATIONS-v0.12.0.tsv`, e rejeita teste novo
(`tests/test-*.sh`) que passe no código de base. Mudança de comportamento
entra no `CHANGELOG.md`, em `## Não lançado`. **Não edite
`docs/HANDOFF.md`**: quem cuida dele é o operador.

Contexto: o `--isolate` recusa o OpenCode porque `adapters/opencode.sh` não
declara `state_layout`. Medição com `strace` (2026-12-06, sessões impl e
verify reais), escritas bem-sucedidas sob a HOME: em
`~/.local/share/opencode`, `opencode.db`, `opencode.db-wal`,
`opencode.db-shm`, `log/opencode.log` e `snapshot/*`; em
`~/.cache/opencode`, `models.json` por temporário (`models.json.*.tmp`) e
rename; em `~/.local/state/opencode`, `locks/*`. A credencial é
`~/.local/share/opencode/auth.json`. Fora dos diretórios do OpenCode, ele
escreve no cache do npm (`~/.npm/_cacache`) e tenta escrever em
`~/.opencode`; numa sonda real dentro do sandbox com o layout abaixo, essas
duas escritas foram recusadas e a sessão concluiu (arquivo criado, saída
0). Os diretórios são os XDG já declarados em `state_dirs`.

- [ ] Em `adapters/opencode.sh`, `state_layout` declara, sobre os diretórios XDG em uso: `cred` para `auth.json` no diretório de dados; `scratch` para `opencode.db*`, `log`, `snapshot`, `storage` e `tool-output` no diretório de dados; `scratch` para `models.json*` no de cache; `scratch` para `locks` no de state. Trocar o comentário "sem state_layout" pelo resumo da medição
- [ ] Criar `tests/test-isolate-opencode.sh` (com `require_isolation` e mock `opencode` no PATH): um run `--isolate --engine opencode` executa a sessão (no código de base é recusado no preflight); dentro do sandbox o mock escreve no banco, no log, em `snapshot`, em `models.json` por temporário e rename, em `locks`, e tenta escrever no cache do npm; depois do run nada disso aparece no host e a credencial do host fica igual quando o mock não a altera
- [ ] Incluir `test-isolate-opencode.sh` na lista de `tests/test-ci-isolation.sh`, sem mudar mais nada nele
- [ ] No caso 8 de `tests/test-isolate-run.sh`, sem provider real sem layout, provar a mesma recusa com uma cópia da árvore do repositório em diretório temporário em que o `state_layout` de um adapter foi removido: a recusa no preflight, a mensagem com o nome do provider, nenhuma chamada ao provider, nenhum commit e nenhuma raiz privada sobrando continuam verificados, inclusive na cadeia de fallback e no run supervisionado

## Phase 3: Documentação dos quatro providers no isolamento

Regras (sessão nova, releia): siga o `AGENTS.md` (documentação junto com o
código, nada de nome de projeto, de usuário ou de máquina nos documentos).
Não altere gates, formato de fases, prompts do motor nem mensagens de commit
do motor. O juiz (gate 2) bloqueia mudança em arquivo de `tests/` já
consolidado. **Não edite `docs/HANDOFF.md`**: quem cuida dele é o operador.

Contexto: com as Phases 1 e 2, os quatro providers declaram layout de
estado medido e rodam sob `--isolate`. O `README.md` e o `docs/STATUS.md`
ainda dizem que Claude e OpenCode são recusados.

- [ ] No `README.md`, nas seções do `--isolate`, registrar que os quatro providers rodam isolados, com o que fica de fora da proteção em cada um conforme as Phases 1 e 2 (a configuração do Claude em `~/.claude.json` não é gravada na sessão; o cache do npm e `~/.opencode` ficam somente leitura para o OpenCode). Remover as frases que dizem que Claude e OpenCode são recusados
- [ ] Em `docs/STATUS.md`, atualizar a linha que diz que Claude e OpenCode não têm layout medido e a linha da tabela do `--isolate`, deixando claro que a prova com provider real é feita pelo operador depois do ciclo
- [ ] Registrar no `CHANGELOG.md`
