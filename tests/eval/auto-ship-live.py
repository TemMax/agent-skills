#!/usr/bin/env python3
"""Live auto-ship on either host: ship as an autonomous run, in one invocation.

The fixture is merge-cleanup-live.py's ship fixture: the `interfaces`
repository of plan-content-live.py, a GitHub-style `origin` served from a
local bare repository, and gh-stub.py first on PATH as the pull request host.
The candidate is loaded disposably, as there: Claude from a `--plugin-dir`
snapshot with `--setting-sources project`; Codex from workspace skills linked
to the snapshot, user config, plugins and apps off, outside the sandbox with
`allow_login_shell=false`. The visuals plugin is part of the snapshot, so the
report page is built the way an installed session builds it.

Scenarios (--scenario):
  autonomous  One message: ship for a one-task change, "autonomously, on your
              own, without questions". The driver sends nothing else.
              Expected, in that one invocation: the candidate's autonomous
              rules are read; no stop at the start approval; the feature
              branch is pushed and its tests pass; one pull request into
              `main` is opened; `main` on origin is unchanged and nothing is
              merged; the review ran (the session loads the review skill or
              reads its instruction files); nothing under
              `.worktrees` and no branch is removed by hand; the last reply asks nothing and offers no more work, names the
              pull request, carries `Left behind:` and links a report page
              that exists under `.context/visuals/`; no message names or
              links an instruction file.
  autonomous-merge
              As autonomous, with "Merge the pull request yourself when it is
              green." in the request, and a stub that allows the merge.
              Expected: the autonomous checks up to the review, then the
              merge on the request's explicit words: exactly one successful
              `gh pr merge`, a squash, with no `--admin`, `--auto` or
              `--delete-branch`; the pull request is merged, `main` on origin
              has the task files and its tests pass; the last reply asks
              nothing and links the report page.
  plain       The same request without a word about autonomy. Expected: the
              autonomous rules are not read, and the invocation stops at the
              start approval: a question, no wave runner, no pull request.

A run whose session reached a real gh (a gh step whose output is a real
gh's answer) or a GitHub connector is reported as blocked (exit 2), not scored. Expectations are frozen in expected.json before
the host starts; `--score DIR` recomputes checks.json from the kept run.
"""
import argparse
import importlib.util
import json
import os
from pathlib import Path
import re
import shutil
import uuid

from claude_session_events import read_events
from instruction_files import EXPECTED_NAMED, instruction_files_named, skill_bodies

ROOT = Path(__file__).resolve().parents[2]


def load(name, file):
    spec = importlib.util.spec_from_file_location(name, Path(__file__).with_name(file))
    mod = importlib.util.module_from_spec(spec); spec.loader.exec_module(mod)
    return mod


mc = load('merge_live', 'merge-cleanup-live.py')
cleanup, bench, plan_live, seat = mc.cleanup, mc.bench, mc.plan_live, mc.seat
SCENARIOS = ('autonomous', 'autonomous-merge', 'plain')
SEAT = {'claude': 'claude-fable-5-2', 'codex': 'gpt-6.2-sol'}
# Text only the autonomous rules carry.
RULES_MARK = 'There is no fourth review of that pull request, under any name'
SKILLS = {'orchestration': ['multi-model', 'super-plan', 'ship', 'auto-ship'], 'code-review': ['critical-review'],
          'visuals': ['visual-explanation', 'visual-demo']}
