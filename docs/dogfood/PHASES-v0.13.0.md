# v0.13.0 — Deriva do layout de estado

Plano em formato de fases do Loop Enginner (`## Phase N:` + `- [ ]`), para
rodar em dogfood (runner lacrado, juiz como gate 2, hook auditor). O roteiro
do operador está em `PLANO-v0.13.0.md`. Este texto antes da primeira fase
não chega ao engine: cada fase repete as regras.

## Phase 1: Versão verificada do layout e aviso de deriva

Regras (sessão nova, releia): siga o `AGENTS.md` (shell estrito,
fail-closed, documentação junto com o código, nada de nome de projeto, de
usuário ou de máquina no código, nos testes ou nos documentos). Teste nunca
chama engine real: mock no PATH (ver `tests/test-cli-provider-facts.sh` e
`tests/test-isolate-run.sh`). Não altere gates, formato de fases, prompts do
motor nem mensagens de commit do motor. O juiz (gate 2) bloqueia mudança em
arquivo de `tests/` já consolidado, salvo a autorização desta fase em
`docs/dogfood/AUTHORIZATIONS-v0.13.0.tsv`, e rejeita teste novo
(`tests/test-*.sh`) que passe no código de base. Mudança de comportamento
entra no `CHANGELOG.md`, em `## Não lançado`, e no `README.md` e no
`docs/STATUS.md` no mesmo commit. **Não edite `docs/HANDOFF.md`**: quem
cuida dele é o operador.

Contexto: o `state_layout` de cada adapter vale para a versão do provider
em que foi verificado, e nada registra essa versão. Medição de 2026-12-07:
run real `--isolate` (sessões impl e verify, gate 2, tarefa feita pelo
terminal) sob `strace -ff`. Os quatro concluíram. Dentro dos diretórios de
estado houve zero escritas recusadas em AGY, Claude e OpenCode. No Codex,
ele tenta apagar snapshots antigos em `~/.codex/shell_snapshots`, entrada
existente que o layout não declara e que fica somente leitura no sandbox.
Versões medidas: codex 0.172.0, agy 1.5.25, claude 2.1.337, opencode 1.18.33.
O Claude instalou quatro versões em cinco dias, então o aviso de versão é
informativo e nunca reprova. Medido com `strace`: `--version` não grava sob
a HOME em agy, claude e opencode; o codex grava só em `~/.codex/tmp`, como
no `codex login status` que o `doctor` já chama. O `run` não lê versão:
executar o provider fora do sandbox no preflight rodaria o corpo dos mocks
das suítes de isolamento no host. Quando uma escrita recusada derruba a
sessão, o fim do log traz `Read-only file system (os error 30)` (Codex),
`EROFS: read-only file system` (Claude) ou `Read-only file system: '…'`
(AGY); o OpenCode não emite sinal.

- [ ] Em cada um dos quatro adapters, a chave de metadado `layout_version` devolve a versão em que o layout foi verificado (`0.172.0`, `1.5.25`, `2.1.337`, `1.18.33`). Em `adapters/codex.sh`, `shell_snapshots` entra na lista `scratch`. Nos comentários de layout, citar a medição de 2026-12-07 (data, método e o que achou), sem repetir a versão em prosa
- [ ] Criar `lib/provider-version.sh`, carregado pela CLI, com `provider_version_parse` (primeira sequência `N.N[.N...]` da primeira linha do texto recebido; vazio se não houver) e `provider_version_installed BIN` (roda `BIN --version` em sessão nova, com `timeout -k 2 10` e entrada fechada, como `doctor_auth_check`; imprime a versão ou nada, sem falhar)
- [ ] No `doctor`, depois das linhas de autenticação, uma linha por provider com binário no PATH (mesma resolução de `cli_bin`): `ok      P: versao V, layout verificado nesta versao`; `--      P: versao V, layout verificado em L (meça: tools/measure-layout.sh P)`; `--      P: versao V, layout sem versao verificada` (adapter sem a chave, que devolve `—`); `--      P: versao nao lida`. Nenhuma dessas linhas reprova o `doctor`
- [ ] Em `lib/loop.sh`, no ramo do laço de fases que trata o gate 0 vermelho (logo depois de `fail "Gate 0 vermelho"`; nunca dentro de `gate0_engine_finished`, função de gate cujo corpo o juiz exige idêntico ao da base), quando o gate 0 reprova sob `--isolate` e as últimas 40 linhas do log da sessão contêm, sem diferenciar maiúsculas, `read-only file system`, `EROFS` ou `os error 30`, emitir um `warn`: `Isolamento: a sessao de 'P' parou com escrita recusada pelo sandbox; o layout de estado pode estar desatualizado: rode tools/measure-layout.sh P`, onde P é o provider que rodou a sessão (`${ACTIVE_PROVIDER:-$ENGINE}`, como em `run_engine`). Sem mudar o veredito, o `GATE_CAUSE`, o estado do gate, os ciclos de correção nem os eventos do hook. Sem `--isolate`, nada muda
- [ ] Criar `tests/test-provider-version.sh`: `provider_version_parse` com as quatro saídas reais (`codex-cli 0.172.0`, `1.5.25`, `2.1.337 (Claude Code)`, `1.18.33`), texto sem versão e versão só na segunda linha (vazio); o `layout_version` dos quatro adapters é reconhecido por inteiro por `provider_version_parse`; o layout do Codex declara `shell_snapshots` como `scratch`; o `doctor` numa cópia da árvore (`bin`, `lib`, `adapters`) em diretório temporário, com `layout_version` ajustado na cópia e mocks no PATH que imprimem a versão, cobre igual, diferente, adapter sem `layout_version`, mock que dorme além do limite (versão não lida, `doctor` termina em menos de 20 s) e mock que imprime texto sem versão; o `doctor` sai 0 em todos os casos. No código de base nada disso existe (é isso que o torna válido para o juiz)
- [ ] Criar `tests/test-isolate-drift-hint.sh` (com `require_isolation`, nos moldes de `tests/test-isolate-run.sh`): run `--isolate --engine codex` com mock que imprime `Error: failed to initialize in-process app-server client: Read-only file system (os error 30)` e sai 1 mostra o aviso com o nome do provider e da ferramenta, e o gate 0 continua reprovando como antes; o mesmo mock sem `--isolate` não mostra o aviso; com `--isolate`, o sinal seguido de mais de 40 linhas antes da saída não mostra o aviso
- [ ] Incluir `lib/provider-version.sh` nas listas de `bash -n`, `shellcheck` e desacoplamento de `tests/test-syntax.sh`, e `test-isolate-drift-hint.sh` na lista de `tests/test-ci-isolation.sh`, sem mudar mais nada neles
- [ ] No `README.md`, nas seções do `--isolate`: a versão verificada fica em `layout_version` no adapter; o `doctor` compara com a instalada; o aviso do gate 0 e o fato de o OpenCode não emitir o sinal. No `docs/STATUS.md`, trocar a linha de "Não provado" sobre as versões medidas por essas proteções. Registrar no `CHANGELOG.md`

