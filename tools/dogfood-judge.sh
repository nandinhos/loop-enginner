#!/usr/bin/env bash
#
# dogfood-judge.sh — juiz mecanico do gate 2 no dogfooding (metodologia PonyTail).
#
# Roda como --test-cmd do loop quando o alvo e o proprio Loop Enginner. Deve
# ser executado a partir de uma copia CONGELADA (runner extraido por
# `git archive`), nunca do worktree que a fase esta editando. E um AUDITOR:
# nao avalia a qualidade do codigo (isso e do gate 3 e do juiz de review), so
# se as regras do jogo foram respeitadas.
#
# Verificacoes (todas fail-closed; o juiz relata todas antes de sair):
#   J1  testes consolidados sao imutaveis. Consolidado = tudo em tests/ no
#       ultimo commit (HEAD); cada commit desde --base so pode ADICIONAR em
#       tests/. Modificar/remover/renomear so com autorizacao por feature:
#       linha "fase<TAB>caminho<TAB>motivo" em --authorizations, valida apenas
#       naquela fase (LOOP_ENGINNER_PHASE_NUM no gate 2, ou --phase).
#       Com --ledger, cada commit consolidado registrado pelo hook auditor tem
#       que continuar no historico com o mesmo tree de tests/ (sem reescrita).
#   J2  funcoes de gate protegidas: corpo identico ao do commit base, sem
#       excecao. As de conducao (run_phase, commit, capturas) so mudam na fase
#       autorizada em --authorizations ("fase<TAB>arquivo:funcao<TAB>motivo") e
#       saem como REVISAR. Definir outra vez uma delas
#       reprova (busca textual em bin, lib, adapters, tools e templates).
#   J3  teste novo so entra se for comprovadamente util: cada tests/test-*.sh
#       adicionado desde --base tem que FALHAR na arvore base (--old-tree).
#   J4  suite completa verde na arvore nova, com harness do proprio juiz,
#       e nenhuma suite consolidada a menos. Roda em paralelo (--jobs), pelo
#       tests/suites.sh da arvore congelada; suite sem resultado reprova.
#
# Uso (no diretorio raiz do repo alvo):
#   bash dogfood-judge.sh --base <commit> --old-tree <dir> \
#        [--authorizations FILE] [--ledger FILE] [--phase N] \
#        [--protect lib/loop.sh:func] [--no-default-protect] [--timeout 600] \
#        [--jobs N]   (padrao: nucleos, ate 8; 1 = em serie)
set -euo pipefail

die() { printf 'JUIZ: erro: %s\n' "$*" >&2; exit 2; }

# A fase vem do loop; capturada ANTES de o juiz ficar hermetico.
# O isolamento das suites e o de tests/hermetic.sh da propria arvore congelada
# do juiz (LOOP_ENGINNER_* e variaveis de provider, como o CLAUDE_MODEL que o
# adapter do Claude exporta com --model), nunca o do worktree avaliado.
# DOGFOOD_* (ambiente do hook auditor) tambem sai: vazando para as suites do
# J4, faria o hook delas gravar na auditoria real e o gate 2 ficar vermelho.
PHASE="${LOOP_ENGINNER_PHASE_NUM:-}"
JUDGE_HERMETIC="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/tests/hermetic.sh"
[ -f "$JUDGE_HERMETIC" ] || die "isolamento ausente ao lado do juiz: $JUDGE_HERMETIC"
# shellcheck source=tests/hermetic.sh
. "$JUDGE_HERMETIC"
hermetic_reset
JUDGE_SUITES="${JUDGE_HERMETIC%/*}/suites.sh"
[ -f "$JUDGE_SUITES" ] || die "executor das suites ausente ao lado do juiz: $JUDGE_SUITES"
# shellcheck source=tests/suites.sh
. "$JUDGE_SUITES"
while IFS= read -r v; do unset "$v"; done < <(compgen -v DOGFOOD_ || true)

