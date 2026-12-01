#!/usr/bin/env bash
# Formatacao de texto para terminal, comum ao painel (lib/loop-watch.sh) e ao
# relatorio (lib/report.sh). Carregado via `source`; sem `set` proprio (o
# painel roda com -uo, o relatorio com -euo) e sem ler variaveis de cor: as
# cores chegam por argumento.

# Remove sequencias OSC/CSI e caracteres de controle (exceto tab e newline).
term_plain() {
  LC_ALL=C sed -E $'s/\033\\][^\a]*(\a|\033\\\\)//g; s/\033\\[[0-?]*[ -/]*[@-~]//g; s/[\001-\010\013-\037\177]//g'
}

repeat_v() { # <destino> <caractere> <vezes>
  local __ch="$2" __n="$3" __out="" __i
  for ((__i=0; __i<__n; __i++)); do __out+="$__ch"; done
  printf -v "$1" '%s' "$__out"
}

pad_v() { # <destino> <texto> <largura>: completa com espacos ou corta com …
  local __s="$2" __w="$3" __n=${#2}
  if [ "$__n" -gt "$__w" ]; then
    if [ "$__w" -gt 1 ]; then __s="${__s:0:__w-1}…"; else __s="${__s:0:__w}"; fi
    __n=$__w
  fi
  printf -v "$1" '%s%*s' "$__s" $((__w - __n)) ''
}

fmt_duration() { # <segundos> -> "1h 05m 03s", "4m 07s", "9s"; nao numerico -> "?"
  local t="${1:-0}" h m s
  [[ "$t" =~ ^[0-9]+$ ]] || { printf '%s' '?'; return 0; }
  h=$((t / 3600)); m=$(((t % 3600) / 60)); s=$((t % 60))
  if [ "$h" -gt 0 ]; then printf '%dh %02dm %02ds' "$h" "$m" "$s"
  elif [ "$m" -gt 0 ]; then printf '%dm %02ds' "$m" "$s"
  else printf '%ds' "$s"; fi
}

# Borda superior com titulo centralizado. <interna> conta os tracos entre os
# cantos; o titulo e cortado com … se nao couber.
term_box_top_v() { # <destino> <interna> <titulo> <abre> <titulo_on> <titulo_off> <fecha>
  local __w="$2" __title="$3" __max_t __pre __rem __l __r
  __max_t=$(( __w - 2 ))
  [ "$__max_t" -ge 0 ] || __max_t=0
  if [ "${#__title}" -gt "$__max_t" ]; then
    if [ "$__max_t" -gt 1 ]; then __title="${__title:0:__max_t-1}…"; else __title="${__title:0:__max_t}"; fi
  fi
  __pre=$(( (__w - ${#__title} - 2) / 2 ))
  [ "$__pre" -ge 0 ] || __pre=0
  __rem=$(( __w - __pre - ${#__title} - 2 ))
  [ "$__rem" -ge 0 ] || __rem=0
  repeat_v __l '─' "$__pre"
  repeat_v __r '─' "$__rem"
  printf -v "$1" '%s┌%s %s%s%s %s┐%s' "$4" "$__l" "$5" "$__title" "$6" "$__r" "$7"
}

term_box_bottom_v() { # <destino> <interna> <abre> <fecha>
  local __b
  repeat_v __b '─' "$2"
  printf -v "$1" '%s└%s┘%s' "$3" "$__b" "$4"
}
