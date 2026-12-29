#!/usr/bin/env bash
# Sessoes do loop sem MCP e conectores do usuario por padrao (opt-in com
# LOOP_ENGINNER_ALLOW_MCP=1). Prova real por provider: docs/arquivo/EXECUTION.md (A1).
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# shellcheck source=tests/lib.sh
. "$ROOT/tests/lib.sh"

mkdir -p "$TMP/bin"
# Grava argv (uma linha por chamada) e o XDG_CONFIG_HOME visto pelo provider.
cat > "$TMP/bin/provider" <<'MOCK'
#!/usr/bin/env bash
printf '%s\txdg=%s\t' "${0##*/}" "${XDG_CONFIG_HOME:-unset}" >> "$MOCK_ARGS"
printf '<%s>' "$@" >> "$MOCK_ARGS"
printf '\n' >> "$MOCK_ARGS"
if [ -n "${XDG_CONFIG_HOME:-}" ] && [ "${XDG_CONFIG_HOME}" != "${PARENT_XDG:-}" ]; then
  find "$XDG_CONFIG_HOME" -mindepth 1 | head -1 >> "$MOCK_ARGS.xdg-conteudo"
fi
exit 0
MOCK
chmod +x "$TMP/bin/provider"
for p in codex claude agy opencode; do ln -s provider "$TMP/bin/$p"; done
printf 'prompt de teste\n' > "$TMP/prompt.txt"

# call PROVIDER MODO [VAR=valor...]: roda adapter_<p>_run e devolve a linha do mock
call() {
  local p="$1" mode="$2"; shift 2
  : > "$TMP/args"
  env "$@" MOCK_ARGS="$TMP/args" PARENT_XDG="$TMP/xdg-pai" XDG_CONFIG_HOME="$TMP/xdg-pai" \
    PATH="$TMP/bin:/usr/bin:/bin" bash -c 'set -euo pipefail; source "$1/adapters/$2.sh"; "adapter_$2_run" "$3" "$4" ""' \
    _ "$ROOT" "$p" "$mode" "$TMP/prompt.txt" >/dev/null
  cat "$TMP/args"
}
has() { grep -qF -- "$2" <<< "$1"; }

for mode in impl verify; do
  # claude: so servidores de --mcp-config (nenhum) => zero MCP e conectores
  out="$(call claude "$mode")"; has "$out" '<--strict-mcp-config>' || fail "claude $mode sem --strict-mcp-config: $out"
  # sem settings de usuario: hooks e plugins do usuario nao rodam na sessao
  has "$out" '<--setting-sources><project,local>' || fail "claude $mode com settings de usuario: $out"
  out="$(call claude "$mode" LOOP_ENGINNER_ALLOW_MCP=1)"; ! has "$out" 'strict-mcp' && ! has "$out" 'setting-sources' || fail "claude $mode com opt-in ainda restrito"

  # codex: sem a config do usuario (MCP, plugins, hooks); a autenticacao continua
  out="$(call codex "$mode")"; has "$out" '<--ignore-user-config>' || fail "codex $mode sem --ignore-user-config: $out"
  out="$(call codex "$mode" LOOP_ENGINNER_ALLOW_MCP=1)"; ! has "$out" 'ignore-user-config' || fail "codex $mode com opt-in ainda ignora a config"

  # agy: nega toda ferramenta MCP (impl roda com skip-permissions)
  out="$(call agy "$mode")"; has "$out" '"deny":["mcp(*)"]' || fail "agy $mode sem deny mcp(*): $out"
  out="$(call agy "$mode" LOOP_ENGINNER_ALLOW_MCP=1)"; ! has "$out" 'mcp(*)' || fail "agy $mode com opt-in ainda nega MCP"

  # opencode: config global vazia (XDG_CONFIG_HOME proprio e vazio)
  rm -f "$TMP/args.xdg-conteudo"
  out="$(call opencode "$mode")"
  has "$out" "xdg=$TMP/xdg-pai" && fail "opencode $mode herdou a config global do usuario"
  has "$out" 'xdg=unset' && fail "opencode $mode sem XDG_CONFIG_HOME proprio"
  [ ! -s "$TMP/args.xdg-conteudo" ] || fail "opencode $mode com config global nao vazia"
  out="$(call opencode "$mode" LOOP_ENGINNER_ALLOW_MCP=1)"; has "$out" "xdg=$TMP/xdg-pai" || fail "opencode $mode com opt-in perdeu a config do usuario"
done
printf 'ok: quatro providers sem MCP por padrao em impl e verify, com opt-in LOOP_ENGINNER_ALLOW_MCP=1\n'

# o agy verify continua com terminal liberado (o deny se soma ao allow)
out="$(call agy verify)"; has "$out" '"allow":["command(*)"]' || fail "agy verify perdeu command(*): $out"
printf 'ok: agy verify mantem command(*) junto com deny mcp(*)\n'

# o diretorio de config vazio do opencode nao sobra depois da sessao
# (pasta propria: no /tmp comum, o que outro programa apaga derruba o find)
mkdir "$TMP/tmp-opencode"
export TMPDIR="$TMP/tmp-opencode"
before="$(find "$TMPDIR" -maxdepth 1 -name 'loop-enginner-opencode-xdg.*' | wc -l)"
call opencode impl >/dev/null
after="$(find "$TMPDIR" -maxdepth 1 -name 'loop-enginner-opencode-xdg.*' | wc -l)"
[ "$after" -eq "$before" ] || fail 'opencode deixou o XDG_CONFIG_HOME temporario para tras'
printf 'ok: opencode remove o XDG_CONFIG_HOME temporario\n'
