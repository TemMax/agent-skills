#!/usr/bin/env bash
set -uo pipefail
cd "$(dirname "$0")/../.." || exit 1
. tests/lib.sh

section "Antigravity root hooks.json files"

for plugin in orchestration code-review; do
  file="plugins/$plugin/hooks.json"
  if python3 - "$file" <<'PY'
import json,sys
d=json.load(open(sys.argv[1]))
assert isinstance(d,dict) and list(d.keys())==["runtime-context"]
h=d["runtime-context"]
assert isinstance(h,dict)
for ev in ("SessionStart","PreInvocation"):
    lst=h[ev]
    assert isinstance(lst,list) and len(lst)==1
    assert lst[0]["command"]=='"$PLUGIN_ROOT/hooks/runtime-context"'
PY
  then pass "$file parses with one runtime-context hook, SessionStart and PreInvocation handlers"
  else fail "$file shape"; fi
  if python3 - "$file" <<'PY'
import json,sys
sys.exit(1 if "hooks" in json.load(open(sys.argv[1])) else 0)
PY
  then pass "$file has no top-level hooks key"
  else fail "$file has a top-level hooks key"; fi
done

check "plugins/visuals/hooks.json does not exist" "[ ! -e plugins/visuals/hooks.json ]"

summary
