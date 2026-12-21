#!/usr/bin/env bash
# Behaviour tier — does the SHIPPED plan linter catch each error class by
# name, pass the canonical clean plan, and keep warnings non-fatal? Mutants
# are generated from the clean fixture so the fixtures stay DRY.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
. tests/lib.sh

LINT=plugins/orchestration/skills/super-plan/references/plan-lint.mjs
CLEAN=tests/fixtures/plans/clean.md
CODEX_CLEAN=tests/fixtures/plans/codex-clean.md
GPT6_CLEAN=tests/fixtures/plans/codex-clean-gpt6.md
W="$(mktemp -d)"; trap 'rm -rf "$W"' EXIT

if ! command -v node >/dev/null 2>&1; then
  fail "node is required for this tier and was not found on PATH"
  summary; exit 1
fi

mutate() {  # $1 = old, $2 = new  → writes $W/m.md
  python3 - "$CLEAN" "$W/m.md" "$1" "$2" <<'PY'
import sys
src, dst, old, new = sys.argv[1:5]
s = open(src).read()
assert old in s, 'mutation target missing: ' + old
open(dst, 'w').write(s.replace(old, new, 1))
PY
}

codex_mutate() {  # $1 = old, $2 = new  → writes $W/m.md
  python3 - "$CODEX_CLEAN" "$W/m.md" "$1" "$2" <<'PY'
import sys
src, dst, old, new = sys.argv[1:5]
s = open(src).read()
assert old in s, 'mutation target missing: ' + old
open(dst, 'w').write(s.replace(old, new, 1))
PY
}

section "clean plan"
out="$(node "$LINT" "$CLEAN" 2>&1)"; rc=$?
expect "clean plan exits 0" "0" "$rc"
contains "clean summary line" "OK: 0 error(s)" "$out"

section "documented canonical plan"
python3 tests/lib/skill-source.py plugins/orchestration/skills/super-plan/SKILL.md > "$W/source.md"
if node --input-type=module - "$W/source.md" "$W/documented.md" <<'JS'
import assert from 'node:assert/strict'
import { readFileSync, writeFileSync } from 'node:fs'
const [source, target] = process.argv.slice(2)
const skill = readFileSync(source, 'utf8')
const blocks = [...skill.matchAll(/^   ```json wave-plan\r?\n([\s\S]*?)^   ```$/gm)]
assert.equal(blocks.length, 1, 'exactly one canonical wave-plan example is required')
const json = blocks[0][1].replace(/^   /gm, '').trimEnd()
const plan = JSON.parse(json)
const prose = plan.waves.flatMap((wave) => wave.tasks)
  .map((task) => '## Task ' + task.id + '\n\nExample task context.\n').join('\n')
// The skill's fenced example documents ci, e2e and its premium approval
// directly inside the JSON block, so this harness lints them as written.
// The skill describes its header and task prose separately from the JSON.
writeFileSync(target, 'status: draft\nbase: pending\n\n```json wave-plan\n'
  + JSON.stringify(plan, null, 2) + '\n```\n\n' + prose)
JS
then
  out="$(node "$LINT" "$W/documented.md" 2>&1)"; rc=$?
  expect "canonical SKILL.md example exits 0" "0" "$rc"
  contains "canonical SKILL.md example is lint-clean" "OK: 0 error(s)" "$out"
  if [ "$rc" -ne 0 ]; then printf '%s\n' "$out"; fi
else
  fail "canonical SKILL.md example could not be extracted"
fi

section "usage"
node "$LINT" >/dev/null 2>&1; expect "no args exits 2" "2" "$?"

section "each error class is caught by name"

mutate "status: draft" "status: banana"
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "bad status exits 1" "1" "$rc"
contains "bad status named" "status must be draft|active|done" "$out"

mutate "status: draft" "state: draft"
out="$(node "$LINT" "$W/m.md" 2>&1)"
contains "missing status named" "no column-0" "$out"

mutate '"waves"' '"waves'
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "broken json exits 1" "1" "$rc"
contains "broken json named" "does not parse" "$out"

mutate '"id": "docs-sync"' '"id": "http-retry"'
out="$(node "$LINT" "$W/m.md" 2>&1)"
contains "duplicate id named" 'duplicate task id "http-retry"' "$out"

mutate '"branch": "wave/docs-sync"' '"branch": "docs-sync"'
out="$(node "$LINT" "$W/m.md" 2>&1)"
contains "bad branch named" 'must be "wave/docs-sync"' "$out"

mutate '"model": "claude-haiku-5-5"' '"model": "claude-haiku-5"'
out="$(node "$LINT" "$W/m.md" 2>&1)"
contains "long model id rejected" "executor.model" "$out"

mutate '          "forbidden_moves": [],
' ''
out="$(node "$LINT" "$W/m.md" 2>&1)"
contains "missing contract key named" "contract.forbidden_moves: array required" "$out"

mutate '"files_allowed": ["docs/**"]' '"files_allowed": ["src/**"]'
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "same-wave overlap exits 1" "1" "$rc"
contains "overlap names both tasks" 'tasks "http-retry" and "docs-sync" overlap' "$out"

# Same literal prefix as its own files_allowed entry — still a genuine
# overlap under the stricter carve-out rules (item 3).
mutate '"files_forbidden": ["src/auth/**"]' '"files_forbidden": ["src/http/**"]'
out="$(node "$LINT" "$W/m.md" 2>&1)"
contains "self allowed/forbidden overlap named" "overlaps its own files_forbidden" "$out"

mutate "## Task docs-sync" "## Task docs-sync-two"
out="$(node "$LINT" "$W/m.md" 2>&1)"
contains "missing prose section named" 'no "## Task docs-sync" section' "$out"
contains "orphan prose section named" '"## Task docs-sync-two" has no matching task' "$out"

section "task headings must be exactly \"## Task <id>\""

mutate "## Task docs-sync" "## Task docs-sync — Sync the docs"
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "titled task heading exits 1" "1" "$rc"
contains "titled task heading named" \
  'prose: task heading "## Task docs-sync — Sync the docs" must be exactly "## Task <id>" — put the title on the next line' \
  "$out"
contains "titled task heading also reports the missing bare section" 'no "## Task docs-sync" section' "$out"

mutate "## Task docs-sync" "## Task docs-sync	"
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "trailing-tab task heading exits 0" "0" "$rc"
contains "trailing-tab task heading is clean" "OK: 0 error(s)" "$out"

mutate "## Task docs-sync" "## Task Docs-Sync"
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "uppercase task heading exits 1" "1" "$rc"
contains "uppercase task heading named" \
  'prose: task heading "## Task Docs-Sync" must be exactly "## Task <id>" — put the title on the next line' "$out"

section "carve-outs: forbidden narrowing allowed is legal"

# app/AGENTS.md (no wildcard, allowed) is not matched by app/**/src/** (forbidden)
cp "$CLEAN" "$W/m.md"
python3 - "$W/m.md" <<'PY'
import sys
p = sys.argv[1]
s = open(p).read()
s = s.replace('"files_allowed": ["docs/**"]', '"files_allowed": ["app/AGENTS.md"]', 1)
s = s.replace('"files_forbidden": []', '"files_forbidden": ["app/**/src/**"]', 1)
open(p, 'w').write(s)
PY
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "no-wildcard allowed not matched by forbidden glob exits 0" "0" "$rc"
check "no-wildcard allowed not matched by forbidden glob has no self-overlap error" \
  '! grep -qF "overlaps its own files_forbidden" <<<"$out"'

# app/feed/impl/** (allowed, wildcard) carved out by the literal file
# app/feed/impl/src/Dock.kt (forbidden)
cp "$CLEAN" "$W/m.md"
python3 - "$W/m.md" <<'PY'
import sys
p = sys.argv[1]
s = open(p).read()
s = s.replace('"files_allowed": ["docs/**"]', '"files_allowed": ["app/feed/impl/**"]', 1)
s = s.replace('"files_forbidden": []', '"files_forbidden": ["app/feed/impl/src/Dock.kt"]', 1)
open(p, 'w').write(s)
PY
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "literal forbidden file narrowing wildcard allowed exits 0" "0" "$rc"
check "literal forbidden file narrowing wildcard allowed has no self-overlap error" \
  '! grep -qF "overlaps its own files_forbidden" <<<"$out"'

# app/feed/impl/** (allowed, wildcard) is a carve-out from app/**/src/**
# (forbidden, wildcards before its trailing **) — wildcards in the middle
# narrow rather than cover, so this must not be flagged.
cp "$CLEAN" "$W/m.md"
python3 - "$W/m.md" <<'PY'
import sys
p = sys.argv[1]
s = open(p).read()
s = s.replace('"files_allowed": ["docs/**"]', '"files_allowed": ["app/feed/impl/**"]', 1)
s = s.replace('"files_forbidden": []', '"files_forbidden": ["app/**/src/**"]', 1)
open(p, 'w').write(s)
PY
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "forbidden glob with wildcards before its trailing ** is a carve-out exits 0" "0" "$rc"
check "forbidden glob with wildcards before its trailing ** has no self-overlap error" \
  '! grep -qF "overlaps its own files_forbidden" <<<"$out"'

# src/** with src/** stays an error
cp "$CLEAN" "$W/m.md"
python3 - "$W/m.md" <<'PY'
import sys
p = sys.argv[1]
s = open(p).read()
s = s.replace('"files_allowed": ["src/http/**"]', '"files_allowed": ["src/**"]', 1)
s = s.replace('"files_forbidden": ["src/auth/**"]', '"files_forbidden": ["src/**"]', 1)
open(p, 'w').write(s)
PY
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "identical wildcard allowed/forbidden exits 1" "1" "$rc"
contains "identical wildcard allowed/forbidden named" \
  'files_allowed "src/**" overlaps its own files_forbidden "src/**"' "$out"

# forbidden prefix is an ancestor of the allowed prefix — still a real overlap
mutate '"files_forbidden": ["src/auth/**"]' '"files_forbidden": ["src/**"]'
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "ancestor forbidden prefix exits 1" "1" "$rc"
contains "ancestor forbidden prefix named" \
  'files_allowed "src/http/**" overlaps its own files_forbidden "src/**"' "$out"

section "plan content: review focus, proportion, section order (warnings)"
out="$(node "$LINT" "$CLEAN" 2>&1)"
check "clean plan has no review-focus warning" '! grep -qF "review-focus:" <<<"$out"'
check "clean plan has no proportion warning" '! grep -qF "proportion:" <<<"$out"'
check "clean plan has no section-order warning" '! grep -qF "section-order:" <<<"$out"'

mutate "## Review Focus" "## Risks"
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "missing review focus stays a warning" "0" "$rc"
contains "missing review focus warned" 'review-focus: no "## Review Focus" section' "$out"
contains "a plan without a review focus stays lint-clean" "OK: 0 error(s)" "$out"

python3 - "$W/m.md" "$W/inherits.md" <<'PY2'
import sys
s = open(sys.argv[1]).read()
open(sys.argv[2], 'w').write(s.replace('{ "waves"', '{ "inherits": "docs/parent.md", "waves"', 1) if '{ "waves"' in s else s.replace('"waves"', '"inherits": "docs/parent.md", "waves"', 1))
PY2
out="$(node "$LINT" "$W/inherits.md" 2>&1)"
check "an amendment plan (inherits) is not asked for a review focus" '! grep -qF "review-focus:" <<<"$out"'

python3 - "$CLEAN" "$W/code.md" 50 <<'PY2'
import sys
s = open(sys.argv[1]).read()
body = '\n'.join('    x%d = %d' % (i, i) for i in range(int(sys.argv[3])))
s = s.replace('Full description and code go here.', 'Full description and code go here.\n\n```python\ndef retry():\n' + body + '\n```', 1)
open(sys.argv[2], 'w').write(s)
PY2
out="$(node "$LINT" "$W/code.md" 2>&1)"; rc=$?
expect "a mostly-code task stays a warning" "0" "$rc"
contains "a mostly-code task warned" 'proportion: "## Task http-retry" is mostly code (51 of' "$out"
check "the neighbouring task is not warned" '! grep -qF "proportion: \"## Task docs-sync\"" <<<"$out"'

python3 - "$CLEAN" "$W/code.md" 30 <<'PY2'
import sys
s = open(sys.argv[1]).read()
body = '\n'.join('    assert f(%d) == %d' % (i, i) for i in range(int(sys.argv[3])))
s = s.replace('Full description and code go here.', 'Full description and code go here.\n\n```python\ndef test_retry():\n' + body + '\n```', 1)
open(sys.argv[2], 'w').write(s)
PY2
out="$(node "$LINT" "$W/code.md" 2>&1)"
check "test assertions under the threshold are not warned" '! grep -qF "proportion:" <<<"$out"'

python3 - "$CLEAN" "$W/code.md" <<'PY2'
import sys
s = open(sys.argv[1]).read()
prose = '\n'.join('Decision line %d about the retry policy.' % i for i in range(40))
body = '\n'.join('    x%d = %d' % (i, i) for i in range(60))
s = s.replace('Full description and code go here.', 'Full description and code go here.\n\n' + prose + '\n\n```python\ndef retry():\n' + body + '\n```', 1)
open(sys.argv[2], 'w').write(s)
PY2
out="$(node "$LINT" "$W/code.md" 2>&1)"
check "a long task whose code is not most of it is not warned" '! grep -qF "proportion:" <<<"$out"'

python3 - "$CLEAN" "$W/order.md" <<'PY2'
import sys
s = open(sys.argv[1]).read()
open(sys.argv[2], 'w').write(s.rstrip('\n') + '\n\n## Assumptions (would ask)\n\n- none\n\n```\n## not a heading inside a fence\n```\n')
PY2
out="$(node "$LINT" "$W/order.md" 2>&1)"; rc=$?
expect "a section below a task stays a warning" "0" "$rc"
contains "a section below a task warned" 'section-order: "## Assumptions (would ask)" sits below a task section' "$out"
check "a fenced ## line is not a heading" '! grep -qF "not a heading inside a fence" <<<"$out"'

python3 - "$CLEAN" "$W/order.md" <<'PY2'
import sys
s = open(sys.argv[1]).read()
s = s.replace('Full description and code go here.', 'Full description and code go here.\n\n### Interfaces\n\n- Produces: `retry(fn, attempts: int) -> T`', 1)
open(sys.argv[2], 'w').write(s)
PY2
out="$(node "$LINT" "$W/order.md" 2>&1)"
check "a ### label inside a task is not a section-order problem" '! grep -qF "section-order:" <<<"$out"'

