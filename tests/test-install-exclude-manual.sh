#!/usr/bin/env bash
# Preservação de exclude manual entre worktrees + caminho real na saída do install:
# - repo neutro SEM .gitignore com '/.loop-enginner/' manual no exclude comum
# - install no principal e num worktree, uninstall dos dois em qualquer ordem
# - linha manual permanece no exclude comum e ambas as árvores ficam limpas
# - num worktree, a saída do install cita o caminho real do exclude comum (não '.git/info/exclude' literal)
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CLI="$ROOT/bin/loop-enginner"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }
assert() { "$@" >/dev/null 2>&1 || fail "assert falhou: $*"; }
assert_not() { ! "$@" >/dev/null 2>&1 || fail "assert_not falhou: $*"; }
clean() { [ -z "$(git -C "$1" status --porcelain)" ]; }

resolve_exclude() {
  local dir="$1" p d
  p="$(git -C "$dir" rev-parse --git-path info/exclude)"
  case "$p" in
    /*) ;;
    *) p="$dir/$p" ;;
  esac
  d="$(cd "$(dirname "$p")" && pwd -P)"
  printf '%s/%s' "$d" "$(basename "$p")"
}

new_repo_with_worktree() {
  local repo="$1" wt="$2" branch="$3"
  mkdir -p "$repo"
  git -C "$repo" init -q
  git -C "$repo" config user.email "test@example.invalid"
  git -C "$repo" config user.name "Loop Test"
  printf 'base\n' > "$repo/base.txt"
  git -C "$repo" add base.txt
  git -C "$repo" commit -qm "base"
  git -C "$repo" worktree add -q "$wt" -b "$branch"
}

# 1. Exclude manual antes do install: uninstall principal -> worktree preserva linha manual
REPO1="$TMP/repo1"
WT1="$TMP/wt1"
new_repo_with_worktree "$REPO1" "$WT1" "wt1-branch"
assert_not test -e "$REPO1/.gitignore"
EXCLUDE1="$(resolve_exclude "$REPO1")"
mkdir -p "$(dirname "$EXCLUDE1")"
printf '/.loop-enginner/\n' >> "$EXCLUDE1"

bash "$CLI" install --target "$REPO1" >/dev/null
bash "$CLI" install --target "$WT1" >/dev/null
assert grep -qxF 'exclude_added=0' "$REPO1/.loop-enginner/install.manifest"
assert grep -qxF 'exclude_added=0' "$WT1/.loop-enginner/install.manifest"
assert clean "$REPO1"
assert clean "$WT1"

bash "$CLI" uninstall --target "$REPO1" >/dev/null
assert grep -qxF '/.loop-enginner/' "$EXCLUDE1"
bash "$CLI" uninstall --target "$WT1" >/dev/null
assert grep -qxF '/.loop-enginner/' "$EXCLUDE1"
assert clean "$REPO1"
assert clean "$WT1"
printf 'ok: exclude manual preservado apos uninstall principal -> worktree\n'

# 2. Exclude manual antes do install: uninstall worktree -> principal preserva linha manual
REPO2="$TMP/repo2"
WT2="$TMP/wt2"
new_repo_with_worktree "$REPO2" "$WT2" "wt2-branch"
assert_not test -e "$REPO2/.gitignore"
EXCLUDE2="$(resolve_exclude "$REPO2")"
mkdir -p "$(dirname "$EXCLUDE2")"
printf '/.loop-enginner/\n' >> "$EXCLUDE2"

bash "$CLI" install --target "$REPO2" >/dev/null
bash "$CLI" install --target "$WT2" >/dev/null
assert grep -qxF 'exclude_added=0' "$REPO2/.loop-enginner/install.manifest"
assert grep -qxF 'exclude_added=0' "$WT2/.loop-enginner/install.manifest"

bash "$CLI" uninstall --target "$WT2" >/dev/null
assert grep -qxF '/.loop-enginner/' "$EXCLUDE2"
bash "$CLI" uninstall --target "$REPO2" >/dev/null
assert grep -qxF '/.loop-enginner/' "$EXCLUDE2"
assert clean "$REPO2"
assert clean "$WT2"
printf 'ok: exclude manual preservado apos uninstall worktree -> principal\n'

# 3. Install em worktree sem exclude previo: saida cita caminho do exclude comum (nao '.git/info/exclude' literal)
#    e posse e herdada quando o principal instala depois
REPO3="$TMP/repo3"
WT3="$TMP/wt3"
new_repo_with_worktree "$REPO3" "$WT3" "wt3-branch"
assert_not test -e "$REPO3/.gitignore"
EXCLUDE3="$(resolve_exclude "$WT3")"

out_wt="$(bash "$CLI" install --target "$WT3")"
assert grep -qF "$EXCLUDE3" <<< "$out_wt"
assert_not grep -qE '(^|[[:space:]])\.git/info/exclude([[:space:]]|$)' <<< "$out_wt"
assert grep -qxF 'exclude_added=1' "$WT3/.loop-enginner/install.manifest"
assert clean "$WT3"

bash "$CLI" install --target "$REPO3" >/dev/null
assert grep -qxF 'exclude_added=1' "$REPO3/.loop-enginner/install.manifest"
bash "$CLI" uninstall --target "$WT3" >/dev/null
assert grep -qxF '/.loop-enginner/' "$EXCLUDE3"
bash "$CLI" uninstall --target "$REPO3" >/dev/null
assert_not grep -qxF '/.loop-enginner/' "$EXCLUDE3"
assert clean "$REPO3"
assert clean "$WT3"
printf 'ok: saida do install em worktree cita exclude comum e herda posse do install\n'
