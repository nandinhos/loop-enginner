#!/usr/bin/env bash
# Extracao, registro e curadoria das licoes das rodadas de debug.

lessons_extract() {
  awk '
    BEGIN { split("tipo sintoma causa correcao prevencao", fields, " ") }
    {
      rest = $0
      while (match(rest, /LOOP-LESSON[[:blank:]]+(tipo|sintoma|causa|correcao|prevencao):/)) {
        key = substr(rest, RSTART, RLENGTH)
        sub(/^LOOP-LESSON[[:blank:]]+/, "", key)
        sub(/:$/, "", key)
        rest = substr(rest, RSTART + RLENGTH)
        value = rest
        sub(/["\\].*$/, "", value)
        gsub(/\t/, " ", value)
        sub(/^[[:space:]]+/, "", value)
        sub(/[[:space:]]+$/, "", value)
        last[key] = value
      }
    }
    END {
      for (i = 1; i <= 5; i++)
        if (fields[i] in last) printf "%s\t%s\n", fields[i], last[fields[i]]
    }
  ' < "$1"
}

_lessons_check_file() {
  if [ -L "$1" ] || { [ -e "$1" ] && [ ! -f "$1" ]; }; then
    printf 'Arquivo de licoes invalido: %s\n' "$1" >&2
    return 1
  fi
}

lessons_record() (
  local phase="$1" title="$2" provider="$3" validated="$4" log="$5"
  local dir="${LESSONS_DIR:-.loop-enginner}" fields key value id epoch tmp="" lock_fd
  local tsv="$dir/state/lessons.tsv"
  local -A lesson=()
  fields="$(lessons_extract "$log")" || return 2
  while IFS=$'\t' read -r key value; do
    case "$key" in tipo|sintoma|causa|correcao|prevencao) lesson["$key"]="$value" ;; esac
  done <<< "$fields"
  [ "${lesson[causa]+x}" ] || return 1

  case "$validated" in sim|nao) ;; *) return 2 ;; esac
  [ ! -L "$dir" ] && [ ! -L "$dir/state" ] || return 2
  mkdir -p -- "$dir/state" || return 2
  # A CLI usa a mesma trava para decidir sem disputar IDs com o loop.
  exec {lock_fd}< "$dir/state" && flock -x "$lock_fd" || return 2
  _lessons_check_file "$tsv" || return 2
  id=1
  if [ -f "$tsv" ]; then
    id="$(awk -F '\t' 'END { printf "%.0f\n", $1 + 1 }' "$tsv")" || return 2
  fi
  epoch="$(date +%s)" || return 2
  title="${title//$'\t'/ }"
  title="${title//$'\n'/ }"
  title="${title//$'\r'/ }"
  tmp="$(mktemp "$tsv.XXXXXX")" || return 2
  trap 'rm -f -- "$tmp"' EXIT
  if [ -f "$tsv" ]; then cat -- "$tsv" > "$tmp" || return 2; fi
  printf '%s\t%s\tpendente\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
    "$id" "$epoch" "$validated" "$phase" "$title" "$provider" \
    "${lesson[tipo]:-}" "${lesson[sintoma]:-}" "${lesson[causa]}" \
    "${lesson[correcao]:-}" "${lesson[prevencao]:-}" >> "$tmp" || return 2
  mv -fT -- "$tmp" "$tsv" || return 2
)

_lessons_render() {
  awk -F '\t' -v mode="$1" '
    {
      for (i = 1; i <= NF; i++) gsub(/[[:cntrl:]]/, "", $i)
      if (mode == "pendente" && $3 != "pendente") next
      if (mode == "mantida")
        printf "\n## Licao %s — %s — Fase %s: %s\n\n", $1, strftime("%Y-%m-%d", $2), $5, $6
      else
        printf "Licao %s — Fase %s: %s\n", $1, $5, $6
      printf "- Validada: %s\n- Tipo: %s\n- Sintoma: %s\n- Causa: %s\n- Correção: %s\n- Prevenção: %s\n\n", $4, $8, $9, $10, $11, $12
    }
  '
}

