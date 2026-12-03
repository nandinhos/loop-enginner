#!/usr/bin/env bash
# test-hermetic-options.sh — garante que tests/hermetic.sh nao altera opcoes do shell chamador.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
HERMETIC="$ROOT/tests/hermetic.sh"
# shellcheck source=tests/lib.sh
. "$ROOT/tests/lib.sh"

[ -f "$HERMETIC" ] || fail "tests/hermetic.sh nao encontrado"

for opt_e in "+e" "-e"; do
  for opt_u in "+u" "-u"; do
    for opt_p in "+o" "-o"; do
      export LOOP_ENGINNER_X="1"
      bash -c '
        set "$2" "$3" "$4" pipefail
        hermetic_file="$1"
        flags_before="$-"
        pf_before="$(shopt -po pipefail || true)"

        . "$hermetic_file"

        flags_after="$-"
        pf_after="$(shopt -po pipefail || true)"
        [ "$flags_before" = "$flags_after" ] || {
          printf "FAIL (%s %s %s pipefail): $- mudou de %s para %s\n" "$2" "$3" "$4" "$flags_before" "$flags_after" >&2
          exit 1
        }
        [ "$pf_before" = "$pf_after" ] || {
          printf "FAIL (%s %s %s pipefail): pipefail mudou de [%s] para [%s]\n" "$2" "$3" "$4" "$pf_before" "$pf_after" >&2
          exit 1
        }

        hermetic_reset
        flags_reset="$-"
        pf_reset="$(shopt -po pipefail || true)"
        [ "$flags_before" = "$flags_reset" ] || {
          printf "FAIL (%s %s %s pipefail): hermetic_reset mudou $- de %s para %s\n" "$2" "$3" "$4" "$flags_before" "$flags_reset" >&2
          exit 1
        }
        [ "$pf_before" = "$pf_reset" ] || {
          printf "FAIL (%s %s %s pipefail): hermetic_reset mudou pipefail de [%s] para [%s]\n" "$2" "$3" "$4" "$pf_before" "$pf_reset" >&2
          exit 1
        }

        rem="$(compgen -v LOOP_ENGINNER_ || true)"
        [ -z "$rem" ] || {
          printf "FAIL (%s %s %s pipefail): LOOP_ENGINNER_ remanescente: %s\n" "$2" "$3" "$4" "$rem" >&2
          exit 1
        }
      ' _ "$HERMETIC" "$opt_e" "$opt_u" "$opt_p" || fail "combinacao ($opt_e $opt_u $opt_p pipefail) falhou"
      unset LOOP_ENGINNER_X
    done
  done
done

printf 'ok: tests/hermetic.sh preserva $- e pipefail em todas as combinacoes de set +/-e, +/-u e pipefail\n'
printf 'ok: hermetic_reset limpa LOOP_ENGINNER_X=1 sem alterar opcoes do shell chamador\n'
