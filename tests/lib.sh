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

# A trava fica com um vigia, nunca com a suíte: um processo que a suíte
# deixe vivo (daemon de teste que sobrevive à limpeza) herdaria o
# descritor e seguraria a trava para sempre. O vigia abre o arquivo só
# para si e solta a trava quando o processo dono termina.
_isolation_lock() {
  local owner="$1" modo=-x lock_file=/tmp/testes-isolamento-bwrap.lock
  case "${2:-}" in
    '') ;;
    compartilhada) modo=-s ;;
    *) fail "modo de trava desconhecido: $2" ;;
  esac
  local wait_secs="${ISOLATION_LOCK_WAIT:-900}" pipe_fd reply=""
  if [ ! -e "$lock_file" ]; then
    (umask 022; set -o noclobber; : > "$lock_file") 2>/dev/null || true
  fi
  [ -f "$lock_file" ] && [ ! -L "$lock_file" ] ||
    fail "arquivo de trava das suítes de isolamento inválido: $lock_file"
  exec {pipe_fd}< <(
    exec 2>/dev/null
    # leitura: compartilha a trava mesmo entre usuários
    exec 3< "$lock_file" || { echo erro; exit 1; }
    flock "$modo" -w "$wait_secs" 3 || { echo ocupada; exit 1; }
    echo trava
    exec 1>/dev/null
    while kill -0 "$owner" 2>/dev/null; do sleep 0.2; done
  )
  IFS= read -r -t "$((wait_secs + 30))" reply <&"$pipe_fd" || true
  exec {pipe_fd}<&-
  case "$reply" in
    trava) ;;
    ocupada) fail "outra suíte de isolamento está rodando; não foi possível obter a trava em $lock_file" ;;
    *) fail "não foi possível abrir o arquivo de trava das suítes de isolamento: $lock_file" ;;
  esac
}

# require_isolation [compartilhada]: serializa suítes com bwrap. As compartilhadas
# rodam juntas entre si, nunca com uma exclusiva (o padrão). Exclusiva é a que cria
# socket que não dá para mascarar, o que faria o isolamento das outras recusar, ou
# que chama o bwrap direto, sem a repetição do loop quando um socket alheio some. Pula sem bwrap utilizável,
# ou falha quando CI_REQUIRE_BWRAP=1. Exige lib/isolate.sh já carregada.
require_isolation() {
  local why
  if isolate_check >/dev/null 2>&1; then
    command -v flock >/dev/null 2>&1 || fail 'flock é obrigatório para serializar as suítes de isolamento'
    _isolation_lock "$BASHPID" "${1:-}"
    return 0
  fi
  why="$(isolate_check 2>&1 | head -1)" || true  # sob pipefail, a falha do check nao aborta
  if [ "${CI_REQUIRE_BWRAP:-0}" = 1 ]; then
    printf 'FALHOU: isolamento obrigatorio indisponivel (%s)\n' "$why" >&2
    exit 1
  fi
  printf 'PULADO: bwrap indisponivel ou user namespace bloqueado (%s)\n' "$why"
  exit 0
}
