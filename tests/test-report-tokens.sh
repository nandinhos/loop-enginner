#!/usr/bin/env bash
# Tokens do relatorio: cada log e lido pelo formato do provider que o
# escreveu. O texto que o engine imprime (codigo, fixtures, logs antigos) nao
# entra na contagem. Formatos reais da auditoria:
# - Codex: banner "OpenAI Codex v" no inicio; a contagem e o ultimo rodape
#   "tokens used" do arquivo (no verify, com o prefixo "[codex] ");
# - Claude: toda linha do stream e um objeto JSON; o evento result pode
#   comecar por outro campo ({"duration_api_ms":...,"type":"result"}).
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

# Codex (impl): o engine imprimiu uma fixture de teste, um rodape velho e um
# evento JSON no meio da saida de um comando. So o rodape final conta.
cat > "$L/phase-01.cycle-1.log" <<'EOF'
OpenAI Codex v0.172.0
--------
workdir: /tmp/fixture
model: gpt-6.2-sol
--------
user
Implemente a fase.
exec
/usr/bin/zsh -lc "sed -n 100,110p tests/fixture.sh"
 succeeded in 0ms:
printf '{"type":"result","subtype":"success","model":"claude-sonnet-4","total_cost_usd":0.0425,"usage":{"input_tokens":1200,"cache_read_input_tokens":300,"output_tokens":450}}\n'
      printf 'tokens used\n10\n'
{"type":"result","usage":{"input_tokens":777,"output_tokens":7}}
tokens used
55
codex
Pronto.
tokens used
148,738
Pronto.
EOF

# Codex (verify): o transcript vem prefixado por "[codex] " (adapter).
cat > "$L/phase-01.verify-1.log" <<'EOF'
[codex] OpenAI Codex v0.172.0
[codex] --------
[codex] model: gpt-6.2-sol
[codex] user
[codex] Confira a fase.
[codex] tokens used
[codex] 14,600
TASK 1: DONE
EOF

# Claude (stream-json com stderr junto): aviso antes do stream, texto solto
# no meio e o result comecando por outro campo.
cat > "$L/phase-02.cycle-1.log" <<'EOF'
aviso do provider antes do stream
{"type":"system","subtype":"init","cwd":"/tmp/fixture"}
{"type":"assistant","message":{"content":[{"type":"text","text":"ok"}],"usage":{"input_tokens":5,"output_tokens":1}}}
{"type":"user","message":{"content":[{"type":"tool_result","content":"{\"type\":\"result\",\"usage\":{\"input_tokens\":888}}"}]}}
{"duration_api_ms":7232,"type":"result","subtype":"success","total_cost_usd":0.5,"usage":{"input_tokens":100,"output_tokens":20}}
tokens used
999
EOF

# Texto puro sem contagem (AGY, OpenCode): nada conta, nem JSON impresso.
printf 'Implementei a fase.\nLOOP-TASK 1 DONE\n' > "$L/phase-03.cycle-1.log"
printf 'Saida do comando: {"usage": {"input_tokens": 5, "output_tokens": 5}}\n' > "$L/phase-04.cycle-1.log"

bash "$ROOT/lib/report.sh" --target "$REPO" --md > "$TMP/report.md"
rep="$(cat "$TMP/report.md")"
assert_contains "$rep" 'in=100 · out=20 · total=163458' \
  'contagem errada: esperado o result do Claude e os rodapes finais do Codex (impl + verify)'
assert_contains "$rep" 'custo=$0.5000' 'custo errado: esperado so o result do Claude'
assert_contains "$rep" 'parcial (3/5 logs com contagem)' \
  'cobertura errada: so os logs com contagem no formato do provider contam'
for vazado in 1200 0.0425 777 888 999 ' 55'; do
  case "$rep" in *"$vazado"*) fail "texto impresso pelo engine entrou na contagem: $vazado" ;; esac
done
printf 'ok: tokens do relatorio vem so do formato de cada provider\n'
