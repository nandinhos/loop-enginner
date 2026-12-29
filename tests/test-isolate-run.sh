#!/usr/bin/env bash
# Run com --isolate: sessao do provider, gate 2 e todo git do motor dentro do
# bwrap; impressao digital dos controles do git conferida apos cada sessao.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
# fora da $HOME, do /tmp e dos diretorios de runtime: so a mascara de sockets
# avulsos cobre um socket daqui (caso 2b)
VARDIR="$(mktemp -d /var/tmp/loop-enginner-isolate-run.XXXXXX)"
SRV_T=""
trap 'kill $SRV_T 2>/dev/null || true; rm -rf "$VARDIR"; [ -n "${KEEP_TMP:-}" ] || { chmod -R u+w "$TMP" 2>/dev/null; rm -rf "$TMP"; }' EXIT

# shellcheck source=tests/lib.sh
. "$ROOT/tests/lib.sh"

# shellcheck source=/dev/null
source "$ROOT/lib/isolate.sh"
require_isolation compartilhada
REAL_BWRAP="$(command -v bwrap)"
export REAL_BWRAP
# estado do provider hermetico: nunca o ~/.codex real (credencial do usuario),
# e raizes privadas so dentro do TMP do teste (nunca as de um run real)
export TMPDIR="$TMP/tmpdir"
mkdir -p "$TMPDIR"
export CODEX_HOME="$TMP/codex-home"
mkdir -p "$CODEX_HOME"
printf 'cfg\n' > "$CODEX_HOME/config.toml"
printf 'cred-0\n' > "$CODEX_HOME/auth.json"
chmod 600 "$CODEX_HOME/auth.json"

H="$HOME/.loop-enginner-isolate-run-$$"
rm -f "$H" "$H.gate2"
cleanup_home() { rm -f "$H" "$H.gate2"; }

espera_marca() {
  local tipo="$1" marca="$2" mensagem="$3" pid="${4:-}"
  local inicio=$SECONDS limite=120
  while ! test "$tipo" "$marca"; do
    if (( SECONDS - inicio >= limite )); then
      printf '%s em %s s\n' "$mensagem" "$limite" >&2
      return 1
    fi
    if [ -n "$pid" ] && ! kill -0 "$pid" 2>/dev/null; then
      test "$tipo" "$marca" && return 0
      printf '%s (processo terminou apos %s s)\n' "$mensagem" "$((SECONDS - inicio))" >&2
      return 1
    fi
    sleep 0.1
  done
}

# Duracao so deste teste: outro programa da maquina pode ter um 'sleep 300'.
export MOCK_SONO="300.$$"
mkdir -p "$TMP/bin"
{
  printf '#!/usr/bin/env bash\n'
  declare -f espera_marca
  cat <<'MOCK'
cat > /dev/null
printf '%s\n' "$*" >> "${MOCK_ARGS:-/dev/null}" 2>/dev/null || true
case "${MOCK_MODE:-ok}" in
  stall) touch provider-travado; sleep "$MOCK_SONO" ;;
  interrupcao) touch provider-iniciado; exec sleep 60 ;;
  exige_alerta) [ -f .loop-enginner/state/isolate.alert ] || { printf 'alerta preventivo ausente\n' >&2; exit 21; } ;;
  socket_tardio)
    touch pede-socket
    for _ in $(seq 1 300); do [ -e socket-pronto ] && break; sleep 0.1; done
    [ -e socket-pronto ] || exit 33 ;;
esac
touch "$MOCK_HOME_PROBE" 2>/dev/null || true
if [ "${MOCK_MODE:-ok}" = adultera ]; then
  printf '[core]\n\tfsmonitor = /tmp/pwned\n' >> inc.cfg 2>/dev/null || true
fi
case "${MOCK_MODE:-ok}" in
  rotaciona|conflito|rotaciona_trava)
    printf 'hack\n' >> "$CODEX_HOME/config.toml" 2>/dev/null || true
    printf 'cred-sessao\n' > "$CODEX_HOME/auth.json.tmp" && mv "$CODEX_HOME/auth.json.tmp" "$CODEX_HOME/auth.json" || exit 31
    # a marca so existe depois do rename: prova que a sessao rotacionou
    [ "$MOCK_MODE" != rotaciona_trava ] || touch rotacionou
    if [ "$MOCK_MODE" = conflito ]; then
      touch rotacionou
      espera_marca -e host-mudou 'host nao sinalizou a mudanca da credencial' || exit 32
    fi
    [ "$MOCK_MODE" != rotaciona_trava ] || exec sleep "$MOCK_SONO" ;;
esac
if [ "${MOCK_MODE:-ok}" = adultera_hook ]; then
  printf '[core]\n\tfsmonitor = ./fsmonitor\n' >> inc.cfg