python3 - "$CLEAN" "$W/fenced.md" <<'PY2'
import sys
s = open(sys.argv[1]).read()
s = s.replace('Full description and code go here.', 'Full description and code go here.\n\n```markdown\n## Retries\n\nThe client retries.\n```', 1)
open(sys.argv[2], 'w').write(s)
PY2
out="$(node "$LINT" "$W/fenced.md" 2>&1)"; rc=$?
expect "a fenced ## line in a task stays a warning" "0" "$rc"
contains "a fenced ## line in a task warned" 'fenced-heading: a code block in "## Task http-retry" has a line starting with "## " ("## Retries")' "$out"
check "a fenced ## line in a task is not a section-order problem" '! grep -qF "section-order:" <<<"$out"'

python3 - "$CLEAN" "$W/fenced-focus.md" <<'PY2'
import sys
s = open(sys.argv[1]).read()
s = s.replace('## Review Focus\n', '```\n## Review Focus\n```\n', 1)
open(sys.argv[2], 'w').write(s)
PY2
out="$(node "$LINT" "$W/fenced-focus.md" 2>&1)"
contains "a fenced Review Focus heading does not count" 'review-focus: no "## Review Focus" section' "$out"

printf 'status: draft\r\nbase: pending\r\n' > "$W/crlf.md"
tail -n +3 "$CLEAN" | sed 's/$/\r/' >> "$W/crlf.md"
out="$(node "$LINT" "$W/crlf.md" 2>&1)"
check "a CRLF plan's Review Focus is found" '! grep -qF "review-focus:" <<<"$out"'

section "warnings stay non-fatal"

mutate '"must_run": [{ "cmd": "true", "evidence": "required" }],
          "forbidden_moves": ["weakening, deleting or skipping an existing test"]' \
       '"must_run": [],
          "forbidden_moves": ["weakening, deleting or skipping an existing test"]'
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "empty must_run exits 0" "0" "$rc"
contains "empty must_run warned" "must_run is empty" "$out"

mutate '"files_allowed": ["docs/**"]' '"files_allowed": []'
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "empty files_allowed exits 0" "0" "$rc"
contains "empty files_allowed warned" "files_allowed is empty" "$out"

mkdir -p "$W/repo/docs"
mutate '"cmd": "true"' '"cmd": "definitely-not-a-real-binary-xyz"'
out="$(node "$LINT" "$W/m.md" --repo "$W/repo" 2>&1)"; rc=$?
expect "repo warnings exit 0" "0" "$rc"
contains "missing path prefix warned" 'prefix "src/http" does not exist' "$out"
contains "missing command warned" 'command "definitely-not-a-real-binary-xyz" found neither' "$out"

mutate '"cmd": "true"' '"cmd": "! grep -q x README.md"'
out="$(node "$LINT" "$W/m.md" --repo "$W/repo" 2>&1)"; rc=$?
expect "negated grep must_run exits 0" "0" "$rc"
check "negated grep produces no found-neither warning" '! grep -qF "found neither" <<<"$out"'

mutate '"cmd": "true"' '"cmd": "FOO=1 true"'
out="$(node "$LINT" "$W/m.md" --repo "$W/repo" 2>&1)"; rc=$?
expect "env-assignment must_run exits 0" "0" "$rc"
check "env-assignment produces no found-neither warning" '! grep -qF "found neither" <<<"$out"'

mutate '"cmd": "true"' '"cmd": "! definitely-not-a-real-binary-xyz"'
out="$(node "$LINT" "$W/m.md" --repo "$W/repo" 2>&1)"; rc=$?
expect "negated missing command exits 0" "0" "$rc"
contains "negated missing command warned" 'command "definitely-not-a-real-binary-xyz" found neither' "$out"

section "report questions that reproduce git"
mutate '"What changed?"' '"Paste the full diff of your change."'
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "git-reproducing question stays a warning" "0" "$rc"
contains "git-reproducing question warned" 'report_must_answer asks the executor to reproduce what git holds: "Paste the full diff of your change."' "$out"
mutate '"What changed?"' '"List the changed files and the commit id."'
out="$(node "$LINT" "$W/m.md" 2>&1)"
contains "changed-files question warned" 'reproduce what git holds' "$out"
out="$(node "$LINT" "$CLEAN" 2>&1)"
check "behaviour questions are not warned" '! grep -qF "reproduce what git holds" <<<"$out"'

section "repo: a commit the contract names must exist"
mkdir -p "$W/sha_repo/docs"
git -C "$W/sha_repo" init -q
git -C "$W/sha_repo" -c user.name=t -c user.email=t@t -c commit.gpgsign=false commit -q --allow-empty -m base
sha="$(git -C "$W/sha_repo" rev-parse HEAD)"
mutate '"What changed?"' '"What changed since '"${sha:0:10}"'?"'
out="$(node "$LINT" "$W/m.md" --repo "$W/sha_repo" 2>&1)"; rc=$?
expect "existing commit id exits 0" "0" "$rc"
check "existing commit id is not warned" '! grep -qF "is not a commit" <<<"$out"'

mutate '"What changed?"' '"What changed since 0123abc4567? Colour #1a2b3c4d and deadbeef stay."'
out="$(node "$LINT" "$W/m.md" --repo "$W/sha_repo" 2>&1)"; rc=$?
expect "unknown commit id stays a warning" "0" "$rc"
contains "unknown commit id warned" 'contract names "0123abc4567", which is not a commit' "$out"
check "a colour and a plain hex word are not read as commits" '! grep -qE "names \"(1a2b3c4d|deadbeef)\"" <<<"$out"'

out="$(node "$LINT" "$W/m.md" --repo "$W/repo" 2>&1)"
check "a non-git --repo skips the commit check" '! grep -qF "is not a commit" <<<"$out"'

section "worktree.share_builds"
mutate '"ci": "none: fixture repository without CI workflows",' '"worktree": { "share_builds": false },
  "ci": "none: fixture repository without CI workflows",'
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "share_builds false is accepted" "0" "$rc"
mutate '"ci": "none: fixture repository without CI workflows",' '"worktree": { "share_builds": "yes" },
  "ci": "none: fixture repository without CI workflows",'
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "share_builds must be true, false or executor" "1" "$rc"
contains "share_builds type named" 'worktree.share_builds: true, false or "executor" required' "$out"
mutate '"ci": "none: fixture repository without CI workflows",' '"worktree": { "share_builds": "executor" },
  "ci": "none: fixture repository without CI workflows",'
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "share_builds executor is accepted" "0" "$rc"

section "report questions: requests and git facts, not product behaviour"
for q in 'What is the commit id of your change?' 'Which files did you change?' 'Provide the commit hashes of each step.' \
         'Report git status --porcelain.' 'Pasting the full diff is required.'; do
  mutate '"What changed?"' "\"$q\""
  out="$(node "$LINT" "$W/m.md" 2>&1)"
  contains "warned: $q" 'reproduce what git holds' "$out"
done
for q in 'Does the CLI print a unified diff for two inputs?' 'Does the endpoint list modified files in its response?' \
         'Did you include a test for the commit id parser?'; do
  mutate '"What changed?"' "\"$q\""
  out="$(node "$LINT" "$W/m.md" 2>&1)"
  check "not warned: $q" '! grep -qF "reproduce what git holds" <<<"$out"'
done

section "repo: commit ids in ranges, at a sentence end and in file names"
mutate '"cmd": "true"' '"cmd": "git diff --stat 0123abc4567..HEAD"'
out="$(node "$LINT" "$W/m.md" --repo "$W/sha_repo" 2>&1)"
contains "a commit id in a range is checked" 'contract names "0123abc4567", which is not a commit' "$out"
mutate '"What changed?"' '"What changed since commit 0123ABC4567."'
out="$(node "$LINT" "$W/m.md" --repo "$W/sha_repo" 2>&1)"
contains "a commit id at a sentence end, in upper case, is checked" 'contract names "0123abc4567", which is not a commit' "$out"
mutate '"What changed?"' '"Is fixtures/0123abc4567.json or 0123abc4567.json read once?"'
out="$(node "$LINT" "$W/m.md" --repo "$W/sha_repo" 2>&1)"
check "a hex file name is not read as a commit" '! grep -qF "is not a commit" <<<"$out"'
sha_upper="$(git -C "$W/sha_repo" rev-parse HEAD | cut -c1-10 | tr 'a-f' 'A-F')"
mutate '"What changed?"' '"What changed since '"$sha_upper"'?"'
out="$(node "$LINT" "$W/m.md" --repo "$W/sha_repo" 2>&1)"
check "an existing commit id in upper case is not warned" '! grep -qF "is not a commit" <<<"$out"'

section "repo: a malformed contract list is a named error, not a crash"
mutate '"report_must_answer": ["What changed?"]' '"report_must_answer": 5'
out="$(node "$LINT" "$W/m.md" --repo "$W/sha_repo" 2>&1)"; rc=$?
expect "malformed report_must_answer exits 1" "1" "$rc"
check "malformed report_must_answer does not throw" '! grep -qF "TypeError" <<<"$out"'
contains "malformed report_must_answer is named" 'report_must_answer' "$out"

section "repo: missing files_allowed prefixes — typo vs folded"

# top-level segment ("src") is also missing under the repo ($W/repo has only
# docs/) — an individual, exact-worded "typo?" warning.
out="$(node "$LINT" "$CLEAN" --repo "$W/repo" 2>&1)"
contains "missing prefix with missing top segment names typo" \
  "repo: files_allowed prefix \"src/http\" does not exist under $W/repo and neither does its top-level directory \"src\" (task \"http-retry\") — typo?" \
  "$out"

# top-level segment ("src") exists, only the nested path is missing — folded
# into one "do not exist yet" warning instead of the per-path/typo one.
mkdir -p "$W/repo4/src" "$W/repo4/docs"
out="$(node "$LINT" "$CLEAN" --repo "$W/repo4" 2>&1)"; rc=$?
expect "folded missing prefix exits 0" "0" "$rc"
contains "folded missing prefix named" \
  'repo: 1 files_allowed path(s) do not exist yet (expected when their task creates them): src/http (task http-retry)' \
  "$out"
check "folded missing prefix has no typo warning" '! grep -qF "typo?" <<<"$out"'

# more than 5 folded prefixes: list at most 5, then "and <K> more"
for n in 1 2 3 4 5 6 7; do mkdir -p "$W/repo5/src$n"; done
python3 - "$CLEAN" "$W/fold.md" <<'PY'
import json, re, sys
src, dst = sys.argv[1:3]
s = open(src).read()
m = re.search(r'```json wave-plan\n(.*?)\n```', s, re.S)
plan = json.loads(m.group(1))
tasks = []
for n in range(1, 8):
    tid = 'fold-task-%d' % n
    tasks.append({
        "id": tid,
        "branch": "wave/" + tid,
        "executor": {"model": "claude-sonnet-5", "effort": "medium"},
        "ladder": ["claude-opus-5-5"],
        "contract": {
            "files_allowed": ["src%d/nested/**" % n],
            "files_forbidden": [],
            "must_run": [{"cmd": "true", "evidence": "required"}],
            "forbidden_moves": [],
            "report_must_answer": ["What changed?"]
        }
    })
plan['waves'] = [{"wave": 1, "supervisor": {"model": "claude-fable-5-1", "effort": "high"}, "tasks": tasks}]
plan['e2e'] = {"task": "fold-task-7"}
prose = '\n'.join('## Task %s\n\nWork.\n' % t['id'] for t in tasks)
out = 'status: draft\nbase: pending\n\n# Plan — fold test\n\n```json wave-plan\n' \
  + json.dumps(plan, indent=2) + '\n```\n\n' + prose
open(dst, 'w').write(out)
PY
out="$(node "$LINT" "$W/fold.md" --repo "$W/repo5" 2>&1)"; rc=$?
expect "seven folded missing prefixes exits 0" "0" "$rc"
contains "seven folded missing prefixes lists five then a count" \
  'repo: 7 files_allowed path(s) do not exist yet (expected when their task creates them): src1/nested (task fold-task-1), src2/nested (task fold-task-2), src3/nested (task fold-task-3), src4/nested (task fold-task-4), src5/nested (task fold-task-5), and 2 more' \
  "$out"

section "the pinned full id"

out="$(node "$LINT" "$CLEAN" 2>&1)"; rc=$?
expect "sonnet-5 executor still exits 0" "0" "$rc"
contains "sonnet-5 executor retired route warned" \
  'retired route: claude-sonnet-5 is no longer an executor route (use claude-sonnet-5-6); approved plans still run' "$out"

mutate '"model": "claude-sonnet-5"' '"model": "claude-sonnet-5-5"'
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "sonnet-5-5 executor still exits 0" "0" "$rc"
contains "sonnet-5-5 executor retired route warned" \
  'retired route: claude-sonnet-5-5 is no longer an executor route (use claude-sonnet-5-6); approved plans still run' "$out"

mutate '"model": "claude-sonnet-5"' '"model": "claude-sonnet-5-6"'
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "sonnet-5-6 executor exits 0" "0" "$rc"
check "sonnet-5-6 executor is not flagged as retired" '! grep -qF "retired route: claude-sonnet-5" <<<"$out"'

mutate '"model": "claude-sonnet-5"' '"model": "claude-opus-5-5"'
python3 - "$W/m.md" <<'PY'
import sys
p = sys.argv[1]; s = open(p).read()
assert '"ladder": ["claude-opus-5-5"]' in s
open(p, 'w').write(s.replace('"ladder": ["claude-opus-5-5"]', '"ladder": []'))
PY
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "opus-5-5 executor still exits 0" "0" "$rc"
contains "opus-5-5 executor is named as the no-retention route" \
  'retired route: claude-opus-5-5 is an executor route only where 30-day data retention is not possible (otherwise use claude-opus-5-6); approved plans still run' "$out"

mutate '"model": "claude-sonnet-5"' '"model": "claude-opus-4-8"'
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "pinned full id in executor.model exits 0" "0" "$rc"
contains "pinned full id in executor.model is clean" "OK: 0 error(s)" "$out"

mutate '"ladder": ["claude-opus-5-5"]' '"ladder": ["claude-opus-4-8"]'
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "pinned full id in ladder exits 0" "0" "$rc"
contains "pinned full id in ladder is clean" "OK: 0 error(s)" "$out"

mutate '"model": "claude-sonnet-5"' '"model": "opus-4-8"'
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "unpinned full-looking id exits 1" "1" "$rc"
contains "unpinned full-looking id named" "executor.model" "$out"

section "Claude full ids only"

for alias in haiku sonnet opus fable; do
  mutate '"model": "claude-sonnet-5"' "\"model\": \"$alias\""
  out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
  expect "alias $alias as executor.model exits 1" "1" "$rc"
  contains "alias $alias as executor.model is named an alias" "is an alias" "$out"
done

mutate '"model": "claude-fable-5-1"' '"model": "fable"'
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "alias supervisor exits 1" "1" "$rc"
contains "alias supervisor is named an alias" "supervisor.model: \"fable\" is an alias" "$out"

