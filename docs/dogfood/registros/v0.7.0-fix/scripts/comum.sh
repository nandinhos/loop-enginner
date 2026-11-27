# Variáveis da retomada do run de correção (carregado com `.`; não muda opções do chamador).
# Sobrescreva por ambiente se a máquina usar outros caminhos.
REPO="${REPO:-$HOME/projects/loop-enginner}"
BASE=7018f8f26bbf36eef5afc93bf9f84435bb953332
SELO_ESPERADO=cf0f822d0ff22fe9f78ddcf0392330c92af76d61d82a0eb72e746e38a5c21aa0
REG_SHA=288f87343e93a6bcbed76be5affb553b629c8ded505e8854c93e34776ebe0081
RUNNER="${RUNNER:-/tmp/le-runner-7018f8f}"
WT="${WT:-$HOME/projects/loop-enginner-dogfood}"
AUD="${AUD:-$HOME/projects/loop-enginner-audit/v0.7.0-fix-m2}"
E="$AUD/evidencia"; REG="$E/registrar.sh"
PHASES="$RUNNER/docs/dogfood/PHASES-v0.7.0-fix.md"
judge_cmd() { # $1 = ledger
  printf 'bash %s/tools/dogfood-judge.sh --base %s --old-tree %s --authorizations %s/docs/dogfood/AUTHORIZATIONS-v0.7.0-fix.tsv --ledger %s' \
    "$RUNNER" "$BASE" "$RUNNER" "$RUNNER" "$1"
}