fi
printf 'ok\n' > result.txt
printf 'TASK 1: DONE\n'
MOCK
} > "$TMP/bin/codex"
chmod +x "$TMP/bin/codex"
cat > "$TMP/bin/bwrap" <<'MOCK'
#!/usr/bin/env bash
if [ -n "${BWRAP_GATE_OBSERVACAO:-}" ]; then
  for arg in "$@"; do
    if [ "$arg" = 'test -s result.txt' ]; then
      [ -f .loop-enginner/state/isolate.alert ] || exit 91
      printf 'presente\n' > "$BWRAP_GATE_OBSERVACAO"
    fi
  done
fi
exec "$REAL_BWRAP" "$@"
MOCK
chmod +x "$TMP/bin/bwrap"

init_repo() {
  local repo="$1"
  git_init_repo "$repo"
  printf '## Phase 1: Entrega\n- [ ] Criar resultado\n' > "$repo/PHASES.md"
  git -C "$repo" add PHASES.md
  git -C "$repo" commit -qm base
}

run_isolated() {
  local repo="$1"; shift
  ( cd "$repo" && PATH="$TMP/bin:/usr/bin:/bin" MOCK_HOME_PROBE="$H" \
      bash "$ROOT/bin/loop-enginner" run --no-supervise --engine codex --isolate "$@" PHASES.md )
}

# 1. run isolado completa: sessao, gate 2 e commit, sem escrever na $HOME
R1="$TMP/r1"
init_repo "$R1"
# o /tmp da sessao e privado: o mock grava os argumentos no worktree (ignorado)
printf '.mock-args\n' >> "$R1/.git/info/exclude"
MOCK_ARGS="$R1/.mock-args" run_isolated "$R1" --model iso-model \
  --test-cmd "touch '$H.gate2' 2>/dev/null; test -s result.txt" > "$TMP/run1.log" 2>&1 \
  || { cat "$TMP/run1.log"; cleanup_home; fail 'run isolado falhou'; }
[ ! -e "$H" ] || { cleanup_home; fail 'sessao isolada escreveu na $HOME'; }
[ ! -e "$H.gate2" ] || { cleanup_home; fail 'gate 2 isolado escreveu na $HOME'; }
grep -q $'META\tstatus\tfinished' "$R1/.loop-enginner/state/run.tsv" || fail 'run isolado sem status finished'
grep -q $'META\tisolate\tbwrap' "$R1/.loop-enginner/state/run.tsv" || fail 'run.tsv sem isolate=bwrap'
[ "$(git -C "$R1" rev-list --count HEAD)" -eq 2 ] || fail 'run isolado sem commit da fase'
grep -q -- '--model iso-model' "$R1/.mock-args" || fail 'selecao de modelo nao chegou ao provider isolado'
st_out="$(bash "$ROOT/bin/loop-enginner" status --target "$R1")"
grep -q 'isolamento=bwrap' <<< "$st_out" || fail "status sem isolamento=bwrap: $st_out"
printf 'ok: run isolado completa (sessao, gate 2 e commit) sem escrever na $HOME\n'

R1b="$TMP/r1b"
init_repo "$R1b"
MOCK_MODE=exige_alerta BWRAP_GATE_OBSERVACAO="$TMP/gate-alerta" run_isolated "$R1b" --no-verify --max-cycles 1 --test-cmd 'test -s result.txt' > "$TMP/run1b.log" 2>&1 \
  || { cat "$TMP/run1b.log"; fail 'sessao iniciou sem alerta preventivo'; }
[ "$(cat "$TMP/gate-alerta" 2>/dev/null)" = presente ] || fail 'alerta nao observado pelo host antes do gate 2'
[ ! -e "$R1b/.loop-enginner/state/isolate.alert" ] || fail 'alerta preventivo nao removido depois de verificacao bem-sucedida'
printf 'ok: sessao e gate 2 rodam com alerta preventivo\n'

if LOOP_ENGINNER_LIB_ONLY=1 bash -c 'source "$1/lib/loop.sh"; ISOLATE_MODE=bwrap; STATE_DIR=/dev/null; isolate_arm teste' _ "$ROOT" > "$TMP/arm-falha.log" 2>&1; then
  fail 'alerta impossivel de criar nao bloqueou execucao'
fi
grep -q 'execucao recusada' "$TMP/arm-falha.log" || fail 'falha de criacao sem diagnostico'
printf 'ok: falha de criacao do alerta impede a execucao\n'

