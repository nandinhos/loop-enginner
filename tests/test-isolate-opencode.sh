#!/usr/bin/env bash
# O OpenCode grava estado descartável no sandbox e preserva os arquivos do host.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=tests/lib.sh
. "$ROOT/tests/lib.sh"
# shellcheck source=/dev/null
source "$ROOT/lib/isolate.sh"
require_isolation compartilhada

# A HOME de teste fica visível sob a raiz somente leitura, fora do /tmp privado.
TMP="$(mktemp -d /var/tmp/isolate-opencode.XXXXXX)"
trap 'rm -rf "$TMP"' EXIT
fixture_home="$TMP/home"
xdg_data="$fixture_home/xdg-data"
xdg_cache="$fixture_home/xdg-cache"
xdg_state="$fixture_home/xdg-state"
unset LOOP_ENGINNER_OPENCODE_BIN LOOP_ENGINNER_FALLBACK_CHAIN LOOP_ENGINNER_HOOK
data="$xdg_data/opencode"
cache="$xdg_cache/opencode"
locks="$xdg_state/opencode/locks"
npm_cache="$fixture_home/.npm/_cacache"
mkdir -p "$TMP/bin" "$TMP/tmp" "$data/"{log,snapshot,storage,tool-output} "$cache" "$locks" "$npm_cache"
printf 'credencial de teste\n' > "$TMP/credencial-original"
install -m 600 "$TMP/credencial-original" "$data/auth.json"
originais=("$data/"opencode.db{,-wal,-shm} "$data/log/opencode.log"
           "$data/"{snapshot,storage,tool-output}/original "$cache/"models.json{,.sessao.tmp}
           "$locks/original")
for arquivo in "${originais[@]}"; do
  printf 'estado original\n' > "$arquivo"
done

cat > "$TMP/bin/opencode" <<'MOCK'
#!/usr/bin/env bash
set -euo pipefail
test "$1" = run
data="$XDG_DATA_HOME/opencode"
cache="$XDG_CACHE_HOME/opencode"
locks="$XDG_STATE_HOME/opencode/locks"
cmp -s "$data/auth.json" <(printf 'credencial de teste\n')
test -d "$HOME/.npm/_cacache"
for arquivo in "$data/"opencode.db{,-wal,-shm} "$data/log/opencode.log" \
               "$data/"{snapshot,storage,tool-output}/sessao "$locks/sessao"; do
  test ! -e "$arquivo"
  printf 'estado da sessão\n' > "$arquivo"
done
test ! -e "$cache/models.json"
test ! -e "$cache/models.json.sessao.tmp"
printf 'modelos da sessão\n' > "$cache/models.json.sessao.tmp"
mv -f -- "$cache/models.json.sessao.tmp" "$cache/models.json"
if (printf 'cache da sessão\n' > "$HOME/.npm/_cacache/sessao") 2>/dev/null; then
  printf 'A sessão conseguiu gravar no cache do npm\n' >&2
  exit 1
fi
printf 'ok\n' > result.txt
MOCK
chmod +x "$TMP/bin/opencode"

repo="$TMP/repo"
git_init_repo "$repo"
printf '## Phase 1: Entrega\n- [ ] Criar resultado\n' > "$repo/PHASES.md"
git -C "$repo" add PHASES.md
git -C "$repo" commit -qm base
( cd "$repo" && PATH="$TMP/bin:/usr/bin:/bin" HOME="$fixture_home" TMPDIR="$TMP/tmp" \
    XDG_DATA_HOME="$xdg_data" XDG_CACHE_HOME="$xdg_cache" XDG_STATE_HOME="$xdg_state" \
    bash "$ROOT/bin/loop-enginner" run --no-supervise --isolate --engine opencode \
    --no-verify --max-cycles 1 --test-cmd 'test -s result.txt' PHASES.md ) \
  > "$TMP/run.log" 2>&1 || { cat "$TMP/run.log"; fail 'run isolado do OpenCode falhou'; }

assert grep -qx ok "$repo/result.txt"
assert grep -q $'META\tstatus\tfinished' "$repo/.loop-enginner/state/run.tsv"
assert grep -q $'META\tisolate\tbwrap' "$repo/.loop-enginner/state/run.tsv"
for arquivo in "${originais[@]}"; do
  assert cmp -s "$arquivo" <(printf 'estado original\n')
done
for arquivo in "$data/"{snapshot,storage,tool-output}/sessao "$locks/sessao" "$npm_cache/sessao"; do
  assert_not test -e "$arquivo"
done
assert cmp -s "$TMP/credencial-original" "$data/auth.json"
printf 'ok: OpenCode isolado descarta estado da sessão e preserva a credencial\n'
