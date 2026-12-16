#!/usr/bin/env bash
# log_model (lib/log-model.sh): o modelo que a CLI do provider anuncia no
# comeco do log, antes de qualquer texto do modelo. As formas positivas sao as
# dos logs reais da auditoria (OpenCode 1.18.33, Codex 0.172.0, Claude Code);
# as negativas sao a mesma linha escrita por quem nao e a CLI.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=tests/lib.sh
. "$ROOT/tests/lib.sh"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
[ -f "$ROOT/lib/log-model.sh" ] || fail 'lib/log-model.sh ausente'
# shellcheck source=lib/log-model.sh
. "$ROOT/lib/log-model.sh"

caso() { printf '%b' "$2" > "$TMP/$1.log"; }

# --- formas reais -------------------------------------------------------------
caso oc-impl "\033[0m\n> build · minimax-m4\n\033[0m\n\033[0m→ \033[0mRead .\nFase concluida.\n"
caso oc-verify "\033[0m\n> plan · gpt-6.1-terra-fast\n\033[0m\nTASK 1: DONE\n"
caso oc-barra "\033[0m\n> build · anthropic/claude-x:free\n\033[0m\n"
caso codex-impl 'OpenAI Codex v0.172.0\n--------\nworkdir: /tmp/x\nmodel: gpt-6.2-sol\nprovider: openai\n--------\nuser\nmodel: gpt-falso\n'
caso codex-verify '[codex] OpenAI Codex v0.172.0\n[codex] --------\n[codex] model: gpt-6.2-sol\n[codex] --------\n[codex] user\n'
caso claude-1 '{"type":"system","subtype":"init","cwd":"/x","tools":["Bash"],"model":"claude-sonnet-5-5","agents":[]}\n{"type":"assistant","message":{"model":"outro"}}\n'
caso claude-hook '{"type":"system","subtype":"hook_started"}\n{"type":"system","subtype":"hook_response"}\n{"type":"system","subtype":"init","cwd":"/x","model":"claude-opus-5-5"}\n'

# --- controles negativos ------------------------------------------------------
# a linha no corpo do proprio OpenCode, com o cabecalho ausente
caso neg-oc-corpo "\033[0m\nerro antes da resposta\n\033[0m\n> build · falso\n\033[0m\n"
# texto de outro provider que imita o cabecalho sem o ESC[0m da CLI
caso neg-texto '\n> build · falso\n\nresposta\n'
caso neg-linha1 '> build · falso\n\033[0m\n'
caso neg-oc-frase "\033[0m\n> build · falso com mais texto\n"
caso neg-codex-corpo 'Saida qualquer.\nOpenAI Codex v0.172.0\n--------\nmodel: falso\n--------\n'
caso neg-codex-sem-model 'OpenAI Codex v0.172.0\n--------\nworkdir: /tmp/x\n--------\nmodel: falso\n'
# init impresso depois de o agente ja ter falado, e init citado em texto puro
caso neg-claude-tarde '{"type":"system","subtype":"hook_started"}\n{"type":"user","message":"x"}\n{"type":"system","subtype":"init","model":"falso"}\n'
caso neg-claude-texto 'texto\n{"type":"system","subtype":"init","model":"falso"}\n'
caso neg-vazio ''

espera() { # <caso> <modelo esperado>
  local got
  got="$(log_model "$TMP/$1.log")" || fail "log_model saiu com erro em $1 ($ctx)"
  [ "$got" = "$2" ] || fail "$1 ($ctx): obtido '$got', esperado '$2'"
}
confere() {
  espera oc-impl minimax-m4
  espera oc-verify gpt-6.1-terra-fast
  espera oc-barra anthropic/claude-x:free
  espera codex-impl gpt-6.2-sol
  espera codex-verify gpt-6.2-sol
  espera claude-1 claude-sonnet-5-5
  espera claude-hook claude-opus-5-5
  local f
  for f in "$TMP"/neg-*.log; do espera "$(basename "$f" .log)" ''; done
}
[ "$(head -c 4 "$TMP/oc-impl.log")" = $'\033[0m' ] || fail 'fixture do OpenCode sem o ESC real'

# O cabecalho tem "·" (multibyte): mesmo resultado em todo awk e locale.
ctx=padrao; confere
n=0
for a in mawk gawk; do
  bin="$(command -v "$a" || true)"; [ -n "$bin" ] || continue
  mkdir -p "$TMP/bin-$a"; ln -sf "$bin" "$TMP/bin-$a/awk"
  for lc in C C.UTF-8; do
    ctx="$a $lc"
    ( export PATH="$TMP/bin-$a:$PATH" LC_ALL="$lc"; confere ) || exit 1
    n=$((n + 1))
  done
done
ctx=ausente
[ -z "$(log_model "$TMP/nao-existe.log")" ] || fail 'log ausente deveria dar vazio'
printf 'ok: modelo anunciado pela CLI no comeco do log (%s combinacoes de awk e locale)\n' "$n"
