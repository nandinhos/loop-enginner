#!/usr/bin/env bash
# hermetic.sh — isolamento de ambiente da suite de testes.
# Desfaz as variaveis que o produto le do ambiente, herdadas do shell chamador:
# LOOP_ENGINNER_* e as de provider fora do prefixo que os adapters declaram
# (model_var, effort_var, env_vars). Com --model, o adapter do Claude exporta
# CLAUDE_MODEL, e o gate 2 herdava a variavel. test-hermetic.sh confere a lista.
# Carregado com '.': nao altera opcoes do shell chamador.

hermetic_reset() {
  local v
  while IFS= read -r v; do
    [ -n "$v" ] && unset -v "$v"
  done < <(compgen -v LOOP_ENGINNER_ || true)
  unset -v CLAUDE_MODEL CLAUDE_CODE_TMPDIR CLAUDE_CONFIG_DIR
}
