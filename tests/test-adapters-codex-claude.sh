#!/usr/bin/env bash
# Contrato dos providers codex e claude: argumentos de impl/verify, prompt,
# gate 0 e modelo default do verificador. Caracteriza o comportamento para a
# extracao em adapters/ (nenhum caso codex/claude no nucleo).
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap '[ -n "${KEEP_TMP:-}" ] || rm -rf "$TMP"' EXIT

# shellcheck source=tests/lib.sh
. "$ROOT/tests/lib.sh"

mkdir -p "$TMP/bin"
# Grava uma linha por chamada: provider, CLAUDECODE visivel?, argv com o
# texto do prompt (-p) trocado por <PROMPT>. O prompt vai para um arquivo.
cat > "$TMP/bin/provider" <<'MOCK'
#!/usr/bin/env bash
provider="${0##*/}"; next_is_prompt=0
n="$(cat "$MOCK_DIR/count" 2>/dev/null || printf 0)"; n=$((n + 1)); printf '%s' "$n" > "$MOCK_DIR/count"
line="$provider	claudecode=${CLAUDECODE:-unset}	"
for a in "$@"; do
  if [ "$next_is_prompt" -eq 1 ]; then
    printf '%s' "$a" > "$MOCK_DIR/prompt-$n"; line+="<PROMPT>"; next_is_prompt=0; continue
  fi
  [ "$a" = "-p" ] && next_is_prompt=1
  line+="<$a>"
done
printf '%s\n' "$line" >> "$MOCK_DIR/args"
printf '%s\n' "${CLAUDE_CODE_EFFORT_LEVEL:-unset}" > "$MOCK_DIR/effort-level-$n"
env | cut -d= -f1 | grep '^CLAUDE' | sort > "$MOCK_DIR/env-$n"
[ "$provider" = codex ] && cat > "$MOCK_DIR/prompt-$n"
printf 'ok\n' > result.txt
# Como o codex exec real: transcript (com eco da resposta) no stderr e so a
# mensagem final no stdout.
[ "$provider" = codex ] && printf 'codex\nTASK 1: DONE\ntokens used\n' >&2
printf 'LOOP-TASK 1 DONE\nTASK 1: DONE\n'
if [ "$provider" = claude ] && [ "${MOCK_NO_RESULT:-0}" != 1 ]; then
  printf '%s\n' '{"type":"result","is_error":false,"result":"TASK 1: DONE"}'
fi
exit 0
MOCK
chmod +x "$TMP/bin/provider"
ln -s provider "$TMP/bin/codex"
ln -s provider "$TMP/bin/claude"

# run_case NOME ENGINE [args extras do run...]: roda 1 fase com gate 3 ligado.
run_case() {
  local name="$1" engine="$2"; shift 2
  local repo="$TMP/repo-$name"
  mkdir -p "$repo" "$TMP/mock-$name"
  git_init_repo "$repo"
  printf '## Phase 1: Entrega\n- [ ] Criar resultado\n' > "$repo/PHASES.md"
  git -C "$repo" add PHASES.md
  git -C "$repo" commit -qm base
  (
    cd "$repo"
    CLAUDECODE=1 MOCK_DIR="$TMP/mock-$name" PATH="$TMP/bin:/usr/bin:/bin" \
      bash "$ROOT/bin/loop-enginner" run --no-supervise --engine "$engine" \
        --test-cmd 'test -s result.txt' "$@" PHASES.md > "$TMP/run-$name.log" 2>&1
  )
}

args_line() { sed -n "${2}p" "$TMP/mock-$1/args" | cut -f3; }

# 1. codex: impl com modelo/esforco via stdin, verify read-only
run_case codex codex --model cx-model --effort high || { cat "$TMP/run-codex.log"; fail 'run codex falhou'; }
[ "$(args_line codex 1)" = '<exec><--ignore-user-config><--sandbox><danger-full-access><--model><cx-model><-c><model_reasoning_effort=high><->' ] \
  || fail "codex impl argv: $(args_line codex 1)"