R1c="$TMP/r1c"
init_repo "$R1c"
( cd "$R1c" && exec env PATH="$TMP/bin:/usr/bin:/bin" MOCK_HOME_PROBE="$H" MOCK_MODE=interrupcao \
    bash "$ROOT/bin/loop-enginner" run --no-supervise --engine codex --isolate --max-cycles 1 PHASES.md ) > "$TMP/run1c.log" 2>&1 &
run_pid=$!
if ! espera_marca -f "$R1c/provider-iniciado" 'provider da prova de interrupcao nao iniciou' "$run_pid"; then
  kill -TERM "$run_pid" 2>/dev/null || true
  wait "$run_pid" 2>/dev/null || true
  cat "$TMP/run1c.log"
  fail 'provider da prova de interrupcao nao iniciou'
fi
kill -TERM "$run_pid"
if wait "$run_pid"; then fail 'run interrompido retornou sucesso'; fi
[ -f "$R1c/.loop-enginner/state/isolate.alert" ] || fail 'interrupcao perdeu alerta preventivo'
if ( cd "$R1c" && PATH="$TMP/bin:/usr/bin:/bin" MOCK_HOME_PROBE="$H" \
    bash "$ROOT/bin/loop-enginner" run --resume --no-supervise --engine codex PHASES.md ) > "$TMP/run1c-resume.log" 2>&1; then
  fail 'retomada passou apos interrupcao durante sessao'
fi
grep -q 'alerta de isolamento' "$TMP/run1c-resume.log" || fail 'retomada apos interrupcao sem diagnostico'
printf 'ok: interrupcao preserva alerta e bloqueia retomada\n'

# 2. o git do motor roda dentro do sandbox: um hook pre-commit nao alcanca a $HOME
R2="$TMP/r2"
init_repo "$R2"
printf '#!/bin/sh\ntouch "%s.hook" 2>/dev/null\ntouch "$(git rev-parse --git-dir)/hook-rodou"\nexit 0\n' "$H" > "$R2/.git/hooks/pre-commit"
chmod +x "$R2/.git/hooks/pre-commit"
run_isolated "$R2" --test-cmd 'test -s result.txt' > "$TMP/run2.log" 2>&1 || { cat "$TMP/run2.log"; fail 'run isolado com hook falhou'; }
[ ! -e "$H.hook" ] || { rm -f "$H.hook"; fail 'hook do git rodou fora do sandbox (escreveu na $HOME)'; }
[ "$(git -C "$R2" rev-list --count HEAD)" -eq 2 ] || fail 'commit da fase nao aconteceu com hook'
[ -f "$R2/.git/hook-rodou" ] || fail 'o hook pre-commit nao rodou (a prova do sandbox nao vale)'
printf 'ok: git do motor (commit com hook) roda dentro do sandbox\n'

# 2b. socket que o host cria depois do inicio do run (durante a sessao): o
#     gate 2 e o git do motor usam a montagem refeita apos a sessao, e o
#     socket ja esta mascarado
R2b="$TMP/r2b"
init_repo "$R2b"
SOCK_T="$VARDIR/tardio.sock"
printf 'pede-socket\nsocket-pronto\nsonda-gate2\n' >> "$R2b/.git/info/exclude"
sonda_t='import socket, sys
try:
    s = socket.socket(socket.AF_UNIX); s.settimeout(2); s.connect(sys.argv[1]); print(s.recv(4).decode())
except OSError as e:
    print("BLOQUEADO", type(e).__name__)'
printf '#!/usr/bin/env bash\npython3 -c %q %q > "$(git rev-parse --git-dir)/sonda-commit"\nexit 0\n' "$sonda_t" "$SOCK_T" > "$R2b/.git/hooks/pre-commit"
chmod +x "$R2b/.git/hooks/pre-commit"
(
  for _ in $(seq 1 600); do [ -e "$R2b/pede-socket" ] && break; sleep 0.1; done
  [ -e "$R2b/pede-socket" ] || exit 0
  python3 - "$SOCK_T" <<'PY' &
import socket, sys
s = socket.socket(socket.AF_UNIX); s.bind(sys.argv[1]); s.listen(8)
while True:
    c, _ = s.accept(); c.sendall(b"PONG"); c.close()
PY
  printf '%s\n' "$!" > "$TMP/srv-tardio.pid"
  for _ in $(seq 1 100); do [ -S "$SOCK_T" ] && break; sleep 0.1; done
  touch "$R2b/socket-pronto"
) &
vigia_t=$!
MOCK_MODE=socket_tardio run_isolated "$R2b" --no-verify --max-cycles 1 \
  --test-cmd "python3 -c '$sonda_t' '$SOCK_T' > sonda-gate2; test -s result.txt" > "$TMP/run2b.log" 2>&1 \
  || { cat "$TMP/run2b.log"; fail 'run isolado com socket tardio falhou'; }
