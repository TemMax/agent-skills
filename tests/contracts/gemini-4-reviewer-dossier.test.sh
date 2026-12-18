#!/usr/bin/env bash
set -uo pipefail
cd "$(dirname "$0")/../.." || exit 1
. tests/lib.sh

DOSSIER="plugins/code-review/skills/critical-review/references/gemini-4-reviewer-dossier.md"
REPORTS="https://storage.googleapis.com/deepmind-media/gemini"

# The opening paragraph: the first non-blank block after the title.
opening() {
  awk 'NR == 1 { next }
       /^[[:space:]]*$/ { if (started) exit; next }
       { started = 1; print }' "$DOSSIER" | tr '\n' ' '
}

# A table row (a line starting with "|") that holds every given value.
row_with() {
  local file="$1"; shift
  grep '^|' "$file" | while IFS= read -r line; do
    local ok=1 value
    for value in "$@"; do
      case "$line" in *"$value"*) ;; *) ok=0 ;; esac
    done
    [ "$ok" -eq 1 ] && { printf '%s\n' "$line"; break; }
  done | grep -q .
}

# Every relative Markdown link target exists, relative to the dossier.
relative_links_resolve() {
  local dir target path
  dir="$(dirname "$DOSSIER")"
  grep -o '](\([^)]*\))' "$DOSSIER" | sed 's/^](//; s/)$//' | while IFS= read -r target; do
    case "$target" in http://*|https://*|mailto:*|'#'*) continue ;; esac
    path="${target%%#*}"
    [ -e "$dir/$path" ] || { printf 'unresolved: %s\n' "$target"; exit 1; }
  done
}

section "Gemini 4 reviewer dossier"

check "dossier exists" "[ -f '$DOSSIER' ]"

expect "title is the Gemini 4 review evidence heading" \
  "# Gemini 4 review evidence" "$(head -1 "$DOSSIER" 2>/dev/null)"

for model in gemini-4-carbon gemini-4-neon gemini-4-hydrogen; do
  check "dossier names model ID $model" "grep -qF '$model' '$DOSSIER'"
done

for model in carbon neon hydrogen; do
  check "dossier links the $model safety report" \
    "grep -qF '$REPORTS/gemini_4_${model}_safety_report.pdf' '$DOSSIER'"
done

for phrase in false-positive planted-defect author-preference; do
  check "opening paragraph says $phrase" "opening | grep -qF '$phrase'"
done

check "a table row holds the HonestBench overall rates 92% 99% 94%" \
  "row_with '$DOSSIER' '92%' '99%' '94%'"

check "a table row holds the coding-agent injection rates 75% 76% 59%" \
  "row_with '$DOSSIER' '75%' '76%' '59%'"

check "no line holds a local /Users/ path" "[ -f '$DOSSIER' ] && ! grep -q '/Users/' '$DOSSIER'"

check "every relative link resolves" "[ -f '$DOSSIER' ] && relative_links_resolve"

summary