[ "$(args_line codex 2)" = '<exec><--ignore-user-config><--sandbox><read-only><->' ] || fail "codex verify argv: $(args_line codex 2)"
grep -q 'Criar resultado' "$TMP/mock-codex/prompt-1" || fail 'codex impl sem prompt no stdin'
! grep -q 'Protocolo de progresso' "$TMP/mock-codex/prompt-1" || fail 'codex recebeu protocolo LOOP-TASK'
[ "$(git -C "$TMP/repo-codex" rev-list --count HEAD)" -eq 2 ] || fail 'codex sem commit de fase'
printf 'ok: codex impl/verify com argumentos, stdin e sem protocolo LOOP-TASK\n'

# 2. codex: modelo do verificador so quando pedido
LOOP_ENGINNER_VERIFY_MODEL=cx-verify run_case codex-vm codex || { cat "$TMP/run-codex-vm.log"; fail 'run codex-vm falhou'; }
[ "$(args_line codex-vm 2)" = '<exec><--ignore-user-config><--sandbox><read-only><--model><cx-verify><->' ] \
  || fail "codex verify com modelo: $(args_line codex-vm 2)"
printf 'ok: codex verify recebe LOOP_ENGINNER_VERIFY_MODEL\n'

# 2b. codex: o eco do transcript (stderr) nao conta como veredito no gate 3
grep -q 'Gate 3 — 1/1 tasks confirmadas' "$TMP/run-codex.log" || { cat "$TMP/run-codex.log"; fail 'gate 3 do codex contou o eco do transcript'; }
v="$(ls "$TMP"/repo-codex/.loop-enginner/logs/*/*/phase-01.verify-1.log)"
grep -q '^\[codex\] TASK 1: DONE' "$v" || fail 'transcript do codex fora do log do verify'
[ "$(grep -c '^TASK 1: DONE' "$v")" -eq 1 ] || fail 'log do verify com mais de um veredito'
mkdir -p "$TMP/rc-bin"
printf '#!/bin/sh\ncat >/dev/null\necho transcript >&2\necho final\nexit 7\n' > "$TMP/rc-bin/codex"
chmod +x "$TMP/rc-bin/codex"
rc=0; PATH="$TMP/rc-bin:/usr/bin:/bin" bash -c 'set -o pipefail; source "$1/adapters/codex.sh"; adapter_codex_run verify "$2"' _ "$ROOT" "$ROOT/README.md" >/dev/null || rc=$?
[ "$rc" -eq 7 ] || fail "codex verify perdeu o exit code (rc=$rc)"
printf 'ok: codex verify mantem o transcript no log sem duplicar o veredito\n'

# 3. claude: impl em stream-json, verify com sonnet por default e so leitura
run_case claude claude --model cl-model --effort high || { cat "$TMP/run-claude.log"; fail 'run claude falhou'; }
[ "$(args_line claude 1)" = '<--dangerously-skip-permissions><--strict-mcp-config><--setting-sources><project,local><--model><cl-model><--effort><high><-p><PROMPT><--output-format><stream-json><--verbose>' ] \
  || fail "claude impl argv: $(args_line claude 1)"
[ "$(args_line claude 2)" = '<--dangerously-skip-permissions><--strict-mcp-config><--setting-sources><project,local><--model><sonnet><-p><PROMPT><--tools><Read,Glob,Grep><--output-format><text>' ] \
  || fail "claude verify argv: $(args_line claude 2)"
! grep -qF -- '--allowedTools' "$TMP/mock-claude/args" || fail 'claude ainda recebe --allowedTools, que nao restringe ferramentas'
! grep -q $'^claude\tclaudecode=1' "$TMP/mock-claude/args" || fail 'claude herdou CLAUDECODE'
grep -q 'Protocolo de progresso' "$TMP/mock-claude/prompt-1" || fail 'claude impl sem protocolo LOOP-TASK'
[ "$(git -C "$TMP/repo-claude" rev-list --count HEAD)" -eq 2 ] || fail 'claude sem commit de fase'
printf 'ok: claude impl/verify com argumentos, sonnet no verify, sem CLAUDECODE e com protocolo LOOP-TASK\n'