wait "$vigia_t" || true
SRV_T="$(cat "$TMP/srv-tardio.pid" 2>/dev/null || true)"
[ -n "$SRV_T" ] && [ -S "$SOCK_T" ] || fail 'daemon tardio nao subiu (prova invalida)'
# controle: do host, o socket tardio responde
[ "$(python3 -c "$sonda_t" "$SOCK_T")" = PONG ] || fail 'socket tardio nao responde no host (prova invalida)'
case "$(cat "$R2b/sonda-gate2" 2>/dev/null)" in
  BLOQUEADO*) ;; *) fail "gate 2 alcancou socket criado depois do inicio do run: $(cat "$R2b/sonda-gate2" 2>/dev/null)" ;;
esac
case "$(cat "$R2b/.git/sonda-commit" 2>/dev/null)" in
  BLOQUEADO*) ;; *) fail "git do motor alcancou socket criado depois do inicio do run: $(cat "$R2b/.git/sonda-commit" 2>/dev/null)" ;;
esac
kill "$SRV_T" 2>/dev/null || true; SRV_T=""
printf 'ok: gate 2 e git do motor nao alcancam socket criado durante a sessao\n'

# a remontagem recusa um git-dir diferente do resolvido no setup
# (o repo vai por variavel: argumento posicional seria lido como plano)
if REPO_T="$R2b" LOOP_ENGINNER_LIB_ONLY=1 bash -c 'source "$1/lib/loop.sh"; ISOLATE_ROOT="$REPO_T"
    ISOLATE_GIT_DIR=/outro; ISOLATE_COMMON_DIR=/outro; isolate_refresh teste' _ "$ROOT" > "$TMP/refresh.log" 2>&1; then
  fail 'remontagem aceitou git-dir diferente do setup'
fi
grep -q 'nao foi possivel remontar o sandbox depois de teste' "$TMP/refresh.log" || { cat "$TMP/refresh.log"; fail 'recusa da remontagem sem diagnostico'; }
REPO_T="$R2b" LOOP_ENGINNER_LIB_ONLY=1 bash -c 'source "$1/lib/loop.sh"; ISOLATE_ROOT="$REPO_T"
    isolate_resolve_git "$REPO_T"; isolate_refresh teste; [ "${#ISOLATE_GIT_ARGS[@]}" -gt 0 ]' _ "$ROOT" > "$TMP/refresh-ok.log" 2>&1 \
  || { cat "$TMP/refresh-ok.log"; fail 'remontagem com o mesmo git-dir falhou'; }
printf 'ok: remontagem recusa git-dir diferente do setup\n'

# 3. controles do git alterados pela sessao: o run aborta sem commit
R3="$TMP/r3"
init_repo "$R3"
printf '[user]\n\tname = Teste\n' > "$R3/inc.cfg"
git -C "$R3" config include.path ../inc.cfg
printf 'inc.cfg\n' >> "$R3/.git/info/exclude"
if MOCK_MODE=adultera run_isolated "$R3" --max-cycles 1 --test-cmd 'test -s result.txt' > "$TMP/run3.log" 2>&1; then
  fail 'run passou com os controles do git alterados'
fi
grep -q 'controles do git mudaram' "$TMP/run3.log" || { cat "$TMP/run3.log"; fail 'abort sem a causa esperada'; }
[ -f "$R3/.loop-enginner/state/isolate.alert" ] || fail 'adulteracao sem alerta persistente'
if ( cd "$R3" && PATH="$TMP/bin:/usr/bin:/bin" MOCK_HOME_PROBE="$H" \
    bash "$ROOT/bin/loop-enginner" run --resume --no-supervise --engine codex PHASES.md ) > "$TMP/run3-resume.log" 2>&1; then
  fail 'retomada passou apesar do alerta persistente'
fi
grep -q 'alerta de isolamento' "$TMP/run3-resume.log" || fail 'retomada recusada sem identificar alerta de isolamento'
[ "$(git -C "$R3" rev-list --count HEAD)" -eq 1 ] || fail 'commit aconteceu com os controles do git alterados'
# sem gate 2 e sem gate 3, so o guard apos a sessao protege o commit
R3b="$TMP/r3b"
init_repo "$R3b"
printf '[user]\n\tname = Teste\n' > "$R3b/inc.cfg"
git -C "$R3b" config include.path ../inc.cfg
printf 'inc.cfg\n' >> "$R3b/.git/info/exclude"
if MOCK_MODE=adultera run_isolated "$R3b" --max-cycles 1 --no-verify > "$TMP/run3b.log" 2>&1; then
  fail 'run sem gates 2/3 passou com os controles do git alterados'