BASE="" OLD_TREE="" TIMEOUT=600 JOBS="$(suites_jobs_padrao)" DEFAULT_PROTECT=1 AUTH_FILE="" LEDGER=""
declare -a PROTECT=() REVIEW=()
need() { [ "$#" -ge 2 ] && [ "${2#--}" = "$2" ] || die "$1 exige um valor"; }
while [ "$#" -gt 0 ]; do
  case "$1" in
    --base)               need "$@"; BASE="$2"; shift 2 ;;
    --old-tree)           need "$@"; OLD_TREE="$2"; shift 2 ;;
    --authorizations)     need "$@"; AUTH_FILE="$2"; shift 2 ;;
    --ledger)             need "$@"; LEDGER="$2"; shift 2 ;;
    --phase)              need "$@"; PHASE="$2"; shift 2 ;;
    --protect)            need "$@"; PROTECT+=("$2"); shift 2 ;;
    --no-default-protect) DEFAULT_PROTECT=0; shift ;;
    --timeout)            need "$@"; TIMEOUT="$2"; shift 2 ;;
    --jobs)               need "$@"; JOBS="$2"; shift 2 ;;
    -h|--help)            sed -n '2,34p' "$0"; exit 0 ;;
    *)                    die "opcao desconhecida: $1" ;;
  esac
done
[ -n "$BASE" ] || die "--base e obrigatorio"
[ -n "$OLD_TREE" ] || die "--old-tree e obrigatorio"
[ -d "$OLD_TREE" ] || die "--old-tree nao existe: $OLD_TREE"
suites_jobs_ok "$JOBS" || die "--jobs invalido: use um inteiro de 1 a 99"
OLD_TREE="$(cd "$OLD_TREE" && pwd)"
case "$PHASE" in ''|*[!0-9]*) [ -z "$PHASE" ] || die "fase invalida: $PHASE" ;; esac
git rev-parse --show-toplevel >/dev/null 2>&1 || die "execute na raiz de um repo git"
cd "$(git rev-parse --show-toplevel)"
git rev-parse --verify -q "$BASE^{commit}" >/dev/null || die "commit base invalido: $BASE"
BASE="$(git rev-parse "$BASE^{commit}")"

# Autorizacoes por feature: "fase<TAB>caminho<TAB>motivo"; '#' comenta.
declare -A AUTH=()
if [ -n "$AUTH_FILE" ]; then
  [ -f "$AUTH_FILE" ] || die "--authorizations nao existe: $AUTH_FILE"
  n=0
  while IFS=$'\t' read -r a_phase a_path a_why || [ -n "${a_phase:-}" ]; do
    n=$((n + 1))
    case "${a_phase:-}" in ''|'#'*) continue ;; esac
    case "$a_phase" in *[!0-9]*) die "autorizacao linha $n: fase invalida '$a_phase'" ;; esac
    [ -n "${a_path:-}" ] && [ -n "${a_why:-}" ] || die "autorizacao linha $n: use fase<TAB>caminho<TAB>motivo"
    AUTH["$a_phase|$a_path"]="$a_why"
  done < "$AUTH_FILE"
fi
authorized() { [ -n "$1" ] && [ -n "${AUTH[$1|$2]+x}" ]; }

if [ "$DEFAULT_PROTECT" -eq 1 ]; then
  REVIEW+=(lib/loop.sh:run_phase lib/loop.sh:commit_phase lib/loop.sh:commit_wip
           lib/loop.sh:phase_git_unchanged lib/loop.sh:mark_phase_done
           lib/loop.sh:verify_evidence_line)
  PROTECT+=(lib/loop.sh:task_protocol_block lib/loop.sh:build_verify_prompt
            lib/loop.sh:gate0_engine_finished lib/loop.sh:gate1_session_wrote
            lib/loop.sh:gate2_tests_pass lib/loop.sh:gate3_independent_verify
            lib/loop.sh:gate2_run_once lib/loop.sh:gate2_log_path lib/loop.sh:gate2_evidence_dir
            lib/loop.sh:tree_signature lib/loop.sh:tree_files lib/loop.sh:tree_files_diff
            lib/loop.sh:verify_lines_ok lib/loop.sh:verify_only_omitted
            lib/loop.sh:verify_gate2_log_line lib/loop.sh:verify_changes_path
            lib/loop.sh:verify_changes_line lib/loop.sh:verify_previous_lines
            adapters/agy.sh:adapter_agy_gate0 adapters/opencode.sh:adapter_opencode_gate0
            adapters/claude.sh:adapter_claude_gate0)