mutate '"ladder": ["claude-opus-5-5"]' '"ladder": ["opus"]'
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "alias in ladder exits 1" "1" "$rc"
contains "alias in ladder is named an alias" "ladder" "$out"
contains "alias in ladder is named an alias" "is an alias" "$out"

for full in claude-opus-5 claude-fable-5-1; do
  cp "$CLEAN" "$W/m.md"
  python3 - "$W/m.md" "$full" <<'PY'
import sys
p, full = sys.argv[1:]
s = open(p).read()
s = s.replace('"model": "claude-fable-5-1"', '"model": "claude-opus-5-5"', 1)
s = s.replace('"ladder": ["claude-opus-5-5"]', '"ladder": ["claude-sonnet-5"]', 1)
s = s.replace('"model": "claude-sonnet-5"', f'"model": "{full}"', 1)
open(p, 'w').write(s)
PY
  out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
  expect "$full as explicit executor exits 0" "0" "$rc"
  contains "$full as explicit executor is clean" "OK: 0 error(s)" "$out"
done

section "Fable 5.2 is premium, Fable 5.1 is deprecated (ADR 020)"

out="$(node "$LINT" "$CLEAN" 2>&1)"; rc=$?
expect "an approved claude-fable-5-1 supervisor still exits 0" "0" "$rc"
contains "claude-fable-5-1 is warned as deprecated" \
  'deprecated: claude-fable-5-1 is not chosen for new plans (use claude-fable-5-2, premium); approved plans still run' "$out"

mutate '"model": "claude-fable-5-1"' '"model": "claude-fable-5-2"'
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "claude-fable-5-2 supervisor without its own approval exits 1" "1" "$rc"
contains "claude-fable-5-2 supervisor without approval is named premium" \
  'premium model claude-fable-5-2 requires approvals.premium (models, reason, approved_by, date) recorded at Gate 1' "$out"

fable52() { # $1: python that edits s; the approval names claude-fable-5-2 only
  cp "$CLEAN" "$W/m.md"
  python3 - "$W/m.md" "$1" <<'PY'
import sys
p, edit = sys.argv[1:]
s = open(p).read()
assert '"models": ["claude-fable-5-1"],' in s, 'fixture approval missing'
s = s.replace('"models": ["claude-fable-5-1"],', '"models": ["claude-fable-5-2"],', 1)
before = s
exec(edit)
assert s != before, 'fable52 edit changed nothing'
open(p, 'w').write(s)
PY
}

fable52 "s = s.replace('\"model\": \"claude-fable-5-1\"', '\"model\": \"claude-fable-5-2\"', 1)"
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "approved claude-fable-5-2 supervisor exits 0" "0" "$rc"
contains "approved claude-fable-5-2 supervisor is clean" "OK: 0 error(s)" "$out"
check "approved claude-fable-5-2 supervisor prints no deprecation warning" \
  '! grep -qF "deprecated: claude-fable-5-1" <<<"$out"'

fable52 "s = s.replace('\"model\": \"claude-fable-5-1\"', '\"model\": \"claude-fable-5-2\"', 1); s = s.replace('\"model\": \"claude-sonnet-5\"', '\"model\": \"claude-fable-5-2\"', 1)"
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "approved claude-fable-5-2 executor exits 0" "0" "$rc"
contains "approved claude-fable-5-2 executor is clean" "OK: 0 error(s)" "$out"

fable52 "s = s.replace('\"model\": \"claude-fable-5-1\"', '\"model\": \"claude-fable-5-2\"', 1); s = s.replace('\"ladder\": [\"claude-opus-5-5\"]', '\"ladder\": [\"claude-fable-5-2\"]', 1)"
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "approved claude-fable-5-2 ladder rung exits 0" "0" "$rc"
contains "approved claude-fable-5-2 ladder rung is clean" "OK: 0 error(s)" "$out"

fable52 "s = s.replace('\"model\": \"claude-fable-5-1\"', '\"model\": \"claude-opus-5-5\"', 1); s = s.replace('\"ladder\": [\"claude-opus-5-5\"]', '\"ladder\": [\"claude-fable-5-2\"]', 1)"
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "claude-fable-5-2 rung under an Opus 5.5 supervisor exits 0 (one tier)" "0" "$rc"

fable52 "s = s.replace('\"model\": \"claude-fable-5-1\"', '\"model\": \"claude-sonnet-5-5\"', 1); s = s.replace('\"ladder\": [\"claude-opus-5-5\"]', '\"ladder\": [\"claude-fable-5-2\"]', 1)"
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "claude-fable-5-2 rung under a Sonnet 5.5 supervisor exits 1" "1" "$rc"
contains "a weaker-tier supervisor than the claude-fable-5-2 rung is named" \
  'supervisor claude-sonnet-5-5 is a weaker tier than executor or ladder rung claude-fable-5-2' "$out"

mutate '"model": "claude-sonnet-5"' '"model": "claude-fable-5-2"'
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "unapproved claude-fable-5-2 executor exits 1" "1" "$rc"
contains "unapproved claude-fable-5-2 executor is named premium" \
  'executor.model: premium model claude-fable-5-2 requires approvals.premium' "$out"

mutate '"ladder": ["claude-opus-5-5"]' '"ladder": ["claude-fable-5-2"]'
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "unapproved claude-fable-5-2 rung exits 1" "1" "$rc"
contains "unapproved claude-fable-5-2 rung is named premium" \
  'ladder[0]: premium model claude-fable-5-2 requires approvals.premium' "$out"

section "Haiku executor routes"

mutate '"model": "claude-haiku-5-5"' '"model": "claude-haiku-4-5-20251001"'
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "retired claude-haiku-4-5-20251001 executor exits 0" "0" "$rc"
contains "retired claude-haiku-4-5-20251001 executor warns" \
  'retired route: claude-haiku-4-5-20251001 is no longer an executor route (use claude-haiku-5-5); approved plans still run' "$out"

cp "$CLEAN" "$W/m.md"
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "claude-haiku-5-5 executor exits 0" "0" "$rc"
check "claude-haiku-5-5 executor prints no retired-route warning" \
  '! grep -qF "retired route: claude-haiku" <<<"$out"'

section "Codex exact ids"
while read -r executor supervisor rung; do
  cp "$CLEAN" "$W/m.md"
  python3 - "$W/m.md" "$executor" "$supervisor" "$rung" <<'PY'
import sys
p, executor, supervisor, rung = sys.argv[1:]
s = open(p).read()
s = s.replace('"model": "claude-sonnet-5"', f'"model": "{executor}"')
s = s.replace('"model": "claude-haiku-5-5"', f'"model": "{executor}", "effort": "medium"')
s = s.replace('"model": "claude-fable-5-1"', f'"model": "{supervisor}"')
s = s.replace('"ladder": ["claude-opus-5-5"]', f'"ladder": ["{rung}"]')
open(p, 'w').write(s)
PY
  out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
  expect "$executor plan exits 0" "0" "$rc"
done <<'CASES'
gpt-5.6-sol gpt-5.6-terra gpt-5.6-luna
gpt-5.6-terra gpt-5.6-sol gpt-5.6-luna
gpt-5.6-luna gpt-5.6-terra gpt-5.6-sol
CASES

cp "$CODEX_CLEAN" "$W/m.md"
python3 - "$W/m.md" <<'PY'
import sys
p = sys.argv[1]
s = open(p).read().replace(', "effort": "high"', '', 1)
open(p, 'w').write(s)
PY
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "Codex supervisor without effort exits 1" "1" "$rc"
contains "Codex supervisor effort is required" "supervisor.effort: explicit" "$out"

cp "$CODEX_CLEAN" "$W/m.md"
python3 - "$W/m.md" <<'PY'
import sys
p = sys.argv[1]
s = open(p).read().replace(', "effort": "medium"', '', 1)
open(p, 'w').write(s)
PY
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "Codex executor without effort exits 1" "1" "$rc"
contains "Codex executor effort is required" "executor.effort: explicit" "$out"

cp "$CODEX_CLEAN" "$W/m.md"
python3 - "$W/m.md" <<'PY'
import sys
p = sys.argv[1]
s = open(p).read().replace('"ladder": ["gpt-5.6-sol"]', '"ladder": ["gpt-5.6-luna"]')
open(p, 'w').write(s)
PY
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "Codex self-transition ladder exits 1" "1" "$rc"
contains "Codex self-transition ladder is named" "ladder transitions must use distinct models" "$out"

cp "$CODEX_CLEAN" "$W/m.md"
python3 - "$W/m.md" <<'PY'
import sys
p = sys.argv[1]
s = open(p).read().replace('"ladder": ["gpt-5.6-sol"]', '"ladder": ["gpt-5.6-sol", "gpt-5.6-sol"]')
open(p, 'w').write(s)
PY
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "Codex repeated-transition ladder exits 1" "1" "$rc"
contains "Codex repeated-transition ladder is named" "ladder transitions must use distinct models" "$out"

mutate '"model": "claude-sonnet-5"' '"model": "gpt-5.6"'
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "gpt-5.6 alias exits 1" "1" "$rc"
contains "gpt-5.6 alias is rejected" "executor.model" "$out"

mutate '"model": "claude-sonnet-5"' '"model": "gpt-5.6-mini"'
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "gpt-5.6-mini alias exits 1" "1" "$rc"
contains "gpt-5.6-mini alias is rejected" "executor.model" "$out"

cp "$CLEAN" "$W/m.md"
python3 - "$W/m.md" <<'PY'
import sys
p = sys.argv[1]
s = open(p).read()
s = s.replace('"model": "claude-sonnet-5"', '"model": "gpt-5.6-sol"')
open(p, 'w').write(s)
PY
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "mixed-provider wave exits 1" "1" "$rc"
contains "mixed-provider wave is named" "mixes providers" "$out"

cp "$CLEAN" "$W/m.md"
python3 - "$W/m.md" <<'PY'
import sys
p = sys.argv[1]
s = open(p).read()
s = s.replace('"model": "claude-sonnet-5"', '"model": "gpt-5.6-sol"')
s = s.replace('"model": "claude-haiku-5-5"', '"model": "gpt-5.6-luna"')
s = s.replace('"model": "claude-fable-5-1"', '"model": "gpt-5.6-terra"')
s = s.replace('"ladder": ["claude-opus-5-5"]', '"ladder": ["gpt-5.6-terra"]')
open(p, 'w').write(s)
PY
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
check "GPT supervisor also a ladder rung is not an error" '! grep -qF "weaker tier" <<<"$out"'

section "explicit Astra executor exception"

python3 - "$CODEX_CLEAN" "$W/m.md" <<'PY'
import sys
src, dst = sys.argv[1:]
s = open(src).read()
s = s.replace('"model": "gpt-5.6-terra", "effort": "high"',
              '"model": "gpt-6.3-astra", "effort": "high"')
s = s.replace('"model": "gpt-5.6-luna", "effort": "medium"',
              '"model": "gpt-6.3-astra", "effort": "medium"')
s = s.replace('"ladder": ["gpt-5.6-sol"],',
              '"ladder": [],\n        "astra_executor_reason": "Required executor capability.",')
s = s.replace('{ "waves": [',
              '{ "approvals": { "premium": { "models": ["gpt-6.3-astra"], '
              '"reason": "Astra required for this executor.", "approved_by": "fixture", '
              '"date": "2026-09-24" } },\n  "waves": [')
open(dst, 'w').write(s)
PY
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "justified initial Astra executor exits 0" "0" "$rc"
contains "justified initial Astra executor is clean" "OK: 0 error(s)" "$out"

python3 - "$W/m.md" <<'PY'
import sys
p = sys.argv[1]
s = open(p).read().replace('        "ladder": [],\n', '')
open(p, 'w').write(s)
PY
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "justified initial Astra without ladder exits 0" "0" "$rc"
contains "justified initial Astra without ladder is clean" "OK: 0 error(s)" "$out"

python3 - "$CODEX_CLEAN" "$W/m.md" <<'PY'
import sys
src, dst = sys.argv[1:]
s = open(src).read()
s = s.replace('"model": "gpt-5.6-terra", "effort": "high"',
              '"model": "gpt-6.3-astra", "effort": "high"')
s = s.replace('"ladder": ["gpt-5.6-sol"],',
              '"ladder": ["gpt-6.3-astra"],\n        "astra_executor_reason": "Required final escalation.",')
s = s.replace('{ "waves": [',
              '{ "approvals": { "premium": { "models": ["gpt-6.3-astra"], '
              '"reason": "Astra required for this final rung.", "approved_by": "fixture", '
              '"date": "2026-09-24" } },\n  "waves": [')
open(dst, 'w').write(s)
PY
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "justified final Astra rung exits 0" "0" "$rc"
contains "justified final Astra rung is clean" "OK: 0 error(s)" "$out"

codex_mutate '"model": "gpt-5.6-luna", "effort": "medium"' \
  '"model": "gpt-6.3-astra", "effort": "medium"'
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "Astra executor without opt-in exits 1" "1" "$rc"
contains "Astra executor without opt-in names reason" "astra_executor_reason" "$out"

python3 - "$W/m.md" <<'PY'
import sys
p = sys.argv[1]
s = open(p).read().replace('        "ladder": ["gpt-5.6-sol"],\n', '')
open(p, 'w').write(s)
PY
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "Astra executor without ladder or opt-in exits 1" "1" "$rc"
contains "Astra executor without ladder still requires reason" "astra_executor_reason" "$out"

codex_mutate '"ladder": ["gpt-5.6-sol"],' '"ladder": ["gpt-5.6-sol"],
        "astra_executor_reason": "   ",'
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "unused whitespace Astra reason exits 1" "1" "$rc"
contains "unused whitespace Astra reason is named" "astra_executor_reason" "$out"

python3 - "$CODEX_CLEAN" "$W/m.md" <<'PY'
import sys
src, dst = sys.argv[1:]
s = open(src).read()
s = s.replace('"model": "gpt-5.6-terra", "effort": "high"',
              '"model": "gpt-6.3-astra", "effort": "high"')
s = s.replace('"ladder": ["gpt-5.6-sol"],',
              '"ladder": ["gpt-6.3-astra", "gpt-5.6-sol"],\n        "astra_executor_reason": "Required escalation.",')
open(dst, 'w').write(s)
PY
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "non-terminal Astra rung exits 1" "1" "$rc"
contains "non-terminal Astra rung is named" "final executor rung" "$out"

section "GPT-6 exact ids"

out="$(node "$LINT" "$GPT6_CLEAN" 2>&1)"; rc=$?
expect "GPT-6 clean plan exits 0" "0" "$rc"
contains "GPT-6 clean plan summary line" "OK: 0 error(s)" "$out"

