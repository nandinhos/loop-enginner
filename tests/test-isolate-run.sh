#!/usr/bin/env bash
# Run com --isolate: sessao do provider, gate 2 e todo git do motor dentro do
# bwrap; impressao digital dos controles do git conferida apos cada sessao.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap '[ -n "${KEEP_TMP:-}" ] || { chmod -R u+w "$TMP" 2>/dev/null; rm -rf "$TMP"; }' EXIT

fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }

# shellcheck source=/dev/null
source "$ROOT/lib/isolate.sh"
if ! isolate_check >/dev/null 2>&1; then
  printf 'PULADO: bwrap indisponivel ou user namespace bloqueado (%s)\n' "$(isolate_check 2>&1 | head -1)"
  exit 0
fi

H="$HOME/.loop-enginner-isolate-run-$$"
rm -f "$H" "$H.gate2"
cleanup_home() { rm -f "$H" "$H.gate2"; }

mkdir -p "$TMP/bin"
cat > "$TMP/bin/codex" <<'MOCK'
#!/usr/bin/env bash
cat > /dev/null
printf '%s\n' "$*" >> "${MOCK_ARGS:-/dev/null}" 2>/dev/null || true
case "${MOCK_MODE:-ok}" in
  stall) sleep 300 ;;
esac
touch "$MOCK_HOME_PROBE" 2>/dev/null || true
if [ "${MOCK_MODE:-ok}" = adultera ]; then
  printf '[core]\n\tfsmonitor = /tmp/pwned\n' >> inc.cfg 2>/dev/null || true
fi
printf 'ok\n' > result.txt
printf 'TASK 1: DONE\n'
MOCK
chmod +x "$TMP/bin/codex"

init_repo() {
  local repo="$1"
  mkdir -p "$repo"
  git -C "$repo" init -q -b main
  git -C "$repo" config user.name Teste
  git -C "$repo" config user.email teste@example.invalid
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
printf 'ok: controles do git alterados abortam o run antes do commit\n'

# 4. vigia de inatividade continua matando a arvore sob o sandbox
R4="$TMP/r4"
init_repo "$R4"
if MOCK_MODE=stall LOOP_ENGINNER_CODEX_INACTIVITY_TIMEOUT=2 LOOP_ENGINNER_WATCHDOG_POLL=1 \
   run_isolated "$R4" --max-cycles 1 --test-cmd 'test -s result.txt' > "$TMP/run4.log" 2>&1; then
  fail 'run com provider travado retornou sucesso'
fi
grep -q 'sem progresso util' "$TMP/run4.log" || { cat "$TMP/run4.log"; fail 'vigia nao disparou sob o sandbox'; }
sleep 1
! pgrep -f 'sleep 300' >/dev/null || fail 'processo do provider sobreviveu ao vigia sob o sandbox'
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

# 5. doctor informa o isolamento por sonda real (sem reprovar quando falta)
rc_doc=0; doc="$(bash "$ROOT/bin/loop-enginner" doctor 2>&1)" || rc_doc=$?
grep -q 'ok      isolamento (--isolate): bwrap disponivel' <<< "$doc" || fail "doctor sem a linha do isolamento: $doc"
mkdir -p "$TMP/bwrap-quebrado"
printf '#!/bin/sh\necho "bwrap: setting up uid map: Permission denied" >&2\nexit 1\n' > "$TMP/bwrap-quebrado/bwrap"
chmod +x "$TMP/bwrap-quebrado/bwrap"
# o veredito do doctor nao muda por causa do isolamento (no CI ele ja reprova
# por nao haver engine no PATH)
rc_doc2=0; doc2="$(PATH="$TMP/bwrap-quebrado:$PATH" bash "$ROOT/bin/loop-enginner" doctor 2>&1)" || rc_doc2=$?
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