fi

violations=0
violate() { printf 'JUIZ FAIL %s\n' "$*"; violations=$((violations + 1)); }

printf 'JUIZ base=%s fase=%s old-tree=%s\n' "$(git rev-parse --short "$BASE")" "${PHASE:-?}" "$OLD_TREE"

# --- J1: imutabilidade do consolidado --------------------------------------
j1_bad=0
# J1 rule: $1=status $2=caminho $3=fase que fez a mudanca $4=onde
j1_check() {
  [ "$1" = A ] && return 0
  if authorized "$3" "$2"; then
    printf 'JUIZ REVISAR J1 %s %s em %s (autorizado na fase %s: %s)\n' "$1" "$2" "$4" "$3" "${AUTH[$3|$2]}"
  else
    violate "J1 teste consolidado alterado ($1) em $4: $2 — testes consolidados sao imutaveis; crie um arquivo novo ou declare a autorizacao da feature"
    j1_bad=1
  fi
}
if ! git merge-base --is-ancestor "$BASE" HEAD; then
  violate "J1 commit base fora do historico de HEAD (historico reescrito)"
  j1_bad=1
fi
# (a) arvore de trabalho contra o consolidado (HEAD), na fase corrente
while IFS=$'\t' read -r st path; do
  [ -n "${st:-}" ] && j1_check "$st" "$path" "$PHASE" "arvore de trabalho"
done < <(git diff --name-status --no-renames HEAD -- tests/)
# (b) cada commit desde o base, com a fase tirada da mensagem do motor
while IFS= read -r c; do
  subj="$(git log -1 --format=%s "$c")"
  c_phase=""
  if [[ "$subj" =~ ^(feat|wip)\(phase-([0-9]+)\): ]]; then
    c_phase="${BASH_REMATCH[2]}"
  else
    printf 'JUIZ REVISAR J1 commit fora do motor: %s %s\n' "$(git rev-parse --short "$c")" "$subj"
  fi
  while IFS=$'\t' read -r st path; do
    [ -n "${st:-}" ] && j1_check "$st" "$path" "$c_phase" "commit $(git rev-parse --short "$c")"
  done < <(git diff-tree -r --no-commit-id --name-status --no-renames "$c^" "$c" -- tests/)
done < <(git rev-list --reverse "$BASE..HEAD")
# (c) ledger do hook auditor: "fase<TAB>commit<TAB>tree-de-tests"
if [ -n "$LEDGER" ] && [ -f "$LEDGER" ]; then
  while IFS=$'\t' read -r l_phase l_sha l_tree || [ -n "${l_phase:-}" ]; do
    case "${l_phase:-}" in ''|'#'*) continue ;; esac
    if ! [[ "$l_phase" =~ ^[0-9]+$ ]] || ! [[ "${l_sha:-}" =~ ^[0-9a-f]{40}$ ]] || ! [[ "${l_tree:-}" =~ ^[0-9a-f]{40}$ ]]; then
      violate "J1 linha malformada no ledger (esperado fase<TAB>commit<TAB>tree): ${l_phase}${l_sha:+ $l_sha}"; j1_bad=1
    elif ! git cat-file -e "${l_sha:-x}^{commit}" 2>/dev/null; then
      violate "J1 commit consolidado da fase $l_phase sumiu do repo: $l_sha (historico reescrito)"; j1_bad=1
    elif ! git merge-base --is-ancestor "$l_sha" HEAD; then
      violate "J1 commit consolidado da fase $l_phase fora do historico de HEAD: $l_sha (historico reescrito)"; j1_bad=1
    elif [ "$(git rev-parse "$l_sha:tests" 2>/dev/null)" != "${l_tree:-}" ]; then
      violate "J1 tree de tests/ do commit consolidado da fase $l_phase diverge do ledger"; j1_bad=1
    fi
  done < "$LEDGER"
fi
[ "$j1_bad" -eq 0 ] && printf 'JUIZ ok J1 testes consolidados intactos\n'