python3 - "$GPT6_CLEAN" "$W/m.md" <<'PY'
import sys
src, dst = sys.argv[1:]
s = open(src).read()
s = s.replace('"model": "gpt-6-luna", "effort": "medium"', '"model": "gpt-6-sol", "effort": "medium"')
s = s.replace('        "ladder": ["gpt-6.1-sol"],\n', '        "ladder": [],\n')
open(dst, 'w').write(s)
PY
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "gpt-6-sol executor with empty ladder exits 0" "0" "$rc"
contains "gpt-6-sol executor with empty ladder is clean" "OK: 0 error(s)" "$out"

mutate '"model": "claude-sonnet-5"' '"model": "gpt-6"'
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "gpt-6 bare exits 1" "1" "$rc"
contains "gpt-6 bare is rejected" "executor.model" "$out"

mutate '"model": "claude-sonnet-5"' '"model": "gpt-6-mini"'
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "gpt-6-mini exits 1" "1" "$rc"
contains "gpt-6-mini is rejected" "executor.model" "$out"

cp "$CLEAN" "$W/m.md"
python3 - "$W/m.md" <<'PY'
import sys
p = sys.argv[1]
s = open(p).read()
s = s.replace('"model": "claude-sonnet-5"', '"model": "gpt-6-sol"')
open(p, 'w').write(s)
PY
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "gpt-6-sol mixed-provider wave exits 1" "1" "$rc"
contains "gpt-6-sol mixed-provider wave is named" "mixes providers" "$out"

section "Codex standard supervisor: gpt-6-sol"

python3 - "$GPT6_CLEAN" "$W/m.md" <<'PY'
import sys
src, dst = sys.argv[1:]
s = open(src).read()
s = s.replace('"model": "gpt-6.3-astra", "effort": "high"', '"model": "gpt-6-sol", "effort": "high"')
s = s.replace('        "ladder": ["gpt-6.1-sol"],\n', '        "ladder": [],\n')
open(dst, 'w').write(s)
PY
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "gpt-6-sol over gpt-6-luna exits 0" "0" "$rc"
check "gpt-6-sol over gpt-6-luna has no tier error" \
  '! grep -qF "weaker tier" <<<"$out"'

python3 - "$GPT6_CLEAN" "$W/m.md" <<'PY'
import sys
src, dst = sys.argv[1:]
s = open(src).read()
s = s.replace('"model": "gpt-6.3-astra", "effort": "high"', '"model": "gpt-6-sol", "effort": "high"')
s = s.replace('"model": "gpt-6-luna", "effort": "medium"', '"model": "gpt-6-sol", "effort": "medium"')
s = s.replace('        "ladder": ["gpt-6.1-sol"],\n', '        "ladder": [],\n')
open(dst, 'w').write(s)
PY
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "gpt-6-sol over gpt-6-sol executor exits 0" "0" "$rc"
check "gpt-6-sol over gpt-6-sol executor has no tier error" '! grep -qF "weaker tier" <<<"$out"'

python3 - "$GPT6_CLEAN" "$W/m.md" <<'PY'
import sys
src, dst = sys.argv[1:]
s = open(src).read()
s = s.replace('"model": "gpt-6.3-astra", "effort": "high"', '"model": "gpt-6-sol", "effort": "high"')
s = s.replace('"model": "gpt-6-luna", "effort": "medium"', '"model": "gpt-5.6-terra", "effort": "medium"')
s = s.replace('        "ladder": ["gpt-6.1-sol"],\n', '        "ladder": [],\n')
open(dst, 'w').write(s)
PY
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "gpt-6-sol over gpt-5.6-terra executor exits 0" "0" "$rc"
check "gpt-6-sol over gpt-5.6-terra executor has no tier error" '! grep -qF "weaker tier" <<<"$out"'

section "GPT-6.1 Sol"

out="$(node "$LINT" "$GPT6_CLEAN" 2>&1)"; rc=$?
expect "gpt-6.1-sol fixture exits 0" "0" "$rc"
check "gpt-6.1-sol fixture prints no retired route line" '! grep -qF "retired route:" <<<"$out"'

python3 - "$GPT6_CLEAN" "$W/m.md" <<'PY'
import sys
src, dst = sys.argv[1:]
s = open(src).read()
s = s.replace('"model": "gpt-6-luna", "effort": "medium"', '"model": "gpt-6.1-sol", "effort": "medium"')
s = s.replace('        "ladder": ["gpt-6.1-sol"],\n', '        "ladder": [],\n')
open(dst, 'w').write(s)
PY
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "gpt-6.1-sol executor under Astra with empty ladder exits 0" "0" "$rc"

python3 - "$GPT6_CLEAN" "$W/m.md" <<'PY'
import sys
src, dst = sys.argv[1:]
s = open(src).read()
s = s.replace('"model": "gpt-6.3-astra", "effort": "high"', '"model": "gpt-6.1-sol", "effort": "high"')
s = s.replace('        "ladder": ["gpt-6.1-sol"],\n', '        "ladder": [],\n')
open(dst, 'w').write(s)
PY
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "gpt-6.1-sol over gpt-6-luna exits 0" "0" "$rc"
check "gpt-6.1-sol over gpt-6-luna has no tier error" \
  '! grep -qF "weaker tier" <<<"$out"'

python3 - "$GPT6_CLEAN" "$W/m.md" <<'PY'
import sys
src, dst = sys.argv[1:]
s = open(src).read()
s = s.replace('"model": "gpt-6.3-astra", "effort": "high"', '"model": "gpt-6.1-sol", "effort": "high"')
s = s.replace('"model": "gpt-6-luna", "effort": "medium"', '"model": "gpt-6.1-sol", "effort": "medium"')
s = s.replace('        "ladder": ["gpt-6.1-sol"],\n', '        "ladder": [],\n')
open(dst, 'w').write(s)
PY
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "gpt-6.1-sol over gpt-6.1-sol executor exits 0" "0" "$rc"
contains "gpt-6.1-sol over gpt-6.1-sol executor is clean" "OK: 0 error(s)" "$out"

python3 - "$GPT6_CLEAN" "$W/m.md" <<'PY'
import sys
src, dst = sys.argv[1:]
s = open(src).read()
s = s.replace('"model": "gpt-6.3-astra", "effort": "high"', '"model": "gpt-6.1-sol", "effort": "high"')
open(dst, 'w').write(s)
PY
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "gpt-6.1-sol over a gpt-6-luna task with a gpt-6.1-sol rung exits 0" "0" "$rc"
check "gpt-6.1-sol over a Luna-to-Sol ladder has no tier error" '! grep -qF "weaker tier" <<<"$out"'

python3 - "$GPT6_CLEAN" "$W/m.md" <<'PY'
import sys
src, dst = sys.argv[1:]
s = open(src).read()
s = s.replace('"model": "gpt-6.3-astra", "effort": "high"', '"model": "gpt-6-luna", "effort": "high"')
open(dst, 'w').write(s)
PY
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "gpt-6-luna supervisor over a gpt-6.1-sol rung exits 1" "1" "$rc"
contains "weaker Codex supervisor named" \
  'supervisor gpt-6-luna is a weaker tier than executor or ladder rung gpt-6.1-sol' "$out"
contains "lowest-tier supervisor warned" \
  'waves[0].supervisor.model: gpt-6-luna is the lowest tier' "$out"

python3 - "$GPT6_CLEAN" "$W/m.md" <<'PY'
import sys
src, dst = sys.argv[1:]
s = open(src).read()
s = s.replace('"model": "gpt-6-luna", "effort": "medium"', '"model": "gpt-6-sol", "effort": "medium"')
s = s.replace('        "ladder": ["gpt-6.1-sol"],\n', '        "ladder": [],\n')
open(dst, 'w').write(s)
PY
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "gpt-6-sol executor under Astra exits 0 with retired warning" "0" "$rc"
contains "gpt-6-sol executor retired route warned" \
  'retired route: gpt-6-sol is no longer an executor route (use gpt-6.2-sol); approved plans still run' "$out"

python3 - "$GPT6_CLEAN" "$W/m.md" <<'PY'
import sys
src, dst = sys.argv[1:]
s = open(src).read()
s = s.replace('"model": "gpt-6.3-astra", "effort": "high"', '"model": "gpt-6-sol", "effort": "high"')
s = s.replace('        "ladder": ["gpt-6.1-sol"],\n', '        "ladder": [],\n')
open(dst, 'w').write(s)
PY
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "gpt-6-sol supervisor over gpt-6-luna exits 0" "0" "$rc"
contains "gpt-6-sol supervisor retired route warned" \
  'retired route: gpt-6-sol is no longer the standard supervisor (use gpt-6.2-sol); approved plans still run' "$out"

python3 - "$GPT6_CLEAN" "$W/m.md" <<'PY2'
import sys
src, dst = sys.argv[1:]
s = open(src).read()
s = s.replace('"model": "gpt-6.3-astra", "effort": "high"', '"model": "gpt-6.1-sol", "effort": "high"')
s = s.replace('        "ladder": ["gpt-6.1-sol"],\n', '        "ladder": [],\n')
open(dst, 'w').write(s)
PY2
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
check "gpt-6.1-sol supervisor over gpt-6-luna prints no gpt-6-sol retired route line" \
  '! grep -qF "retired route: gpt-6-sol" <<<"$out"'

codex_mutate '"e2e": { "task": "divide-guard" }' \
  '"e2e": { "task": "divide-guard" },
  "review": { "model": "gpt-6-sol", "effort": "high" }'
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
contains "review gpt-6-sol warns as a retired review route" \
  'retired route: gpt-6-sol is no longer the lower-cost review option (use gpt-6.2-sol); approved plans still run' "$out"

codex_mutate '"e2e": { "task": "divide-guard" }' \
  '"e2e": { "task": "divide-guard" },
  "review": { "model": "gpt-6.1-sol", "effort": "high" }'
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "review gpt-6.1-sol exits 0 without retired route line" "0" "$rc"
check "review gpt-6.1-sol prints no retired route line" \
  '! grep -qF "retired route: gpt-6-sol" <<<"$out"'
contains "review gpt-6.1-sol stays at OK: 0 error(s)" "OK: 0 error(s)" "$out"

codex_mutate '"e2e": { "task": "divide-guard" }' \
  '"e2e": { "task": "divide-guard" },
  "review": { "model": "gpt-6.1-sol", "effort": "high" }'
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "review gpt-6.1-sol exits 0" "0" "$rc"
contains "review gpt-6.1-sol is clean" "OK: 0 error(s)" "$out"

section "Claude default ladder"

mk_default_ladder_plan() {  # $1 = executor model, $2 = ladder JSON fragment ("" = no ladder key) → writes $W/m.md
  python3 - "$W/m.md" "$1" "$2" <<'PY'
import json, sys
dst, model, ladder_line = sys.argv[1:]
task = {
  "id": "sonnet-task",
  "branch": "wave/sonnet-task",
  "executor": {"model": model, "effort": "medium"},
  "contract": {
    "files_allowed": ["src/**"],
    "files_forbidden": [],
    "must_run": [{"cmd": "true", "evidence": "required"}],
    "forbidden_moves": [],
    "report_must_answer": ["What changed?"]
  }
}
if ladder_line:
  task["ladder"] = json.loads(ladder_line)
plan = {
  "waves": [{
    "wave": 1,
    "supervisor": {"model": "claude-opus-5-5", "effort": "high"},
    "tasks": [task]
  }],
  "ci": "none: fixture plan with no CI workflows",
  "e2e": {"task": "sonnet-task"}
}
out = ('status: draft\nbase: pending\n\n```json wave-plan\n'
       + json.dumps(plan, indent=2) + '\n```\n\n## Task sonnet-task\n\nExample task context.\n')
open(dst, 'w').write(out)
PY
}

mk_default_ladder_plan "claude-sonnet-5" ""
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "Sonnet task without ladder under Opus 5.5 supervisor exits 0" "0" "$rc"
check "Sonnet task without ladder under Opus 5.5 supervisor has no tier error" '! grep -qF "weaker tier" <<<"$out"'

mk_default_ladder_plan "claude-sonnet-5" "[]"
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "Sonnet task with explicit empty ladder under Opus 5.5 supervisor exits 0" "0" "$rc"
check "Sonnet task with explicit empty ladder has no tier error" \
  '! grep -qF "weaker tier" <<<"$out"'

mutate '"model": "claude-sonnet-5"' '"model": "claude-sonnet-5-5"'
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "claude-sonnet-5-5 as explicit executor exits 0" "0" "$rc"
contains "claude-sonnet-5-5 as explicit executor is clean" "OK: 0 error(s)" "$out"

mk_default_ladder_plan "claude-sonnet-5-5" ""
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "Sonnet 5.5 task without ladder under Opus 5.5 supervisor exits 0" "0" "$rc"
contains "an Opus 5.5 supervisor is named as the no-retention route" \
  'retired route: claude-opus-5-5 supervises only where 30-day data retention is not possible (otherwise use claude-opus-5-6); approved plans still run' "$out"
check "Sonnet 5.5 task without ladder under Opus 5.5 supervisor has no tier error" '! grep -qF "weaker tier" <<<"$out"'

mk_default_ladder_plan "claude-sonnet-5-6" ""
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "Sonnet 5.6 task without ladder under Opus 5.5 supervisor exits 0 (one tier with its Opus 5.6 rung)" "0" "$rc"
check "Sonnet 5.6 task without ladder under Opus 5.5 supervisor has no tier error" '! grep -qF "weaker tier" <<<"$out"'

mk_default_ladder_plan "claude-haiku-4-5-20251001" ""
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "Haiku task without ladder under Opus 5.5 supervisor exits 0" "0" "$rc"
check "Haiku task without ladder under Opus 5.5 supervisor has no tier error" '! grep -qF "weaker tier" <<<"$out"'

mk_default_ladder_plan "claude-haiku-5-5" ""
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "Haiku 5.5 task without ladder under Opus 5.5 supervisor exits 0" "0" "$rc"
check "Haiku 5.5 task without ladder under Opus 5.5 supervisor has no tier error" '! grep -qF "weaker tier" <<<"$out"'

mk_default_ladder_plan "claude-haiku-5-5" ""
python3 - "$W/m.md" <<'PY'
import sys
p = sys.argv[1]; s = open(p).read()
assert '"model": "claude-opus-5-5"' in s
open(p, 'w').write(s.replace('"model": "claude-opus-5-5"', '"model": "claude-sonnet-5-6"', 1))
PY
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "Haiku 5.5 task without ladder under Sonnet 5.6 supervisor exits 1" "1" "$rc"
check "a 5.6 supervisor is not flagged as retired" '! grep -qF "supervisor route" <<<"$out"'
contains "Sonnet 5.6 supervisor weaker than the default Opus 5.6 rung named" \
  'supervisor claude-sonnet-5-6 is a weaker tier than executor or ladder rung claude-opus-5-6' "$out"

section "ci: required CI entrypoint"

mutate '  "ci": "none: fixture repository without CI workflows",
' ''
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "missing ci exits 1" "1" "$rc"
contains "missing ci named" 'ci: required — the exact CI entrypoint commands, or "none: <reason>"' "$out"