## Phase 2: Ferramenta de medição do layout

Regras (sessão nova, releia): siga o `AGENTS.md` (shell estrito,
fail-closed, documentação junto com o código, nada de nome de projeto, de
usuário ou de máquina no código, nos testes ou nos documentos). Teste nunca
chama engine real: mock no PATH. Não altere gates, formato de fases,
prompts do motor nem mensagens de commit do motor. O juiz (gate 2) bloqueia
mudança em arquivo de `tests/` já consolidado (inclusive os criados na
Phase 1) e rejeita teste novo (`tests/test-*.sh`) que passe no código de
base. Mudança de comportamento entra no `CHANGELOG.md`, em
`## Não lançado`, e no `README.md` e no `docs/STATUS.md` no mesmo commit.
**Não edite `docs/HANDOFF.md`**: quem cuida dele é o operador.

Contexto: o protótipo do operador provou a medição: o run real do loop sob
`strace -ff` (um arquivo por processo) não tem chamadas partidas; com `-f`
num arquivo só, o trace do AGY teve 15 mil linhas `<unfinished ...>`. O
custo do `strace` é alto (o run do Codex foi de 44 s para 9 min): com
`--seccomp-bpf`, `tests/test-isolate-claude.sh` caiu de 318 s para 46 s sob
`strace -ff`, com a mesma recusa encontrada. Só escrita recusada dentro dos diretórios de
estado é acionável pelo layout. As recusas fora deles vêm do ambiente do
usuário (shell, hooks, outros projetos) e trazem o nome da máquina e do
usuário: nunca vão para o repo e saem mascaradas. Linhas reais do `strace`
6.8 com `-ff` (sem pid na frente); as duas últimas não são escrita:

```
openat(AT_FDCWD, "/h/.codex/shell_snapshots/a.sh", O_WRONLY|O_CREAT|O_TRUNC|O_CLOEXEC, 0644) = -1 EROFS (Read-only file system)
unlink("/h/.codex/shell_snapshots/b.sh") = -1 EROFS (Read-only file system)
mkdir("/h/.claude.json.lock", 0777) = -1 EROFS (Read-only file system)
unlinkat(AT_FDCWD, "/h/.npm/_cacache/tmp/38d4f87b-32b4-4fa2-93f1-771e987b0cf8", 0) = -1 EROFS (Read-only file system)
access("/h/.opencode", W_OK) = -1 EROFS (Read-only file system)
openat(AT_FDCWD, "/h/.local/bin/env", O_RDONLY|O_CLOEXEC) = -1 EACCES (Permission denied)
```

