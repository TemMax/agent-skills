status: draft
base: pending

# Plan — Antigravity one file

```json wave-plan
{ "waves": [
  { "wave": 1,
    "supervisor": { "model": "gemini-4-neon", "effort": "high" },
    "tasks": [
      { "id": "one",
        "branch": "wave/one",
        "executor": { "model": "gemini-4-hydrogen", "effort": "high" },
        "contract": {
          "files_allowed": ["src/**"],
          "files_forbidden": [],
          "must_run": [{ "cmd": "test -f src/one.txt", "evidence": "required" }],
          "forbidden_moves": ["weakening, deleting or skipping an existing test"],
          "report_must_answer": ["Which file was created?"] } }
    ] }
],
  "ci": "none: fixture repository without CI workflows",
  "e2e": "not-applicable: fixture has no end-to-end surface"
}
```

## Review Focus

none found

## Task one

Create src/one.txt.