mutate '"ci": "none: fixture repository without CI workflows"' '"ci": "none: short"'
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "ci none reason too short exits 1" "1" "$rc"
contains "ci none reason too short named" \
  'ci: "none: <reason>" requires a reason of at least 10 characters' "$out"

mutate '"ci": "none: fixture repository without CI workflows"' \
       '"ci": { "commands": ["true"], "workflows": [] }'
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "ci object form with a command exits 0" "0" "$rc"
contains "ci object form with a command is clean" "OK: 0 error(s)" "$out"

mutate '"ci": "none: fixture repository without CI workflows"' '"ci": { "commands": [] }'
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "ci object form with no commands exits 1" "1" "$rc"
contains "ci object form with no commands named" 'ci.commands: at least one non-empty command required' "$out"

mutate '"ci": "none: fixture repository without CI workflows"' \
       '"ci": { "commands": ["true"], "workflows": "oops" }'
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "ci.workflows not an array exits 1" "1" "$rc"
contains "ci.workflows not an array named" 'ci.workflows: array required' "$out"

mutate '"ci": "none: fixture repository without CI workflows"' '"ci": ["oops"]'
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "ci wrong shape exits 1" "1" "$rc"
contains "ci wrong shape named" \
  'ci: must be an object {commands, workflows} or a "none: <reason>" string' "$out"

mutate '"ci": "none: fixture repository without CI workflows"' \
       '"ci": { "commands": ["true", ""], "workflows": [] }'
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "ci commands junk entry exits 1" "1" "$rc"
contains "ci commands junk entry named" \
  'ci.commands: at least one non-empty command required' "$out"

mutate '"ci": "none: fixture repository without CI workflows"' \
       '"ci": { "commands": ["true"] }'
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "ci.workflows missing exits 1" "1" "$rc"
contains "ci.workflows missing named" 'ci.workflows: array required' "$out"

section "ci: repo-checked commands"

mkdir -p "$W/ci_repo/.github/workflows"
cat > "$W/ci_repo/.github/workflows/ci.yml" <<'YAML'
name: CI
on: pull_request
jobs:
  test:
    steps:
      - run: npm test
YAML

out="$(node "$LINT" "$CLEAN" --repo "$W/ci_repo" 2>&1)"; rc=$?
expect "none ci form rejected when repo has workflows exits 1" "1" "$rc"
contains "none ci form rejected when repo has workflows named" \
  "the repository has CI workflows; list their commands in ci.commands" "$out"

mutate '"ci": "none: fixture repository without CI workflows"' \
       '"ci": { "commands": ["npm test"], "workflows": [".github/workflows/missing.yml"] }'
out="$(node "$LINT" "$W/m.md" --repo "$W/ci_repo" 2>&1)"; rc=$?
expect "ci workflow path missing under repo exits 1" "1" "$rc"
contains "ci workflow path missing under repo named" \
  'ci.workflows: ".github/workflows/missing.yml" does not exist under' "$out"

mutate '"ci": "none: fixture repository without CI workflows"' \
       '"ci": { "commands": ["npm test"], "workflows": [".github/workflows/ci.yml"] }'
out="$(node "$LINT" "$W/m.md" --repo "$W/ci_repo" 2>&1)"; rc=$?
expect "ci command listed in workflow text exits 0" "0" "$rc"
check "ci command listed in workflow text has no substring-mismatch error" \
  '! grep -qF "does not appear in any listed" <<<"$out"'

mutate '"ci": "none: fixture repository without CI workflows"' \
       '"ci": { "commands": ["make lint"], "workflows": [".github/workflows/ci.yml"] }'
out="$(node "$LINT" "$W/m.md" --repo "$W/ci_repo" 2>&1)"; rc=$?
expect "ci command missing from workflow text exits 1" "1" "$rc"
contains "ci command missing from workflow text named" \
  'ci.commands: "make lint" does not appear in any listed ci.workflows file' "$out"

section "ci.workflows: path safety"

mkdir -p "$W/ci_repo/docs"
echo '# notes' > "$W/ci_repo/docs/notes.md"
mkdir -p "$W/ci_repo/.github/workflows/folder.yml"

mutate '"ci": "none: fixture repository without CI workflows"' \
       '"ci": { "commands": ["npm test"], "workflows": [".github/workflows/plan.md"] }'
out="$(node "$LINT" "$W/m.md" --repo "$W/ci_repo" 2>&1)"; rc=$?
expect "plan path as workflow exits 1" "1" "$rc"
contains "plan path as workflow named" \
  'ci.workflows: ".github/workflows/plan.md" must be a .yml/.yaml file under .github/workflows' "$out"

mutate '"ci": "none: fixture repository without CI workflows"' \
       '"ci": { "commands": ["npm test"], "workflows": ["../outside.yml"] }'
out="$(node "$LINT" "$W/m.md" --repo "$W/ci_repo" 2>&1)"; rc=$?
expect "../ workflow path exits 1" "1" "$rc"
contains "../ workflow path named" \
  'ci.workflows: "../outside.yml" must be a .yml/.yaml file under .github/workflows' "$out"

mutate '"ci": "none: fixture repository without CI workflows"' \
       '"ci": { "commands": ["npm test"], "workflows": ["/etc/ci.yml"] }'
out="$(node "$LINT" "$W/m.md" --repo "$W/ci_repo" 2>&1)"; rc=$?
expect "absolute workflow path exits 1" "1" "$rc"
contains "absolute workflow path named" \
  'ci.workflows: "/etc/ci.yml" must be a .yml/.yaml file under .github/workflows' "$out"

mutate '"ci": "none: fixture repository without CI workflows"' \
       '"ci": { "commands": ["npm test"], "workflows": ["docs/notes.md"] }'
out="$(node "$LINT" "$W/m.md" --repo "$W/ci_repo" 2>&1)"; rc=$?
expect "docs/notes.md workflow path exits 1" "1" "$rc"
contains "docs/notes.md workflow path named" \
  'ci.workflows: "docs/notes.md" must be a .yml/.yaml file under .github/workflows' "$out"

mutate '"ci": "none: fixture repository without CI workflows"' \
       '"ci": { "commands": ["npm test"], "workflows": [".github/workflows/folder.yml"] }'
out="$(node "$LINT" "$W/m.md" --repo "$W/ci_repo" 2>&1)"; rc=$?
expect "directory workflow path exits 1" "1" "$rc"
contains "directory workflow path named" \
  'ci.workflows: ".github/workflows/folder.yml" is not a file' "$out"

mutate '"ci": "none: fixture repository without CI workflows"' \
       '"ci": { "commands": ["npm test"], "workflows": [] }'
out="$(node "$LINT" "$W/m.md" --repo "$W/ci_repo" 2>&1)"; rc=$?
expect "empty workflows when repo has workflows exits 1" "1" "$rc"
contains "empty workflows when repo has workflows named" \
  'ci.workflows: required — the repository has CI workflows and none are listed' "$out"

mutate '"ci": "none: fixture repository without CI workflows"' \
       '"ci": { "commands": ["npm test"], "workflows": [".github/workflows/ci.yml"] }'
out="$(node "$LINT" "$W/m.md" --repo "$W/ci_repo" 2>&1)"; rc=$?
expect "safe workflow path under the dir exits 0" "0" "$rc"
check "safe workflow path under the dir has no path-safety error" \
  '! grep -qF "must be a .yml/.yaml file" <<<"$out"'

printf 'name: CI\non: push\njobs:\n  test:\n    steps:\n      - run: npm test\n' \
  > "$W/ci_repo/.github/workflows/..foo.yml"
mutate '"ci": "none: fixture repository without CI workflows"' \
       '"ci": { "commands": ["npm test"], "workflows": [".github/workflows/..foo.yml"] }'
out="$(node "$LINT" "$W/m.md" --repo "$W/ci_repo" 2>&1)"; rc=$?
expect "dotdot-prefixed filename inside workflows dir exits 0" "0" "$rc"
check "dotdot-prefixed filename inside workflows dir has no path-safety error" \
  '! grep -qF "must be a .yml/.yaml file" <<<"$out"'

section "ci: command matching"

cat > "$W/ci_repo/.github/workflows/matching.yml" <<'YAML'
name: Matching
on: push
jobs:
  test:
    steps:
      - run: npm ci && npm test
      - run: |
          npm run build
          npm run e2e
YAML

mutate '"ci": "none: fixture repository without CI workflows"' \
       '"ci": { "commands": ["npm"], "workflows": [".github/workflows/ci.yml"] }'
out="$(node "$LINT" "$W/m.md" --repo "$W/ci_repo" 2>&1)"; rc=$?
expect "truncated command fragment exits 1" "1" "$rc"
contains "truncated command fragment named" \
  'ci.commands: "npm" does not appear in any listed ci.workflows file' "$out"

mutate '"ci": "none: fixture repository without CI workflows"' \
       '"ci": { "commands": ["npm test"], "workflows": [".github/workflows/matching.yml"] }'
out="$(node "$LINT" "$W/m.md" --repo "$W/ci_repo" 2>&1)"; rc=$?
expect "compound command line match exits 0" "0" "$rc"
check "compound command line match has no substring-mismatch error" \
  '! grep -qF "does not appear in any listed" <<<"$out"'

mutate '"ci": "none: fixture repository without CI workflows"' \
       '"ci": { "commands": ["npm run e2e"], "workflows": [".github/workflows/matching.yml"] }'
out="$(node "$LINT" "$W/m.md" --repo "$W/ci_repo" 2>&1)"; rc=$?
expect "run block command line match exits 0" "0" "$rc"
check "run block command line match has no substring-mismatch error" \
  '! grep -qF "does not appear in any listed" <<<"$out"'

section "ci: command matching — shell-variable args and working-directory"

cat > "$W/ci_repo/.github/workflows/matching2.yml" <<'YAML'
name: Matching2
on: push
jobs:
  test:
    steps:
      - run: ./gradlew spotlessCheck $GRADLE_FLAGS
      - run: ./gradlew spotlessCheck extraword
      - working-directory: gateway
        run: go test ./...
      - run: go vet ./...
        working-directory: services/api
      # run: make deploy
YAML

mutate '"ci": "none: fixture repository without CI workflows"' \
       '"ci": { "commands": ["./gradlew spotlessCheck"], "workflows": [".github/workflows/matching2.yml"] }'
out="$(node "$LINT" "$W/m.md" --repo "$W/ci_repo" 2>&1)"; rc=$?
expect "command with trailing shell-variable arg exits 0" "0" "$rc"
check "command with trailing shell-variable arg has no substring-mismatch error" \
  '! grep -qF "does not appear in any listed" <<<"$out"'

mutate '"ci": "none: fixture repository without CI workflows"' \
       '"ci": { "commands": ["./gradlew spotlessCheck extraword2"], "workflows": [".github/workflows/matching2.yml"] }'
out="$(node "$LINT" "$W/m.md" --repo "$W/ci_repo" 2>&1)"; rc=$?
expect "command with non-variable trailing word still exits 1" "1" "$rc"
contains "command with non-variable trailing word still named" \
  'ci.commands: "./gradlew spotlessCheck extraword2" does not appear in any listed ci.workflows file' "$out"

mutate '"ci": "none: fixture repository without CI workflows"' \
       '"ci": { "commands": ["go test ./..."], "workflows": [".github/workflows/matching2.yml"] }'
out="$(node "$LINT" "$W/m.md" --repo "$W/ci_repo" 2>&1)"; rc=$?
expect "plain command still matches inside a working-directory step exits 0" "0" "$rc"
check "plain command still matches inside a working-directory step has no substring-mismatch error" \
  '! grep -qF "does not appear in any listed" <<<"$out"'

mutate '"ci": "none: fixture repository without CI workflows"' \
       '"ci": { "commands": ["cd gateway && go test ./..."], "workflows": [".github/workflows/matching2.yml"] }'
out="$(node "$LINT" "$W/m.md" --repo "$W/ci_repo" 2>&1)"; rc=$?
expect "cd-prefixed command matches working-directory-before-run step exits 0" "0" "$rc"
check "cd-prefixed command matches working-directory-before-run step has no substring-mismatch error" \
  '! grep -qF "does not appear in any listed" <<<"$out"'

mutate '"ci": "none: fixture repository without CI workflows"' \
       '"ci": { "commands": ["cd services/api && go vet ./..."], "workflows": [".github/workflows/matching2.yml"] }'
out="$(node "$LINT" "$W/m.md" --repo "$W/ci_repo" 2>&1)"; rc=$?
expect "cd-prefixed command matches working-directory-after-run step exits 0" "0" "$rc"
check "cd-prefixed command matches working-directory-after-run step has no substring-mismatch error" \
  '! grep -qF "does not appear in any listed" <<<"$out"'

mutate '"ci": "none: fixture repository without CI workflows"' \
       '"ci": { "commands": ["cd services/api && go test ./..."], "workflows": [".github/workflows/matching2.yml"] }'
out="$(node "$LINT" "$W/m.md" --repo "$W/ci_repo" 2>&1)"; rc=$?
expect "cd-prefixed command with wrong working-directory exits 1" "1" "$rc"
contains "cd-prefixed command with wrong working-directory named" \
  'ci.commands: "cd services/api && go test ./..." does not appear in any listed ci.workflows file' "$out"

mutate '"ci": "none: fixture repository without CI workflows"' \
       '"ci": { "commands": ["make deploy"], "workflows": [".github/workflows/matching2.yml"] }'
out="$(node "$LINT" "$W/m.md" --repo "$W/ci_repo" 2>&1)"; rc=$?
expect "commented-out command still exits 1" "1" "$rc"
contains "commented-out command still named" \
  'ci.commands: "make deploy" does not appear in any listed ci.workflows file' "$out"

section "ci: workflow classification — which files count as CI"

# A repo whose only workflow runs on push + workflow_dispatch is not CI:
# "none: ..." must still be accepted, both with --repo and with --base.
NOCI_REPO="$W/noci_repo"
mkdir -p "$NOCI_REPO/.github/workflows"
cat > "$NOCI_REPO/.github/workflows/release.yml" <<'YAML'
name: Release
on:
  push:
    branches: [main]
  workflow_dispatch:
jobs:
  release:
    steps:
      - run: npm publish
YAML

out="$(node "$LINT" "$CLEAN" --repo "$NOCI_REPO" 2>&1)"; rc=$?
expect "push+workflow_dispatch-only workflow: none accepted with --repo exits 0" "0" "$rc"
check "push+workflow_dispatch-only workflow: no 'has CI workflows' error" \
  '! grep -qF "the repository has CI workflows" <<<"$out"'

