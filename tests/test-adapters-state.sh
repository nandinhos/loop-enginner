#!/usr/bin/env bash
# Diretorios de estado que cada provider precisa gravar sob --isolate
# (medidos com o provider real dentro do bwrap: aceite A2, docs/arquivo/EXECUTION.md).
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=tests/lib.sh
. "$ROOT/tests/lib.sh"

# state PROVIDER [VAR=valor...]
state() { local p="$1"; shift
  env -u CODEX_HOME -u CLAUDE_CONFIG_DIR -u CLAUDE_CODE_TMPDIR -u XDG_DATA_HOME -u XDG_CACHE_HOME -u XDG_STATE_HOME \
    HOME=/h "$@" bash -c 'source "$1/adapters/$2.sh"; "adapter_$2_meta" state_dirs' _ "$ROOT" "$p"; }
expect() { local got; got="$(state "$1" "${@:3}" | tr '\n' ' ')"; [ "$got" = "$2" ] || fail "$1 state_dirs: '$got' (esperado '$2')"; }

expect codex '/h/.codex '
expect codex '/c '              CODEX_HOME=/c
expect claude '/h/.claude /h/.claude.json /h/.local/state/claude '
expect claude '/cfg /s/claude /tmp-claude ' CLAUDE_CONFIG_DIR=/cfg CLAUDE_CODE_TMPDIR=/tmp-claude XDG_STATE_HOME=/s
expect agy '/h/.gemini/antigravity-cli /h/.gemini/antigravity /h/.config/antigravity '
expect opencode '/h/.local/share/opencode /h/.cache/opencode /h/.local/state/opencode '
expect opencode '/d/opencode /c/opencode /s/opencode ' XDG_DATA_HOME=/d XDG_CACHE_HOME=/c XDG_STATE_HOME=/s
printf 'ok: quatro adapters declaram os diretorios de estado medidos no A2\n'