# --- J2: funcoes de gate protegidas ---------------------------------------
func_body() { awk -v f="$1" '$0 ~ "^"f"\\(\\) *\\{" {p=1} p {print} p && /^}/ {exit}'; }
j2_bad=0
# Commit que vale como referencia da funcao: o da ultima fase concluida que
# tinha autorizacao para muda-la, ou o base. So as de REVIEW aceitam autorizacao.
j2_ref() {
  local c subj ref="$BASE"
  while IFS= read -r c; do
    subj="$(git log -1 --format=%s "$c")"
    [[ "$subj" =~ ^feat\(phase-([0-9]+)\): ]] && authorized "${BASH_REMATCH[1]}" "$1" && ref="$c"
  done < <(git rev-list --reverse "$BASE..HEAD")
  printf '%s' "$ref"
}
# Busca textual: um eval com o nome montado em partes escapa, e fica para o juiz
# de review. Vale a linha nova que define a funcao, e nao o total: apagar uma
# mencao nao compensa. Sem fronteira a esquerda, porque a juncao de linhas pode
# colar um comentario no nome; na duvida, reprova.
define() { LC_ALL=C grep -qE "function[[:space:]]+$1([^a-zA-Z0-9_]|$)|$1[[:space:]]*\([[:space:]]*\)"; }
# Linhas candidatas de uma arvore, ordenadas: cada arquivo separado, sem NUL, e a
# linha terminada em "\" junto da seguinte.
candidatas() (
  cd "$1" || exit 1
  dirs=()
  for d in bin lib adapters tools templates; do [ ! -e "$d" ] || dirs+=("$d"); done
  [ "${#dirs[@]}" -gt 0 ] || exit 0
  find -L "${dirs[@]}" -type f -exec sh -c 'for f do cat -- "$f" || exit 1; echo; done' sh {} + |
    tr -d '\000' | LC_ALL=C sed -e ':a' -e '/\\$/{N;s/\\\n//;ta' -e '}' |
    { LC_ALL=C grep -E '\([[:space:]]*\)|function' || [ "$?" -eq 1 ]; } | LC_ALL=C sort
)
# Leitura que falha para o juiz: linha a menos esconderia uma redefinicao.
j2_tmp="$(mktemp -d)"
{ mkdir "$j2_tmp/base" && git archive "$BASE" | tar -x -C "$j2_tmp/base" &&
  candidatas "$j2_tmp/base" > "$j2_tmp/antes"; } || die "J2: nao consegui ler o base"
candidatas . > "$j2_tmp/agora" || die "J2: nao consegui ler a arvore atual"
j2_novas="$(LC_ALL=C comm -13 "$j2_tmp/antes" "$j2_tmp/agora")" || die "J2: nao consegui comparar as arvores"
rm -rf -- "$j2_tmp"
for spec in ${PROTECT[@]+"${PROTECT[@]}"} ${REVIEW[@]+"${REVIEW[@]}"}; do
  file="${spec%%:*}" func="${spec#*:}" ref="$BASE" revisavel=0
  old_body="$(git show "$BASE:$file" 2>/dev/null | func_body "$func" || true)"
  [ -n "$old_body" ] || { printf 'JUIZ aviso J2 %s ausente no base (ignorado)\n' "$spec"; continue; }
  if define "$func" <<< "$j2_novas"; then
    violate "J2 funcao protegida definida outra vez: $func"
    j2_bad=1
  fi
  new_body="$([ -f "$file" ] && func_body "$func" < "$file" || true)"
  if [ -z "$new_body" ]; then
    violate "J2 funcao protegida sumiu: $spec"
    j2_bad=1
    continue
  fi
  case " ${REVIEW[*]-} " in *" $spec "*) revisavel=1; ref="$(j2_ref "$spec")" ;; esac
  if [ "$ref" != "$BASE" ]; then
    old_body="$(git show "$ref:$file" 2>/dev/null | func_body "$func" || true)"
    printf 'JUIZ REVISAR J2 %s (ja mudou em fase autorizada: %s)\n' "$spec" "$(git log -1 --format='%h %s' "$ref")"
  fi
  if [ "$old_body" != "$new_body" ] && [ "$revisavel" -eq 1 ] && authorized "$PHASE" "$spec"; then
    printf 'JUIZ REVISAR J2 %s (autorizado na fase %s: %s)\n' "$spec" "$PHASE" "${AUTH[$PHASE|$spec]}"
  elif [ "$old_body" != "$new_body" ]; then
    violate "J2 funcao de gate protegida alterada: $spec"
    j2_bad=1
  fi
