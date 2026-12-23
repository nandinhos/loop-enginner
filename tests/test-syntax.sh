#!/usr/bin/env bash
# Sintaxe de todos os scripts + shellcheck (severidade error) quando houver.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

# shellcheck source=tests/lib.sh
. "$ROOT/tests/lib.sh"

for f in "$ROOT/bin/loop-enginner" "$ROOT/install-global.sh" \
         "$ROOT/lib/loop.sh" "$ROOT/lib/loop-watch.sh" \
         "$ROOT/lib/supervisor.sh" "$ROOT/lib/report.sh" \
         "$ROOT/templates/hook.example.sh" "$ROOT"/tests/*.sh; do
  bash -n "$f" || fail "bash -n: $f"
  [ -x "$f" ] || fail "nao executavel: $f"
done
for f in "$ROOT"/adapters/*.sh "$ROOT/lib/fallback.sh" "$ROOT/lib/recovery.sh" "$ROOT/lib/duration.sh" "$ROOT/lib/proc.sh" "$ROOT/lib/term.sh" "$ROOT/lib/provider-version.sh" "$ROOT/lib/lessons.sh" "$ROOT/lib/log-model.sh" "$ROOT/lib/stream-result.sh"; do
  bash -n "$f" || fail "bash -n: $f"
done
printf 'ok: bash -n e +x em todos os scripts\n'

if command -v shellcheck >/dev/null 2>&1; then
  shellcheck -S error "$ROOT/bin/loop-enginner" "$ROOT/install-global.sh" \
    "$ROOT/lib/loop.sh" "$ROOT/lib/fallback.sh" "$ROOT/lib/recovery.sh" \
    "$ROOT/lib/duration.sh" "$ROOT/lib/proc.sh" "$ROOT/lib/term.sh" "$ROOT/lib/provider-version.sh" "$ROOT/lib/lessons.sh" "$ROOT/lib/log-model.sh" "$ROOT/lib/stream-result.sh" "$ROOT/lib/supervisor.sh" "$ROOT/lib/report.sh" "$ROOT/lib/loop-watch.sh" \
    "$ROOT"/adapters/*.sh "$ROOT"/tests/*.sh \
    || fail "shellcheck -S error"
  printf 'ok: shellcheck -S error\n'
else
  printf 'skip: shellcheck ausente\n'
fi

# A lib e os adapters nao podem voltar a acoplar nos nomes/projetos de origem.
if grep -nE 'RALPH_|RALPH-TASK|ralph\.sh|ralph-watch|\.phases/|bc-harness|claude-profiles|ralph-provider-bin|ralph-events|watcher-features|ralph-dispatch|ralph-watcher|ralph-codex-dispatch' \
     "$ROOT/lib/loop.sh" "$ROOT/lib/fallback.sh" "$ROOT/lib/recovery.sh" "$ROOT/lib/duration.sh" "$ROOT/lib/proc.sh" "$ROOT/lib/term.sh" "$ROOT/lib/provider-version.sh" "$ROOT/lib/lessons.sh" "$ROOT/lib/log-model.sh" "$ROOT/lib/stream-result.sh" "$ROOT/lib/supervisor.sh" "$ROOT/lib/report.sh" "$ROOT/lib/loop-watch.sh" "$ROOT"/adapters/*.sh; then
  fail "residuo de acoplamento na lib/adapters (ver acima)"
fi
printf 'ok: lib e adapters sem residuos de acoplamento\n'
