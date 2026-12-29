#!/usr/bin/env bash
# Debug sistematico, lock de concorrencia, pausa graciosa e retomada segura.
# Carregado via `source` por lib/loop.sh.

RECOVERY_DIR="${STATE_DIR:-.loop-enginner/state}/recovery"
SESSION_FILE="${STATE_DIR:-.loop-enginner/state}/session.tsv"
LOCK_FILE="${STATE_DIR:-.loop-enginner/state}/run.lock"
PAUSE_FILE="${STATE_DIR:-.loop-enginner/state}/pause.request"

declare -A SESSION_META=()
LOCK_HELD=0
LOCK_OWNER=0
RESUME_CLEANED_PHASE=""
RESUME_LAST_GATE=""
RESUME_LAST_CAUSE_FILE=""
RESUME_LAST_DIFF_FILE=""
RESUME_LESSONS_FILE=""

_rec_log() {
  if declare -F log >/dev/null 2>&1; then log "$1"; else printf '[recovery] %s\n' "$1"; fi
}

_rec_warn() {
  if declare -F warn >/dev/null 2>&1; then warn "$1"; else printf '[recovery] aviso: %s\n' "$1" >&2; fi
}

_rec_fail() {
  if declare -F fail >/dev/null 2>&1; then fail "$1"; else printf '[recovery] erro: %s\n' "$1" >&2; fi
}

_rec_sanitize() {
  printf '%s' "${1:-}" | tr '\t\r\n' '   '
}

recovery_init_dirs() {
  STATE_DIR="${STATE_DIR:-.loop-enginner/state}"
  RECOVERY_DIR="$STATE_DIR/recovery"
  SESSION_FILE="$STATE_DIR/session.tsv"
  LOCK_FILE="$STATE_DIR/run.lock"
  PAUSE_FILE="$STATE_DIR/pause.request"
  mkdir -p "$STATE_DIR" "$RECOVERY_DIR"
}

recovery_lock_acquire() {
  recovery_init_dirs || return 1
  local git_dir fd owner_pid="" self="$BASHPID"
  git_dir="$(git rev-parse --absolute-git-dir)" || return 1
  command -v flock >/dev/null 2>&1 || { _rec_fail 'flock nao encontrado (util-linux necessario).'; return 1; }
  if [[ "${LOOP_ENGINNER_LOCK_FD:-}" =~ ^[0-9]+$ ]] &&
     [[ "${LOOP_ENGINNER_LOCK_OWNER:-}" =~ ^[0-9]+$ ]] &&
     [ "${LOOP_ENGINNER_LOCK_OWNER}" = "$PPID" ] &&
     [ "$(readlink "/proc/$self/fd/$LOOP_ENGINNER_LOCK_FD" 2>/dev/null)" = "$git_dir" ] &&
     [ "$(readlink "/proc/$PPID/fd/$LOOP_ENGINNER_LOCK_FD" 2>/dev/null)" = "$git_dir" ]; then
    LOCK_HELD=1
    LOCK_OWNER=0
    return 0
  fi
  recovery_close_lock_fd
  exec {fd}< "$git_dir" || return 1
  if ! flock -n "$fd"; then
    exec {fd}<&-
    owner_pid="$(cut -f1 "$LOCK_FILE" 2>/dev/null | head -n 1 || true)"
    _rec_fail "Ja existe um run ativo neste repositorio (PID ${owner_pid:-desconhecido})."
    return 1
  fi
  if [ -f "$LOCK_FILE" ]; then
    owner_pid="$(cut -f1 "$LOCK_FILE" 2>/dev/null | head -n 1 || true)"
    if [[ "$owner_pid" =~ ^[0-9]+$ ]] && [ "$owner_pid" != "$self" ]; then
      if kill -0 "$owner_pid" 2>/dev/null; then
        exec {fd}<&-
        _rec_fail "Ja existe um run ativo neste repositorio (PID $owner_pid)."
        _rec_fail "Acompanhe com 'loop-enginner watch' ou solicite pausa com 'loop-enginner pause'."
        return 1
      fi
      _rec_warn "Lock orfao encontrado de processo encerrado (PID $owner_pid); assumindo lock."
    fi
  fi

  local tmp="$LOCK_FILE.$self"
  if ! printf '%s\t%s\n' "$self" "$(date +%s)" > "$tmp" || ! mv -f "$tmp" "$LOCK_FILE"; then
    exec {fd}<&-
    return 1
  fi
  LOOP_ENGINNER_LOCK_FD="$fd"
  LOOP_ENGINNER_LOCK_OWNER="$self"
  export LOOP_ENGINNER_LOCK_FD LOOP_ENGINNER_LOCK_OWNER
  LOCK_HELD=1
  LOCK_OWNER=1
  return 0
}

