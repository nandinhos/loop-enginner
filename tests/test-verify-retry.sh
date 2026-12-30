#!/usr/bin/env bash
# Gate 3: resposta do verificador sem o veredito de alguma task, e sem task
# reprovada, repete so a sessao verificadora, uma vez. No dogfood de 2026-12-30 a
# linha omitida custou dois ciclos inteiros, com sessao nova e suite completa.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
. "$ROOT/tests/lib.sh"
. "$ROOT/tests/hermetic.sh"
hermetic_reset
mkdir -p "$TMP/bin"
# O verificador responde com o arquivo resposta-N, sendo N a vez dele.
cat > "$TMP/bin/claude" <<'MOCK'
#!/usr/bin/env bash
set -euo pipefail
modo=impl
while [ "$#" -gt 0 ]; do
  case "$1" in --tools) modo=verify ;; -p) prompt="$2" ;; esac
  shift
done
printf 'x\n' >> "$MOCK_DIR/$modo"
if [ "$modo" = impl ]; then
  printf 'x\n' >> a.txt
  printf '{"type":"result","is_error":false,"total_cost_usd":0.50,"usage":{"input_tokens":1,"output_tokens":2},"result":"ok"}\n'
  exit 0
fi
n="$(wc -l < "$MOCK_DIR/verify" | tr -d ' ')"
printf '%s\n' "$prompt" > "$MOCK_DIR/prompt-$n"
case "$(cat "$MOCK_DIR/resposta-$n")" in
  morre) exit 3 ;;
  escreve) printf 'y\n' >> a.txt; printf 'TASK 1: DONE\nTASK 2: DONE\nTASK 3: DONE\n' > "$MOCK_DIR/resposta-$n" ;;
esac
texto="$(sed ':a;N;$!ba;s/\n/\\n/g' "$MOCK_DIR/resposta-$n")"
printf '{"type":"assistant","timestamp":"2026-12-30T10:00:0%s.000Z","message":{"content":[{"type":"tool_use","id":"t%s","name":"Read","input":{"file_path":"leitura-%s.txt"}}]}}\n' "$n" "$n" "$n"
printf '{"type":"result","is_error":false,"total_cost_usd":0.25,"usage":{"input_tokens":1,"output_tokens":2},"result":"%s"}\n' "$texto"
MOCK
chmod +x "$TMP/bin/claude"

D1='TASK 1: DONE' D2='TASK 2: DONE' D3='TASK 3: DONE'
# caso <nome> <resposta da vez 1> <resposta da vez 2>; saida do run em $rc
caso() {
  repo="$TMP/$1"; export MOCK_DIR="$TMP/$1.mock"
  mkdir -p "$MOCK_DIR"
  : > "$MOCK_DIR/impl"; : > "$MOCK_DIR/verify"; : > "$MOCK_DIR/suite"
  printf '%b\n' "$2" > "$MOCK_DIR/resposta-1"
  printf '%b\n' "$3" > "$MOCK_DIR/resposta-2"
  git_init_repo "$repo"
  printf '## Phase 1: Entrega\n- [ ] um\n- [ ] dois\n- [ ] tres\n' > "$repo/PHASES.md"
  git -C "$repo" add -A && git -C "$repo" commit -qm base
  rc=0
  (cd "$repo" && LOOP_ENGINNER_FALLBACK_CHAIN='' PATH="$TMP/bin:$PATH" \
    bash "$ROOT/bin/loop-enginner" run --engine claude --no-supervise --max-cycles 1 --debug-rounds 0 \
    --test-cmd "echo x >> '$MOCK_DIR/suite'" PHASES.md) > "$repo.log" 2>&1 || rc=$?
  logs="$(dirname "$(find "$repo/.loop-enginner/logs" -name 'phase-01.test-1.log' | head -n 1)")"
  causa="$(cat "$repo/.loop-enginner/state/recovery/phase-01-causes.md" 2> /dev/null || true)"
}
vezes() { # verificador; implementador e suite rodam sempre uma vez so
  [ "$(wc -l < "$MOCK_DIR/verify")" -eq "$1" ] || { cat "$repo.log"; fail "$repo: esperava $1 sessoes do verificador, houve $(wc -l < "$MOCK_DIR/verify")"; }
  [ "$(wc -l < "$MOCK_DIR/impl")" -eq 1 ] || fail "$repo: a repeticao gastou sessao de implementacao"
  [ "$(wc -l < "$MOCK_DIR/suite")" -eq 1 ] || fail "$repo: a repeticao rodou a suite de novo"
}
aprovou() { [ "$rc" -eq 0 ] || { cat "$repo.log"; fail "$repo: fase completa reprovada"; }; }
reprovou() { [ "$rc" -ne 0 ] || { cat "$repo.log"; fail "$repo: o gate 3 aprovou sem confirmar tudo"; }; }