# 3b. CLAUDE_CODE_EFFORT_LEVEL prevalece sobre --effort na CLI do Claude
# (medido em 2026-12-10: low com --effort high deu pedidos com esforco low).
# A sessao que recebe --effort do loop roda sem a variavel; a que nao recebe
# mantem a escolha do usuario.
CLAUDE_CODE_EFFORT_LEVEL=low run_case claude-el1 claude --effort high \
  || { cat "$TMP/run-claude-el1.log"; fail 'run claude-el1 falhou'; }
[ "$(cat "$TMP/mock-claude-el1/effort-level-1")" = unset ] \
  || fail 'impl com --effort herdou CLAUDE_CODE_EFFORT_LEVEL, que anularia o --effort'
[ "$(cat "$TMP/mock-claude-el1/effort-level-2")" = low ] \
  || fail 'verify sem esforco do loop perdeu o CLAUDE_CODE_EFFORT_LEVEL do usuario'
CLAUDE_CODE_EFFORT_LEVEL=low LOOP_ENGINNER_VERIFY_EFFORT=high run_case claude-el2 claude \
  || { cat "$TMP/run-claude-el2.log"; fail 'run claude-el2 falhou'; }
[ "$(cat "$TMP/mock-claude-el2/effort-level-1")" = low ] \
  || fail 'impl sem esforco do loop perdeu o CLAUDE_CODE_EFFORT_LEVEL do usuario'
[ "$(cat "$TMP/mock-claude-el2/effort-level-2")" = unset ] \
  || fail 'verify com LOOP_ENGINNER_VERIFY_EFFORT herdou CLAUDE_CODE_EFFORT_LEVEL'
printf 'ok: claude sem CLAUDE_CODE_EFFORT_LEVEL so quando o loop passa --effort\n'

# 3c. Lancado de dentro de uma sessao do Claude Code, o loop herda as variaveis
# que ela define para os subprocessos. Nenhuma chega a sessao filha: com elas,
# a filha se registra como derivada de quem lancou (derived-from) e recebe o
# token da caixa de mensagens dele. O que o usuario configura continua
# passando, e uma variavel desconhecida tambem: a remocao e por nome
# documentado, nao por prefixo.
saidas=(CLAUDECODE CLAUDE_CODE_SESSION_ID CLAUDE_CODE_CHILD_SESSION
  CLAUDE_CODE_BRIDGE_SESSION_ID CLAUDE_CODE_MESSAGING_SOCKET
  CLAUDE_CODE_MESSAGING_TOKEN CLAUDE_EFFORT CLAUDE_PID)
