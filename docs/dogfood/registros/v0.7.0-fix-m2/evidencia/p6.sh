#!/usr/bin/env bash
set -uo pipefail
S="$1"; WT=~/projects/loop-enginner-dogfood; BASE=7018f8f26bbf36eef5afc93bf9f84435bb953332
REG=~/projects/loop-enginner-audit/v0.7.0-fix-m2/evidencia/registrar.sh
H=$(git -C "$WT" rev-parse HEAD)
mk() { rm -rf "$S/$1"; mkdir -p "$S/$1"; git -C "$WT" archive "$2" | tar -x -C "$S/$1"; }
mk base "$BASE"; mk head "$H"
for t in test-hermetic-options.sh test-install-exclude-manual.sh; do cp "$S/head/tests/$t" "$S/base/tests/$t"; done
# mutantes a partir do HEAD
mk m8 "$H"; sed -i 's|^# Carregado com .\..: nao altera opcoes do shell chamador.$|set -euo pipefail|' "$S/m8/tests/hermetic.sh"
mk m9 "$H"; sed -i 's|elif has_other_worktree_with_loop_enginner "$ROOT" 1; then|elif has_other_worktree_with_loop_enginner "$ROOT"; then|' "$S/m9/bin/loop-enginner"
mk m10 "$H"; perl -0pi -e 's/  elif has_other_worktree_with_loop_enginner "\$ROOT" 1; then\n    exclude_added=1\n//' "$S/m10/bin/loop-enginner"
mk m11 "$H"; sed -i 's|info "registrado $EXCLUDE_LINE em $exclude_file"|info "registrado $EXCLUDE_LINE em .git/info/exclude"|' "$S/m11/bin/loop-enginner"
for m in m8 m9 m10 m11; do echo "== $m"; diff -r "$S/head" "$S/$m" | head -8; done > "$S/mutantes.diff"
neg() { echo "cd '$S/$1' && bash tests/$2 > /tmp/p6-$1-$2.out 2>&1; rc=\$?; tail -4 /tmp/p6-$1-$2.out; echo rc=\$rc; [ \$rc -ne 0 ] && echo $3"; }
pos() { echo "cd '$S/$1' && bash tests/$2 2>&1 | tail -4; [ \${PIPESTATUS[0]} -eq 0 ] && echo $3"; }
"$REG" P6.1 6 "test-hermetic-options VERMELHO na BASE" 0 VERMELHO-NA-BASE "$(neg base test-hermetic-options.sh VERMELHO-NA-BASE)"
"$REG" P6.2 6 "test-install-exclude-manual VERMELHO na BASE" 0 VERMELHO-NA-BASE "$(neg base test-install-exclude-manual.sh VERMELHO-NA-BASE)"
"$REG" P6.3 6 "test-hermetic-options VERDE no HEAD" 0 VERDE-NO-HEAD "$(pos head test-hermetic-options.sh VERDE-NO-HEAD)"
"$REG" P6.4 6 "test-install-exclude-manual VERDE no HEAD" 0 VERDE-NO-HEAD "$(pos head test-install-exclude-manual.sh VERDE-NO-HEAD)"
"$REG" P6.5 6 "reproducao da fase 1 nao mostra DEFEITO no HEAD" 0 SEM-DEFEITO "cd '$S/head' && out=\$(bash -c 'set +e; . tests/hermetic.sh; case \$- in *e*) echo DEFEITO;; esac'); echo \"[\$out]\"; [ -z \"\$out\" ] && echo SEM-DEFEITO"
"$REG" P6.6 6 "cenario 2a (linha manual) preservada nas duas ordens no HEAD" 0 2A-OK "for o in pw wp; do bash '$S/cenario.sh' '$S/head' '$S/w2a-'\$o \$o; done | tee /tmp/p6-2a.out; ! grep -q REMOVIDA /tmp/p6-2a.out && [ \$(grep -c PRESERVADA /tmp/p6-2a.out) -eq 2 ] && echo 2A-OK"
"$REG" P6.7 6 "cenario 2b (linha do install) removida nas duas ordens no HEAD" 0 2B-OK "for o in pw wp; do bash '$S/cenario-posse.sh' '$S/head' '$S/w2b-'\$o \$o; done | tee /tmp/p6-2b.out; ! grep -q SOBROU /tmp/p6-2b.out && [ \$(grep -c 'removida (ok)' /tmp/p6-2b.out) -eq 2 ] && echo 2B-OK"
"$REG" P6.8 6 "mutante M8 (set -euo de volta) pego por test-hermetic-options" 0 MUTANTE-PEGO "grep -n 'set -euo' '$S/m8/tests/hermetic.sh' && $(neg m8 test-hermetic-options.sh MUTANTE-PEGO)"
"$REG" P6.9 6 "mutante M9 (posse sem exigir manifest do dono) pego por test-install-exclude-manual" 0 MUTANTE-PEGO "grep -n 'elif has_other_worktree_with_loop_enginner \"\\\$ROOT\"; then' '$S/m9/bin/loop-enginner' && $(neg m9 test-install-exclude-manual.sh MUTANTE-PEGO)"
"$REG" P6.10 6 "mutante M10 (sem heranca de posse, variante da dev) pego por test-install-exclude-manual" 0 MUTANTE-PEGO "! grep -q 'has_other_worktree_with_loop_enginner \"\\\$ROOT\" 1' '$S/m10/bin/loop-enginner' && $(neg m10 test-install-exclude-manual.sh MUTANTE-PEGO)"
"$REG" P6.11 6 "mutante M11 (mensagem com texto fixo) pego por test-install-exclude-manual" 0 MUTANTE-PEGO "grep -n 'em .git/info/exclude\"' '$S/m11/bin/loop-enginner' && $(neg m11 test-install-exclude-manual.sh MUTANTE-PEGO)"
"$REG" P6.12 6 "suite completa VERDE no HEAD" 0 'RESULT: 17 passaram, 0 falharam' "cd '$S/head' && bash tests/run-tests.sh 2>&1 | tail -3"
