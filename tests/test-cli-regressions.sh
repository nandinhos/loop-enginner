#!/usr/bin/env bash
# Contratos negativos de configuracao e instalacao em fixtures descartaveis.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CLI="$ROOT/bin/loop-enginner"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }
repo() {
  mkdir -p "$1"
  git -C "$1" init -q
  git -C "$1" config user.name 'Loop Test'
  git -C "$1" config user.email 'test@example.invalid'
  printf 'base\n' > "$1/base.txt"
  git -C "$1" add base.txt
  git -C "$1" commit -qm base
}

case "${1:-all}" in
  config|all)
    REPO="$TMP/config"
    repo "$REPO"
    bash "$CLI" install --target "$REPO" >/dev/null
    CFG="$REPO/.loop-enginner/config.env"
    VALUE='printf '\''%s'\'' "hello world"'
    bash "$CLI" config --target "$REPO" --engine agy --model model-a --effort high \
      --fallback-chain 'agy opencode' --test-cmd "$VALUE" >/dev/null
    actual="$(bash -c 'source "$1"; printf "%s" "${LOOP_ENGINNER_TEST_CMD-}"' _ "$CFG")"
    [ "$actual" = "$VALUE" ] || fail 'config nao preservou aspas'
    printf 'LOOP_ENGINNER_MAX_RECOVERIES=0\n' >> "$CFG"
    bash "$CLI" config --target "$REPO" --effort low >/dev/null
    actual="$(bash -c 'source "$1"; printf "%s|%s|%s" "$LOOP_ENGINNER_TEST_CMD" "$LOOP_ENGINNER_FALLBACK_CHAIN" "$LOOP_ENGINNER_MAX_RECOVERIES"' _ "$CFG")"
    [ "$actual" = "$VALUE|agy opencode|0" ] || fail 'update parcial perdeu valores/customizacao'
    VALUE=$'printf '\''%s'\'' "$HOME" `literal` \\ valor\nsegunda linha'
    bash "$CLI" config --target "$REPO" --test-cmd "$VALUE" >/dev/null
    actual="$(bash -c 'source "$1"; printf "%s" "$LOOP_ENGINNER_TEST_CMD"' _ "$CFG")"
    [ "$actual" = "$VALUE" ] || fail 'config nao preservou dolar/backticks/newline'
    bash "$CLI" config --target "$REPO" --test-cmd '' --fallback-chain '' --model '' >/dev/null
    actual="$(bash -c 'source "$1"; printf "%s|%s|%s" "$LOOP_ENGINNER_TEST_CMD" "$LOOP_ENGINNER_FALLBACK_CHAIN" "$LOOP_ENGINNER_AGY_MODEL"' _ "$CFG")"
    [ "$actual" = '||' ] || fail 'limpeza explicita ignorada'
    before="$(sha256sum "$CFG")"
    if bash "$CLI" config --target "$REPO" --engine invalid > "$TMP/invalid.log" 2>&1; then fail 'engine invalida aceita'; fi
    [ "$before" = "$(sha256sum "$CFG")" ] || fail 'config invalida substituiu anterior'
    if bash "$CLI" config --target "$REPO" --model > "$TMP/missing.log" 2>&1; then fail 'valor ausente aceito'; fi
    grep -q 'exige' "$TMP/missing.log" || fail 'valor ausente sem diagnostico amigavel'
    if bash "$CLI" config --target "$REPO" --unknown > /dev/null 2>&1; then fail 'flag desconhecida aceita'; fi
    OTHER="$TMP/defaults"
    repo "$OTHER"
    bash "$CLI" config --target "$OTHER" --engine codex >/dev/null
    actual="$(bash -c 'source "$1"; printf "%s" "${LOOP_ENGINNER_CODEX_MODEL-}"' _ "$OTHER/.loop-enginner/config.env")"
    [ -z "$actual" ] || fail 'default de modelo pertence a outro provider'
    for provider in claude opencode; do
      OTHER="$TMP/defaults-$provider"
      repo "$OTHER"
      bash "$CLI" config --target "$OTHER" --engine "$provider" >/dev/null
      actual="$(bash -c 'source "$1"; printf "%s|%s|%s" "${LOOP_ENGINNER_AGY_MODEL-}" "${LOOP_ENGINNER_CODEX_MODEL-}" "${LOOP_ENGINNER_OPENCODE_MODEL-}"' _ "$OTHER/.loop-enginner/config.env")"
      [ "$actual" = '||' ] || fail "default de $provider herdou modelo de outro provider"
    done
    printf 'ok: configuracao literal, merge parcial, defaults e argumentos\n'
    ;;
esac