fi
grep -q 'controles do git mudaram durante sessao impl' "$TMP/run3b.log" || { cat "$TMP/run3b.log"; fail 'guard da sessao nao disparou'; }
[ "$(git -C "$R3b" rev-list --count HEAD)" -eq 1 ] || fail 'commit aconteceu sem gates com os controles alterados'
R3c="$TMP/r3c"
init_repo "$R3c"
printf '[user]\n\tname = Teste\n' > "$R3c/inc.cfg"
git -C "$R3c" config include.path ../inc.cfg
printf 'inc.cfg\n' >> "$R3c/.git/info/exclude"
if ( cd "$R3c" && PATH="$TMP/bin:/usr/bin:/bin" MOCK_HOME_PROBE="$H" MOCK_MODE=adultera \
    bash "$ROOT/bin/loop-enginner" run --engine codex --isolate --max-cycles 1 --no-verify PHASES.md ) > "$TMP/run3c.log" 2>&1; then
  fail 'supervisor passou com controles adulterados'
fi
[ -f "$R3c/.loop-enginner/state/isolate.alert" ] || fail 'supervisor sem alerta persistente'
grep -q 'retomada automatica bloqueada' "$TMP/run3c.log" || { cat "$TMP/run3c.log"; fail 'supervisor nao informou bloqueio'; }
! grep -q 'Acionando retomada automatica' "$TMP/run3c.log" || fail 'supervisor tentou retomar apos alerta'
printf 'ok: controles do git alterados abortam o run antes do commit\n'

R3d="$TMP/r3d"
init_repo "$R3d"
printf '[user]\n\tname = Teste\n' > "$R3d/inc.cfg"
git -C "$R3d" config include.path ../inc.cfg
printf 'inc.cfg\nfsmonitor\nhook-executou\n' >> "$R3d/.git/info/exclude"
printf '#!/bin/sh\ntouch "%s.hook"\nexit 0\n' "$H" > "$R3d/fsmonitor"
chmod +x "$R3d/fsmonitor"
mkdir -p "$R3d/.loop-enginner"
printf '#!/bin/sh\nif [ "$1" = isolate_alert ]; then touch hook-executou; git status --porcelain >/dev/null; fi\n' > "$R3d/.loop-enginner/hook.sh"
chmod +x "$R3d/.loop-enginner/hook.sh"
if MOCK_MODE=adultera_hook run_isolated "$R3d" --max-cycles 1 --no-verify > "$TMP/run3d.log" 2>&1; then
  fail 'run passou com adulteracao antes do hook de alerta'
fi
if [ -e "$H.hook" ]; then
  rm -f "$H.hook"
  fail 'hook de alerta executou controle Git no host'
fi
[ -f "$R3d/hook-executou" ] || fail 'hook de alerta nao executou; prova invalida'
printf 'ok: hook de alerta nao executa controle Git no host\n'

# 4. vigia de inatividade continua matando a arvore sob o sandbox
R4="$TMP/r4"
init_repo "$R4"
if MOCK_MODE=stall LOOP_ENGINNER_CODEX_INACTIVITY_TIMEOUT=2 LOOP_ENGINNER_WATCHDOG_POLL=1 \
   run_isolated "$R4" --max-cycles 1 --test-cmd 'test -s result.txt' > "$TMP/run4.log" 2>&1; then
  fail 'run com provider travado retornou sucesso'
fi
grep -q 'sem progresso util' "$TMP/run4.log" || { cat "$TMP/run4.log"; fail 'vigia nao disparou sob o sandbox'; }
[ -e "$R4/provider-travado" ] || fail 'controle: o provider nao chegou a travar'
sono_vivo() { pgrep -f "^sleep 300\\.$$\$" >/dev/null; }
sleep "$MOCK_SONO" & controle=$!
for _ in $(seq 50); do ! sono_vivo || break; sleep 0.1; done
sono_vivo || fail 'controle: a busca nao acha um processo igual ao do provider'
kill "$controle"; wait "$controle" 2>/dev/null || true
for _ in $(seq 100); do sono_vivo || break; sleep 0.1; done
! sono_vivo || fail 'processo do provider sobreviveu ao vigia sob o sandbox'
printf 'ok: vigia de inatividade mata o provider isolado\n'

# 4b. retomada sem --isolate mantem o isolamento da sessao original
grep -q $'^isolate\tbwrap$' "$R4/.loop-enginner/state/session.tsv" || fail 'session.tsv sem isolate=bwrap'
( cd "$R4" && PATH="$TMP/bin:/usr/bin:/bin" MOCK_HOME_PROBE="$H" \
    bash "$ROOT/bin/loop-enginner" run --resume --no-supervise --engine codex --test-cmd 'test -s result.txt' PHASES.md ) > "$TMP/run4b.log" 2>&1 \
  || { cat "$TMP/run4b.log"; fail 'retomada falhou'; }
