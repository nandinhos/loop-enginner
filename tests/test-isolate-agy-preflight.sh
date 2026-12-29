#!/usr/bin/env bash
# Preflight do AGY sob --isolate: a sessao grava no worktree e pode ter trocado o
# executavel que mora nele. Ele nunca roda no host. O mock so consegue gravar em
# calls fora do sandbox: cada linha ali e uma execucao no host.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap '[ -n "${KEEP_TMP:-}" ] || rm -rf "$TMP"' EXIT

# shellcheck source=tests/lib.sh
. "$ROOT/tests/lib.sh"
# shellcheck source=tests/hermetic.sh
. "$ROOT/tests/hermetic.sh"
hermetic_reset
# shellcheck source=tests/agy-preflight-lib.sh
. "$ROOT/tests/agy-preflight-lib.sh"

# shellcheck source=/dev/null
. "$ROOT/lib/isolate.sh"
require_isolation compartilhada
mkdir -p "$TMP/home" "$TMP/tmpdir"
ISO=(HOME="$TMP/home" TMPDIR="$TMP/tmpdir" LOOP_ENGINNER_AGY_EFFORT=low)
must_run iso-fora "${ISO[@]}" -- --no-supervise --engine agy --isolate
expect_calls iso-fora probe 2
expect_calls iso-fora session 0
for caso in relativo absoluto link; do
  repo="$TMP/repo-iso-$caso"
  new_repo "$repo"
  mkdir "$repo/tools"
  bin=tools/agy
  case "$caso" in
    link)     ln -s "$TMP/bin/agy" "$repo/tools/agy" ;;
    absoluto) cp "$TMP/bin/agy" "$repo/tools/agy"; ln -s "$repo/tools/agy" "$TMP/bin/agy-por-link"; bin="$TMP/bin/agy-por-link" ;;
    *)        cp "$TMP/bin/agy" "$repo/tools/agy" ;;
  esac
  git -C "$repo" add tools
  git -C "$repo" commit -qm agy
  must_run "iso-$caso" "${ISO[@]}" LOOP_ENGINNER_AGY_BIN="$bin" -- --no-supervise --engine agy --isolate
  [ ! -e "$TMP/mock-iso-$caso/calls" ] || die_log "iso-$caso" 'executavel do worktree rodou no host'
  in_log "iso-$caso" "modelo e esforco de 'agy' nao conferidos"
done
printf 'ok: sob --isolate, executavel do worktree nao roda no host\n'