case "${1:-all}" in
  manifest|all)
    REPO="$TMP/manifest"
    repo "$REPO"
    bash "$CLI" install --target "$REPO" >/dev/null
    printf 'sentinela\n' > "$REPO/sentinel.txt"
    printf 'file=.loop-enginner/../sentinel.txt\n' >> "$REPO/.loop-enginner/install.manifest"
    if bash "$CLI" uninstall --target "$REPO" > "$TMP/manifest.log" 2>&1; then fail 'manifest traversal aceito'; fi
    [ -f "$REPO/sentinel.txt" ] || fail 'sentinela removida'
    [ -f "$REPO/.loop-enginner/config.env.example" ] || fail 'manifest invalido causou remocao parcial'
    LINKREPO="$TMP/link-repo"
    repo "$LINKREPO"
    mkdir -p "$TMP/externo"
    printf 'sentinela\n' > "$TMP/externo/sentinel.txt"
    ln -s "$TMP/externo" "$LINKREPO/.loop-enginner"
    if bash "$CLI" install --target "$LINKREPO" > /dev/null 2>&1; then fail 'install aceitou raiz symlink'; fi
    if bash "$CLI" uninstall --target "$LINKREPO" --purge > /dev/null 2>&1; then fail 'purge aceitou raiz symlink'; fi
    [ -f "$TMP/externo/sentinel.txt" ] || fail 'symlink removeu sentinela externa'
    RUNTIME="$TMP/runtime"
    repo "$RUNTIME"
    bash "$CLI" install --target "$RUNTIME" >/dev/null
    ln -s "$TMP/externo" "$RUNTIME/.loop-enginner/state"
    if bash "$CLI" uninstall --target "$RUNTIME" > /dev/null 2>&1; then fail 'uninstall aceitou runtime symlink'; fi
    [ -f "$RUNTIME/.loop-enginner/config.env.example" ] || fail 'runtime symlink causou remocao parcial'
    [ -f "$TMP/externo/sentinel.txt" ] || fail 'runtime symlink removeu externo'
    LOCKED="$TMP/locked"
    repo "$LOCKED"
    bash "$CLI" install --target "$LOCKED" >/dev/null
    git_dir="$(git -C "$LOCKED" rev-parse --absolute-git-dir)"
    exec {lock_fd}<"$git_dir"
    flock -n "$lock_fd"
    if bash "$CLI" uninstall --target "$LOCKED" > /dev/null 2>&1; then fail 'uninstall aceitou repo em uso'; fi
    [ -f "$LOCKED/.loop-enginner/config.env.example" ] || fail 'uninstall ativo alterou instalacao'
    flock -u "$lock_fd"
    exec {lock_fd}<&-
    printf 'ok: manifest validado integralmente e raiz symlink recusada\n'
    ;;
esac

case "${1:-all}" in
  worktree|all)
    REPO="$TMP/main"
    WT="$TMP/worktree com espaco"
    repo "$REPO"
    printf '## Phase 1: Worktree\n- [ ] Criar resultado\n' > "$REPO/PHASES.md"
    git -C "$REPO" add PHASES.md
    git -C "$REPO" commit -qm plano
    git -C "$REPO" worktree add -qb other "$WT"
    bash "$CLI" install --target "$WT" >/dev/null
    [ -z "$(git -C "$WT" status --porcelain)" ] || fail 'worktree suja apos install'
    mkdir -p "$TMP/worktree-bin"
    cat > "$TMP/worktree-bin/codex" <<'MOCK'
#!/usr/bin/env bash
cat >/dev/null
printf 'entrega\n' > resultado.txt
printf 'LOOP-TASK 1 DONE\n'
MOCK
    chmod +x "$TMP/worktree-bin/codex"
    PATH="$TMP/worktree-bin:/usr/bin:/bin" bash "$CLI" run --target "$WT" --no-supervise \
      --engine codex --no-verify --test-cmd 'test -s resultado.txt' PHASES.md > "$TMP/worktree-run.log" 2>&1 \
      || { cat "$TMP/worktree-run.log"; fail 'run em worktree falhou'; }
    [ -z "$(git -C "$WT" status --porcelain)" ] || fail 'worktree suja apos run'
    grep -q $'META\tstatus\tfinished' "$WT/.loop-enginner/state/run.tsv" || fail 'worktree sem status finished'
    [ "$(git -C "$WT" log -1 --format=%s)" = 'feat(phase-1): Worktree' ] || fail 'worktree sem commit de fase'
    bash "$CLI" install --target "$REPO" >/dev/null
    bash "$CLI" uninstall --target "$WT" >/dev/null
    [ -z "$(git -C "$REPO" status --porcelain)" ] || fail 'uninstall removeu exclude compartilhado ainda usado'
    OTHER="$TMP/newline"
    repo "$OTHER"
    printf 'custom-sem-newline' > "$OTHER/.git/info/exclude"
    bash "$CLI" install --target "$OTHER" >/dev/null
    grep -qxF 'custom-sem-newline' "$OTHER/.git/info/exclude" || fail 'exclude concatenado'
    grep -qxF '/.loop-enginner/' "$OTHER/.git/info/exclude" || fail 'exclude nao registrado'
    PRE="$TMP/preexisting"
    repo "$PRE"
    printf '/.loop-enginner/\n' >> "$PRE/.git/info/exclude"
    bash "$CLI" install --target "$PRE" >/dev/null
    (cd "$PRE" && bash "$CLI" uninstall >/dev/null)
    grep -qxF '/.loop-enginner/' "$PRE/.git/info/exclude" || fail 'exclude preexistente removido'
    printf 'ok: worktree, exclude compartilhado e newline\n'
    ;;
esac
