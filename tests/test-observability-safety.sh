#!/usr/bin/env bash
# Isolamento de processos, historico e consumo por execucao logica.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
REPO="$TMP/repo"
mkdir -p "$REPO/.loop-enginner/state" "$REPO/.loop-enginner/logs/logical-a/attempt-1" "$REPO/.loop-enginner/logs/logical-a/attempt-2"
git -C "$REPO" init -q
cat > "$REPO/.loop-enginner/state/run.tsv" <<'EOF'
META	schema_version	2
META	project	fixture
META	plan	plan-a
META	logical_run	logical-a
META	run	attempt-2
META	logs_root	.loop-enginner/logs/logical-a
META	log_dir	.loop-enginner/logs/logical-a/attempt-2
META	status	failed
META	started	1700000000
META	ended	1700000001
META	provider	claude
META	pid	99999999
META	pid_start	1
META	phase_cur	1
META	cycle	1
PHASE	1	skipped	0	pending pending pending pending	Titulo | literal
TASK	1	1	pending	Task
EOF
printf '1700000000\tphase_done\t1\tvelho\tother-plan\tlogical-a\tattempt-1\n' > "$REPO/.loop-enginner/state/history.tsv"
printf '1700000000\tphase_commit\t1\tdeadbeef|antigo|claude|1|1\tother-plan\tlogical-a\tattempt-1\n' >> "$REPO/.loop-enginner/state/history.tsv"
printf '{"type":"result","usage":{"input_tokens":999,"output_tokens":1}}\n' > "$REPO/.loop-enginner/logs/phase-01.cycle-1.log"
printf '{"type":"assistant","usage":{"input_tokens":999,"output_tokens":999}}\n{"type":"result","usage":{"input_tokens":10,"output_tokens":2}}\n' > "$REPO/.loop-enginner/logs/logical-a/attempt-1/phase-01.cycle-1.log"
printf '{"type":"result","usage":{"input_tokens":20,"output_tokens":3}}\n' > "$REPO/.loop-enginner/logs/logical-a/attempt-2/phase-01.cycle-1.log"
failures=0
check() {
  if "$@"; then printf 'ok: %s\n' "$1"; else printf 'FAIL: %s\n' "$1" >&2; failures=$((failures+1)); fi
}
watch_scope() (
  export LOOP_ENGINNER_LIB_ONLY=1
  source "$ROOT/lib/loop-watch.sh" "$REPO"
  read_state
  phase_counts
  [ "$PH_DONE" -eq 0 ] || return 1
  [ "$(watch_health 42)" = recovery_required ] || return 1
  [ "$(watch_process_count)" -eq 0 ] || return 1
)
check watch_scope
watch_identity() (
  export LOOP_ENGINNER_LIB_ONLY=1
  cd "$REPO"
  source "$ROOT/lib/loop-watch.sh" "$REPO"
  read_state
  local pid="$BASHPID" stat
  stat="$(cat "/proc/$pid/stat")"
  META[pid]="$pid"
  META[pid_start]="$(awk '{print $20}' <<< "${stat##*) }")"
  [ "$(watch_process_count)" -gt 0 ] || return 1
  META[pid_start]=0
  [ "$(watch_process_count)" -eq 0 ] || return 1
  [ "$(printf '\033]0;hostile\007safe\033[2J\033[31mRED\033[0m\r\b' | watch_plain)" = safeRED ] || return 1
)
check watch_identity
watch_two_repos() (
  export LOOP_ENGINNER_LIB_ONLY=1
  local other="$TMP/other-repo" pid stat count_a count_b
  mkdir -p "$other"
  (cd "$other" && exec sleep 30) &
  pid=$!
  trap 'kill "$pid" 2>/dev/null || true; wait "$pid" 2>/dev/null || true' EXIT
  # Espere o processo atingir o cwd correto antes de testar a fronteira.
  for _ in {1..100}; do
    [ "$(readlink -f "/proc/$pid/cwd" 2>/dev/null || true)" = "$other" ] && break
    sleep 0.01
  done
  source "$ROOT/lib/loop-watch.sh" "$REPO"
  read_state
  stat="$(cat "/proc/$pid/stat")"
  META[pid]="$pid"
  META[pid_start]="$(awk '{print $20}' <<< "${stat##*) }")"
  META[status]=running
  RECOVERY[supervisor_state]=idle
  count_b="$(watch_process_count)"
  [ "$count_b" -eq 0 ] && [ "$(watch_health "$count_b")" = heartbeat_stale ] || return 1
  REPO="$other"
  count_a="$(watch_process_count)"
  [ "$count_a" -gt 0 ] && [ "$(watch_health "$count_a")" = active ]
)
check watch_two_repos
bash "$ROOT/lib/report.sh" --target "$REPO" --md > "$TMP/report.md"
report_scope() {
  ! grep -q 'deadbeef\|done (\*)' "$TMP/report.md" || return 1
  grep -q 'in=30' "$TMP/report.md" || return 1
  grep -q 'out=5' "$TMP/report.md" || return 1
  grep -qF 'Titulo \| literal' "$TMP/report.md" || return 1
}
check report_scope
mixed_scope() {
  printf 'tokens used\n100\n' > "$REPO/.loop-enginner/logs/logical-a/attempt-2/phase-02.cycle-1.log"
  bash "$ROOT/lib/report.sh" --target "$REPO" --md > "$TMP/mixed.md"
  grep -q 'total=135' "$TMP/mixed.md"
}
check mixed_scope
partial_scope() {
  printf 'sessao sem metrica\n' > "$REPO/.loop-enginner/logs/logical-a/attempt-2/phase-01.verify-1.log"
  bash "$ROOT/lib/report.sh" --target "$REPO" --md > "$TMP/partial.md"
  grep -q 'parcial (3/4 logs com contagem)' "$TMP/partial.md"
}
check partial_scope
legacy_scope() {
  sed -i '/META\tschema_version/d; /META\tlogs_root/d; /META\tlog_dir/d' "$REPO/.loop-enginner/state/run.tsv"
  bash "$ROOT/lib/report.sh" --target "$REPO" --md > "$TMP/legacy.md"
  grep -q 'legado' "$TMP/legacy.md" || return 1
  ! grep -q 'in=999' "$TMP/legacy.md" || return 1
}
check legacy_scope
python3 "$ROOT/tests/test-watch-pty.py" "$ROOT/lib/loop-watch.sh" "$REPO"
[ "$failures" -eq 0 ] || exit 1
