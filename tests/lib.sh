#!/usr/bin/env bash
# lib.sh — helpers comuns da suite de testes.
# Carregado com '.': nao altera opcoes do shell chamador nem executa nada.

# Falha o teste: mensagem no stderr e saida 1.
fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }

# O comando tem que passar / tem que falhar (saida descartada).
assert() { "$@" >/dev/null 2>&1 || fail "assert falhou: $*"; }
assert_not() { ! "$@" >/dev/null 2>&1 || fail "assert_not falhou: $*"; }

# assert_contains <texto> <trecho> <mensagem>: mostra o texto se faltar.
assert_contains() {
  local haystack="$1" needle="$2" msg="$3"
  case "$haystack" in
    *"$needle"*) ;;
    *) printf '%s\n' "$haystack" >&2; fail "$msg (esperado: $needle)" ;;
  esac
}

# git_init_repo <dir>: repo vazio com identidade de teste, sem commit.
git_init_repo() {
  local dir="$1"
  mkdir -p "$dir"
  git -C "$dir" init -q
  git -C "$dir" config user.email "test@example.invalid"
  git -C "$dir" config user.name "Loop Test"
}

# require_isolation: pula o teste (exit 0) sem bwrap utilizavel, ou falha
# (exit 1) quando CI_REQUIRE_BWRAP=1. Exige lib/isolate.sh ja carregada.
require_isolation() {
  local why
  isolate_check >/dev/null 2>&1 && return 0
  why="$(isolate_check 2>&1 | head -1)" || true  # sob pipefail, a falha do check nao aborta
  if [ "${CI_REQUIRE_BWRAP:-0}" = 1 ]; then
    printf 'FALHOU: isolamento obrigatorio indisponivel (%s)\n' "$why" >&2
    exit 1
  fi
  printf 'PULADO: bwrap indisponivel ou user namespace bloqueado (%s)\n' "$why"
  exit 0
}