grep -q $'META\tisolate\tbwrap' "$R4/.loop-enginner/state/run.tsv" || fail 'retomada perdeu o isolamento'
grep -q 'Isolamento bwrap ativo' "$TMP/run4b.log" || fail 'retomada sem isolamento ativo'
[ ! -e "$H" ] || { cleanup_home; fail 'retomada escreveu na $HOME'; }
printf 'ok: retomada sem --isolate mantem o isolamento da sessao\n'
cleanup_home

# 5. doctor informa o isolamento por sonda real (sem reprovar quando falta).
#    Engines falsos no PATH: o doctor consulta o login de cada CLI, e o teste
#    nunca chama engine real.
DOC_BIN="$TMP/doctor-bin"
mkdir -p "$DOC_BIN"
for e in codex claude agy opencode; do printf '#!/bin/sh\nexit 0\n' > "$DOC_BIN/$e"; chmod +x "$DOC_BIN/$e"; done
rc_doc=0; doc="$(PATH="$DOC_BIN:$PATH" bash "$ROOT/bin/loop-enginner" doctor 2>&1)" || rc_doc=$?
grep -q 'ok      isolamento (--isolate): bwrap disponivel' <<< "$doc" || fail "doctor sem a linha do isolamento: $doc"
mkdir -p "$TMP/bwrap-quebrado"
printf '#!/bin/sh\necho "bwrap: setting up uid map: Permission denied" >&2\nexit 1\n' > "$TMP/bwrap-quebrado/bwrap"
chmod +x "$TMP/bwrap-quebrado/bwrap"
# o veredito do doctor nao muda por causa do isolamento
rc_doc2=0; doc2="$(PATH="$TMP/bwrap-quebrado:$DOC_BIN:$PATH" bash "$ROOT/bin/loop-enginner" doctor 2>&1)" || rc_doc2=$?
[ "$rc_doc2" -eq "$rc_doc" ] || fail "doctor mudou o veredito por falta de isolamento ($rc_doc -> $rc_doc2)"
grep -q -- '--      isolamento (--isolate) indisponivel' <<< "$doc2" || fail "doctor sem o aviso de isolamento indisponivel: $doc2"
printf 'ok: doctor informa o isolamento por sonda real\n'

# 6. variaveis nao exportadas do loop e do adapter chegam ao bash isolado
pre="$(LOOP_ENGINNER_LIB_ONLY=1 bash -c 'source "$1/lib/loop.sh"; load_adapter claude
  LOOP_ENGINNER_X_TESTE="a b"; CLAUDE_MODEL=modelo-iso; OUTRA_VAR=nao
  isolate_env_prelude claude' _ "$ROOT")"
grep -q "export LOOP_ENGINNER_X_TESTE=a\\\\ b;" <<< "$pre" || fail "prelude sem LOOP_ENGINNER_*: $pre"
grep -q 'export CLAUDE_MODEL=modelo-iso;' <<< "$pre" || fail "prelude sem env_vars do adapter: $pre"
! grep -q OUTRA_VAR <<< "$pre" || fail 'prelude vazou variavel fora do contrato'
printf 'ok: prelude leva LOOP_ENGINNER_* e env_vars do adapter para a sessao isolada\n'

# 7. estado do provider: config adulterada nao persiste e credencial trocada
#    por rename e promovida; conflito com o host para o run com alerta
R7="$TMP/r7"
init_repo "$R7"
MOCK_MODE=rotaciona run_isolated "$R7" --no-verify --max-cycles 1 --test-cmd 'test -s result.txt' > "$TMP/run7.log" 2>&1 \
  || { cat "$TMP/run7.log"; fail 'run com credencial rotacionada falhou'; }
[ "$(cat "$CODEX_HOME/config.toml")" = cfg ] || fail 'config do provider adulterada persistiu'
[ "$(cat "$CODEX_HOME/auth.json")" = cred-sessao ] || fail 'credencial rotacionada nao promovida pelo run'
[ "$(stat -c %a "$CODEX_HOME/auth.json")" = 600 ] || fail 'promocao mudou o modo da credencial'
grep -q 'credencial renovada promovida' "$TMP/run7.log" || fail 'promocao sem registro no log'
! grep -q 'cred-sessao' "$TMP/run7.log" || fail 'log do run contem conteudo da credencial'
! ls -d "$TMPDIR"/loop-enginner-estado.* 2>/dev/null | grep -q . || fail 'raiz privada do estado nao removida ao fim do run'
printf 'ok: run isolado descarta config adulterada e promove credencial renovada\n'

