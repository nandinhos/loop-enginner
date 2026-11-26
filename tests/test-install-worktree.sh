#!/usr/bin/env bash
# Install/uninstall em git worktree:
# - exclude resolvido via git rev-parse --git-path info/exclude (comum a todos os worktrees)
# - arvore do worktree sem .gitignore permanece limpa apos install
# - multi-worktree: uninstall preserva exclude se houver outro checkout com .loop-enginner/
# - uninstall do ultimo checkout remove a linha do exclude comum
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CLI="$ROOT/bin/loop-enginner"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }
assert() { "$@" >/dev/null 2>&1 || fail "assert falhou: $*"; }
assert_not() { ! "$@" >/dev/null 2>&1 || fail "assert_not falhou: $*"; }
clean() { [ -z "$(git -C "$1" status --porcelain)" ]; }

# 1. Cenario: repo neutro sem .gitignore + worktree unico
REPO1="$TMP/repo1"
mkdir -p "$REPO1"
git -C "$REPO1" init -q
git -C "$REPO1" config user.email "test@example.invalid"
git -C "$REPO1" config user.name "Loop Test"
printf 'base\n' > "$REPO1/base.txt"
git -C "$REPO1" add base.txt
git -C "$REPO1" commit -qm "base"

WT1="$TMP/wt1"
git -C "$REPO1" worktree add -q "$WT1" -b wt1-branch
assert clean "$WT1"

EXCLUDE1="$(git -C "$WT1" rev-parse --git-path info/exclude)"
case "$EXCLUDE1" in
  /*) ;;
  *) EXCLUDE1="$WT1/$EXCLUDE1" ;;
esac

# Install no worktree: deve gravar no exclude comum e status do worktree deve ficar limpo
bash "$CLI" install --target "$WT1" >/dev/null
assert test -f "$WT1/.loop-enginner/install.manifest"
assert grep -qxF '/.loop-enginner/' "$EXCLUDE1"
assert clean "$WT1"
printf 'ok: install em worktree unico mantem status limpo e grava no exclude comum\n'

# Uninstall no worktree unico: deve remover linha do exclude comum e deixar arvore limpa
bash "$CLI" uninstall --target "$WT1" >/dev/null
assert_not grep -qxF '/.loop-enginner/' "$EXCLUDE1"
assert clean "$WT1"
assert clean "$REPO1"
printf 'ok: uninstall em worktree unico remove linha do exclude comum e deixa arvore limpa\n'

# 2. Cenario: install no checkout principal E num worktree
REPO2="$TMP/repo2"
mkdir -p "$REPO2"
git -C "$REPO2" init -q
git -C "$REPO2" config user.email "test@example.invalid"
git -C "$REPO2" config user.name "Loop Test"
printf 'base\n' > "$REPO2/base.txt"
git -C "$REPO2" add base.txt
git -C "$REPO2" commit -qm "base"

WT2="$TMP/wt2"
git -C "$REPO2" worktree add -q "$WT2" -b wt2-branch

EXCLUDE2="$(git -C "$REPO2" rev-parse --git-path info/exclude)"
case "$EXCLUDE2" in
  /*) ;;
  *) EXCLUDE2="$REPO2/$EXCLUDE2" ;;
esac

# Install em ambos
bash "$CLI" install --target "$REPO2" >/dev/null
assert clean "$REPO2"

bash "$CLI" install --target "$WT2" >/dev/null
assert clean "$WT2"
assert grep -qxF '/.loop-enginner/' "$EXCLUDE2"

# Uninstall do worktree: deve preservar linha de exclude (principal ainda ativo)
out_wt="$(bash "$CLI" uninstall --target "$WT2")"
assert grep -qxF '/.loop-enginner/' "$EXCLUDE2"
assert clean "$REPO2"
assert clean "$WT2"
assert grep -qF "preservada" <<< "$out_wt"
printf 'ok: uninstall do worktree preserva linha de exclude se principal ainda contem .loop-enginner/\n'

# Uninstall do checkout principal: agora deve remover linha do exclude comum
out_main="$(bash "$CLI" uninstall --target "$REPO2")"
assert_not grep -qxF '/.loop-enginner/' "$EXCLUDE2"
assert clean "$REPO2"
assert clean "$WT2"
printf 'ok: uninstall do principal remove linha do exclude comum apos desinstalacao dos demais worktrees\n'

# 3. Cenario: ordem invertida (uninstall do principal primeiro, depois do worktree)
REPO3="$TMP/repo3"
mkdir -p "$REPO3"
git -C "$REPO3" init -q
git -C "$REPO3" config user.email "test@example.invalid"
git -C "$REPO3" config user.name "Loop Test"
printf 'base\n' > "$REPO3/base.txt"
git -C "$REPO3" add base.txt
git -C "$REPO3" commit -qm "base"

WT3="$TMP/wt3"
git -C "$REPO3" worktree add -q "$WT3" -b wt3-branch

EXCLUDE3="$(git -C "$REPO3" rev-parse --git-path info/exclude)"
case "$EXCLUDE3" in
  /*) ;;
  *) EXCLUDE3="$REPO3/$EXCLUDE3" ;;
esac

bash "$CLI" install --target "$REPO3" >/dev/null
bash "$CLI" install --target "$WT3" >/dev/null

out_main3="$(bash "$CLI" uninstall --target "$REPO3")"
assert grep -qxF '/.loop-enginner/' "$EXCLUDE3"
assert clean "$WT3"
assert grep -qF "preservada" <<< "$out_main3"

bash "$CLI" uninstall --target "$WT3" >/dev/null
assert_not grep -qxF '/.loop-enginner/' "$EXCLUDE3"
assert clean "$REPO3"
assert clean "$WT3"
printf 'ok: ordem inversa de uninstall tambem preserva exclude e remove no ultimo checkout\n'