lessons_pending() {
  local dir="${LESSONS_DIR:-.loop-enginner}"
  local tsv="$dir/state/lessons.tsv"
  [ ! -L "$dir" ] && [ ! -L "$dir/state" ] || return 1
  _lessons_check_file "$tsv" || return 1
  if [ -f "$tsv" ]; then _lessons_render pendente < "$tsv"; fi
}

lessons_decision() {
  printf '%s\n' 'Decida cada uma: loop-enginner lessons keep <id> | loop-enginner lessons discard <id>'
}

lessons_list() {
  local pending
  pending="$(lessons_pending)" || return 1
  if [ -z "$pending" ]; then
    printf 'Nao ha licoes pendentes.\n'
  else
    printf 'Licoes aprendidas (curadoria pendente)\n\n%s\n\n' "$pending"
    lessons_decision
  fi
}

_lessons_curate() (
  local status="$1" dir="${LESSONS_DIR:-.loop-enginner}"
  shift
  local tsv="$dir/state/lessons.tsv" md="$dir/lessons.md"
  local id all=0 ids="" rows tmp="" md_tmp="" md_backup="" lock_fd source=/dev/null
  [ "$#" -gt 0 ] || { printf 'Informe um ID de licao ou all.\n' >&2; return 1; }
  for id in "$@"; do
    if [ "$id" = all ]; then
      all=1
    elif [[ "$id" =~ ^[0-9]+$ ]]; then
      ids+=" $id"
    else
      printf 'ID de licao invalido: %s\n' "$id" >&2
      return 1
    fi
  done

  [ ! -L "$dir" ] && [ ! -L "$dir/state" ] || return 1
  if [ -d "$dir/state" ]; then
    exec {lock_fd}< "$dir/state" && flock -x "$lock_fd" || return 1
  fi
  _lessons_check_file "$tsv" || return 1
  if [ -f "$tsv" ]; then source="$tsv"; fi
  rows="$(awk -F '\t' -v ids="${ids# }" -v all="$all" '
    BEGIN {
      n = split(ids, original, " ")
      for (i = 1; i <= n; i++) {
        id = original[i]
        sub(/^0+/, "", id)
        requested[i] = "id" id
        wanted[requested[i]] = 1
      }
    }
    $3 == "pendente" && (all || ("id" $1) in wanted) {
      found["id" $1] = 1
      rows[++count] = $0
    }
    END {
      for (i = 1; i <= n; i++)
        if (!(requested[i] in found)) {
          printf "ID de licao inexistente ou sem curadoria pendente: %s\n", original[i] > "/dev/stderr"
          exit 1
        }
      for (i = 1; i <= count; i++) print rows[i]
    }
  ' "$source")" || return 1
  [ -n "$rows" ] || return 0

  trap 'rm -f -- "${tmp:-}" "${md_tmp:-}" "${md_backup:-}"' EXIT
  tmp="$(mktemp "$tsv.XXXXXX")" || return 1
  awk -F '\t' -v OFS='\t' -v status="$status" '
    FILENAME == "-" { chosen["id" $1] = 1; next }
    ("id" $1) in chosen { $3 = status }
    { print }
  ' - "$tsv" <<< "$rows" > "$tmp" || return 1

  if [ "$status" = mantida ]; then
    _lessons_check_file "$md" || return 1
    md_tmp="$(mktemp "$md.XXXXXX")" || return 1
    if [ -f "$md" ]; then
      md_backup="$md_tmp.original"
      ln -- "$md" "$md_backup" && cp -p -- "$md" "$md_tmp" || return 1
    fi
    _lessons_render mantida <<< "$rows" >> "$md_tmp" || return 1
    mv -fT -- "$md_tmp" "$md" || return 1
  fi
  if ! mv -fT -- "$tmp" "$tsv"; then
    # Se a troca do TSV falhar, desfaça a promoção do Markdown.
    if [ -n "$md_backup" ]; then
      if ! mv -fT -- "$md_backup" "$md"; then
        printf 'Copia original das licoes preservada em %s\n' "$md_backup" >&2
        md_backup=""
      fi
    elif [ "$status" = mantida ]; then
      rm -f -- "$md"
    fi
    return 1
  fi
)

lessons_keep() { _lessons_curate mantida "$@"; }
lessons_discard() { _lessons_curate descartada "$@"; }