printf 'cred-0\n' > "$CODEX_HOME/auth.json"
R7b="$TMP/r7b"
init_repo "$R7b"
printf 'rotacionou\nhost-mudou\n' >> "$R7b/.git/info/exclude"
rc7=0
MOCK_MODE=conflito run_isolated "$R7b" --no-verify --max-cycles 1 --test-cmd 'test -s result.txt' > "$TMP/run7b.log" 2>&1 &
pid7=$!
if ! espera_marca -e "$R7b/rotacionou" 'sessao de conflito nao rotacionou'; then
  kill "$pid7" 2>/dev/null || true
  cat "$TMP/run7b.log"
  fail 'sessao de conflito nao rotacionou'
fi
printf 'cred-host\n' > "$CODEX_HOME/auth.json"
touch "$R7b/host-mudou"
wait "$pid7" || rc7=$?
[ "$rc7" -eq 3 ] || { cat "$TMP/run7b.log"; fail "conflito de credencial nao parou o run com exit 3 (exit $rc7)"; }
[ "$(cat "$CODEX_HOME/auth.json")" = cred-host ] || fail 'conflito sobrescreveu a credencial do host'
[ -f "$R7b/.loop-enginner/state/isolate.alert" ] || fail 'conflito de credencial sem alerta persistente'
grep -q 'conflito na credencial' "$TMP/run7b.log" || fail 'conflito sem mensagem explicita'
keep="$(ls -d "$TMPDIR"/loop-enginner-estado.* 2>/dev/null | head -1)"
[ -n "$keep" ] || fail 'candidata do conflito nao foi preservada'
[ "$(stat -c %a "$keep")" = 700 ] || fail 'raiz preservada sem modo 0700'
rm -rf -- "$TMPDIR"/loop-enginner-estado.*
printf 'ok: conflito de credencial para o run com alerta e preserva o host\n'

# 7c. vigia mata a sessao depois de rotacionar: a credencial nao se perde em
#     silencio (a promocao roda no shell principal, depois do wait).
#     A tentativa so prova algo se a sessao rotacionou antes do vigia: o mock
#     cria 'rotacionou' depois do rename. Sem a marca (runner lento demais para
#     subir a sessao dentro do limite), a tentativa e inconclusiva: o host tem
#     que ficar intacto e o limite do vigia dobra. Nenhuma tentativa
#     conclusiva e falha, nunca verde.
conclusivo=0
for lim in 2 4 8; do
  printf 'cred-0\n' > "$CODEX_HOME/auth.json"
  R7c="$TMP/r7c-$lim"
  init_repo "$R7c"
  printf 'rotacionou\n' >> "$R7c/.git/info/exclude"
  if MOCK_MODE=rotaciona_trava LOOP_ENGINNER_CODEX_INACTIVITY_TIMEOUT="$lim" LOOP_ENGINNER_WATCHDOG_POLL=1 \
     run_isolated "$R7c" --no-verify --max-cycles 1 --test-cmd 'test -s result.txt' > "$TMP/run7c.log" 2>&1; then
    fail 'run com provider travado retornou sucesso'
  fi
  grep -q 'sem progresso util' "$TMP/run7c.log" || { cat "$TMP/run7c.log"; fail 'vigia nao disparou'; }
  if [ -e "$R7c/rotacionou" ]; then
    [ "$(cat "$CODEX_HOME/auth.json")" = cred-sessao ] || { cat "$TMP/run7c.log"; fail 'credencial rotacionada perdida quando o vigia matou a sessao'; }
    conclusivo=1
    break
  fi
  [ "$(cat "$CODEX_HOME/auth.json")" = cred-0 ] || { cat "$TMP/run7c.log"; fail 'credencial do host mudou sem rotacao na sessao'; }
  printf 'aviso: 7c inconclusivo com vigia de %ss (a sessao nao rotacionou a tempo); repetindo\n' "$lim"
done
[ "$conclusivo" -eq 1 ] || fail 'sessao nunca rotacionou antes do vigia (2s, 4s e 8s): 7c sem prova'
printf 'ok: credencial rotacionada promovida mesmo com sessao morta pelo vigia\n'

# 7d. raiz privada dentro do worktree (TMPDIR gravavel pela sessao) e recusada
R7d="$TMP/r7d"
init_repo "$R7d"
mkdir -p "$R7d/tmp"
printf 'tmp/\n' >> "$R7d/.git/info/exclude"
if TMPDIR="$R7d/tmp" run_isolated "$R7d" --no-verify --max-cycles 1 --test-cmd 'test -s result.txt' > "$TMP/run7d.log" 2>&1; then
  fail 'raiz privada dentro do worktree foi aceita'