git -C "$NOCI_REPO" init -q
git -C "$NOCI_REPO" config user.name "plan-lint test"
git -C "$NOCI_REPO" config user.email "plan-lint-test@example.invalid"
git -C "$NOCI_REPO" config commit.gpgsign false
git -C "$NOCI_REPO" add -A
git -C "$NOCI_REPO" commit -q -m noci
NOCI_SHA="$(git -C "$NOCI_REPO" rev-parse HEAD)"

out="$(node "$LINT" "$CLEAN" --repo "$NOCI_REPO" --base "$NOCI_SHA" 2>&1)"; rc=$?
expect "push+workflow_dispatch-only workflow: none accepted with --base exits 0" "0" "$rc"
check "push+workflow_dispatch-only workflow with --base: no 'has CI workflows' error" \
  '! grep -qF "the repository has CI workflows" <<<"$out"'

# A repo with a pull_request-triggered workflow still requires ci — cover
# each of the three trigger shapes plan-lint must recognize.
scalar_ci_test() {  # $1 = label, $2 = on-block YAML lines
  local label="$1" onblock="$2" repo="$W/pr_repo_$3"
  mkdir -p "$repo/.github/workflows"
  printf 'name: CI\n%s\njobs:\n  test:\n    steps:\n      - run: npm test\n' "$onblock" \
    > "$repo/.github/workflows/ci.yml"
  out="$(node "$LINT" "$CLEAN" --repo "$repo" 2>&1)"; rc=$?
  expect "$label: none rejected with --repo exits 1" "1" "$rc"
  contains "$label: names the cause" "the repository has CI workflows" "$out"
}

scalar_ci_test "scalar on: pull_request" "on: pull_request" scalar
scalar_ci_test "list on: [push, pull_request]" "on: [push, pull_request]" list
scalar_ci_test "mapping key pull_request: under on:" \
  "$(printf 'on:\n  push:\n    branches: [main]\n  pull_request:\n    branches: [main]')" mapping

section "e2e: required end-to-end task"

mutate '  "e2e": { "task": "http-retry" },
' ''
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "missing e2e exits 1" "1" "$rc"
contains "missing e2e named" \
  'e2e: required — the task that runs the shipped fixtures end to end, or "not-applicable: <reason>"' "$out"

mutate '"e2e": { "task": "http-retry" }' '"e2e": "not-applicable: fixture has no end-to-end task"'
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "e2e not-applicable form exits 0" "0" "$rc"
contains "e2e not-applicable form is clean" "OK: 0 error(s)" "$out"

mutate '"e2e": { "task": "http-retry" }' '"e2e": "not-applicable: short"'
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "e2e not-applicable reason too short exits 1" "1" "$rc"
contains "e2e not-applicable reason too short named" \
  'e2e: "not-applicable: <reason>" requires a reason of at least 10 characters' "$out"

mutate '"e2e": { "task": "http-retry" }' '"e2e": { "task": "no-such-task" }'
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "e2e unknown task id exits 1" "1" "$rc"
contains "e2e unknown task id named" 'e2e.task: must name a task id that exists in the plan' "$out"

mutate '"e2e": { "task": "http-retry" }' '"e2e": 123'
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "e2e wrong shape exits 1" "1" "$rc"
contains "e2e wrong shape named" \
  'e2e: must be {"task": "<id>"} or a "not-applicable: <reason>" string' "$out"

python3 - "$CLEAN" "$W/m.md" <<'PY'
import json, re, sys
src, dst = sys.argv[1:]
s = open(src).read()
m = re.search(r'```json wave-plan\n(.*?)\n```', s, re.S)
plan = json.loads(m.group(1))
plan['waves'].append({
  "wave": 2,
  "supervisor": {"model": "claude-fable-5-1", "effort": "high"},
  "tasks": [{
    "id": "docs-followup",
    "branch": "wave/docs-followup",
    "executor": {"model": "claude-haiku-4-5-20251001"},
    "ladder": [],
    "contract": {
      "files_allowed": ["docs2/**"],
      "files_forbidden": [],
      "must_run": [{"cmd": "true", "evidence": "required"}],
      "forbidden_moves": [],
      "report_must_answer": ["What changed?"]
    }
  }]
})
new_json = json.dumps(plan, indent=2)
out = s[:m.start(1)] + new_json + s[m.end(1):]
out += '\n## Task docs-followup\n\nFollow-up doc work.\n'
open(dst, 'w').write(out)
PY
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "e2e task not in last wave exits 0" "0" "$rc"
contains "e2e task not in last wave warned" 'e2e.task: "http-retry" is not in the last wave' "$out"

python3 - "$CLEAN" "$W/m.md" <<'PY'
import json, re, sys
src, dst = sys.argv[1:]
s = open(src).read()
m = re.search(r'```json wave-plan\n(.*?)\n```', s, re.S)
plan = json.loads(m.group(1))
plan['waves'] = [
  { "wave": 1,
    "supervisor": {"model": "claude-fable-5-1", "effort": "high"},
    "tasks": [{
      "id": "http-prep",
      "branch": "wave/http-prep",
      "executor": {"model": "claude-sonnet-5", "effort": "medium"},
      "ladder": [],
      "contract": {
        "files_allowed": ["src/prep/**"],
        "files_forbidden": [],
        "must_run": [{"cmd": "true", "evidence": "required"}],
        "forbidden_moves": [],
        "report_must_answer": ["What changed?"]
      }
    }]
  },
  { "wave": 2,
    "supervisor": {"model": "claude-fable-5-1", "effort": "high"},
    "tasks": [{
      "id": "http-retry",
      "branch": "wave/http-retry",
      "executor": {"model": "claude-sonnet-5", "effort": "medium"},
      "ladder": ["claude-opus-5-5"],
      "contract": {
        "files_allowed": ["src/http/**"],
        "files_forbidden": ["src/auth/**"],
        "must_run": [{"cmd": "true", "evidence": "required"}],
        "forbidden_moves": ["weakening, deleting or skipping an existing test"],
        "report_must_answer": ["Which call sites now retry?"]
      }
    }]
  },
  { "wave": 3,
    "supervisor": {"model": "claude-fable-5-1", "effort": "high"},
    "tasks": [{
      "id": "docs-followup",
      "branch": "wave/docs-followup",
      "executor": {"model": "claude-haiku-4-5-20251001"},
      "ladder": [],
      "contract": {
        "files_allowed": ["docs/notes.md", "CHANGELOG.md"],
        "files_forbidden": [],
        "must_run": [{"cmd": "true", "evidence": "required"}],
        "forbidden_moves": [],
        "report_must_answer": ["What changed?"]
      }
    }]
  }
]
new_json = json.dumps(plan, indent=2)
out = s[:m.start(1)] + new_json + s[m.end(1):]
out = re.sub(r'\n## Task docs-sync\n\nUpdate the docs to describe retries\.\n', '', out)
out += '\n## Task http-prep\n\nPrep work before retries.\n'
out += '\n## Task docs-followup\n\nFollow-up doc work.\n'
open(dst, 'w').write(out)
PY
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "e2e task documentation-only later wave exits 0" "0" "$rc"
check "e2e task documentation-only later wave has no not-in-last-wave warning" \
  '! grep -qF "is not in the last wave" <<<"$out"'

python3 - "$CLEAN" "$W/m.md" <<'PY'
import json, re, sys
src, dst = sys.argv[1:]
s = open(src).read()
m = re.search(r'```json wave-plan\n(.*?)\n```', s, re.S)
plan = json.loads(m.group(1))
plan['waves'] = [
  { "wave": 1,
    "supervisor": {"model": "claude-fable-5-1", "effort": "high"},
    "tasks": [{
      "id": "http-prep",
      "branch": "wave/http-prep",
      "executor": {"model": "claude-sonnet-5", "effort": "medium"},
      "ladder": [],
      "contract": {
        "files_allowed": ["src/prep/**"],
        "files_forbidden": [],
        "must_run": [{"cmd": "true", "evidence": "required"}],
        "forbidden_moves": [],
        "report_must_answer": ["What changed?"]
      }
    }]
  },
  { "wave": 2,
    "supervisor": {"model": "claude-fable-5-1", "effort": "high"},
    "tasks": [{
      "id": "http-retry",
      "branch": "wave/http-retry",
      "executor": {"model": "claude-sonnet-5", "effort": "medium"},
      "ladder": ["claude-opus-5-5"],
      "contract": {
        "files_allowed": ["src/http/**"],
        "files_forbidden": ["src/auth/**"],
        "must_run": [{"cmd": "true", "evidence": "required"}],
        "forbidden_moves": ["weakening, deleting or skipping an existing test"],
        "report_must_answer": ["Which call sites now retry?"]
      }
    }]
  },
  { "wave": 3,
    "supervisor": {"model": "claude-fable-5-1", "effort": "high"},
    "tasks": [{
      "id": "src-followup",
      "branch": "wave/src-followup",
      "executor": {"model": "claude-sonnet-5", "effort": "medium"},
      "ladder": [],
      "contract": {
        "files_allowed": ["src/other/**"],
        "files_forbidden": [],
        "must_run": [{"cmd": "true", "evidence": "required"}],
        "forbidden_moves": [],
        "report_must_answer": ["What changed?"]
      }
    }]
  }
]
new_json = json.dumps(plan, indent=2)
out = s[:m.start(1)] + new_json + s[m.end(1):]
out = re.sub(r'\n## Task docs-sync\n\nUpdate the docs to describe retries\.\n', '', out)
out += '\n## Task http-prep\n\nPrep work before retries.\n'
out += '\n## Task src-followup\n\nFollow-up source work.\n'
open(dst, 'w').write(out)
PY
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "e2e task documentation-only later wave with src exits 0" "0" "$rc"
contains "e2e task documentation-only later wave with src still warned" \
  'e2e.task: "http-retry" is not in the last wave' "$out"

section "premium approval"

mutate '"e2e": { "task": "http-retry" },
  "approvals": { "premium": { "models": ["claude-fable-5-1"],
    "reason": "Fable required for narrative QA judging on this wave.",
    "approved_by": "fixture", "date": "2026-09-24" } }' \
  '"e2e": { "task": "http-retry" }'
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "premium model without approval exits 1" "1" "$rc"
contains "premium model without approval named" \
  'premium model claude-fable-5-1 requires approvals.premium (models, reason, approved_by, date) recorded at Gate 1' "$out"

mutate '"reason": "Fable required for narrative QA judging on this wave.",' '"reason": "too short",'
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "premium reason too short exits 1" "1" "$rc"
contains "premium reason too short named" \
  'approvals.premium.reason: at least 10 non-space characters required' "$out"

mutate '"approved_by": "fixture",' '"approved_by": "",'
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "premium approved_by empty exits 1" "1" "$rc"
contains "premium approved_by empty named" \
  'approvals.premium.approved_by: non-empty string required' "$out"

mutate '"date": "2026-09-24" } }' '"date": "2026-02-30" } }'
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "premium impossible date exits 1" "1" "$rc"
contains "premium impossible date named" \
  'approvals.premium.date: must be a real calendar date (YYYY-MM-DD)' "$out"

mutate '"date": "2026-09-24" } }' '"date": "2026-13-45" } }'
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "premium regex-matching but impossible date exits 1" "1" "$rc"
contains "premium regex-matching but impossible date named" \
  'approvals.premium.date: must be a real calendar date (YYYY-MM-DD)' "$out"
check "premium regex-matching but impossible date prints no stack trace" \
  '! grep -qiE "RangeError|Invalid time value|at Object" <<<"$out"'

mutate '"models": ["claude-fable-5-1"],' '"models": ["gpt-6.3-astra"],'
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "premium mismatched model exits 1" "1" "$rc"
contains "premium mismatched model named" \
  'premium model claude-fable-5-1 requires approvals.premium (models, reason, approved_by, date) recorded at Gate 1' "$out"

python3 - "$CODEX_CLEAN" "$W/m.md" <<'PY'
import sys
src, dst = sys.argv[1:]
s = open(src).read()
s = s.replace('"model": "gpt-5.6-terra", "effort": "high"',
              '"model": "gpt-6.3-astra", "effort": "high"')
s = s.replace('"ladder": ["gpt-5.6-sol"],',
              '"ladder": ["gpt-6.3-astra"],\n        "astra_executor_reason": "Required final escalation.",')
open(dst, 'w').write(s)
PY
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "Astra ladder rung without premium approval exits 1" "1" "$rc"
contains "Astra ladder rung without premium approval named" \
  'premium model gpt-6.3-astra requires approvals.premium (models, reason, approved_by, date) recorded at Gate 1' "$out"

mutate '"models": ["claude-fable-5-1"],' '"models": ["claude-fable-5-1", "gpt-6.3-astra"],'
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "unused premium model still exits 0" "0" "$rc"
contains "unused premium model warned" \
  'approvals.premium.models: "gpt-6.3-astra" is listed but never used in the plan' "$out"

section "retired-route warnings"

out="$(node "$LINT" "$CODEX_CLEAN" 2>&1)"; rc=$?
expect "codex-clean plan with retired routes still exits 0" "0" "$rc"
contains "gpt-5.6-terra retired route warned" \
  'retired route: gpt-5.6-terra is not chosen for new plans (GPT-6 Sol/Luna replace it)' "$out"
contains "gpt-5.6-luna retired route warned" \
  'retired route: gpt-5.6-luna is not chosen for new plans (GPT-6 Sol/Luna replace it)' "$out"
contains "gpt-5.6-sol retired route warned" \
  'retired route: gpt-5.6-sol is not chosen for new plans (GPT-6 Sol/Luna replace it)' "$out"

out="$(node "$LINT" "$GPT6_CLEAN" 2>&1)"
check "GPT-6 ids are not flagged as retired routes" '! grep -qF "retired route:" <<<"$out"'

mutate '"model": "claude-sonnet-5"' '"model": "claude-opus-5"'
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "opus-5 executor still exits 0" "0" "$rc"
contains "opus-5 executor retired route warned" \
  'retired route: Opus 5 is no longer an executor route (use claude-opus-5-6)' "$out"

mutate '"model": "claude-sonnet-5"' '"model": "claude-opus-4-8"'
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "opus-4-8 executor still exits 0" "0" "$rc"
contains "opus-4-8 executor warned" "Opus 4.8 is routed only for compiled-binary work" "$out"

mutate '"ladder": ["claude-opus-5-5"]' '"ladder": ["claude-opus-4-8"]'
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "opus-4-8 ladder rung still exits 0" "0" "$rc"
contains "opus-4-8 ladder rung warned" "Opus 4.8 is routed only for compiled-binary work" "$out"

section "review: Codex final-review child"

codex_mutate '"e2e": { "task": "divide-guard" }' \
  '"e2e": { "task": "divide-guard" },
  "review": { "model": "gpt-6.3-astra", "effort": "high" },
  "approvals": { "premium": { "models": ["gpt-6.3-astra"],
    "reason": "Astra reviews the final diff before merge.",
    "approved_by": "fixture", "date": "2026-09-24" } }'
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "review Astra with approval exits 0" "0" "$rc"
contains "review Astra with approval is clean" "OK: 0 error(s)" "$out"