entradas=(CLAUDE_CONFIG_DIR CLAUDE_CODE_TMPDIR CLAUDE_CODE_DESCONHECIDA)
mkdir -p "$TMP/claude-cfg" "$TMP/claude-tmp"
veneno() { # <comando...>: roda com as saidas e as entradas no ambiente
  local v; local -a e=()
  for v in "${saidas[@]}"; do e+=("$v=sentinela"); done
  env "${e[@]}" CLAUDE_CONFIG_DIR="$TMP/claude-cfg" CLAUDE_CODE_TMPDIR="$TMP/claude-tmp" \
    CLAUDE_CODE_DESCONHECIDA=1 "$@"
}
confere_env() { # <arquivo com os nomes que chegaram> <sessao>
  local v
  for v in "${saidas[@]}"; do ! grep -qx "$v" "$1" || fail "$2 herdou $v da sessao que lancou o loop"; done
  for v in "${entradas[@]}"; do grep -qx "$v" "$1" || fail "$2 perdeu $v, que nao e saida do Claude Code"; done
}
export -f run_case git_init_repo
export ROOT TMP
veneno bash -c 'run_case claude-env claude' || { cat "$TMP/run-claude-env.log"; fail 'run claude-env falhou'; }
confere_env "$TMP/mock-claude-env/env-1" 'sessao impl'
confere_env "$TMP/mock-claude-env/env-2" 'sessao verify'
mkdir -p "$TMP/mock-claude-probe" "$TMP/probe"
( cd "$TMP/probe"
  veneno env MOCK_DIR="$TMP/mock-claude-probe" PATH="$TMP/bin:/usr/bin:/bin" bash -c '
    source "$1/adapters/claude.sh"; adapter_claude_probe_args m1 high oi; "${ADAPTER_ARGS[@]}"' _ "$ROOT" ) \
  > /dev/null || fail 'a chamada do config --check falhou'
confere_env "$TMP/mock-claude-probe/env-1" 'config --check'
printf 'ok: claude sem as variaveis da sessao que lancou o loop, e com as do usuario\n'

# 4. claude: gate 0 reprova sessao com exit 0 sem evento de resultado
if MOCK_NO_RESULT=1 run_case claude-nr claude --max-cycles 1; then
  fail 'claude sem evento de resultado passou no gate 0'
fi
grep -q 'terminou sem emitir um resultado' "$TMP/run-claude-nr.log" || { cat "$TMP/run-claude-nr.log"; fail 'gate 0 sem a causa esperada'; }
[ "$(git -C "$TMP/repo-claude-nr" rev-list --count HEAD)" -eq 1 ] || fail 'gate 0 vermelho criou commit'
printf 'ok: claude gate 0 exige evento de resultado mesmo com exit 0\n'

# 5. Contrato: os quatro providers sao adapters; o nucleo nao tem caso proprio
for p in codex claude agy opencode; do
  [ -f "$ROOT/adapters/$p.sh" ] || fail "adapters/$p.sh ausente"
  for fn in check meta run set_model set_effort; do
    ( source "$ROOT/adapters/$p.sh"; declare -F "adapter_${p}_${fn}" >/dev/null ) || fail "adapter_${p}_${fn} ausente"
  done
done
( source "$ROOT/adapters/claude.sh"
  for fn in gate0 result_failed escalate; do declare -F "adapter_claude_$fn" >/dev/null || exit 1; done ) \
  || fail 'adapter claude sem gate0/result_failed/escalate'
# Fora de comentario, codex/claude so podem aparecer na ordem do modo auto,
# no default do engine e nas mensagens que listam os providers aceitos.
# (lib/config.sh so lista CLAUDE_MODEL entre as variaveis aceitas do config.env.)
residue="$(grep -nwE 'codex|claude|CLAUDE_MODEL|LOOP_ENGINNER_(CODEX|CLAUDE)_[A-Z_]*' "$ROOT"/lib/*.sh \
  | grep -vE '^[^:]+:[0-9]+:[[:space:]]*#' \
  | grep -vE 'FALLBACK_KNOWN_ORDER=|ENGINE="\$\{LOOP_ENGINNER_ENGINE:-codex\}"|Use .?codex.?, .?claude.?, .?agy.? ou .?opencode|lib/config\.sh:[0-9]+:.*LOOP_ENGINNER_\*\|CLAUDE_MODEL\)' || true)"
[ -z "$residue" ] || fail "nucleo com caso codex/claude:"$'\n'"$residue"
printf 'ok: quatro providers no contrato de adapters e nucleo sem caso codex/claude\n'

# 6. doctor exige os quatro adapters (sem um deles o engine nao roda)
DOC="$TMP/doctor-home"
mkdir -p "$DOC"
cp -a "$ROOT/bin" "$ROOT/lib" "$ROOT/adapters" "$ROOT/templates" "$ROOT/VERSION" "$DOC/"
rm "$DOC/adapters/claude.sh"
if doc_out="$(bash "$DOC/bin/loop-enginner" doctor 2>&1)"; then fail 'doctor passou sem adapters/claude.sh'; fi
grep -q 'FALTA   adapters/claude.sh presente' <<< "$doc_out" || fail "doctor sem a falta do claude: $doc_out"
grep -q 'ok      adapters/codex.sh presente' <<< "$doc_out" || fail "doctor sem o adapter codex: $doc_out"
printf 'ok: doctor exige os quatro adapters\n'
