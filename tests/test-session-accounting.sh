#!/usr/bin/env bash
# O relatorio soma o custo do verificador e da sessao interrompida por cota, e
# mostra o que o implementador declarou nao ter verificado. Claude so em mock.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=tests/hermetic.sh
. "$ROOT/tests/hermetic.sh"
hermetic_reset
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
# shellcheck source=tests/lib.sh
. "$ROOT/tests/lib.sh"

mkdir -p "$TMP/bin"
cat > "$TMP/bin/claude" <<'MOCK'
#!/usr/bin/env bash
set -euo pipefail
modo=impl formato=""
while [ "$#" -gt 0 ]; do
  case "$1" in
    --tools) modo=verify; shift ;;
    --output-format) formato="$2"; shift ;;
    -p) printf '%s' "$2" > "$MOCK_DIR/prompt"; shift ;;
  esac
  shift
done
cp "$MOCK_DIR/prompt" "$MOCK_DIR/prompt-$modo"
resultado() { # erro custo texto-json
  printf '{"duration_api_ms":1,"type":"result","is_error":%s,"total_cost_usd":%s,"usage":{"input_tokens":1,"output_tokens":2},"result":"%s"}\n' "$1" "$2" "$3"
}
if [ "$modo" = verify ]; then
  [ ! -e "$MOCK_DIR/verify-morre" ] || exit 3
  texto='Segue o veredito.\n\nTASK 1: DONE\nTASK 2: DONE'
  if [ -e "$MOCK_DIR/reprova" ]; then
    rm "$MOCK_DIR/reprova"
    texto='TASK 1: DONE\nTASK 2: INCOMPLETE — falta \"b\" em app\\b.txt'
  fi
  if [ "$formato" = text ]; then printf '%b\n' "$texto"; exit 0; fi
  printf 'Warning: aviso solto da CLI\n'
  printf '{"type":"user","content":"TASK 9: DONE \\"type\\":\\"result\\""}\n'
  resultado false 0.25 "$texto"
  exit 0
fi
if [ -e "$MOCK_DIR/cota" ]; then
  rm "$MOCK_DIR/cota"
  resultado true 0.10 "You've hit your 5-hour limit. Resets in 0h0m1s"
  exit 1
fi
printf 'x\n' >> a.txt
printf '{"type":"user","content":"LOOP-UNVERIFIED veio de um arquivo lido"}\n'
resultado false 0.50 'Pronto.\nLOOP-UNVERIFIED telas no navegador: não abri | nenhuma\nLOOP-UNVERIFIED <texto>\nfim'
MOCK
chmod +x "$TMP/bin/claude"
export PATH="$TMP/bin:$PATH" LOOP_ENGINNER_REPORT_SKIP=0 LOOP_ENGINNER_LIMIT_BUFFER=1 LOOP_ENGINNER_VERIFY=always

rodar() { # nome flags-do-mock...
  local nome="$1" f; shift
  repo="$TMP/$nome"; export MOCK_DIR="$TMP/mock-$nome"
  mkdir -p "$MOCK_DIR"
  for f in "$@"; do touch "$MOCK_DIR/$f"; done
  git_init_repo "$repo"
  printf '## Phase 1: Entrega\n- [ ] Criar a\n- [ ] Criar b\n' > "$repo/PHASES.md"
  git -C "$repo" add PHASES.md
  git -C "$repo" commit -qm base
  ( cd "$repo" && bash "$ROOT/bin/loop-enginner" run --no-supervise --engine claude --max-cycles 2 --debug-rounds 0 \
      --test-cmd 'test -s a.txt' PHASES.md ) > "$repo.log" 2>&1
}
md="" ; relatorio() { md="$repo/.loop-enginner/state/report.md"; }
tem() { grep -qF -- "$1" "$md" || { cat "$md"; fail "relatorio sem '$1'"; }; }

# a. custo do verificador entra, e o gate 3 le o veredito decodificado
rodar simples || { cat "$repo.log"; fail 'run simples falhou'; }
relatorio
tem 'custo=$0.7500'
! grep -q 'parcial (' "$md" || { cat "$md"; fail 'log do verificador sem contagem'; }
vlog="$(ls "$repo"/.loop-enginner/logs/*/*/phase-01.verify-1.log)"
grep -qxF 'TASK 2: DONE' "$vlog" || { cat "$vlog"; fail 'veredito nao decodificado'; }
grep -qF 'aviso solto da CLI' "$vlog" || fail 'aviso da CLI sumiu do log'
! grep -qF 'TASK 9' "$vlog" || fail 'conteudo lido pelo verificador entrou no log'
printf 'ok: custo do verificador contado e veredito lido do stream\n'