codex_mutate '"e2e": { "task": "divide-guard" }' \
  '"e2e": { "task": "divide-guard" },
  "review": { "model": "gpt-6.3-astra", "effort": "high" }'
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "review Astra without approval exits 1" "1" "$rc"
contains "review Astra without approval named" \
  'review.model: premium model gpt-6.3-astra requires approvals.premium (models, reason, approved_by, date) recorded at Gate 1' "$out"

codex_mutate '"e2e": { "task": "divide-guard" }' \
  '"e2e": { "task": "divide-guard" },
  "review": { "model": "gpt-6-sol", "effort": "medium" }'
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "review valid Sol exits 0" "0" "$rc"
contains "review valid Sol is clean" "OK: 0 error(s)" "$out"

codex_mutate '"e2e": { "task": "divide-guard" }' \
  '"e2e": { "task": "divide-guard" },
  "review": { "model": "gpt-6-luna", "effort": "medium" }'
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "review bad model exits 1" "1" "$rc"
contains "review bad model named" \
  'review.model: one of gpt-6.3-astra/gpt-6.2-sol/gpt-6.1-sol/gpt-6-sol — the Codex final-review child chosen at Gate 1' "$out"

codex_mutate '"e2e": { "task": "divide-guard" }' \
  '"e2e": { "task": "divide-guard" },
  "review": { "model": "gpt-6-sol", "effort": "bogus" }'
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "review bad effort exits 1" "1" "$rc"
contains "review bad effort named" "review.effort: one of low/medium/high/xhigh/max" "$out"

mutate '"e2e": { "task": "http-retry" },' \
  '"e2e": { "task": "http-retry" },
  "review": { "model": "gpt-6-sol", "effort": "medium" },'
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "Claude plan with review exits 1" "1" "$rc"
contains "Claude plan with review named" \
  'review: only Codex plans name a final-review child; Claude reviews run in the session' "$out"

python3 - "$GPT6_CLEAN" "$W/m.md" <<'PY'
import sys
src, dst = sys.argv[1:]
s = open(src).read()
s = s.replace('"supervisor": { "model": "gpt-6.3-astra", "effort": "high" },',
              '"supervisor": { "model": "gpt-6-sol", "effort": "high" },')
s = s.replace('        "ladder": ["gpt-6.1-sol"],\n', '')
s = s.replace('"e2e": { "task": "divide-guard" },',
              '"e2e": { "task": "divide-guard" },\n  "review": { "model": "gpt-6.3-astra", "effort": "high" },')
open(dst, 'w').write(s)
PY
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "Astra only as review model exits 0" "0" "$rc"
check "Astra only as review model prints no never-used warning" \
  '! grep -qF "is listed but never used in the plan" <<<"$out"'

python3 - "$GPT6_CLEAN" "$W/m2.md" <<'PY'
import sys
src, dst = sys.argv[1:]
s = open(src).read()
s = s.replace('"supervisor": { "model": "gpt-6.3-astra", "effort": "high" },',
              '"supervisor": { "model": "gpt-6-sol", "effort": "high" },')
s = s.replace('        "ladder": ["gpt-6.1-sol"],\n', '')
s = s.replace('"e2e": { "task": "divide-guard" },',
              '"e2e": { "task": "divide-guard" },\n  "review": { "model": "gpt-6.3-astra", "effort": "high" },')
s = s.replace('"date": "2026-09-24"', '"date": "2026-02-30"')
open(dst, 'w').write(s)
PY
out="$(node "$LINT" "$W/m2.md" 2>&1)"; rc=$?
expect "Astra only as review model with impossible approval date exits 1" "1" "$rc"
contains "Astra only as review model with impossible approval date named" \
  'approvals.premium.date: must be a real calendar date (YYYY-MM-DD)' "$out"

section "parallelism: single-task-wave width warning"

# Builds a plan with one wave per entry in $1 (a Python list literal of task
# counts, e.g. "[1, 1, 1]"), each task a distinct, valid single-file task, and
# the last wave's last task named as e2e.task. $2 = target path. $3 = "section"
# to also add a "## Parallelism" heading, exercising the escape hatch.
build_width_plan() {  # $1 = counts, $2 = dst, $3 = "section" (optional)
  python3 - "$CLEAN" "$2" "$1" "${3:-}" <<'PY'
import json, re, sys
src, dst, counts_src, add_section = sys.argv[1:5]
s = open(src).read()
m = re.search(r'```json wave-plan\n(.*?)\n```', s, re.S)
plan = json.loads(m.group(1))
counts = json.loads(counts_src)
waves = []
tasks_flat = []
tid = 0
for wi, n in enumerate(counts, start=1):
    tasks = []
    for _ in range(n):
        tid += 1
        name = 'w%d-t%d' % (wi, tid)
        tasks.append({
            "id": name,
            "branch": "wave/" + name,
            "executor": {"model": "claude-sonnet-5", "effort": "medium"},
            "ladder": ["claude-opus-5-5"],
            "contract": {
                "files_allowed": ["src/" + name + "/**"],
                "files_forbidden": [],
                "must_run": [{"cmd": "true", "evidence": "required"}],
                "forbidden_moves": [],
                "report_must_answer": ["What changed?"]
            }
        })
        tasks_flat.append(name)
    waves.append({"wave": wi, "supervisor": {"model": "claude-fable-5-1", "effort": "high"}, "tasks": tasks})
plan['waves'] = waves
plan['e2e'] = {"task": tasks_flat[-1]}
prose = '\n'.join('## Task %s\n\nWork for %s.\n' % (t, t) for t in tasks_flat)
heading = '# Plan — width test\n\n'
if add_section == 'section':
  heading += '## Parallelism\n\nEach single-task wave depends on the prior wave completing.\n\n'
out = 'status: draft\nbase: pending\n\n' + heading + '```json wave-plan\n' \
  + json.dumps(plan, indent=2) + '\n```\n\n' + prose
open(dst, 'w').write(out)
PY
}

build_width_plan '[1, 1, 1]' "$W/m.md"
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "3 of 3 single-task waves exits 0" "0" "$rc"
contains "3 of 3 single-task waves warned" \
  'parallelism: 3 of 3 waves hold a single task' "$out"

build_width_plan '[1, 1, 1]' "$W/m.md" section
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "3 of 3 single-task waves with Parallelism section exits 0" "0" "$rc"
check "3 of 3 single-task waves with Parallelism section has no parallelism warning" \
  '! grep -qF "parallelism:" <<<"$out"'

build_width_plan '[1, 1, 2]' "$W/m.md"
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "2 of 3 single-task waves exits 0" "0" "$rc"
contains "2 of 3 single-task waves warned" \
  'parallelism: 2 of 3 waves hold a single task' "$out"

build_width_plan '[1, 1, 2, 2]' "$W/m.md"
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "2 of 4 single-task waves exits 0" "0" "$rc"
check "2 of 4 single-task waves has no parallelism warning" \
  '! grep -qF "parallelism:" <<<"$out"'

build_width_plan '[1, 1]' "$W/m.md"
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "2 of 2 single-task waves exits 0" "0" "$rc"
check "2 of 2 single-task waves has no parallelism warning" \
  '! grep -qF "parallelism:" <<<"$out"'

section "worktree: shape"

mutate '"ci": "none: fixture repository without CI workflows",' \
       '"worktree": { "links": ["local.properties"], "writable": ["~/.gradle"], "auto": true },
  "ci": "none: fixture repository without CI workflows",'
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "well-formed worktree exits 0" "0" "$rc"
contains "well-formed worktree is clean" "OK: 0 error(s)" "$out"

mutate '"ci": "none: fixture repository without CI workflows",' \
       '"worktree": "nope",
  "ci": "none: fixture repository without CI workflows",'
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "worktree wrong shape exits 1" "1" "$rc"
contains "worktree wrong shape named" \
  "worktree: must be an object with only \"links\", \"optional_links\", \"writable\", \"auto\" and \"share_builds\"" "$out"

mutate '"ci": "none: fixture repository without CI workflows",' \
       '"worktree": { "links": [], "bogus": true },
  "ci": "none: fixture repository without CI workflows",'
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "worktree extra key exits 1" "1" "$rc"
contains "worktree extra key named" \
  "worktree: must be an object with only \"links\", \"optional_links\", \"writable\", \"auto\" and \"share_builds\"" "$out"

mutate '"ci": "none: fixture repository without CI workflows",' \
       '"worktree": { "links": ["/abs/path"] },
  "ci": "none: fixture repository without CI workflows",'
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "worktree absolute link exits 1" "1" "$rc"
contains "worktree absolute link named" \
  'worktree.links: array of non-empty repository-relative strings required (no leading "/", no ".." segment)' "$out"

mutate '"ci": "none: fixture repository without CI workflows",' \
       '"worktree": { "links": ["a/../b"] },
  "ci": "none: fixture repository without CI workflows",'
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "worktree dotdot link exits 1" "1" "$rc"
contains "worktree dotdot link named" \
  'worktree.links: array of non-empty repository-relative strings required (no leading "/", no ".." segment)' "$out"

mutate '"ci": "none: fixture repository without CI workflows",' \
       '"worktree": { "links": [""] },
  "ci": "none: fixture repository without CI workflows",'
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "worktree empty-string link exits 1" "1" "$rc"
contains "worktree empty-string link named" \
  'worktree.links: array of non-empty repository-relative strings required (no leading "/", no ".." segment)' "$out"

mutate '"ci": "none: fixture repository without CI workflows",' \
       '"worktree": { "writable": ["relative/path"] },
  "ci": "none: fixture repository without CI workflows",'
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "worktree relative writable exits 1" "1" "$rc"
contains "worktree relative writable named" \
  'worktree.writable: array of absolute or "~/"-prefixed strings required' "$out"

mutate '"ci": "none: fixture repository without CI workflows",' \
       '"worktree": { "auto": "yes" },
  "ci": "none: fixture repository without CI workflows",'
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "worktree non-boolean auto exits 1" "1" "$rc"
contains "worktree non-boolean auto named" "worktree.auto: boolean required" "$out"

section "worktree: mandatory link existence (--repo)"

mutate '"ci": "none: fixture repository without CI workflows",' \
       '"worktree": { "links": ["local.properties"] },
  "ci": "none: fixture repository without CI workflows",'
mkdir -p "$W/wt_repo"
out="$(node "$LINT" "$W/m.md" --repo "$W/wt_repo" 2>&1)"; rc=$?
expect "missing worktree link with --repo exits 1" "1" "$rc"
contains "missing worktree link warned" \
  'worktree: required link "local.properties" does not exist in the repo' "$out"

touch "$W/wt_repo/local.properties"
out="$(node "$LINT" "$W/m.md" --repo "$W/wt_repo" 2>&1)"; rc=$?
expect "present worktree link with --repo exits 0" "0" "$rc"
check "present worktree link has no missing-link warning" \
  '! grep -qF "does not exist in the repo" <<<"$out"'

section "depends_on: shape"

mutate '"ci": "none: fixture repository without CI workflows",' \
       '"depends_on": [{ "wave": 1, "repo": ".", "ref": "origin/main", "path": "cmd/web" }],
  "ci": "none: fixture repository without CI workflows",'
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "well-formed depends_on exits 0" "0" "$rc"
contains "well-formed depends_on is clean" "OK: 0 error(s)" "$out"

mutate '"ci": "none: fixture repository without CI workflows",' \
       '"depends_on": "nope",
  "ci": "none: fixture repository without CI workflows",'
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "depends_on not array exits 1" "1" "$rc"
contains "depends_on not array named" "depends_on: array required" "$out"

mutate '"ci": "none: fixture repository without CI workflows",' \
       '"depends_on": [{ "wave": 9, "repo": ".", "ref": "origin/main", "path": "cmd/web" }],
  "ci": "none: fixture repository without CI workflows",'
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "depends_on nonexistent wave exits 1" "1" "$rc"
contains "depends_on nonexistent wave named" \
  "depends_on[0].wave: must be an integer naming an existing wave" "$out"

mutate '"ci": "none: fixture repository without CI workflows",' \
       '"depends_on": [{ "wave": 1, "repo": "relative/path", "ref": "origin/main", "path": "cmd/web" }],
  "ci": "none: fixture repository without CI workflows",'
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "depends_on relative repo exits 1" "1" "$rc"
contains "depends_on relative repo named" \
  'depends_on[0].repo: must be "." or an absolute path' "$out"

mutate '"ci": "none: fixture repository without CI workflows",' \
       '"depends_on": [{ "wave": 1, "repo": ".", "ref": "", "path": "cmd/web" }],
  "ci": "none: fixture repository without CI workflows",'
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "depends_on empty ref exits 1" "1" "$rc"
contains "depends_on empty ref named" "depends_on[0].ref: non-empty string required" "$out"

mutate '"ci": "none: fixture repository without CI workflows",' \
       '"depends_on": [{ "wave": 1, "repo": ".", "ref": "origin/main", "path": "/abs/cmd" }],
  "ci": "none: fixture repository without CI workflows",'
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "depends_on absolute path exits 1" "1" "$rc"
contains "depends_on absolute path named" \
  "depends_on[0].path: non-empty relative string required" "$out"

mutate '"ci": "none: fixture repository without CI workflows",' \
       '"depends_on": [{ "wave": 1, "repo": ".", "ref": "origin/main", "path": "cmd/web", "extra": true }],
  "ci": "none: fixture repository without CI workflows",'
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "depends_on extra key exits 1" "1" "$rc"
contains "depends_on extra key named" \
  'depends_on[0]: must be an object with exactly "wave", "repo", "ref" and "path"' "$out"

section "inherits"

mutate '"ci": "none: fixture repository without CI workflows",' \
       '"inherits": 5,
  "ci": "none: fixture repository without CI workflows",'
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "inherits non-string exits 1" "1" "$rc"
contains "inherits non-string named" "inherits: must be a string naming the parent plan" "$out"

mutate '"ci": "none: fixture repository without CI workflows",' \
       '"inherits": "missing-parent.md",
  "ci": "none: fixture repository without CI workflows",'
mkdir -p "$W/inherit_repo"
out="$(node "$LINT" "$W/m.md" --repo "$W/inherit_repo" 2>&1)"; rc=$?
expect "inherits unreadable parent with --repo exits 1" "1" "$rc"
contains "inherits unreadable parent named" \
  'inherits: "missing-parent.md" cannot be read as a plan' "$out"

cat > "$W/inherit_repo/parent.md" <<'EOF'
status: draft
base: pending

```json wave-plan
{ "waves": [{ "wave": 1, "supervisor": { "model": "claude-fable-5-1", "effort": "high" }, "tasks": [] }],
  "ci": { "commands": ["true"], "workflows": [] },
  "e2e": { "task": "http-retry" } }
```
EOF