recovery_close_lock_fd() {
  local fd="${LOOP_ENGINNER_LOCK_FD:-}"
  if [[ "$fd" =~ ^[0-9]+$ ]]; then exec {fd}<&-; fi
  unset LOOP_ENGINNER_LOCK_FD LOOP_ENGINNER_LOCK_OWNER
}

recovery_lock_release() {
  [ "${LOCK_HELD:-0}" -eq 1 ] || return 0
  if [ "${LOCK_OWNER:-0}" -eq 1 ] && [ -f "$LOCK_FILE" ]; then
    local owner_pid
    owner_pid="$(cut -f1 "$LOCK_FILE" 2>/dev/null | head -n 1 || true)"
    if [ -z "$owner_pid" ] || [ "$owner_pid" = "${LOOP_ENGINNER_LOCK_OWNER:-}" ]; then
      rm -f "$LOCK_FILE" 2>/dev/null || true
    fi
  fi
  recovery_close_lock_fd
  LOCK_HELD=0
  LOCK_OWNER=0
  return 0
}

recovery_pause_requested() {
  [ -f "$PAUSE_FILE" ]
}

recovery_pause_clear() {
  rm -f "$PAUSE_FILE" 2>/dev/null || true
}

recovery_session_read() {
  SESSION_META=()
  recovery_init_dirs
  [ -f "$SESSION_FILE" ] || return 1
  local k v
  while IFS=$'\t' read -r k v; do
    [ -n "$k" ] || continue
    SESSION_META["$k"]="$v"
  done < "$SESSION_FILE"
  return 0
}

recovery_session_write() {
  recovery_init_dirs || return 1
  SESSION_META[updated_at]="$(date +%s)"
  local tmp="$SESSION_FILE.$$" k v
  {
    for k in schema_version state phase_num phase_file phase_title base_head base_branch run_start_head logical_run logs_root run_started \
             input_file input_stamp engine cli_model_set cli_model cli_effort_set cli_effort fallback_chain active_provider \
             test_cmd verify_mode isolate max_cycles debug_rounds last_gate last_cause_file \
             last_diff_file lessons_file untracked_before_file untracked_format checkpoint backup_dir updated_at; do
      v="$(_rec_sanitize "${SESSION_META[$k]:-}")"
      printf '%s\t%s\n' "$k" "$v"
    done
  } > "$tmp" || return 1
  mv -f "$tmp" "$SESSION_FILE" || return 1
  return 0
}

recovery_snapshot_untracked() {
  local out_file="$1"
  mkdir -p "$(dirname "$out_file")" || return 1
  git ls-files --others --exclude-standard -z > "$out_file" || return 1
  SESSION_META[untracked_format]=nul
}

_rec_phase_slug() {
  local p="${1:-0}"
  if [[ "$p" =~ ^[0-9]+$ ]]; then
    printf 'phase-%02d' "$((10#$p))"
  else
    printf 'phase-%s' "$p"
  fi
}

recovery_record_lesson() {
  local phase_num="$1" gate="$2" cause_file="$3" diff_file="${4:-}" provider="${5:-${ACTIVE_PROVIDER:-${ENGINE:-desconhecido}}}"
  recovery_init_dirs
  local slug lessons_file
  slug="$(_rec_phase_slug "$phase_num")"
  lessons_file="$RECOVERY_DIR/${slug}-lessons.md"
  {
    printf '### Tentativa em %s (provider: %s | gate: %s)\n' \
      "$(date '+%Y-%m-%d %H:%M:%S')" "$provider" "${gate:-desconhecido}"
    if [ -n "$cause_file" ] && [ -s "$cause_file" ]; then
      printf -- '- Causa observada:\n'
      head -n 15 "$cause_file" | sed 's/^/  /'
    else
      printf -- '- Causa observada: sessao interrompida ou encerrada sem causa detalhada.\n'
    fi
    if [ -n "$diff_file" ]; then
      printf -- '- Patch arquivado: %s\n' "$diff_file"
    fi
    printf '\n'
  } >> "$lessons_file"
  RESUME_LESSONS_FILE="$lessons_file"
  printf '%s' "$lessons_file"
}

_recovery_is_in_before() {
  local path="$1" before_file="$2"
  [ -n "$before_file" ] && [ -f "$before_file" ] && grep -zqxF -- "$path" "$before_file" 2>/dev/null
}