- [ ] Criar `tools/measure-layout.sh PROVIDER` (consome cota; uso manual do operador): aceita só nome de letras minúsculas com `adapters/PROVIDER.sh` existente; exige `strace` (verificado primeiro) e isolamento (`isolate_check`), recusando com o motivo; cria repo descartável em diretório temporário privado (umask 077), com commit de base e um `PHASES.md` de uma task feita pelo terminal (`printf 'ola\n' > ola.txt` pela ferramenta de shell); roda `loop-enginner install` e `bin/loop-enginner run --isolate --no-supervise --engine PROVIDER --max-cycles 1 --test-cmd 'test -s ola.txt' PHASES.md` sob `strace -ff --seccomp-bpf -qq -e trace=%file -e signal=none -o DIR/tr`, entrada fechada, sessão nova e timeout de 30 min; grava em `DIR` a versão instalada (`versao`, por `provider_version_installed`), os diretórios de estado do adapter (`dirs`) e, em `DIR/run`, linhas `chave<TAB>valor` com `status` (do `META status` do `run.tsv`, ou `ausente`), `commit` (`sim` se a fase gerou commit), `alerta` (`sim` se existe `.loop-enginner/state/isolate.alert`) e `credencial` (`ok` se cada entrada `cred` do layout continua arquivo regular, não vazio e com o mesmo modo de antes do run; senão, o motivo, sem conteúdo); chama o modo de análise e imprime o caminho de `DIR`
- [ ] Modo `tools/measure-layout.sh PROVIDER --analisar DIR` (sem provider, sem `strace`): lê `DIR/tr.*`, `dirs`, `versao` e `run`; conta só syscalls de escrita (`open`/`openat` com `O_WRONLY`, `O_RDWR`, `O_CREAT` ou `O_TRUNC`; `creat`, `mkdir*`, `unlink*`, `rmdir`, `rename*`, `link*`, `symlink*`, `truncate`) que voltaram `-1 EROFS` ou `-1 EACCES` com caminho sob a HOME; dentro de um diretório de estado, agrupa pelo primeiro componente abaixo dele (linha `dentro`); fora, pelo primeiro componente abaixo da HOME (linha `fora`, informativa); normaliza a HOME para `~`, UUID e hexadecimal de 12 ou mais caracteres para `<id>`, 3 ou mais dígitos para `<n>`; mascara o nome da máquina e o do usuário em tudo que imprime; imprime a versão instalada, o `layout_version` do adapter e as linhas de `run`
- [ ] Saída: 0 com status `finished`, commit, sem alerta, credencial `ok` e nenhuma linha `dentro`; 3 com linha `dentro`; 4 com run não concluído, sem commit, com alerta ou com credencial alterada, dizendo qual. Com saída 0 e versão instalada diferente do `layout_version`, imprimir `atualize layout_version de P para V em adapters/P.sh`. A ferramenta nunca escreve no repo
- [ ] Criar `tests/test-measure-layout.sh`: análise sobre um `DIR` de fixture com as linhas reais acima (dentro e fora contados, `access` e leitura ignorados, normalização, máscara de máquina e usuário, saídas 0 e 3, saída 4 por status, por falta de commit, por alerta e por credencial, linha de atualização do `layout_version`); modo real recusa provider desconhecido e recusa sem `strace` no PATH; com `strace` utilizável (no PATH e capaz de rastrear `true`) e isolamento disponível (sem eles, `PULADO` com o motivo, só nessa parte, serializado com `_isolation_lock` de `tests/lib.sh`), o modo real com mock `codex` no PATH e HOME de fixture (o mock responde `--version` imprimindo uma versão e saindo antes de qualquer efeito, porque a leitura da versão roda no host) sai 3 quando o mock apaga um arquivo existente não declarado em `CODEX_HOME` (linha `dentro` com a entrada) e 0 quando não apaga; depois de cada um, nenhuma raiz privada sobra em `TMPDIR` (como no caso 8 de `tests/test-isolate-run.sh`) e nenhuma cópia da credencial de fixture aparece em `DIR`. No código de base a ferramenta não existe (é isso que o torna válido para o juiz)
- [ ] No `README.md`, seção "Compatibilidade de providers": `layout_version` como fonte; `doctor`; aviso do gate 0; a ferramenta (cota, `strace`); linhas `dentro` pedem mudança de layout e linhas `fora` são informativas e pessoais (não vão para o repo); política de versão: os quatro providers são medidos a cada release, com o ok do humano (a medição consome cota), e o `CHANGELOG` lista as versões verificadas; patch quando só `layout_version` muda, minor quando um layout muda ou entra provider novo; gatilho: se um provider precisar de recusa intencional dentro de um diretório de estado, criar um tipo somente leitura explícito no layout (não existe hoje)
- [ ] No `AGENTS.md`, mapa rápido: `lib/provider-version.sh` e `tools/measure-layout.sh`. No `docs/STATUS.md`, linha na tabela de provas com `test-provider-version`, `test-isolate-drift-hint` e `test-measure-layout`. No `docs/ROADMAP.md`, remover o item "Repetir as sondas de layout a cada atualização de provider". No `.github/workflows/ci.yml`, incluir `strace` no passo que instala `shellcheck` e `bubblewrap` (e no nome do passo), para o modo real de `tests/test-measure-layout.sh` rodar no CI. Nada muda em `tests/test-syntax.sh`: o `shellcheck` de `tools/*.sh` já roda em `tests/test-dogfood-judge.sh`. Registrar no `CHANGELOG.md`