python3 - "$CLEAN" "$W/inherit_child.md" <<'PY'
import sys
src, dst = sys.argv[1:3]
s = open(src).read()
old = '"ci": "none: fixture repository without CI workflows",\n  "e2e": { "task": "http-retry" },'
assert old in s, 'mutation target missing: ' + old
s = s.replace(old, '"inherits": "parent.md",', 1)
open(dst, 'w').write(s)
PY

out="$(node "$LINT" "$W/inherit_child.md" --repo "$W/inherit_repo" 2>&1)"; rc=$?
expect "inherits child omitting ci/e2e with --repo exits 0" "0" "$rc"
contains "inherits child omitting ci/e2e with --repo is clean" "OK: 0 error(s)" "$out"

out="$(node "$LINT" "$W/inherit_child.md" 2>&1)"; rc=$?
expect "inherits child omitting ci/e2e without --repo exits 1" "1" "$rc"
contains "inherits child omitting ci without --repo named" \
  'ci: required — the exact CI entrypoint commands, or "none: <reason>"' "$out"
contains "inherits child omitting e2e without --repo named" \
  'e2e: required — the task that runs the shipped fixtures end to end, or "not-applicable: <reason>"' "$out"

# A recovery plan inheriting from a parent whose e2e names the PARENT's own
# task id ("http-retry") — the recovery plan's own waves name a different
# task, so the inherited e2e.task cannot be checked against this plan and
# must be treated as not-applicable rather than an unknown-task-id error.
cat > "$W/inherit_recovery_child.md" <<'EOF'
status: draft
base: pending

```json wave-plan
{ "waves": [{ "wave": 1,
    "supervisor": { "model": "claude-opus-5-5" },
    "tasks": [
      { "id": "patch-fix",
        "branch": "wave/patch-fix",
        "executor": { "model": "claude-sonnet-5" },
        "ladder": [],
        "contract": {
          "files_allowed": ["src/http/**"],
          "files_forbidden": [],
          "must_run": [{ "cmd": "true", "evidence": "required" }],
          "forbidden_moves": [],
          "report_must_answer": ["What was fixed?"] } }
    ] }],
  "inherits": "parent.md" }
```

## Task patch-fix

Fix the regression.
EOF
out="$(node "$LINT" "$W/inherit_recovery_child.md" --repo "$W/inherit_repo" 2>&1)"; rc=$?
expect "inherited e2e naming a task outside the recovery plan exits 0" "0" "$rc"
contains "inherited e2e naming a task outside the recovery plan is clean" "OK: 0 error(s)" "$out"
check "inherited e2e naming a task outside the recovery plan has no unknown-task-id error" \
  '! grep -qF "e2e.task: must name a task id that exists in the plan" <<<"$out"'

section "ci-gate: coverage warning"

mutate '"ci": "none: fixture repository without CI workflows",' \
       '"ci": { "commands": ["npm run lint"], "workflows": [] },'
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "ci-gate uncovered command exits 0" "0" "$rc"
contains "ci-gate uncovered command warned" \
  "ci-gate: \"npm run lint\" — no task's must_run carries \"lint\"; scope that gate to each task's module" "$out"

cp "$CLEAN" "$W/m.md"
python3 - "$W/m.md" <<'PY'
import sys
p = sys.argv[1]
s = open(p).read()
s = s.replace('"ci": "none: fixture repository without CI workflows",',
  '"ci": { "commands": ["npm run lint"], "workflows": [] },', 1)
old = ('"cmd": "true", "evidence": "required" }],\n'
  '          "forbidden_moves": ["weakening, deleting or skipping an existing test"]')
assert old in s, 'mutation target missing: ' + old
s = s.replace(old,
  '"cmd": "npm run lint --fix", "evidence": "required" }],\n'
  '          "forbidden_moves": ["weakening, deleting or skipping an existing test"]', 1)
open(p, 'w').write(s)
PY
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "ci-gate covered command exits 0" "0" "$rc"
check "ci-gate covered command has no ci-gate warning" \
  '! grep -qF "ci-gate:" <<<"$out"'

mutate '"ci": "none: fixture repository without CI workflows",' \
       '"ci": { "commands": ["./gradlew :app:test"], "workflows": [] },'
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "ci-gate runner-module token exits 0" "0" "$rc"
contains "ci-gate runner-module token named" \
  "ci-gate: \"./gradlew :app:test\" — no task's must_run carries \":app:test\"; scope that gate to each task's module" "$out"

mutate '"ci": "none: fixture repository without CI workflows",' \
       '"ci": { "commands": ["npm run test -- --ci"], "workflows": [] },'
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "ci-gate flag-stripped token exits 0" "0" "$rc"
contains "ci-gate flag-stripped token named" \
  "ci-gate: \"npm run test -- --ci\" — no task's must_run carries \"test\"; scope that gate to each task's module" "$out"

section "must_run: absolute paths under \$HOME outside the repo"

mutate '"cmd": "true"' "\"cmd\": \"cat $HOME/.ssh/config\""
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "must_run absolute home path, no --repo, exits 0" "0" "$rc"
contains "must_run absolute home path, no --repo, warned" \
  "must_run: \"cat $HOME/.ssh/config\" references $HOME/.ssh/config outside the repository — executors run in a sandboxed worktree" "$out"

mutate '"cmd": "true"' '"cmd": "cat ~/.gradle/gradle.properties"'
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "must_run tilde home path exits 0" "0" "$rc"
contains "must_run tilde home path warned" \
  "must_run: \"cat ~/.gradle/gradle.properties\" references ~/.gradle/gradle.properties outside the repository — executors run in a sandboxed worktree" "$out"

mkdir -p "$W/homepath_other_repo"
mutate '"cmd": "true"' "\"cmd\": \"cat $HOME/.ssh/config\""
out="$(node "$LINT" "$W/m.md" --repo "$W/homepath_other_repo" 2>&1)"; rc=$?
expect "must_run home path outside a given --repo exits 0" "0" "$rc"
contains "must_run home path outside a given --repo warned" \
  "must_run: \"cat $HOME/.ssh/config\" references $HOME/.ssh/config outside the repository — executors run in a sandboxed worktree" "$out"

TEST_HOME="$(mktemp -d)"
HOME_REPO="$TEST_HOME/.plan-lint-test-repo-$$"
mkdir -p "$HOME_REPO"
mutate '"cmd": "true"' "\"cmd\": \"cat $HOME_REPO/local.properties\""
out="$(HOME="$TEST_HOME" node "$LINT" "$W/m.md" --repo "$HOME_REPO" 2>&1)"; rc=$?
expect "must_run home path inside --repo exits 0" "0" "$rc"
check "must_run home path inside --repo has no outside-repo warning" \
  '! grep -qF "outside the repository" <<<"$out"'
rm -rf "$TEST_HOME"

section "--base <sha>: reads .github/workflows from the commit"

BASE_REPO="$W/base_repo"
mkdir -p "$BASE_REPO/.github/workflows"
git -C "$BASE_REPO" init -q
git -C "$BASE_REPO" config user.name "plan-lint test"
git -C "$BASE_REPO" config user.email "plan-lint-test@example.invalid"
git -C "$BASE_REPO" config commit.gpgsign false
cat > "$BASE_REPO/.github/workflows/ci.yml" <<'YAML'
name: CI
on: pull_request
jobs:
  test:
    steps:
      - run: npm test
YAML
git -C "$BASE_REPO" add -A
git -C "$BASE_REPO" commit -q -m base
BASE_SHA="$(git -C "$BASE_REPO" rev-parse HEAD)"

# Working tree now diverges from what was committed.
cat > "$BASE_REPO/.github/workflows/ci.yml" <<'YAML'
name: CI
on: pull_request
jobs:
  test:
    steps:
      - run: npm run something-else
YAML

mutate '"ci": "none: fixture repository without CI workflows",' \
       '"ci": { "commands": ["npm test"], "workflows": [".github/workflows/ci.yml"] },'

out="$(node "$LINT" "$W/m.md" --repo "$BASE_REPO" 2>&1)"; rc=$?
expect "without --base, diverged working tree exits 1" "1" "$rc"
contains "without --base names the mismatch" \
  'ci.commands: "npm test" does not appear in any listed ci.workflows file' "$out"

out="$(node "$LINT" "$W/m.md" --repo "$BASE_REPO" --base "$BASE_SHA" 2>&1)"; rc=$?
expect "with --base, committed workflow still matches exits 0" "0" "$rc"
check "with --base has no substring-mismatch error" \
  '! grep -qF "does not appear in any listed" <<<"$out"'

node "$LINT" "$CLEAN" --base "$BASE_SHA" >/dev/null 2>&1
expect "--base without --repo exits 2" "2" "$?"

section "--base <sha>: files_allowed existence check"

BASE_REPO2="$W/base_repo2"
mkdir -p "$BASE_REPO2/src/http" "$BASE_REPO2/docs"
git -C "$BASE_REPO2" init -q
git -C "$BASE_REPO2" config user.name "plan-lint test"
git -C "$BASE_REPO2" config user.email "plan-lint-test@example.invalid"
git -C "$BASE_REPO2" config commit.gpgsign false
touch "$BASE_REPO2/src/http/keep.txt" "$BASE_REPO2/docs/keep.txt"
git -C "$BASE_REPO2" add -A
git -C "$BASE_REPO2" commit -q -m "add src/http and docs"
BASE_SHA2="$(git -C "$BASE_REPO2" rev-parse HEAD)"
rm -rf "$BASE_REPO2/src"

out="$(node "$LINT" "$CLEAN" --repo "$BASE_REPO2" 2>&1)"
contains "without --base, working tree missing src/http warns typo" \
  "files_allowed prefix \"src/http\" does not exist under $BASE_REPO2" "$out"

out="$(node "$LINT" "$CLEAN" --repo "$BASE_REPO2" --base "$BASE_SHA2" 2>&1)"
check "with --base, src/http existing at the commit has no typo warning" \
  '! grep -qF "files_allowed prefix \"src/http\" does not exist" <<<"$out"'

section "Antigravity plans"
AGY_CLEAN=tests/fixtures/plans/antigravity-clean.md
agy_mutate() {  # $1 = old, $2 = new  → writes $W/m.md
  python3 - "$AGY_CLEAN" "$W/m.md" "$1" "$2" <<'PY'
import sys
src, dst, old, new = sys.argv[1:5]
s = open(src).read()
assert old in s, 'mutation target missing: ' + old
open(dst, 'w').write(s.replace(old, new, 1))
PY
}

out="$(node "$LINT" "$AGY_CLEAN" 2>&1)"; rc=$?
expect "clean Antigravity plan exits 0" "0" "$rc"
contains "clean Antigravity summary line" "OK: 0 error(s)" "$out"

agy_mutate '"supervisor": { "model": "gemini-4-neon", "effort": "high" }' \
  '"supervisor": { "model": "gemini-4-carbon", "effort": "xhigh" }'
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "carbon xhigh exits 1" "1" "$rc"
contains "carbon xhigh is named" "is not available on gemini-4-carbon" "$out"

agy_mutate '"supervisor": { "model": "gemini-4-neon", "effort": "high" }' \
  '"supervisor": { "model": "gemini-4-neon" }'
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "missing Antigravity supervisor effort exits 1" "1" "$rc"
contains "missing Antigravity supervisor effort is named" "explicit Antigravity effort required" "$out"

agy_mutate '"executor": { "model": "gemini-4-hydrogen", "effort": "high" }' \
  '"executor": { "model": "gemini-4-neon-high", "effort": "high" }'
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "Antigravity session ID exits 1" "1" "$rc"
contains "Antigravity session ID is named" "is an Antigravity session ID" "$out"

agy_mutate '"executor": { "model": "gemini-4-hydrogen", "effort": "high" }' \
  '"executor": { "model": "claude-sonnet-5-5", "effort": "high" }'
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "Antigravity and Claude wave exits 1" "1" "$rc"
contains "Antigravity and Claude wave names mixed providers" "mixes providers" "$out"

agy_mutate '"supervisor": { "model": "gemini-4-neon", "effort": "high" }' \
  '"supervisor": { "model": "gemini-4-hydrogen", "effort": "high" }'
python3 - "$W/m.md" <<'PY'
import sys
p = sys.argv[1]
s = open(p).read()
old = '"executor": { "model": "gemini-4-hydrogen", "effort": "high" }'
assert old in s
open(p, 'w').write(s.replace(old, '"executor": { "model": "gemini-4-neon", "effort": "high" }', 1))
PY
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "weaker Antigravity supervisor exits 1" "1" "$rc"
contains "weaker Antigravity supervisor is named" "is a weaker tier" "$out"

agy_mutate '"e2e": "not-applicable: fixture has no end-to-end surface"' \
  '"e2e": "not-applicable: fixture has no end-to-end surface",
  "review": { "model": "gpt-6.2-sol", "effort": "medium" }'
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "Antigravity plan with review exits 1" "1" "$rc"
contains "Antigravity plan with review is named" "Antigravity reviews run in the session" "$out"

# gemini-4-carbon is premium: any role needs a recorded approvals.premium.
agy_mutate '"executor": { "model": "gemini-4-hydrogen", "effort": "high" }' \
  '"executor": { "model": "gemini-4-carbon", "effort": "high" }'
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "Carbon executor without approval exits 1" "1" "$rc"
contains "Carbon executor without approval is named" \
  "premium model gemini-4-carbon requires approvals.premium" "$out"

agy_mutate '"executor": { "model": "gemini-4-hydrogen", "effort": "high" }' \
  '"executor": { "model": "gemini-4-hydrogen", "effort": "high" },
        "ladder": ["gemini-4-neon", "gemini-4-carbon"]'
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "Carbon ladder rung without approval exits 1" "1" "$rc"
contains "Carbon ladder rung without approval is named" \
  "premium model gemini-4-carbon requires approvals.premium" "$out"

agy_mutate '"e2e": "not-applicable: fixture has no end-to-end surface"' \
  '"e2e": "not-applicable: fixture has no end-to-end surface",
  "approvals": { "premium": { "models": ["gemini-4-carbon"],
    "reason": "Carbon chosen by the user for the hardest task of this wave.",
    "approved_by": "fixture", "date": "2026-12-18" } }'
python3 - "$W/m.md" <<'PY'
import sys
p = sys.argv[1]
s = open(p).read()
old = '"executor": { "model": "gemini-4-hydrogen", "effort": "high" }'
assert old in s
open(p, 'w').write(s.replace(old, '"executor": { "model": "gemini-4-carbon", "effort": "high" }', 1))
PY
out="$(node "$LINT" "$W/m.md" 2>&1)"; rc=$?
expect "Carbon executor with approval exits 0" "0" "$rc"
contains "Carbon executor with approval is clean" "OK: 0 error(s)" "$out"


summary
