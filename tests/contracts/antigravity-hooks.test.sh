#!/usr/bin/env bash
set -uo pipefail
cd "$(dirname "$0")/../.." || exit 1
. tests/lib.sh

section "Antigravity root hooks.json files"

for plugin in orchestration code-review; do
  file="plugins/$plugin/hooks.json"
  if [ "$plugin" = orchestration ]; then
    keys='["orchestration-runtime-context","orchestration-drift-check"]'
  else
    keys='["code-review-runtime-context"]'
  fi
  # agy lists hooks by name across plugins: a name shared by two plugins shows
  # only one of them, so every hook name carries its plugin.
  if python3 - "$file" "$keys" "$plugin" <<'PY'
import json,sys
d=json.load(open(sys.argv[1]))
assert isinstance(d,dict) and list(d.keys())==json.loads(sys.argv[2])
h=d[sys.argv[3]+"-runtime-context"]
assert isinstance(h,dict)
for ev in ("SessionStart","PreInvocation"):
    lst=h[ev]
    assert isinstance(lst,list) and len(lst)==1
    assert lst[0]["command"]=="./hooks/runtime-context"
PY
  then pass "$file parses with top-level hooks $keys, runtime-context on SessionStart and PreInvocation"
  else fail "$file shape"; fi
  if python3 - "$file" <<'PY'
import json,sys
sys.exit(1 if "hooks" in json.load(open(sys.argv[1])) else 0)
PY
  then pass "$file has no top-level hooks key"
  else fail "$file has a top-level hooks key"; fi
done

file=plugins/orchestration/hooks.json
if python3 - "$file" <<'PY'
import json,sys
h=json.load(open(sys.argv[1]))["orchestration-drift-check"]
assert isinstance(h,dict) and list(h.keys())==["Stop"]
lst=h["Stop"]
assert isinstance(lst,list) and len(lst)==1
assert lst[0]["type"]=="command"
assert lst[0]["command"]=="./hooks/drift-check"
assert lst[0]["timeout"]==360
PY
then pass "$file drift-check hook has one Stop handler running hooks/drift-check with timeout 360"
else fail "$file drift-check hook shape"; fi

check "plugins/visuals/hooks.json does not exist" "[ ! -e plugins/visuals/hooks.json ]"

summary
