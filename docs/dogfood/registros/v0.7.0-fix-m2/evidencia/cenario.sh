#!/usr/bin/env bash
# $1 runner, $2 dir de trabalho, $3 ordem (pw|wp)
set -uo pipefail
LE="$1/bin/loop-enginner"; W="$2"; rm -rf "$W"; mkdir -p "$W"
git -c init.defaultBranch=main init -q "$W/p" && cd "$W/p" && git -c user.email=t@t -c user.name=t commit -q --allow-empty -m base
echo '/.loop-enginner/' >> .git/info/exclude
git worktree add -q "$W/wt" -b wt 2>/dev/null
out_p=$("$LE" install --target "$W/p" 2>&1); out_w=$("$LE" install --target "$W/wt" 2>&1)
echo "msg_wt: $(echo "$out_w" | grep -i exclude || echo '(sem linha de exclude)')"
if [ "$3" = pw ]; then "$LE" uninstall --target "$W/p" >/dev/null 2>&1; "$LE" uninstall --target "$W/wt" >/dev/null 2>&1
else "$LE" uninstall --target "$W/wt" >/dev/null 2>&1; "$LE" uninstall --target "$W/p" >/dev/null 2>&1; fi
grep -qxF '/.loop-enginner/' .git/info/exclude && echo "ordem $3: linha manual PRESERVADA" || echo "ordem $3: linha manual REMOVIDA (defeito)"
echo "status p=[$(git -C "$W/p" status --porcelain)] wt=[$(git -C "$W/wt" status --porcelain)]"
