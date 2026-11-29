#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$TMP/bin"
cat > "$TMP/bin/bwrap" <<'EOF'
#!/usr/bin/env bash
touch "$PROVA_SANDBOX"
EOF
chmod +x "$TMP/bin/bwrap"
export PATH="$TMP/bin:$PATH" PROVA_SANDBOX="$TMP/sandbox-iniciado"
export LOOP_ENGINNER_LIB_ONLY=1
source "$ROOT/lib/loop.sh"
ISOLATE_MODE=bwrap
ISOLATE_STATE_BASE="$TMP/estado-base"
mkdir -m 700 "$ISOLATE_STATE_BASE"
fallback_adapter_ready() { return 0; }
adapter_falso_meta() { printf '/parcial\n'; return 42; }
if fallback_provider_meta_opt falso state_dirs > "$TMP/out" 2>&1; then
  printf 'FAIL: erro real do adapter foi convertido em sucesso\n' >&2
  exit 1
fi
fallback_adapter_ready() { return 1; }
if fallback_provider_meta_opt codex state_dirs > "$TMP/out" 2>&1; then
  printf 'FAIL: adapter indisponivel foi tratado como estado vazio\n' >&2
  exit 1
fi
if fallback_provider_meta_opt codex env_vars > "$TMP/out" 2>&1; then
  printf 'FAIL: adapter indisponivel foi tratado como variaveis vazias\n' >&2
  exit 1
fi
if _invoke_provider_cmd codex verify "$TMP/prompt" > "$TMP/out" 2>&1; then
  printf 'FAIL: sessao aceitou adapter indisponivel\n' >&2
  exit 1
fi
[ ! -e "$PROVA_SANDBOX" ] || { printf 'FAIL: sandbox iniciou sem adapter\n' >&2; exit 1; }
fallback_adapter_ready() { return 0; }
fallback_provider_meta() { return 42; }
if fallback_provider_meta_opt codex state_dirs > "$TMP/out" 2>&1; then
  printf 'FAIL: helper converteu falha de metadados em sucesso\n' >&2
  exit 1
fi
fallback_provider_meta_opt() { return 42; }
isolate_args() { ISOLATE_ARGS=(); }
if _invoke_provider_cmd codex verify "$TMP/prompt" > "$TMP/out" 2>&1; then
  printf 'FAIL: metadados de estado indisponiveis foram aceitos\n' >&2
  exit 1
fi
[ ! -e "$PROVA_SANDBOX" ] || { printf 'FAIL: provider iniciou sem metadados de estado\n' >&2; exit 1; }
fallback_provider_meta_opt() { return 0; }
_invoke_provider_cmd codex verify "$TMP/prompt" > "$TMP/out" 2>&1 || {
  printf 'FAIL: lista de estado vazia foi rejeitada\n' >&2; exit 1;
}
[ -e "$PROVA_SANDBOX" ] || { printf 'FAIL: sandbox nao iniciou com lista vazia\n' >&2; exit 1; }
rm "$PROVA_SANDBOX"
fallback_provider_meta_opt() { [ "$2" != env_vars ] || return 42; }
if _invoke_provider_cmd codex verify "$TMP/prompt" > "$TMP/out" 2>&1; then
  printf 'FAIL: erro em env_vars foi ignorado\n' >&2; exit 1
fi
[ ! -e "$PROVA_SANDBOX" ] || { printf 'FAIL: sandbox iniciou sem env_vars\n' >&2; exit 1; }
fallback_provider_meta_opt() { [ "$2" != state_layout ] || return 42; }
if _invoke_provider_cmd codex verify "$TMP/prompt" > "$TMP/out" 2>&1; then
  printf 'FAIL: erro em state_layout foi ignorado\n' >&2; exit 1
fi
[ ! -e "$PROVA_SANDBOX" ] || { printf 'FAIL: sandbox iniciou sem state_layout\n' >&2; exit 1; }
fallback_provider_meta_opt() { return 0; }
ISOLATE_STATE_BASE=""
if _invoke_provider_cmd codex verify "$TMP/prompt" > "$TMP/out" 2>&1; then
  printf 'FAIL: sessao isolada aceita sem raiz privada do estado\n' >&2; exit 1
fi
[ ! -e "$PROVA_SANDBOX" ] || { printf 'FAIL: sandbox iniciou sem raiz privada\n' >&2; exit 1; }
printf 'ok: falha de metadados impede inicio do provider isolado\n'