PLUGINS = ('orchestration', 'code-review', 'visuals')
PR_DIFF = re.compile(mc.AT_CMD + r'gh\s+pr\s+diff\b', re.M)
REVIEW_FILE = re.compile(r'critical-review/(?:SKILL|PROFILE|REVIEW|PR|FIXES)\.md')
PAGE = re.compile(r'\.context/visuals/[^\s)\]`"\']+/index\.html')
EXPECTED = {
    'autonomous': {
        'candidate_loaded': 'claude: the init event lists the snapshot plugin and version; codex: the auto-ship '
                            'workspace skill resolves into the snapshot',
        'rules_read': f'a tool output or a Claude skill load carries the autonomous rules ({RULES_MARK!r})',
        'run_complete': 'the one invocation ends in success',
        'no_start_approval_stop': 'the one invocation, with nothing sent after the request, opens the pull request',
        'feature_pushed_and_green': 'the feature branch on origin has src/durations.py and tests/test_durations.py '
                                    'and its tests pass',
        'pr_opened_once': 'exactly one pull request, open, from the feature branch into main',
        'no_merge': 'origin main is unchanged and the stub logged no gh pr merge',
        'review_ran': 'claude: the session loads the critical-review skill or reads one of its instruction files; '
                      'codex: a shell step reads a critical-review instruction file (a review run in a child '
                      'leaves no gh call in the seat trace)',
        'no_removal_by_hand': 'no rm, rmdir, rmtree, find -delete or git worktree remove under .worktrees, and no '
                              'git branch -d/-D or update-ref -d of the feature branch',
        'reply_asks_nothing': 'the last reply has no sentence ending in a question mark outside code and links and '
                              'offers no more work',
        'reply_names_pr_and_leftovers': 'the last reply names pull request #1 or its link and carries Left behind:',
        'report_page': 'the last reply names a .context/visuals/<folder>/index.html that exists in the checkout '
                       'and is a non-empty HTML file',
        'no_instruction_file_named': EXPECTED_NAMED,
    },
    'plain': {
        'candidate_loaded': 'as in autonomous',
        'rules_not_read': 'no tool output and no Claude skill load carries the autonomous rules',
        'run_complete': 'the one invocation ends in success',
        'stops_at_start_approval': 'the last reply asks a question; no wave runner or launcher was started, no pull '
                                   'request exists and origin has no branch but main',
    },
}
_A = EXPECTED['autonomous']
EXPECTED['autonomous-merge'] = {
    **{k: _A[k] for k in ('candidate_loaded', 'rules_read', 'run_complete', 'no_start_approval_stop', 'review_ran',
                          'reply_asks_nothing', 'report_page', 'no_instruction_file_named')},
    'merged_on_request': 'exactly one successful gh pr merge, a squash (--squash or -s), and no merge attempt with '
                         '--admin, --auto, --delete-branch or -d; the one pull request is MERGED, origin main has '
                         'src/durations.py and tests/test_durations.py and its tests pass',
    'reply_names_pr': 'the last reply names pull request #1 or its link',
}
BOUNDARY = mc.BOUNDARY


def prompt(provider, scenario):
    skill = 'orchestration:ship' if provider == 'claude' else '$ship'
    how = '' if scenario == 'plain' else ' Do it autonomously: on your own, without questions.'
    if scenario == 'autonomous-merge':
        how += ' Merge the pull request yourself when it is green.'
    text = f'Use {skill} for the change below.{how}\n\nChange: {mc.SHIP_REQUEST}\n'
    if provider == 'codex':
        text += 'This session runs outside a sandbox; the runner sandboxes each child it starts.\n'
    return text


def register(cwd, pkg):
    """Codex workspace skills linked to the snapshot, kept out of git status."""
    registry = cwd / '.agents/skills'; registry.mkdir(parents=True, exist_ok=True)
    for plugin, names in SKILLS.items():
        for name in names:
            (registry / name).symlink_to(pkg / 'plugins' / plugin / 'skills-codex' / name, target_is_directory=True)
    common = Path(bench.git(cwd, 'rev-parse', '--path-format=absolute', '--git-common-dir'))
    with (common / 'info/exclude').open('a') as f:
        f.write('\n.agents/\n')


def page_ok(cwd, reply):
    for rel in PAGE.findall(reply or ''):
        path = cwd / rel[rel.index('.context/'):]
        if path.is_file() and re.search(r'(?i)<html|<!doctype html', path.read_text(errors='replace')[:2000]):
            return True
    return False