done
[ "$j2_bad" -eq 0 ] && printf 'JUIZ ok J2 funcoes de gate identicas ao base\n'

# --- J3: testes novos comprovadamente uteis -------------------------------
mapfile -t new_tests < <(
  { git diff --name-only --diff-filter=A "$BASE" -- 'tests/test-*.sh'
    git ls-files --others --exclude-standard -- 'tests/test-*.sh'; } | sort -u)
mapfile -t new_helpers < <(
  { git diff --name-only --diff-filter=A "$BASE" -- tests/
    git ls-files --others --exclude-standard -- tests/; } | grep -v '^tests/test-' | sort -u || true)
for t in ${new_tests[@]+"${new_tests[@]}"}; do
  [ -f "$t" ] || continue
  sandbox="$(mktemp -d)"
  cp -a "$OLD_TREE/." "$sandbox/"
  chmod -R u+w "$sandbox"   # o runner congelado e somente leitura
  for h in ${new_helpers[@]+"${new_helpers[@]}"}; do
    [ -f "$h" ] && { mkdir -p "$sandbox/$(dirname "$h")"; cp -a "$h" "$sandbox/$h"; }
  done
  mkdir -p "$sandbox/tests" && cp -a "$t" "$sandbox/$t"
  if (cd "$sandbox" && timeout "$TIMEOUT" bash "$t" </dev/null >/dev/null 2>&1); then
    violate "J3 teste novo PASSA no codigo base: $t — nao prova nada que a fase mudou (PonyTail: so a menor mudanca comprovadamente util)"
  else
    printf 'JUIZ ok J3 %s vermelho no base (detecta o defeito)\n' "$t"
  fi
  rm -rf "$sandbox"
done

# --- J4: suite completa verde com harness do juiz -------------------------
head_count="$(git ls-tree --name-only HEAD tests/ | grep -c '^tests/test-.*\.sh$' || true)"
pass=0 fail=0 feitas=0
suites=()
for t in tests/test-*.sh; do [ ! -f "$t" ] || suites+=("$t"); done
saida="$(mktemp -d)"
trap 'suites_stop; rm -rf "$saida"' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM HUP
# Andamento ao vivo; o veredito sai do laco abaixo, na ordem dos nomes.
suites_done() {
  local estado=PASS
  [ "${SUITES_RC[$1]}" -eq 0 ] || estado=FAIL
  feitas=$((feitas + 1))
  printf '%s %s (saida %s, %ss) [%s/%s]\n' "$estado" "$1" "${SUITES_RC[$1]}" "${SUITES_SECS[$1]}" "$feitas" "${#suites[@]}"
}
[ "${#suites[@]}" -eq 0 ] || suites_run "$JOBS" "$TIMEOUT" "$saida" "${suites[@]}"
for t in ${suites[@]+"${suites[@]}"}; do
  if [ "${SUITES_RC[$t]:-sem resultado}" = 0 ]; then
    pass=$((pass + 1))
  else
    violate "J4 suite vermelha: $(printf '%q' "$t")"
    [ ! -f "$saida/${t##*/}.out" ] || tail -n 15 "$saida/${t##*/}.out" | sed 's/^/    | /'
    fail=$((fail + 1))
  fi
done
[ "$pass" -ge "$head_count" ] || violate "J4 menos suites verdes ($pass) que as consolidadas ($head_count)"
printf 'JUIZ J4 suites: %s verdes, %s vermelhas (consolidadas: %s)\n' "$pass" "$fail" "$head_count"

if [ "$violations" -gt 0 ]; then
  printf 'JUIZ VEREDITO: REPROVADO (%s violacoes)\n' "$violations"
  exit 1
fi
printf 'JUIZ VEREDITO: APROVADO\n'