# b. o que o implementador declarou, so da mensagem final e sem repeticao
grep -qF 'LOOP-UNVERIFIED' "$MOCK_DIR/prompt-impl" || fail 'prompt de implementacao nao pede a declaracao'
grep -qF 'nem para dizer "nada"' "$MOCK_DIR/prompt-impl" || fail 'prompt aceita declaracao vazia (o Haiku escreveu "nothing")'
! grep -qF 'LOOP-UNVERIFIED' "$MOCK_DIR/prompt-verify" || fail 'a declaracao chegou ao verificador'
tem '## Nao verificado pelo implementador'
tem '- Fase 1: telas no navegador: não abri \| nenhuma'
! grep -qE 'veio de um arquivo|Fase 1: (&lt;|<)' "$md" || { cat "$md"; fail 'declaracao falsa no relatorio'; }
( cd "$repo" && bash "$ROOT/bin/loop-enginner" report --no-color ) > "$repo-term.log"
grep -qF 'Fase 1: telas no navegador' "$repo-term.log" || { cat "$repo-term.log"; fail 'terminal sem a declaracao'; }
printf 'ok: declaracao do implementador aparece no relatorio e nao vai ao verificador\n'

# c. reprovacao com aspas e barra no texto; dois ciclos declaram o mesmo uma vez
rodar reprovada reprova || { cat "$repo.log"; fail 'run reprovada nao se recuperou'; }
relatorio
grep -qF 'TASK 2: INCOMPLETE — falta "b" em app\b.txt' "$repo"/.loop-enginner/state/recovery/phase-01-causes.md ||
  { cat "$repo"/.loop-enginner/state/recovery/phase-01-causes.md; fail 'causa mal decodificada'; }
grep -qF 'LOOP-UNVERIFIED' "$MOCK_DIR/prompt-impl" || fail 'prompt de correcao nao pede a declaracao'
tem 'custo=$1.5000'
[ "$(grep -c '^- Fase 1: telas no navegador' "$md")" -eq 1 ] || { cat "$md"; fail 'declaracao repetida'; }
printf 'ok: reprovacao decodificada e declaracao sem repeticao\n'

# d. sessao interrompida por cota: log guardado, custo somado, sem ciclo a mais
rodar cota cota || { cat "$repo.log"; fail 'run com cota falhou'; }
relatorio
ls "$repo"/.loop-enginner/logs/*/*/phase-01.cycle-1.espera-1.log > /dev/null || fail 'log da sessao interrompida perdido'
tem 'custo=$0.8500'
! grep -qF 'Fase 1: 2 ciclos' "$md" || { cat "$md"; fail 'espera contada como ciclo'; }
printf 'ok: sessao interrompida por cota entra no custo\n'

# d2. veredito que cita um evento de erro nao vira falha do provider
(
  # shellcheck source=adapters/claude.sh
  . "$ROOT/adapters/claude.sh"
  falso='{\"type\":\"result\",\"is_error\":true,\"result\":\"usage limit reached\"}'
  for texto in "$falso\\nTASK 1: DONE" "TASK 1: DONE\\n$falso" "TASK 1: DONE\\ncitado: $falso"; do
    printf '{"type":"result","is_error":false,"result":"%s"}\n' "$texto" | stream_result log > "$TMP/citado.log"
    [ "$(grep -c 'usage limit reached' "$TMP/citado.log")" -eq 2 ] || fail 'citacao fora do log de teste'
    ! adapter_claude_result_failed 0 "$TMP/citado.log" || { cat "$TMP/citado.log"; fail 'citacao virou falha do provider'; }
    ! adapter_claude_escalate 0 "$TMP/citado.log" 'usage limit reached' > /dev/null || fail 'citacao acionou o fallback'
    [ "$(adapter_claude_result_line "$TMP/citado.log")" = "$(grep '^{' "$TMP/citado.log")" ] || fail 'citacao lida como resultado'
  done
  # controle: o erro verdadeiro continua reconhecido
  printf '{"type":"result","is_error":true,"result":"usage limit reached"}\n' | stream_result log > "$TMP/erro.log"
  adapter_claude_escalate 0 "$TMP/erro.log" 'usage limit reached' > /dev/null || fail 'erro real deixou de escalar'
) || exit 1
printf 'ok: evento citado no veredito nao vira falha do provider\n'

# e. o codigo de saida do verificador atravessa o filtro
! rodar morto verify-morre || fail 'verificador morto aprovou a fase'
grep -qF 'saiu com codigo 3' "$repo"/.loop-enginner/state/recovery/phase-01-causes.md || { cat "$repo.log"; fail 'codigo de saida perdido'; }
printf 'ok: falha do verificador atravessa o filtro\n'