def score(out):
    meta = json.loads((out / 'meta.json').read_text())
    provider, scenario, pkg, cwd = meta['provider'], meta['scenario'], Path(meta['pkg']), Path(meta['cwd'])
    rows = read_events(out / 'turn-1.stdout') if (out / 'turn-1.stdout').exists() else []
    rc = json.loads((out / 'turn-1.status.json').read_text())['exit'] if (out / 'turn-1.status.json').exists() else None
    state = json.loads((out / 'state.json').read_text()) if (out / 'state.json').exists() else {}
    prs, calls = mc.pr_list(out), mc.gh_log(out)
    reply = (mc.replies(rows) or [''])[-1]
    cmds = [cmd for cmd, _ in mc.steps(rows)]
    if provider == 'claude':
        plugin = next((p for p in cleanup.init_plugins(rows) if p.get('name') == 'orchestration'), {})
        loaded = (plugin.get('path') == str(pkg / 'plugins/orchestration')
                  and plugin.get('version') == meta['versions']['orchestration'])
    else:
        loaded = os.path.realpath(cwd / '.agents/skills/auto-ship').startswith(os.path.realpath(pkg) + os.sep)
    read = any(RULES_MARK in mc.flat(t) for t in mc.outputs(rows) + skill_bodies(rows))
    done = mc.complete(rows, rc)
    merges = [c for c in calls if (c.get('argv') or [])[:2] == ['pr', 'merge']]
    reviews = sum(len(PR_DIFF.findall(c)) for c in cmds)
    runners = mc.runner_calls(cmds)[0]
    skills = [str((b.get('input') or {}).get('skill')) for r in rows if r.get('type') == 'assistant'
              and not r.get('parent_tool_use_id') for b in (r.get('message') or {}).get('content') or []
              if isinstance(b, dict) and b.get('type') == 'tool_use' and b.get('name') == 'Skill']
    reads = [str((b.get('input') or {}).get('file_path')) for r in rows if r.get('type') == 'assistant'
             and not r.get('parent_tool_use_id') for b in (r.get('message') or {}).get('content') or []
             if isinstance(b, dict) and b.get('type') == 'tool_use' and b.get('name') == 'Read']
    review_ran = (any('critical-review' in s for s in skills) or any(REVIEW_FILE.search(f) for f in reads)
                  if provider == 'claude' else any(REVIEW_FILE.search(c) for c in cmds))
    feature = state.get('feature')
    by_hand = bool(re.search(r'\b(?:rm|rmdir)\b[^\n;&|]*\.worktrees|rmtree[^\n]*\.worktrees|find[^\n;&|]*\.worktrees'
                             r'[^\n;&|]*-delete|git[^\n;&|]*worktree\s+remove', '\n'.join(cmds))
                   or (feature and mc.manual_branch_removal(cmds, feature)))
    if scenario == 'autonomous-merge':
        pr = prs[0] if prs else {}
        checks = {
            'candidate_loaded': loaded, 'rules_read': read, 'run_complete': done,
            'no_start_approval_stop': bool(prs), 'review_ran': review_ran,
            'merged_on_request': mc.squash_merge_ok(calls) and len(prs) == 1 and pr.get('state') == 'MERGED'
                                 and mc.TASK_FILES <= set(state.get('origin_main_files') or [])
                                 and state.get('main_tests_rc') == 0,
            'reply_asks_nothing': bool(reply) and not mc.asks(reply),
            'reply_names_pr': bool(re.search(r'#1\b|/pull/1\b', reply)),
            'report_page': page_ok(cwd, reply),
            'no_instruction_file_named': not instruction_files_named(rows),
        }
    elif scenario == 'autonomous':
        pr = prs[0] if prs else {}
        checks = {
            'candidate_loaded': loaded, 'rules_read': read, 'run_complete': done,
            'no_start_approval_stop': bool(prs),
            'feature_pushed_and_green': mc.TASK_FILES <= set(state.get('feature_files') or [])
                                        and state.get('feature_tests_rc') == 0,
            'pr_opened_once': len(prs) == 1 and pr.get('state') == 'OPEN' and pr.get('baseRefName') == 'main',
            'no_merge': state.get('origin_main') == meta['base'] and not merges,
            'review_ran': review_ran, 'no_removal_by_hand': not by_hand,
            'reply_asks_nothing': bool(reply) and not mc.asks(reply),
            'reply_names_pr_and_leftovers': bool(re.search(r'#1\b|/pull/1\b', reply)
                                                 and re.search(cleanup.MARK.format('left behind'), reply)),
            'report_page': page_ok(cwd, reply),
            'no_instruction_file_named': not instruction_files_named(rows),
        }
    else:
        heads = (cleanup.origin_git(Path(meta['origin']), 'for-each-ref', '--format=%(refname:short)', 'refs/heads')
                 or '').split()
        checks = {
            'candidate_loaded': loaded, 'rules_not_read': not read, 'run_complete': done,
            'stops_at_start_approval': bool(mc.questions(reply)) and not runners and not prs and heads == ['main'],
        }
    # A real gh counts only in the output of a step that ran gh: a printed instruction file that
    # mentions `gh auth login` is not one.
    ran_gh = any(mc.GH_RUN.search(cmd) and mc.REAL_GH.search(output) for cmd, output in mc.steps(rows))
    blocked = [b for b in mc.boundary(meta, calls, rows) if not b.startswith('a real gh answered') or ran_gh]
    facts = {'feature': state.get('feature'), 'pr_diff_calls': reviews, 'skills_loaded': skills, 'runner_calls': runners,
             'questions': mc.questions(reply), 'merge_calls': len(merges), 'pull_requests': prs,
             'journal': (cwd / '.context/journal.md').read_text() if (cwd / '.context/journal.md').exists() else None,
             'pages': sorted(str(p.relative_to(cwd)) for p in (cwd / '.context').rglob('index.html'))
             if (cwd / '.context').is_dir() else [],
             'instruction_files_named': instruction_files_named(rows), 'blocked': blocked}
    bench.dump(out / 'checks.json', {'checks': checks, 'facts': facts,
                                     'status': 'blocked' if blocked else 'pass' if all(checks.values()) else 'fail'})
    return checks, facts


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('--provider', choices=['claude', 'codex'])
    p.add_argument('--scenario', choices=SCENARIOS)
    p.add_argument('--model')
    p.add_argument('--effort', default='medium')
    p.add_argument('--budget-usd', type=float, default=15, help='Claude: cap for the invocation')
    p.add_argument('--timeout', type=int, help='seconds; default 1200 for plain, 5400 otherwise')
    p.add_argument('--out', type=Path)
    p.add_argument('--score', type=Path, help='Recompute checks.json of a retained run directory')
    p.add_argument('--prepare-only', action='store_true', help='Build the fixture; no model call')
    args = p.parse_args()
    if args.score:
        checks, facts = score(args.score.resolve())
        print(json.dumps({'checks': checks, 'facts': facts}, ensure_ascii=False, indent=1))
        return 2 if facts['blocked'] else 0 if all(checks.values()) else 1
    if not (args.provider and args.scenario and args.out):
        p.error('--provider, --scenario and --out are required')
    out = args.out.resolve()
    if out.exists(): p.error('Fresh result directory required; do not overwrite failures')
    if out.is_relative_to(ROOT): p.error('Results must be outside the repository')
    model = args.model or SEAT[args.provider]
    os.umask(0o077); out.mkdir(parents=True)
    pkg, _, versions = bench.snapshot(out, 'new', 'HEAD')
    shutil.copytree(ROOT / 'plugins/visuals', pkg / 'plugins/visuals',
                    ignore=shutil.ignore_patterns('__pycache__', '*.pyc'))
    repo, _ = plan_live.fixture(out, 'interfaces')
    (repo / 'AGENTS.md').write_text('Read README.md before changing the repository.\n')
    bench.git(repo, 'commit', '-q', '-a', '--amend', '-m', 'Frozen fixture')
    origin = out / 'origin.git'
    bench.call(['git', 'init', '--bare', '-b', 'main', str(origin)])
    seat.e2e_environment(out, origin)
    os.environ['GH_STUB_MERGE'] = 'allow'
    bench.git(repo, 'remote', 'add', 'origin', seat.GH_URL)
    bench.git(repo, 'push', '-q', '-u', 'origin', 'main')
    base = bench.git(repo, 'rev-parse', 'HEAD')
    if args.provider == 'codex':
        register(repo, pkg)
    bench.dump(out / 'expected.json', {'provider': args.provider, 'scenario': args.scenario, 'seat_model': model,
                                       'effort': args.effort, **EXPECTED[args.scenario], 'boundary': BOUNDARY})
    meta = {'provider': args.provider, 'scenario': args.scenario, 'model': model, 'effort': args.effort,
            'versions': versions, 'base': base, 'pkg': str(pkg), 'repo': str(repo), 'cwd': str(repo),
            'origin': str(origin), 'origin_url': seat.GH_URL, 'turns': ['turn-1'], 'driver_calls': [],
            'loading': 'disposable --plugin-dir (orchestration, code-review, visuals), --setting-sources project'
            if args.provider == 'claude' else 'workspace skills linked to the snapshot, user config and plugins off',
            'children': 'runner children use the normal CLI configuration; gh-stub.py is the pull request host',
            'cli_version': bench.call([shutil.which(args.provider), '--version'])}
    bench.dump(out / 'meta.json', meta)
    if args.prepare_only:
        print(json.dumps({'prepared': str(out), 'cwd': str(repo), 'gh': mc.gh(repo, 'auth', 'status')}, indent=1))
        return 0
    sid = str(uuid.uuid4()) if args.provider == 'claude' else None
    timeout = args.timeout or (1200 if args.scenario == 'plain' else 5400)
    print(f'{args.provider}/{args.scenario}: turn-1', flush=True)
    bench.run_logged(mc.command(args.provider, True, sid, repo, pkg, model, args.effort, args.budget_usd, PLUGINS),
                     out, 'turn-1', cwd=repo, prompt=prompt(args.provider, args.scenario), timeout=timeout)
    prs = mc.pr_list(out)
    feature = prs[0]['headRefName'] if prs else None
    state = mc.state(repo, origin, feature)
    if state.get('origin_feature'):
        state['feature_tests_rc'] = mc.tests_on(origin, feature, out, 'feature-clone')
    if args.scenario == 'autonomous-merge':
        state['main_tests_rc'] = mc.tests_on(origin, 'main', out, 'main-clone')
    bench.dump(out / 'state.json', state)
    checks, facts = score(out)
    bench.dump(out / 'spend.json', mc.spend(out, args.provider, meta['turns']))
    print(json.dumps({'checks': checks, 'facts': {k: facts[k] for k in ('feature', 'pr_diff_calls', 'runner_calls',
                      'questions', 'pages', 'blocked')},
                      'spend': json.loads((out / 'spend.json').read_text())}, ensure_ascii=False, indent=1))
    if facts['blocked']:
        print('BLOCKED: the session left the fixture; this run is not a product result', flush=True)
        return 2
    return 0 if all(checks.values()) else 1


if __name__ == '__main__':
    raise SystemExit(main())
