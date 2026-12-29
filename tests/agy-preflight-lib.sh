#!/usr/bin/env bash
# agy-preflight-lib.sh — engines falsos e helpers de test-agy-preflight.sh e
# test-isolate-agy-preflight.sh. Carregado com '.', com TMP, ROOT e tests/lib.sh
# prontos. O mock do AGY resolve a selecao como a CLI 1.5.32 (o esforco faz parte
# do nome do modelo) e nunca chama engine real.

mkdir -p "$TMP/bin"
# calls: tipo (version, probe, session), modo, diretorio e argv sem o prompt.
cat > "$TMP/bin/agy" <<'MOCK'
#!/usr/bin/env bash
kind=session; mode=impl; line=""; model=""; effort=""; prev=""
for a in "$@"; do
  case "$a" in
    --version)      kind=version ;;
    --print=/model) kind=probe ;;
    --print=*)      ;;
    *)              line+="<$a>" ;;
  esac
  [ "$a" != plan ] || mode=verify
  case "$prev" in --model) model="$a" ;; --effort) effort="$a" ;; esac
  prev="$a"
done
printf '%s\t%s\t%s\t%s\n' "$kind" "$mode" "$PWD" "$line" >> "$MOCK_DIR/calls"

case "$kind" in
  version) printf '%s\n' "${MOCK_VERSION-1.5.32}"; exit 0 ;;
  probe)
    if [ -n "${MOCK_DAEMON:-}" ]; then sleep 120 & printf '%s\n' "$!" > "$MOCK_DAEMON"; fi
    case "${MOCK_PROBE:-}" in
      texto)  printf 'Claro! Qual modelo voce quer usar?\n'; exit 0 ;;
      rc)     printf 'gemini-4-hydrogen-low\tGemini 4 Hydrogen (Low)\n'; exit 3 ;;
      trava)  trap '' TERM; while :; do sleep 1; done ;;
      depois) [ ! -e "$MOCK_DIR/caiu" ] || { printf 'error: invalid model selection: offline\n' >&2; exit 1; } ;;
    esac
    sufixo=""
    case "$model" in
      ""|gemini-4-hydrogen) sufixo="${effort:-medium}" ;;
      gemini-4-hydrogen-*)  sufixo="${model##*-}"
        if [ -n "$effort" ] && [ "$effort" != "$sufixo" ]; then
          printf 'error: invalid model selection (--model "%s" --effort "%s"): --model %s conflicts with --effort=%s\n' \
            "$model" "$effort" "$model" "$effort" >&2
          exit 1
        fi ;;
      *) printf 'error: invalid model selection (--model "%s" --effort "%s"): model %s is not recognized\n' \
           "$model" "$effort" "$model" >&2
         exit 1 ;;
    esac
    printf 'gemini-4-hydrogen-%s\tGemini 4 Hydrogen (%s)\n' "$sufixo" "$sufixo"
    exit 0 ;;
esac

if [ "$mode" = impl ]; then
  if [ "${MOCK_PROBE:-}" = depois ] && [ ! -e "$MOCK_DIR/caiu" ]; then
    : > "$MOCK_DIR/caiu"
    sleep 60
    exit 1
  fi
  printf 'ok\n' > result.txt
  printf 'LOOP-TASK 1 DONE\n'
else
  printf 'TASK 1: DONE\n'
fi
MOCK
cat > "$TMP/bin/codex" <<'MOCK'
#!/usr/bin/env bash
cat > /dev/null
printf 'codex\t-\t%s\t-\n' "$PWD" >> "$MOCK_DIR/calls"
if [ -n "${MOCK_CODEX_TRAVA:-}" ] && [ ! -e "$MOCK_DIR/travou" ]; then
  : > "$MOCK_DIR/travou"
  sleep 60
  exit 1
fi
printf 'ok\n' > result.txt
printf 'LOOP-TASK 1 DONE\nTASK 1: DONE\n'
MOCK
cat > "$TMP/bin/claude" <<'MOCK'
#!/usr/bin/env bash
printf 'claude\t-\t%s\t-\n' "$PWD" >> "$MOCK_DIR/calls"
printf 'ok\n' > result.txt
printf '%s\n' '{"type":"result","is_error":false,"result":"TASK 1: DONE"}'
MOCK
# Encurta so o prazo da sonda, e prova que ele existe e termina em KILL.
cat > "$TMP/bin/timeout" <<'MOCK'
#!/usr/bin/env bash
if [ "${MOCK_PROBE:-}" = trava ] && [[ " $* " == *" --print=/model "* ]]; then
  [ "$1 $2 $3" = "-k 2 30" ] || { printf 'prazo inesperado: %s\n' "$1 $2 $3" >&2; exit 99; }
  shift 3
  exec /usr/bin/timeout -k 1 1 "$@"
fi
exec /usr/bin/timeout "$@"
MOCK
chmod +x "$TMP/bin/"*

new_repo() {
  git_init_repo "$1"
  printf '## Phase 1: Entrega\n- [ ] Criar resultado\n' > "$1/PHASES.md"
  git -C "$1" add PHASES.md
  git -C "$1" commit -qm base
}

# run_case NOME [VAR=valor...] -- [args do run...]
run_case() {
  local name="$1"; shift
  local -a vars=()
  while [ "$1" != -- ]; do vars+=("$1"); shift; done
  shift
  mkdir -p "$TMP/mock-$name"
  [ -d "$TMP/repo-$name" ] || new_repo "$TMP/repo-$name"
  (
    cd "$TMP/repo-$name"
    env MOCK_DIR="$TMP/mock-$name" PATH="$TMP/bin:/usr/bin:/bin" ${vars[@]+"${vars[@]}"} \
      bash "$ROOT/bin/loop-enginner" run --max-cycles 1 --debug-rounds 0 \
        --test-cmd 'test -s result.txt' "$@" PHASES.md > "$TMP/run-$name.log" 2>&1
  )
}
die_log() { cat "$TMP/run-$1.log" >&2; cat "$TMP/mock-$1/calls" >&2 || true; fail "$1: $2"; }
must_run() { run_case "$@" || die_log "$1" 'o run deveria passar'; }
# calls NOME TIPO [MODO]: quantas chamadas daquele tipo.
calls() {
  [ -f "$TMP/mock-$1/calls" ] || { printf '0'; return 0; }
  awk -F '\t' -v k="$2" -v m="${3:-}" '$1 == k && (m == "" || $2 == m) { n++ } END { printf "%d", n }' "$TMP/mock-$1/calls"
}
expect_calls() { [ "$(calls "$1" "$2" "${4:-}")" -eq "$3" ] || die_log "$1" "esperava $3 chamada(s) $2 ${4:-}"; }
in_log() { grep -qF -- "$2" "$TMP/run-$1.log" || die_log "$1" "log sem: $2"; }

# must_reject NOME MODO TRECHO_DA_CLI [VAR=valor...] -- [args...]
must_reject() {
  local name="$1" mode="$2" text="$3" rc=0; shift 3
  run_case "$name" "$@" || rc=$?
  [ "$rc" -eq 1 ] || die_log "$name" "esperava saida 1, veio $rc"
  in_log "$name" "o AGY nao confirmou a sessao $mode"
  [ -z "$text" ] || in_log "$name" "$text"
  expect_calls "$name" session 0
  expect_calls "$name" codex 0
  expect_calls "$name" claude 0
}