recovery_fingerprint() (
  set -o pipefail
  {
    git rev-parse HEAD || exit 1
    git symbolic-ref -q HEAD || git rev-parse HEAD || exit 1
    git status --porcelain=v1 -z --untracked-files=all || exit 1
    git ls-files --stage -v -z || exit 1
    git diff --no-ext-diff --no-textconv --binary --full-index HEAD || exit 1
    git diff --no-ext-diff --no-textconv --binary --full-index --cached HEAD || exit 1
    git ls-files --others --exclude-standard -z | while IFS= read -r -d '' path; do
      case "$path" in .loop-enginner|.loop-enginner/*) continue ;; esac
      printf '%s\0' "$path"
      stat -c '%f' -- "$path" || exit 1
      if [ -L "$path" ]; then
        readlink -z -- "$path" || exit 1
      elif [ -f "$path" ]; then
        sha256sum < "$path" || exit 1
      else
        _rec_fail "Tipo de arquivo nao suportado na recuperacao: $path"
        exit 1
      fi
    done || exit 1
  } | sha256sum | cut -d' ' -f1
)

recovery_checkpoint() {
  [ "${#SESSION_META[@]}" -gt 0 ] || return 0
  local fingerprint
  fingerprint="$(recovery_fingerprint)" || return 1
  SESSION_META[schema_version]=2
  SESSION_META[checkpoint]="$fingerprint"
  recovery_session_write
}

_recovery_archive_dirty() {
  local phase_num="$1" base_head="$2" before_file="$3" patch_file="$4"
  local staging archive u index_file
  if [ -n "$(git ls-files --unmerged)" ] ||
     git diff --raw HEAD | grep -q '^:160000 ' ||
     git diff --cached --raw HEAD | grep -q '^:160000 '; then
    _rec_fail 'Recuperacao automatica de conflitos ou submodulos nao suportada; resolva manualmente.'
    return 1
  fi
  staging="$(mktemp -d "$RECOVERY_DIR/.backup-XXXXXX")" || return 1
  archive="${staging%/*}/phase-$phase_num-${staging##*.backup-}.backup"
  index_file="$(git rev-parse --git-path index)" || return 1
  if ! cp -- "$index_file" "$staging/index.raw" ||
     ! git diff --no-ext-diff --no-textconv --binary --full-index --cached "$base_head" > "$staging/index.patch" ||
     ! git diff --no-ext-diff --no-textconv --binary --full-index > "$staging/worktree.patch" ||
     ! git ls-files --others --exclude-standard -z > "$staging/all-untracked.list"; then
    _rec_fail "Falha ao arquivar estado Git; nenhuma limpeza executada. Backup parcial: $staging"
    return 1
  fi
  : > "$staging/untracked.list" || return 1
  while IFS= read -r -d '' u; do
    case "$u" in .loop-enginner|.loop-enginner/*) continue ;; esac
    if _recovery_is_in_before "$u" "$before_file"; then continue; fi
    printf '%s\0' "$u" >> "$staging/untracked.list" || return 1
  done < "$staging/all-untracked.list"
  if ! tar --create --file "$staging/untracked.tar" --null --verbatim-files-from --files-from "$staging/untracked.list" ||
     ! tar --list --file "$staging/untracked.tar" >/dev/null; then
    _rec_fail "Falha no backup integral; nenhuma limpeza executada. Backup parcial: $staging"
    return 1
  fi
  printf 'schema_version\t2\nbase_head\t%s\nbase_branch\t%s\nphase_num\t%s\ncheckpoint\t%s\n' \
    "$base_head" "${SESSION_META[base_branch]:-}" "$phase_num" "${SESSION_META[checkpoint]:-}" > "$staging/metadata.tsv" || return 1
  if ! (cd "$staging" && sha256sum index.raw index.patch worktree.patch untracked.list untracked.tar metadata.tsv > checksums.sha256 && sha256sum -c checksums.sha256 >/dev/null); then
    _rec_fail "Falha de integridade no backup; nenhuma limpeza executada."
    return 1
  fi
  mv "$staging" "$archive" || return 1
  SESSION_META[backup_dir]="$archive"
  {
    printf '# Resumo da recuperacao da Fase %s\n# Backup integral: %s\n' "$phase_num" "$archive"
    git diff --stat "$base_head" || return 1
    printf '\n# Index e worktree preservados separadamente; untracked em untracked.tar.\n'
  } > "$patch_file" || return 1
  return 0
}

recovery_prepare_resume() {
  recovery_init_dirs
  RESUME_CLEANED_PHASE=""
  RESUME_LAST_GATE=""
  RESUME_LAST_CAUSE_FILE=""
  RESUME_LAST_DIFF_FILE=""
  RESUME_LESSONS_FILE=""

  local dirty
  dirty="$(git status --porcelain 2>/dev/null || true)"

  if ! recovery_session_read; then
    if [ -n "$dirty" ]; then
      _rec_fail "Arvore de trabalho suja sem sessao recuperavel em $SESSION_FILE."
      _rec_fail "Fail-closed: nenhum arquivo foi descartado. Commite ou limpe manualmente."
      return 1
    fi
    return 0
  fi

  local st phase_num base_head before_file
  st="${SESSION_META[state]:-}"
  phase_num="${SESSION_META[phase_num]:-}"
  base_head="${SESSION_META[base_head]:-}"
  before_file="${SESSION_META[untracked_before_file]:-}"

  if [ "$st" = "finished" ]; then
    if [ -n "$dirty" ]; then
      _rec_fail "Ultimo run ja terminou (state=finished), mas ha alteracoes manuais na arvore."
      _rec_fail "Fail-closed: commite ou descarte manualmente antes de rodar."
      return 1
    fi
    return 0
  fi

  # Arvore limpa: preserva contexto da fase pendente/pausada para debug sistematico se houver.
  if [ -z "$dirty" ]; then
    if [ -n "$phase_num" ]; then
      RESUME_CLEANED_PHASE="$phase_num"
      RESUME_LAST_GATE="${SESSION_META[last_gate]:-}"
      RESUME_LAST_CAUSE_FILE="${SESSION_META[last_cause_file]:-}"
      RESUME_LAST_DIFF_FILE="${SESSION_META[last_diff_file]:-}"
      RESUME_LESSONS_FILE="${SESSION_META[lessons_file]:-}"
    fi
    return 0
  fi

  case "$st" in
    failed|paused|running) ;;
    *)
      _rec_fail "Estado de sessao invalido para limpeza automatica ('$st') com arvore suja."
      return 1
      ;;
  esac

  if ! [[ "$phase_num" =~ ^[0-9]+$ ]]; then
    _rec_fail "Arvore suja fora de uma fase incompleta aberta (phase_num vazio)."
    _rec_fail "Fail-closed: alteracoes manuais externas preservadas; commite ou descarte manualmente."
    return 1
  fi

  local cur_head
  cur_head="$(git rev-parse HEAD 2>/dev/null || true)"
  if [ -z "$base_head" ] || [ -z "$cur_head" ] || [ "$cur_head" != "$base_head" ]; then
    _rec_fail "HEAD atual (${cur_head:-?}) difere de base_head registrado (${base_head:-?})."
    _rec_fail "Fail-closed: commits externos detectados; nada foi descartado."
    return 1
  fi

  local branch fingerprint
  branch="$(git symbolic-ref -q HEAD || git rev-parse HEAD)" || return 1
  if [ "${SESSION_META[schema_version]:-}" != 2 ] ||
     [ "${SESSION_META[untracked_format]:-}" != nul ] ||
     [ ! -f "$before_file" ] ||
     [ -z "${SESSION_META[checkpoint]:-}" ] ||
     [ "$branch" != "${SESSION_META[base_branch]:-}" ]; then
    _rec_fail 'Sessao sem checkpoint completo ou branch divergente; nenhum arquivo foi descartado.'
    return 1
  fi
  fingerprint="$(recovery_fingerprint)" || return 1
  if [ "$fingerprint" != "${SESSION_META[checkpoint]}" ]; then
    _rec_fail 'Arvore alterada apos o checkpoint da tentativa; alteracoes externas preservadas.'
    return 1
  fi

  local ts slug patch_file
  ts="$(date '+%Y%m%d-%H%M%S')"
  slug="$(_rec_phase_slug "$phase_num")"
  patch_file="$RECOVERY_DIR/${slug}-${ts}.patch"

  _recovery_archive_dirty "$phase_num" "$base_head" "$before_file" "$patch_file" || return 1

  if [ "$(recovery_fingerprint)" != "$fingerprint" ] ||
     [ "$(git rev-parse HEAD)" != "$base_head" ] ||
     [ "$(git symbolic-ref -q HEAD || git rev-parse HEAD)" != "$branch" ]; then
    _rec_fail 'Arvore alterada durante o backup; nenhum arquivo foi descartado.'
    return 1
  fi

  git reset -q HEAD -- . || return 1
  git checkout -q -- . || return 1

  local u dir
  while IFS= read -r -d '' u; do
    case "$u" in
      .loop-enginner|.loop-enginner/*) continue ;;
    esac
    if _recovery_is_in_before "$u" "$before_file"; then
      continue
    fi
    rm -f -- "$u" || return 1
    dir="$(dirname -- "$u")"
    while [ "$dir" != "." ] && [ "$dir" != "/" ] && [ "$dir" != ".loop-enginner" ]; do
      rmdir "$dir" 2>/dev/null || break
      dir="$(dirname -- "$dir")"
    done
  done < <(git ls-files --others --exclude-standard -z 2>/dev/null || true)

  dirty="$(git status --porcelain 2>/dev/null || true)"
  if [ -n "$dirty" ]; then
    _rec_fail "Restaram alteracoes nao pertencentes a fase incompleta apos limpeza segura:"
    printf '%s\n' "$dirty" | sed 's/^/    /' >&2
    return 1
  fi

  RESUME_CLEANED_PHASE="$phase_num"
  RESUME_LAST_GATE="${SESSION_META[last_gate]:-interrupcao inesperada}"
  RESUME_LAST_CAUSE_FILE="${SESSION_META[last_cause_file]:-}"
  RESUME_LAST_DIFF_FILE="$patch_file"
  RESUME_LESSONS_FILE="${SESSION_META[lessons_file]:-}"
  if [ -z "$RESUME_LESSONS_FILE" ] && [ -f "$RECOVERY_DIR/${slug}-lessons.md" ]; then
    RESUME_LESSONS_FILE="$RECOVERY_DIR/${slug}-lessons.md"
  fi
  if [ -z "$RESUME_LESSONS_FILE" ]; then
    RESUME_LESSONS_FILE="$(recovery_record_lesson "$phase_num" "$RESUME_LAST_GATE" "$RESUME_LAST_CAUSE_FILE" "$patch_file")"
  fi

  SESSION_META[last_diff_file]="$patch_file"
  SESSION_META[checkpoint]=""
  SESSION_META[lessons_file]="$RESUME_LESSONS_FILE"
  recovery_session_write

  _rec_log "Retomada segura (Fase $phase_num): trabalho parcial arquivado em $patch_file e arvore restaurada em ${base_head:0:7}"
  return 0
}

recovery_systematic_debug_block() {
  local gate="${1:-}" cause="${2:-}" diff_file="${3:-}" lessons_file="${4:-}"
  cat <<'SDEBUG'

## Protocolo de Debug Sistematico (obrigatorio apos falha)
Voce esta corrigindo ou retomando esta fase apos uma falha anterior. NAO repita cegamente a mesma abordagem que falhou:
1. Inspecione a causa real abaixo, os logs completos em .loop-enginner/logs/ e o codigo real antes de editar qualquer arquivo.
2. Consulte a documentacao oficial da stack/API via **Context7** quando disponivel nesta sessao para confirmar contratos e assinaturas exatas (se Context7 nao estiver disponivel no ambiente, valide pelos docs locais do repo e pelos testes reais — nao bloqueie por isso).
3. Consulte a **memoria disponivel** (hub de memoria como dev-memory, memoria da sessao e licoes locais em .loop-enginner/state/recovery/) para verificar padroes de erro ja ocorridos; essa consulta e estritamente opcional e NAO bloqueante caso nenhum hub de memoria esteja disponivel.
4. Formule 1 hipotese objetiva e falsificavel sobre a causa raiz, confirme por evidencia ou teste minimo, aplique a correcao cirurgica e comprove como manda a secao "Validacao nesta sessao".
SDEBUG

  if [ -n "$gate" ] || [ -n "$cause" ]; then
    echo
    echo "### Falha anterior observada (${gate:-gate desconhecido})"
    if [ -n "$cause" ]; then
      echo '```'
      printf '%s\n' "$cause"
      echo '```'
    fi
  fi

  if [ -n "$diff_file" ] && [ -s "$diff_file" ]; then
    echo
    echo "### Resumo da tentativa anterior arquivada ($diff_file)"
    echo '```diff'
    head -n 60 "$diff_file"
    echo '```'
  fi

  if [ -n "$lessons_file" ] && [ -s "$lessons_file" ]; then
    # Com a causa ja mostrada acima, a ultima tentativa do arquivo e ela mesma.
    local previous
    if [ -n "$cause" ]; then
      previous="$(awk '/^### Tentativa em / { printf "%s", block; block = "" }
        { block = block $0 "\n" }' "$lessons_file" | tail -n 40)"
    else
      previous="$(tail -n 40 "$lessons_file")"
    fi
    if [ -n "$previous" ]; then
      echo
      echo "### Licoes locais registradas desta fase ($lessons_file)"
      echo '```markdown'
      printf '%s\n' "$previous"
      echo '```'
    fi
  fi
}
