#!/usr/bin/env bash
# Modelo que a CLI do provider anuncia no comeco do log da sessao, comum ao
# relatorio (lib/report.sh) e ao painel (lib/loop-watch.sh). Carregado via
# `source`; sem `set` proprio.
#
# O log tambem traz texto do modelo, saida de comando e codigo, e nada disso
# conta: so valem as linhas que a CLI escreve antes da primeira resposta, na
# posicao e na forma exatas. Fora delas, o resultado e vazio (n/d). A decisao e
# pela forma do log, e nao pelo provider do run: o fallback mistura os dois.
#   OpenCode  linha 1 so com ESC[0m e linha 2 "> <agente> · <modelo>". E texto
#             interno da CLI, sem o provider na frente do modelo (conferido no
#             codigo da 1.18.33 e nos 7 logs reais da auditoria, 2026-12-15).
#   Codex     linha 1 "OpenAI Codex v", "--------", linhas "chave: valor" e
#             outro "--------"; no verify, tudo com o prefixo "[codex] ".
#   Claude    evento init do stream-json, com so eventos "system" antes dele.
# O AGY nao anuncia o modelo.

log_model() { # <arquivo>
  [ -f "$1" ] || return 0
  awk '
    function achou(m) { if (m ~ /^[A-Za-z0-9._:\/@-]+$/) print m; exit }
    { sub(/\r$/, "") }
    NR == 1 && $0 == "\033[0m" { forma = "cabecalho"; next }
    NR == 1 && /^[{]"type":"system"/ { forma = "eventos" }
    forma == "cabecalho" {
      if ($0 ~ /^> [A-Za-z0-9_.-]+ · [^ ]+$/) achou($NF)
      exit
    }
    forma == "eventos" {
      if ($0 !~ /^[{]"type":"system"/) exit
      if ($0 !~ /^[{]"type":"system","subtype":"init"/) next
      if (!match($0, /"model":"[^"]+"/)) exit
      achou(substr($0, RSTART + 9, RLENGTH - 10))
    }
    {
      pfx = ""; linha = $0
      if (match(linha, /^\[[a-z0-9_-]+\] /)) {
        pfx = substr(linha, 1, RLENGTH); linha = substr(linha, RLENGTH + 1)
      }
    }
    NR == 1 { if (linha !~ /^OpenAI Codex v/) exit; cab = pfx; next }
    pfx != cab { exit }
    NR == 2 { if (linha !~ /^-+$/) exit; next }
    linha ~ /^model: / { sub(/^model: /, "", linha); sub(/[[:space:]]+$/, "", linha); achou(linha) }
    linha !~ /^[a-z][a-z ]*: / { exit }
  ' "$1" 2>/dev/null || true
}
