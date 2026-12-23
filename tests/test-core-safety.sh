#!/usr/bin/env bash
# Regressao dos contratos de conclusao, planos e autoria de commits.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=tests/lib.sh
. "$ROOT/tests/lib.sh"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$TMP/bin"
cat > "$TMP/bin/codex" <<'MOCK'
#!/usr/bin/env bash
cat >/dev/null
if [[ "$*" == *read-only* ]]; then
  case "$CASE" in
    verify-error) printf 'TASK 1: DONE\n'; exit 7 ;;
    duplicate) printf 'TASK 1: DONE\nTASK 1: DONE\n' ;;
    range) printf 'TASK 99: DONE\n' ;;
    suffix) printf 'TASK 1: DONEgarbage\n' ;;
    missing) printf 'TASK 1: DONE\n' ;;
    many) for i in {1..12}; do printf 'TASK %s: DONE\n' "$i"; done ;;
    many-duplicate) for i in {1..11} 11; do printf 'TASK %s: DONE\n' "$i"; done ;;
    many-range) for i in {1..11} 13; do printf 'TASK %s: DONE\n' "$i"; done ;;
    incomplete) printf 'TASK 1: INCOMPLETE - falta implementacao\n' ;;
    *) printf 'TASK 1: DONE - arquivo conferido\n' ;;
  esac
else
  printf 'feature\n' > feature.txt
  if [ "$CASE" = autocommit ]; then
    git add feature.txt
    git commit -qm 'commit indevido do engine'
  elif [ "$CASE" = branch ]; then
    git checkout -qb branch-indevida
  fi
  printf 'LOOP-TASK 1 DONE\n'
fi
MOCK
chmod +x "$TMP/bin/codex"
failures=0
run_case() (
  local name="$1" expected="$2" tasks="${3:-1}" rc=0
  local repo="$TMP/$name"
  git_init_repo "$repo"
  printf '## Phase 1: Entrega\n- [ ] Criar feature\n' > "$repo/PHASES.md"
  local i
  for ((i = 2; i <= tasks; i++)); do printf -- '- [ ] Task %s\n' "$i" >> "$repo/PHASES.md"; done
  case "$name" in
    phase-duplicate) printf '## Phase 1: Outra\n- [ ] Outra task\n' >> "$repo/PHASES.md" ;;
    sparse) printf '## Phase 5: Entrega\n- [ ] Criar feature\n' > "$repo/PHASES.md" ;;
  esac
  git -C "$repo" add PHASES.md
  git -C "$repo" commit -qm base
  if [ "$name" = commit-rejected ]; then
    printf '#!/usr/bin/env bash\nexit 1\n' > "$repo/.git/hooks/pre-commit"
    chmod +x "$repo/.git/hooks/pre-commit"
  fi
  cd "$repo"
  local -a extra=()
  [ "$name" != sparse ] || extra=(--from 5)
  CASE="$name" PATH="$TMP/bin:$PATH" LOOP_ENGINNER_REPORT_SKIP=1 \
    bash "$ROOT/bin/loop-enginner" run --no-supervise --engine codex \
      --max-cycles 1 --test-cmd true "${extra[@]}" PHASES.md > "$TMP/$name.log" 2>&1 || rc=$?
  if [ "$expected" = fail ]; then
    if [ "$rc" -eq 0 ]; then cat "$TMP/$name.log"; printf 'FAIL: %s aceito indevidamente\n' "$name"; return 1; fi
    if grep -q $'META\tstatus\tfinished' .loop-enginner/state/run.tsv 2>/dev/null; then
      printf 'FAIL: %s marcado finished\n' "$name"; return 1
    fi
    if [ "$name" = commit-rejected ]; then
      [ "$(git rev-list --count HEAD)" -eq 1 ] || return 1
      [ -z "$(cat .loop-enginner/run/.progress 2>/dev/null || true)" ] || return 1
      [ -f feature.txt ] || return 1
    fi
  else
    if [ "$rc" -ne 0 ]; then cat "$TMP/$name.log"; printf 'FAIL: %s saiu %s\n' "$name" "$rc"; return 1; fi
    [ "$(git rev-list --count HEAD)" -eq 2 ] || return 1
    grep -q $'META\tstatus\tfinished' .loop-enginner/state/run.tsv || return 1
  fi
  printf 'ok: contrato %s\n' "$name"
)
for name in commit-rejected verify-error duplicate range suffix missing incomplete phase-duplicate autocommit branch many-duplicate many-range; do
  n=1
  case "$name" in duplicate|missing) n=2 ;; many-*) n=12 ;; esac
  if ! run_case "$name" fail "$n"; then failures=$((failures + 1)); fi
done
# Com 10 tasks ou mais, o ID tem que ser comparado como numero ("2" > "12" em texto).
for name in valid sparse many; do
  n=1
  [ "$name" != many ] || n=12
  if ! run_case "$name" pass "$n"; then failures=$((failures + 1)); fi
done
[ "$failures" -eq 0 ] || { printf 'FAIL: %s contratos violados\n' "$failures"; exit 1; }
