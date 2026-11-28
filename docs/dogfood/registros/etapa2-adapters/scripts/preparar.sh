#!/usr/bin/env bash
# Etapa 2: cria o repo descartavel de um engine e instala o runner congelado.
# Uso: preparar.sh ENGINE [SUFIXO]   (cria repo-ENGINE[-SUFIXO]; aborta se ja existir)
# RUNNER: commit do runner congelado em runner-<commit> (default 6908f37).
set -euo pipefail
E="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ENGINE="$1"
R="$E/runner-${RUNNER:-6908f37}"
REPO="$E/repo-$ENGINE${2:+-$2}"
[ ! -e "$REPO" ] || { echo "preparar: $REPO ja existe" >&2; exit 2; }

mkdir -p "$REPO"
git -C "$REPO" init -q -b main
git -C "$REPO" config user.name "Etapa 2"
git -C "$REPO" config user.email etapa2@example.invalid
cat > "$REPO/README.md" <<'EOF'
# calc

Calculadora de linha de comando em bash: `bash calc.sh <operacao> A B`.
EOF
cat > "$REPO/AGENTS.md" <<'EOF'
# AGENTS.md

- Bash estrito (`set -euo pipefail`), sem dependencias externas.
- Testes em `tests/test-calc.sh`: saem com codigo diferente de 0 em falha.
EOF
git -C "$REPO" add README.md AGENTS.md
git -C "$REPO" commit -qm "base"

bash "$R/bin/loop-enginner" install --target "$REPO" >/dev/null
cat > "$REPO/.loop-enginner/PHASES.md" <<'EOF'
# calc — Etapa 2

## Phase 1: Soma
- [ ] Criar `calc.sh` executavel: `bash calc.sh soma A B` imprime a soma dos inteiros A e B (ex.: `soma 2 3` imprime `5`; `soma -1 1` imprime `0`)
- [ ] Criar `tests/test-calc.sh` executavel que verifica os dois exemplos da soma e sai com codigo diferente de 0 se algum falhar

## Phase 2: Subtracao e erro
- [ ] Adicionar `bash calc.sh subtrai A B` que imprime A menos B (ex.: `subtrai 5 3` imprime `2`)
- [ ] Operacao desconhecida sai com codigo 2 e mensagem de uso no stderr; os testes cobrem `subtrai` e esse erro
EOF
echo "repo pronto: $REPO (runner $(cat "$R/.commit"))"