caso completa "$D1\n$D2\n$D3" ''
aprovou; vezes 1
assert grep -qF 'esta fase tem 3 tasks' "$MOCK_DIR/prompt-1"
printf 'ok: resposta completa nao repete, e o prompt diz quantas linhas espera\n'

caso omitida "$D1\n$D2" "$D1\n$D2\n$D3"
aprovou; vezes 2
assert grep -qxF "$D3" "$logs/phase-01.verify-1.log"
assert_not grep -qxF "$D3" "$logs/phase-01.verify-1.tentativa-1.log"
assert test -s "$logs/phase-01.verify-1.tentativa-1.stream.jsonl"
cmp -s "$MOCK_DIR/prompt-1" "$MOCK_DIR/prompt-2" || fail 'a repeticao recebeu a resposta anterior no prompt'
md="$(cat "$repo/.loop-enginner/state/report.md")"
assert_contains "$md" 'custo=$1.0000' 'custo da sessao repetida fora do relatorio'
case "$md" in *'Fase 1: 2 ciclos'*) fail 'repeticao contada como ciclo' ;; esac
bash "$ROOT/bin/loop-enginner" trace --target "$repo" > /dev/null
rota="$(cat "$repo"/.loop-enginner/logs/run-*/CAIXA-PRETA.md)"
assert_contains "$rota" 'verificador repetido' 'caixa-preta sem a repeticao'
assert_contains "$rota" 'leitura-1.txt' 'caixa-preta sem os passos da primeira tentativa'
assert_contains "$rota" 'leitura-2.txt' 'caixa-preta sem os passos da segunda tentativa'
printf 'ok: linha omitida repete so o verificador, com custo e passos registrados\n'

caso muda '' "$D1\n$D2\n$D3"
aprovou; vezes 2
printf 'ok: resposta sem nenhum veredito tambem repete\n'

caso persiste "$D1\n$D2" "$D1\n$D2"
reprovou; vezes 2
assert_contains "$causa" 'cobriu 2 de 3 tasks' 'causa sem a cobertura'
assert_contains "$causa" 'phase-01.verify-1.tentativa-1.log' 'causa sem o log da tentativa anterior'
printf 'ok: omissao repetida reprova, sem terceira sessao\n'

caso defeito "$D1\n$D2" "$D1\n$D2\nTASK 3: INCOMPLETE — falta"
reprovou; vezes 2
assert_contains "$causa" 'TASK 3: INCOMPLETE — falta' 'defeito achado na repeticao fora da causa'
caso reprovada "$D1\nTASK 2: INCOMPLETE — falta" "$D1\n$D2\n$D3"
reprovou; vezes 1
caso repetida-id "$D1\n$D1" "$D1\n$D2\n$D3"
reprovou; vezes 1
caso fora-da-faixa "$D1\nTASK 9: DONE" "$D1\n$D2\n$D3"
reprovou; vezes 1
# Fora do formato, o gate nao le a linha como veredito; ela nao pode virar omissao.
n=0
for r in '- TASK 3: INCOMPLETE — falta' '**TASK 3: INCOMPLETE** — falta' 'Task 3: incomplete — falta' \
  'TASK 3 - FALTA o teste' '| TASK 3 | nao feita |' 'A terceira esta INCOMPLETE' \
  '[x] TASK 3: INCOMPLETE' '[fail] TASK 3: falta' '[codex] TASK 3: INCOMPLETE' \
  'O teste da terceira nao existe.' '{"TASK 3": "INCOMPLETE"}'; do
  n=$((n + 1))
  caso "formato-$n" "$D1\n$D2\n$r" "$D1\n$D2\n$D3"
  reprovou; vezes 1
done
caso ressalva "$D1\nTASK 2: DONE — menos o teste" "$D1\n$D2\n$D3"
reprovou; vezes 1
# O que o provider transcreve (prompt, ferramentas) nao e a resposta.
printf '[codex] > TASK 1: INCOMPLETE — copiada do prompt\nTASK 1: DONE\n' > "$TMP/transcrito"
LIB="$ROOT/lib/loop.sh" LOG="$TMP/transcrito" LOOP_ENGINNER_LIB_ONLY=1 \
  bash -c '. "$LIB"; ACTIVE_PROVIDER=codex; verify_only_omitted 2 < "$LOG"' || fail 'transcricao do provider impediu a repeticao'
printf 'ok: defeito apontado ou veredito invalido reprova sem segunda chance, em qualquer formato\n'

caso morre "$D1\n$D2" morre
reprovou; vezes 2
assert_contains "$causa" 'saiu com codigo 3' 'falha da segunda sessao sem causa'
caso escreve "$D1\n$D2" escreve
reprovou; vezes 2
assert_contains "$causa" 'alterou a arvore' 'escrita na segunda sessao passou'
printf 'ok: a segunda sessao passa pelas mesmas barreiras da primeira\n'
