#!/usr/bin/env bash
# O Claude grava estado descartável no sandbox e preserva os arquivos do host.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=tests/lib.sh
. "$ROOT/tests/lib.sh"
# shellcheck source=/dev/null
source "$ROOT/lib/isolate.sh"
require_isolation compartilhada

# A HOME de teste fica visível sob a raiz somente leitura, fora do /tmp privado.
TMP="$(mktemp -d /var/tmp/isolate-claude.XXXXXX)"
trap 'rm -rf "$TMP"' EXIT
export HOME="$TMP/home"
export XDG_STATE_HOME="$HOME/xdg-state"
export TMPDIR="$TMP/tmp"
unset CLAUDE_CONFIG_DIR CLAUDE_CODE_TMPDIR
config="$HOME/.claude"
locks="$XDG_STATE_HOME/claude/locks"
mkdir -p "$TMP/bin" "$TMPDIR" "$config/sessions" "$config/projects" "$locks"
printf 'configuração original\n' > "$TMP/config-original"
cp "$TMP/config-original" "$HOME/.claude.json"
printf 'credencial de teste\n' > "$TMP/credencial-original"
install -m 600 "$TMP/credencial-original" "$config/.credentials.json"

cat > "$TMP/bin/claude" <<'MOCK'
#!/usr/bin/env bash
set -euo pipefail
config="$HOME/.claude"
cmp -s "$config/.credentials.json" <(printf 'credencial de teste\n')
cmp -s "$HOME/.claude.json" <(printf 'configuração original\n')
printf 'sessão\n' > "$config/sessions/sessao.json"
printf 'histórico\n' > "$config/projects/projeto.jsonl"
mkdir -p "$XDG_STATE_HOME/claude/locks"
printf 'trava\n' > "$XDG_STATE_HOME/claude/locks/sessao.lock"
if (printf 'configuração da sessão\n' > "$HOME/.claude.json.tmp" &&
    mv -f -- "$HOME/.claude.json.tmp" "$HOME/.claude.json") 2>/dev/null; then
  printf 'A sessão conseguiu substituir ~/.claude.json\n' >&2
  exit 1
fi
printf 'ok\n' > result.txt
printf '{"type":"result","is_error":false}\n'
MOCK
chmod +x "$TMP/bin/claude"

repo="$TMP/repo"
git_init_repo "$repo"
printf '## Phase 1: Entrega\n- [ ] Criar resultado\n' > "$repo/PHASES.md"
git -C "$repo" add PHASES.md
git -C "$repo" commit -qm base
( cd "$repo" && PATH="$TMP/bin:/usr/bin:/bin" \
    bash "$ROOT/bin/loop-enginner" run --no-supervise --isolate --engine claude \
    --no-verify --max-cycles 1 --test-cmd 'test -s result.txt' PHASES.md ) \
  > "$TMP/run.log" 2>&1 || { cat "$TMP/run.log"; fail 'run isolado do Claude falhou'; }

assert grep -qx ok "$repo/result.txt"
assert grep -q $'META\tstatus\tfinished' "$repo/.loop-enginner/state/run.tsv"
assert grep -q $'META\tisolate\tbwrap' "$repo/.loop-enginner/state/run.tsv"
assert_not test -e "$config/sessions/sessao.json"
assert_not test -e "$config/projects/projeto.jsonl"
assert_not test -e "$locks/sessao.lock"
assert_not test -e "$HOME/.claude.json.tmp"
assert cmp -s "$TMP/config-original" "$HOME/.claude.json"
assert cmp -s "$TMP/credencial-original" "$config/.credentials.json"
printf 'ok: Claude isolado grava estado descartável e preserva configuração e credencial\n'
