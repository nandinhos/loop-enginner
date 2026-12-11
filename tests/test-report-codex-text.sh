#!/usr/bin/env bash
# Relatorio de logs do Codex em texto (impl e verify), com a forma real do
# run 1 do debug no clone do spadaer (2026-12-09, Codex 0.172.0):
# - o rodape do verify sai intercalado com o stdout: "[codex] tokens used",
#   uma linha sem prefixo ("TASK 3: DONE") e so depois "[codex] 31,395". O
#   numero e a proxima linha com o MESMO prefixo do rodape;
# - o modelo vem do bloco de cabecalho: linha 1 "OpenAI Codex v", depois
#   "--------", linhas "chave: valor" e outro "--------". Uma linha "model:"
#   impressa no corpo (saida de comando, codigo) nao conta.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
. "$ROOT/tests/lib.sh"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
REPO="$TMP/repo"
L="$REPO/.loop-enginner/logs/logical-a/attempt-1"
mkdir -p "$REPO/.loop-enginner/state" "$L"
git -C "$REPO" init -q
cat > "$REPO/.loop-enginner/state/run.tsv" <<'EOF'
META	schema_version	2
META	project	fixture
META	plan	plan-a
META	logical_run	logical-a
META	run	attempt-1
META	logs_root	.loop-enginner/logs/logical-a
META	log_dir	.loop-enginner/logs/logical-a/attempt-1
META	status	done
META	started	1700000000
META	ended	1700000001
META	provider	codex
PHASE	1	done	1	pass pass pass pass	Fase
TASK	1	1	done	Task
EOF

cat > "$L/phase-01.cycle-1.log" <<'EOF'
OpenAI Codex v0.172.0
--------
workdir: /tmp/fixture
model: gpt-6.2-sol
provider: openai
approval: never
sandbox: danger-full-access
reasoning effort: none
reasoning summaries: none
session id: 00000000-0000-0000-0000-000000000001
--------
user
Implemente a fase.
exec
/usr/bin/zsh -lc "grep -n model config/app.php"
 succeeded in 0ms:
model: gpt-falso-do-corpo
codex
Pronto.
tokens used
94,365
Pronto.
EOF

cat > "$L/phase-01.verify-1.log" <<'EOF'
[codex] OpenAI Codex v0.172.0
[codex] --------
[codex] workdir: /tmp/fixture
[codex] model: gpt-6.2-sol
[codex] provider: openai
[codex] approval: never
[codex] sandbox: read-only
[codex] reasoning effort: none
[codex] reasoning summaries: none
[codex] session id: 00000000-0000-0000-0000-000000000002
[codex] --------
[codex] user
[codex] LOOP_ENGINNER_VERIFY
[codex] model: gpt-falso-do-prompt
[codex] codex
[codex] TASK 1: DONE
[codex] TASK 2: DONE
[codex] TASK 3: DONE
TASK 1: DONE
TASK 2: DONE
[codex] tokens used
TASK 3: DONE
[codex] 31,395
EOF

# Controle negativo: sem banner na linha 1, um bloco parecido no meio do log
# nao e cabecalho.
cat > "$L/phase-02.cycle-1.log" <<'EOF'
Saida de um comando qualquer.
OpenAI Codex v0.172.0
--------
model: gpt-falso-sem-banner
--------
EOF

bash "$ROOT/lib/report.sh" --target "$REPO" --md > "$TMP/report.md"
rep="$(cat "$TMP/report.md")"
assert_contains "$rep" 'total=125760' \
  'contagem errada: esperado 94.365 (impl) + 31.395 (verify com rodape intercalado)'
assert_contains "$rep" '| Modelos observados nos logs | `gpt-6.2-sol` |' \
  'modelo do cabecalho do Codex nao foi lido'
for falso in gpt-falso-do-corpo gpt-falso-do-prompt gpt-falso-sem-banner; do
  case "$rep" in *"$falso"*) fail "linha model: fora do cabecalho entrou no relatorio: $falso" ;; esac
done
printf 'ok: rodape intercalado do verify e modelo do cabecalho do Codex\n'
