#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

# shellcheck source=tests/lib.sh
. "$ROOT/tests/lib.sh"
# shellcheck source=/dev/null
. "$ROOT/lib/isolate.sh"
require_isolation compartilhada

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
repo="$TMP/repo"
marca_sail="$TMP/sonda-sail"
git_init_repo "$repo"
mkdir -p "$TMP/bin" "$TMP/codex-home" "$TMP/tmpdir" "$repo/vendor/bin"
export CODEX_HOME="$TMP/codex-home"
export TMPDIR="$TMP/tmpdir"
printf 'cfg\n' > "$CODEX_HOME/config.toml"
printf 'credencial de teste\n' > "$CODEX_HOME/auth.json"
chmod 600 "$CODEX_HOME/auth.json"

touch "$repo/artisan"
printf '## Phase 1: Entrega\n- [ ] Criar resultado\n' > "$repo/PHASES.md"
{
  cat <<'MOCK'
#!/usr/bin/env bash
set -euo pipefail
MOCK
  printf 'marca_sail=%q\n' "$marca_sail"
  cat <<'MOCK'
case "${1:-}" in
  ps)
    printf 'sonda\n' > "$marca_sail"
    printf 'Up\n'
    ;;
  test) test -s result.txt ;;
  *) exit 1 ;;
esac
MOCK
} > "$repo/vendor/bin/sail"
cat > "$TMP/bin/codex" <<'MOCK'
#!/usr/bin/env bash
set -euo pipefail
cat > /dev/null
printf 'chamada\n' >> .mock-chamadas
printf 'ok\n' > result.txt
printf 'TASK 1: DONE\n'
MOCK
chmod +x "$repo/vendor/bin/sail" "$TMP/bin/codex"
printf '/.mock-chamadas\n' >> "$repo/.git/info/exclude"
git -C "$repo" add -f artisan vendor/bin/sail PHASES.md
git -C "$repo" commit -qm base

run_sail() {
  (cd "$repo" && PATH="$TMP/bin:/usr/bin:/bin" LOOP_ENGINNER_ISOLATE=off \
    bash "$ROOT/bin/loop-enginner" run --no-supervise --no-verify --engine codex \
    --max-cycles 1 --debug-rounds 0 --test-cmd "vendor/bin/sail test" "$@" PHASES.md)
}

rc=0
out="$(run_sail --isolate 2>&1)" || rc=$?
assert_not test -e "$marca_sail"
assert test "$rc" -ne 0
assert_contains "$out" 'Laravel Sail com --isolate' 'preflight deve recusar Sail sob isolamento'
assert_not test -e "$repo/.mock-chamadas"

out="$(run_sail 2>&1)" || { printf '%s\n' "$out" >&2; fail 'run sem isolamento falhou'; }
assert test -s "$marca_sail"
assert_contains "$out" 'Sail: containers de pe' 'preflight sem isolamento deve consultar o Sail'
assert test -s "$repo/.mock-chamadas"
printf 'ok: Sail recusado sob isolamento; sonda preservada no run comum\n'
