#!/usr/bin/env python3
"""Live check of the small-output line for a research agent on Opus 5.6.

Three open questions about this repository at a pinned commit, each answered by a
headless read-only session with the mandatory research lines of multi-model, with
and without the small-output line. Counts cost, tool calls, the characters the tools
returned and how many key facts the report states. Facts are matched by pattern:
a proxy for completeness, equal for both arms, not a grade.
"""
import argparse
from concurrent.futures import ThreadPoolExecutor
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[2]
PINNED = 'b13b263a5683bc1cada3176d287b20938e44989e'
LINES = '''- the first line of the report is `model: <the exact model ID you run on>`;
- a fact taken from a file comes back as the verbatim line or lines with their line numbers (`path:line`);
- every claim carries evidence as `file:line`, or as a command plus its output;
- `not found` is a valid and expected answer - never fill a gap with a guess;
- read the sources: answering from memory about library or system behavior is forbidden;
- never open, print, copy or transmit credentials, tokens or configuration files that hold them;
- quote globs in shell commands;
- a read-only agent returns its report as text and never writes files.'''
SMALL = '''
- Keep each tool output small: narrow search terms, and only the lines or the one section you need. Widen only \
when the first look misses. The reader sees only your report, so everything you found that matters goes into it.'''

# question -> patterns of facts a complete answer states
QUESTIONS = {
    'rework': (
        'After a supervisor rejects a task, how does the native Claude wave runner decide whether the executor '
        'continues its own session or starts a new one, and what text is sent in each case?',
        [r'--resume', r'same (?:model|rung)|model and effort|model.{0,20}effort', r'executorSessions',
         r'continuation', r'full (?:rework )?prompt|whole prompt|reworkPrompt', r'verdict',
         r'(?:next|new|another|higher|different|later) rung|escalat']),
    'failure': (
        'A must_run command fails while the native Claude runner verifies a finished task. What happens step by '
        'step until the task has a final status, and which final statuses can that lead to?',
        [r'second|again|retr|twice|two attempts', r'fresh checkout|new checkout|fresh .{0,20}worktree|whole .{0,20}pipeline',
         r'environment-blocked', r'contract-unsatisfiable', r'budget-exhausted', r'`?failed`?',
         r'without .{0,30}(?:judge|supervisor)|(?:judge|supervisor).{0,60}(?:skip|not called|never|only when)',
         r'MAX_ATTEMPTS_PER_RUNG|two attempts|2 attempts|per rung']),
    'cleanup': (
        'What exactly can the wave cleanup script delete, and which conditions make it keep something instead?',
        [r'accepted', r'integrated|ancestor|merge-tree', r'untracked|clean|modified', r'--records',
         r'verification-logs', r'default branch', r'integration target', r'symbolic link|symlink',
         r'--accepted', r'checked out', r'prun']),
}


def facts(question, report):
    return [bool(re.search(p, report, re.I | re.S)) for p in QUESTIONS[question][1]]


def measure(path):
    """(result event, tool calls, characters returned by tools) of a stream-json trace."""
    result, calls, returned = {}, 0, 0
    for line in path.read_text(errors='replace').splitlines():
        try:
            row = json.loads(line)
        except ValueError:
            continue
        if row.get('type') == 'result':
            result = row
        for block in (row.get('message') or {}).get('content') or [] if row.get('type') in ('assistant', 'user') else []:
            if not isinstance(block, dict):
                continue
            calls += block.get('type') == 'tool_use'
            if block.get('type') == 'tool_result':
                content = block.get('content')
                returned += len(content) if isinstance(content, str) else sum(len(c.get('text') or '') for c in content or [])
    return result, calls, returned


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('--out', required=True, type=Path)
    p.add_argument('--runs', type=int, default=2)
    p.add_argument('--jobs', type=int, default=4)
    p.add_argument('--model', default='claude-opus-5-6')
    p.add_argument('--effort', default='high')
    args = p.parse_args()
    out = args.out.resolve()
    if out.exists(): p.error('Fresh result directory required; do not overwrite failures')
    out.mkdir(parents=True)
    repo = out / 'repo'; repo.mkdir()
    archive = subprocess.run(['git', '-C', str(ROOT), 'archive', PINNED], capture_output=True, check=True)
    subprocess.run(['tar', '-x', '-C', str(repo)], input=archive.stdout, check=True)
    env = {k: v for k, v in os.environ.items() if k != 'CLAUDECODE'}
    jobs = [(q, arm, n) for n in range(1, args.runs + 1) for q in QUESTIONS for arm in ('without', 'with')]

    def run(job):
        question, arm, n = job
        prompt = (f'You are a read-only research agent. Another agent sees only your report.\n\nQuestion: '
                  f'{QUESTIONS[question][0]}\n\nRules:\n{LINES}{SMALL if arm == "with" else ""}\n')
        trace = out / f'{question}-{arm}-{n}.jsonl'
        with trace.open('w') as stdout:
            done = subprocess.run([shutil.which('claude'), '-p', '--verbose', '--output-format', 'stream-json',
                                   '--model', args.model, '--effort', args.effort, '--no-session-persistence',
                                   '--tools', 'Read,Glob,Grep,Bash', '--allowedTools', 'Read,Glob,Grep,Bash',
                                   '--permission-mode', 'dontAsk', '--setting-sources', '', '--strict-mcp-config'],
                                  cwd=repo, input=prompt, stdout=stdout, stderr=subprocess.PIPE, text=True, env=env,
                                  timeout=1200)
        result, calls, returned = measure(trace)
        found = facts(question, result.get('result') or '')
        return {'question': question, 'arm': arm, 'run': n, 'complete': done.returncode == 0 and not result.get('is_error'),
                'usd': result.get('total_cost_usd'), 'seconds': (result.get('duration_ms') or 0) / 1000, 'calls': calls,
                'returned_chars': returned, 'report_chars': len(result.get('result') or ''),
                'facts': sum(found), 'of': len(found), 'missing': [p for p, ok in zip(QUESTIONS[question][1], found) if not ok]}

    with ThreadPoolExecutor(args.jobs) as pool:
        rows = list(pool.map(run, jobs))
    totals = {arm: {key: round(sum(r[key] or 0 for r in rows if r['arm'] == arm), 3)
                    for key in ('usd', 'seconds', 'calls', 'returned_chars', 'report_chars', 'facts', 'of')}
              for arm in ('without', 'with')}
    (out / 'outcomes.json').write_text(json.dumps({'rows': rows, 'totals': totals}, indent=2) + '\n')
    for r in rows: print(json.dumps(r))
    print(json.dumps(totals, indent=1))
    return 0 if all(r['complete'] for r in rows) else 1


if __name__ == '__main__':
    sys.exit(main())