fi
grep -q 'raiz privada' "$TMP/run7d.log" || { cat "$TMP/run7d.log"; fail 'recusa sem citar a raiz privada'; }
[ "$(git -C "$R7d" rev-list --count HEAD)" -eq 1 ] || fail 'sessao rodou com raiz privada no worktree'
printf 'ok: raiz privada dentro do worktree recusada\n'

# 8. Remove o layout numa copia do runner para exercitar a recusa no preflight.
R8_ROOT="$TMP/runner-sem-layout"
mkdir -p "$R8_ROOT"
cp -a -- "$ROOT"/{bin,lib,adapters} "$R8_ROOT/"
sed -i '/^[[:space:]]*state_layout)/,/^[[:space:]]*;;$/d' "$R8_ROOT/adapters/opencode.sh"
for provider in opencode claude agy; do
  printf '#!/bin/sh\nprintf "%%s\\n" "$*" >> "$MOCK_CHAMADAS"\nexit 1\n' > "$TMP/bin/$provider"
  chmod +x "$TMP/bin/$provider"
done
for caso in engine fallback supervisionado; do
  eng=opencode chain=""
  run_flags=(--no-supervise)
  case "$caso" in
    fallback) eng=codex; chain="codex opencode" ;;
    supervisionado) run_flags=() ;;
  esac
  R8="$TMP/r8-$caso"
  init_repo "$R8"
  rc=0
  ( cd "$R8" && PATH="$TMP/bin:/usr/bin:/bin" MOCK_HOME_PROBE="$H" MOCK_CHAMADAS="$R8/chamadas8" \
      MOCK_ARGS="$R8/chamadas8" LOOP_ENGINNER_FALLBACK_CHAIN="$chain" LOOP_ENGINNER_SUPERVISE=on \
      LOOP_ENGINNER_OPENCODE_BIN=opencode \
      bash "$R8_ROOT/bin/loop-enginner" run "${run_flags[@]}" --engine "$eng" --isolate --no-verify \
      --test-cmd 'test -s result.txt' PHASES.md ) > "$TMP/run8.log" 2>&1 || rc=$?
  [ "$rc" -ne 0 ] || { cat "$TMP/run8.log"; fail "--isolate aceitou provider sem layout medido ($caso)"; }
  grep -q 'opencode.*layout de estado medido' "$TMP/run8.log" \
    || { cat "$TMP/run8.log"; fail "recusa sem citar o provider sem layout ($caso)"; }
  [ ! -e "$R8/chamadas8" ] || fail "provider chamado antes da recusa ($caso)"
  [ ! -e "$R8/.loop-enginner/state/run.tsv" ] || fail "recusa ocorreu depois do preflight ($caso)"
  ! grep -q 'Acionando retomada automatica' "$TMP/run8.log" || { cat "$TMP/run8.log"; fail 'supervisor retomou apos a recusa'; }
  [ "$(git -C "$R8" rev-list --count HEAD)" -eq 1 ] || fail "sessao rodou apesar da recusa ($caso)"
  [ -z "$(find "$TMPDIR" -maxdepth 1 -name 'loop-enginner-estado.*')" ] || fail "raiz privada sobrou apos a recusa ($caso)"
done
printf 'ok: --isolate recusa adapter sem layout (engine, cadeia ou supervisor) antes de qualquer sessao\n'

# 8b. cadeia auto sob --isolate pula quem nao tem layout medido e segue
R8a="$TMP/r8-auto"
init_repo "$R8a"
( cd "$R8a" && PATH="$TMP/bin:/usr/bin:/bin" MOCK_HOME_PROBE="$H" MOCK_CHAMADAS="$R8a/chamadas8" \
    LOOP_ENGINNER_FALLBACK_CHAIN=auto LOOP_ENGINNER_OPENCODE_BIN=opencode LOOP_ENGINNER_AGY_BIN=agy \
    bash "$R8_ROOT/bin/loop-enginner" run --no-supervise --engine codex --isolate --no-verify \
    --test-cmd 'test -s result.txt' PHASES.md ) > "$TMP/run8a.log" 2>&1 \
  || { cat "$TMP/run8a.log"; fail 'cadeia auto recusou o run isolado com codex'; }
grep -q "'opencode' fora da cadeia auto" "$TMP/run8a.log" || { cat "$TMP/run8a.log"; fail 'cadeia auto sem aviso do provider pulado'; }
! grep -q 'Isolamento recusado' "$TMP/run8a.log" || fail 'cadeia auto imprimiu recusa falsa'
[ ! -e "$R8a/chamadas8" ] || fail 'provider sem layout chamado na cadeia auto'
grep -q $'META\tstatus\tfinished' "$R8a/.loop-enginner/state/run.tsv" || fail 'cadeia auto: run isolado nao concluiu'
printf 'ok: cadeia auto sob --isolate pula opencode e segue com codex\n'
