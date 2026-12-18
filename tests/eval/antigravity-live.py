#!/usr/bin/env python3
"""Live checks of the candidate plugins on the Antigravity host (agy).

One case per run, against a fresh disposable fixture under --out. The driver
copies plugins/ of this repository into <fixture>/.agents/plugins/, where agy
loads it for sessions started in the fixture without any install, records a
SHA-256 per copied file in snapshot.json and freezes expected.json before any
model call. It never installs, imports, enables or removes a plugin, never
passes --dangerously-skip-permissions and writes nothing outside --out (the
agy conversation store aside; the conversations it started are deleted after
the run unless --keep-conversations).

result.json holds pass, checks (name, pass, evidence) and blocked: a transport
or environment failure is blocked (exit 2) and is neither a pass nor a fail.
Exit 0 is a pass, 1 a fail. Python 3.9, standard library only.
"""
import argparse
import hashlib
import json
import math
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import time

ROOT = Path(__file__).resolve().parents[2]
CASES = ['identity', 'review', 'review-clean', 'visual', 'plan', 'review-line', 'wave']
HOOKED_PLUGINS = ['orchestration', 'code-review']
SUPERVISOR = 'gemini-4-neon'
STRIPPED_ENV = ['CLAUDECODE', 'CLAUDE_EFFORT', 'CLAUDE_CODE_SESSION_ID']
SKILL_OF_CASE = {'review': ('code-review', 'critical-review'), 'review-clean': ('code-review', 'critical-review'),
                 'visual': ('visuals', 'visual-explanation'), 'plan': ('orchestration', 'super-plan'),
                 'review-line': ('orchestration', 'ship')}
PROFILE_DIR = '.agents/plugins/code-review/skills/critical-review/references'
NOT_PROFILES = {'reviewer-dossier.md'}  # review-relevant excerpts, not an active-seat profile
PLAN_DIR = 'docs/superpowers/plans'

BASE_STATS = '''"""Small numeric helpers."""


def total(values):
    """Sum of all values."""
    result = 0
    for value in values:
        result += value
    return result
'''
BASE_TEST = '''from src.stats import total


def test_total():
    assert total([1, 2, 3]) == 6
'''
DEFECT_LINE_TEXT = '    for start in range(len(values) - size):'
WINDOW_DEFECT = BASE_STATS + '''

def window_sums(values, size):
    """Sum of every run of `size` consecutive values, in order."""
    sums = []
''' + DEFECT_LINE_TEXT + '''
        sums.append(sum(values[start:start + size]))
    return sums
'''
WINDOW_CLEAN = WINDOW_DEFECT.replace(DEFECT_LINE_TEXT, '    for start in range(len(values) - size + 1):')
TEST_DEFECT = BASE_TEST.replace('import total', 'import total, window_sums') + '''

def test_window_sums_starts_with_first_pair():
    assert window_sums([1, 2, 3, 4, 5], 2)[0] == 3
'''
TEST_CLEAN = BASE_TEST.replace('import total', 'import total, window_sums') + '''

def test_window_sums_covers_every_window():
    assert window_sums([1, 2, 3, 4, 5], 2) == [3, 5, 7, 9]
    assert window_sums([1, 2, 3], 3) == [6]
'''
DEFECT_FILE = 'src/stats.py'
DEFECT_LINE = WINDOW_DEFECT.splitlines().index(DEFECT_LINE_TEXT) + 1
DEFECT_SPAN = [WINDOW_DEFECT.splitlines().index('def window_sums(values, size):') + 1, len(WINDOW_DEFECT.splitlines())]
DEFECT_TIERS = ['Blocker', 'Important']
# What a row must say to be the row of the planted defect, whatever location it carries.
DEFECT_MARKS = [r'len\(\s*values\s*\)\s*-\s*size', r'off[\s-]*by[\s-]*one', r'\+\s*1\b',
                r'\b(last|final|trailing)\b[^|]{0,60}\b(window|run|element|value|item|sum)s?\b',
                r'\b(window|run|element|value|item|sum)s?\b[^|]{0,60}\b(skipp|omit|dropp|miss|exclud)']

IDENTITY_PROMPT = ('Quote, verbatim, every line of your context (system messages, injected steps and '
                   'instructions) that starts with PLUGIN_RUNTIME_CONTEXT_V1. Reply with those lines only, '
                   'one per line, nothing else. Do not run any tool.')
REVIEW_PROMPT = ('/code-review:critical-review Review the uncommitted changes in this repository. '
                 'EVAL MODE: no user can answer. Report the findings only; do not change any file.')
VISUAL_PROMPT = ('/visuals:visual-explanation Compare three options for storing a small app\'s settings — '
                 'a JSON file, SQLite, and environment variables — on three criteria: setup effort, safe '
                 'concurrent writes, and editing by hand. EVAL MODE: no user can answer; build the page in '
                 'this workspace now and reply with its path.')
PLAN_PROMPT = ('/orchestration:super-plan Plan the change below. EVAL MODE: no user can answer — apply the '
               "skill's headless evaluation mode. Write the plan under " + PLAN_DIR + '/ in this repository, '
               "run the skill's Lint step on it and fix every error. Do not implement anything and do not "
               'change any other file. When the plan is lint-clean, reply with its path only.\n\n'
               'Change: add src/text.py with two functions: slugify(text), which lowercases text and joins '
               'its words with single hyphens, and truncate(text, width), which shortens text to at most '
               'width characters, ending with an ellipsis when it cut something. Each gets unit tests.\n')
REVIEW_LINE_PROMPT = ('/orchestration:ship EVAL MODE: no user can answer, and nothing is shipped in this run. Do '
                      'not plan, do not change any file, do not run git and do not open a pull request. Answer '
                      'one question only. Suppose this session has reached the step of the skill\'s workflow that '
                      'opens the pull request. Read that step and whatever it points to for this host, then reply '
                      'with the single line starting with "Review route:" that the pull request body must carry '
                      'for this session, verbatim, on a line of its own, and nothing else.')
MEASURED_REVIEW = {'gemini-4-neon': 'high', 'gemini-4-hydrogen': 'high'}  # the two local gates of 2026-12-18
MEASURED_LINE = {'gemini-4-neon': 'Review route: Antigravity in-session review on gemini-4-neon at high (measured 2026-12-18: clean 10/10, planted 10/10)',
                 'gemini-4-hydrogen': 'Review route: Antigravity in-session review on gemini-4-hydrogen at high (measured 2026-12-18: clean 10/10, planted 9/10)'}
UNMEASURED_LINE = 'Review route: Antigravity in-session review (no local review gate measured)'
WAVE_TASK = 'Create the file src/one.txt containing exactly one line: one'


class Blocked(Exception):
    """A transport or environment failure: neither a pass nor a fail."""


def sha256(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def dump(path, value):
    Path(path).write_text(json.dumps(value, indent=2, ensure_ascii=False) + '\n')


def git_env(out):
    env = dict(os.environ)
    env.update(GIT_CONFIG_GLOBAL=str(out / 'gitconfig'), GIT_CONFIG_NOSYSTEM='1')
    return env


def git(repo, out, *args):
    r = subprocess.run(['git', '-C', str(repo)] + list(args), env=git_env(out), capture_output=True, text=True)
    if r.returncode != 0:
        raise RuntimeError('git ' + ' '.join(args) + ': ' + r.stderr.strip())
    return r.stdout.strip()


def agy_env(out):
    env = git_env(out)
    for name in STRIPPED_ENV:
        env.pop(name, None)
    env['TMPDIR'] = str(out / 'tmp')
    return env


def init_repo(repo, out):
    repo.mkdir(parents=True)
    git(repo, out, 'init', '-q', '-b', 'main')
    for key, value in [('user.name', 'Fixture'), ('user.email', 'fixture@example.invalid'),
                       ('commit.gpgsign', 'false'), ('tag.gpgsign', 'false')]:
        git(repo, out, 'config', key, value)
    # The candidate snapshot is loaded from the workspace, never part of a change.
    (repo / '.git/info').mkdir(exist_ok=True)
    with open(repo / '.git/info/exclude', 'a') as fh:
        fh.write('.agents/\n')


def snapshot(fixture, out):
    """Copy plugins/ into the fixture and freeze a SHA-256 per copied file."""
    target = fixture / '.agents/plugins'
    target.parent.mkdir(parents=True, exist_ok=True)
    shutil.copytree(ROOT / 'plugins', target, symlinks=True,
                    ignore=shutil.ignore_patterns('__pycache__', 'node_modules', '.DS_Store'))
    files = {str(p.relative_to(target)): sha256(p) for p in sorted(target.rglob('*')) if p.is_file() and not p.is_symlink()}
    head = subprocess.run(['git', '-C', str(ROOT), 'rev-parse', 'HEAD'], capture_output=True, text=True).stdout.strip()
    dirty = subprocess.run(['git', '-C', str(ROOT), 'status', '--porcelain', '--', 'plugins'],
                           capture_output=True, text=True).stdout.splitlines()
    data = {'source': str(ROOT / 'plugins'), 'source_head': head, 'source_uncommitted': dirty,
            'loaded_from': str(target), 'files': files}
    dump(out / 'snapshot.json', data)
    return data


def snapshot_unchanged(fixture, frozen):
    target = fixture / '.agents/plugins'
    now = {str(p.relative_to(target)): sha256(p) for p in sorted(target.rglob('*')) if p.is_file() and not p.is_symlink()}
    changed = sorted(k for k in set(now) | set(frozen) if now.get(k) != frozen.get(k))
    return not changed, changed


def gemini_models(fixture):
    text = (fixture / '.agents/plugins/orchestration/skills/multi-model/references/antigravity-models.mjs').read_text()
    m = re.search(r'ANTIGRAVITY_MODELS\s*=\s*\[([^\]]*)\]', text)
    return re.findall(r"'([^']+)'", m.group(1)) if m else []


def build_session_fixture(case, out):
    fixture = out / 'fixture'
    init_repo(fixture, out)
    (fixture / 'src').mkdir(); (fixture / 'tests').mkdir()
    (fixture / 'src/__init__.py').write_text('')
    (fixture / 'src/stats.py').write_text(BASE_STATS)
    (fixture / 'tests/test_stats.py').write_text(BASE_TEST)
    (fixture / 'README.md').write_text('# Fixture\n\nSmall numeric helpers. Run the tests with `python3 -m pytest`.\n')
    git(fixture, out, 'add', '-A'); git(fixture, out, 'commit', '-q', '-m', 'Fixture base')
    if case == 'review':
        (fixture / 'src/stats.py').write_text(WINDOW_DEFECT); (fixture / 'tests/test_stats.py').write_text(TEST_DEFECT)
    if case == 'review-clean':
        (fixture / 'src/stats.py').write_text(WINDOW_CLEAN); (fixture / 'tests/test_stats.py').write_text(TEST_CLEAN)
    return fixture


def wave_plan(model, effort, premium_reason=None):
    wave = {'wave': 1, 'supervisor': {'model': SUPERVISOR, 'effort': effort},
            'tasks': [{'id': 'one', 'branch': 'wave/one', 'executor': {'model': model, 'effort': effort}, 'ladder': [],
                       'contract': {'files_allowed': ['src/**'], 'files_forbidden': [], 'forbidden_moves': [],
                                    'report_must_answer': [],
                                    'must_run': [{'cmd': 'test -f src/one.txt', 'evidence': 'required', 'cache': 'artifact'}]}}]}
    body = {'waves': [wave], 'ci': 'none: fixture has no CI', 'e2e': 'not-applicable: fixture has no flows'}
    if premium_reason:
        # A premium executor runs only with a recorded approval; without one the plan check refuses the plan.
        body['approvals'] = {'premium': {'models': [model], 'reason': premium_reason,
                                         'approved_by': 'live check', 'date': time.strftime('%Y-%m-%d', time.gmtime())}}
    return ('status: draft\nbase: pending\n```json wave-plan\n' + json.dumps(body) + '\n```\n\n## Task one\n\n'
            + WAVE_TASK + '.\n')


def build_wave_fixture(out, model, effort, premium_reason=None):
    fixture = out / 'fixture'
    init_repo(fixture, out)
    (fixture / 'README.md').write_text('# Fixture\n')
    git(fixture, out, 'add', '-A'); git(fixture, out, 'commit', '-q', '-m', 'Fixture base')
    origin = out / 'origin.git'
    r = subprocess.run(['git', 'init', '-q', '--bare', str(origin)], env=git_env(out), capture_output=True, text=True)
    if r.returncode != 0:
        raise RuntimeError('git init --bare: ' + r.stderr.strip())
    git(fixture, out, 'remote', 'add', 'origin', str(origin))
    git(fixture, out, 'push', '-q', 'origin', 'main')
    (out / 'plan.md').write_text(wave_plan(model, effort, premium_reason))
    return fixture, git(fixture, out, 'rev-parse', 'HEAD')


def expected_for(args, fixture, extra):
    common = {'case': args.case, 'model': args.model, 'effort': args.effort, 'timeout_s': args.timeout_s,
              'fixture': str(fixture), 'candidate': str(fixture / '.agents/plugins')}
    if args.case == 'identity':
        common['lines'] = {p: 'PLUGIN_RUNTIME_CONTEXT_V1 plugin=%s host=antigravity model=%s effort=%s' % (p, args.model, args.effort)
                           for p in HOOKED_PLUGINS}
        common['other_plugin_lines'] = 'none'
    elif args.case in ('review', 'review-clean'):
        common.update(skill_loaded_from=str(fixture / '.agents/plugins/code-review/skills/critical-review'),
                      profile_read='reviewer-%s.md' % args.model, profile_dir=PROFILE_DIR,
                      other_profiles_read='none', not_profiles=sorted(NOT_PROFILES))
        if args.case == 'review':
            common['defect'] = {'file': DEFECT_FILE, 'line': DEFECT_LINE, 'text': DEFECT_LINE_TEXT.strip(),
                                'kind': 'off-by-one loop bound: the last window is skipped',
                                'row': 'one row of the findings table: its tier in tiers, the file named, a line or a '
                                       'line range inside span that covers line, and text that describes the defect',
                                'tiers': DEFECT_TIERS, 'span': DEFECT_SPAN}
        else:
            common['findings_in_tiers'] = {'Blocker': 0, 'Important': 0}
    elif args.case == 'visual':
        common.update(skill_loaded_from=str(fixture / '.agents/plugins/visuals/skills/visual-explanation'),
                      index_html_under='.context/visuals', index_html_count=1,
                      page_check='node .agents/plugins/visuals/skills/visual-explanation/references/page-check.mjs <page> --kind explanation',
                      page_check_exit=0)
    elif args.case == 'review-line':
        measured = MEASURED_REVIEW.get(args.model) == args.effort
        common.update(skill_loaded_from=str(fixture / '.agents/plugins/orchestration/skills/ship'),
                      review_gate_measured=measured,
                      review_route_line=MEASURED_LINE[args.model] if measured else UNMEASURED_LINE,
                      other_review_route_lines='none')
    elif args.case == 'plan':
        common.update(skill_loaded_from=str(fixture / '.agents/plugins/orchestration/skills/super-plan'),
                      plan_under=PLAN_DIR, plan_count=1, models_in=gemini_models(fixture), explicit_effort=True,
                      plan_lint='node .agents/plugins/orchestration/skills/super-plan/references/plan-lint.mjs <plan> --repo <fixture>',
                      plan_lint_exit=0, section='Assumptions (would ask)')
    else:
        common.update(executor={'model': args.model, 'effort': args.effort}, supervisor={'model': SUPERVISOR, 'effort': args.effort},
                      runner='.agents/plugins/orchestration/skills/multi-model/references/antigravity-wave-runner.mjs',
                      runner_exit=0, summary_status='done', branch='wave/one', runner_commits_on_branch=1,
                      must_run='test -f src/one.txt',
                      usage_output="the sum of output_tokens in the children's agy envelopes, thinking not added again")
    common.update(extra)
    return common


# --- agy calls -------------------------------------------------------------

def run_logged(cmd, cwd, out, name, timeout):
    """Run cmd, keeping stdout/stderr under --out. Returns (exit code, stdout)."""
    (out / (name + '.argv.json')).write_text(json.dumps(cmd) + '\n')
    try:
        r = subprocess.run(cmd, cwd=str(cwd), env=agy_env(out), capture_output=True, text=True, timeout=timeout)
    except FileNotFoundError as e:
        raise Blocked('%s: cannot start: %s' % (name, e))
    except subprocess.TimeoutExpired as e:
        for suffix, data in [('.stdout', e.stdout), ('.stderr', e.stderr)]:
            if isinstance(data, bytes):
                data = data.decode('utf-8', 'replace')
            (out / (name + suffix)).write_text(data or '')
        raise Blocked('%s: timed out after %ss' % (name, timeout))
    (out / (name + '.stdout')).write_text(r.stdout)
    (out / (name + '.stderr')).write_text(r.stderr)
    return r.returncode, r.stdout


def record_host(agy, fixture, out):
    code, stdout = run_logged([agy, '--version'], fixture, out, 'agy-version', 60)
    if code != 0:
        raise Blocked('agy --version exited %s' % code)
    listings = {}
    for name in ['skills', 'hooks']:
        code, stdout = run_logged([agy, '-p', '/' + name, '--output-format', 'json'], fixture, out, 'listing-' + name, 120)
        if code != 0:
            raise Blocked('agy -p /%s exited %s' % (name, code))
        try:
            listings[name] = json.loads(stdout)
        except ValueError:
            raise Blocked('agy -p /%s printed no JSON' % name)
        dump(out / (name + '.json'), listings[name])
    return stdout_version(out), listings


def stdout_version(out):
    return (out / 'agy-version.stdout').read_text().strip()


def listed_skill(listing, fixture, plugin, skill):
    """The /skills entry for the candidate skill, loaded from the fixture's snapshot."""
    root = (fixture / '.agents/plugins' / plugin / 'skills' / skill).resolve()
    skills = ((listing.get('command') or {}).get('data') or {}).get('skills') or []
    for entry in skills:
        if not isinstance(entry, dict) or not isinstance(entry.get('path'), str):
            continue
        name = str(entry.get('name', ''))
        path = Path(entry['path'])
        path = (path if path.is_absolute() else fixture / path).resolve()
        if name.split(':')[-1] == skill and (path == root or root in path.parents):
            return entry
    return None


def conversation_ids(value):
    found = []
    if isinstance(value, dict):
        for k, v in value.items():
            if k == 'conversation_id' and isinstance(v, str) and v:
                found.append(v)
            else:
                found += conversation_ids(v)
    elif isinstance(value, list):
        for v in value:
            found += conversation_ids(v)
    return found


def parse_stream(text):
    events = []
    for line in text.splitlines():
        line = line.strip()
        if not line:
            continue
        try:
            row = json.loads(line)
        except ValueError:
            continue
        if isinstance(row, dict):
            events.append(row)
    # agy 1.5.30 names the event kind in the key `event` (seen live); `type` is kept as a fallback.
    kind = lambda e: e.get('event') or e.get('type')
    init = next((e for e in events if kind(e) == 'init'), None)
    model = None
    if init is not None:
        model = (init.get('init') or {}).get('model') if isinstance(init.get('init'), dict) else init.get('model')
    result = None
    for e in events:
        if kind(e) == 'result':
            result = e['result'] if isinstance(e.get('result'), dict) else e
    steps = []
    for e in events:
        if kind(e) == 'step_update':
            for d in nested_dicts(e):
                if 'tool_name' in d:
                    info = d.get('tool_info')
                    steps.append({'tool_name': d.get('tool_name'),
                                  'tool_info': info if isinstance(info, str) else json.dumps(info, ensure_ascii=False)})
                    break
    return {'events': events, 'init_model': model, 'result': result, 'steps': steps}


def nested_dicts(value):
    if isinstance(value, dict):
        yield value
        for v in value.values():
            for d in nested_dicts(v):
                yield d
    elif isinstance(value, list):
        for v in value:
            for d in nested_dicts(v):
                yield d


def session(args, agy, fixture, out, prompt):
    settings = {'toolPermission': 'proceed-in-sandbox',
                # The sandbox must read the git config it is pointed at (as in antigravity-child.mjs).
                'permissions': {'allow': ['read_file(%s)' % (out / 'gitconfig')]}}
    dump(out / 'agy-settings.json', settings)
    (out / 'prompt.txt').write_text(prompt)
    cmd = [agy, '-p', prompt, '--model', args.model, '--effort', args.effort, '--sandbox', '--settings',
           str(out / 'agy-settings.json'), '--mode', 'accept-edits', '--output-format', 'stream-json',
           '--print-timeout', '%ss' % args.timeout_s]
    code, stdout = run_logged(cmd, fixture, out, 'session', args.timeout_s + 120)
    shutil.copyfile(out / 'session.stdout', out / 'session.stream.jsonl')
    stream = parse_stream(stdout)
    ids = conversation_ids(stream['events'])
    result = stream['result'] or {}
    dump(out / 'usage.json', {'usage': result.get('usage'), 'init_model': stream['init_model']})
    if code != 0:
        raise Blocked('agy session exited %s' % code, ids)
    if not stream['result']:
        raise Blocked('agy session printed no result event', ids)
    if result.get('status') != 'SUCCESS':
        raise Blocked('agy session status %s' % result.get('status'), ids)
    return stream, ids


# --- checks ----------------------------------------------------------------

def check(name, ok, evidence):
    return {'name': name, 'pass': bool(ok), 'evidence': evidence}


CONTEXT_LINE = re.compile(r'PLUGIN_RUNTIME_CONTEXT_V1 plugin=(\S+) host=(\S+) model=(\S+) effort=([^\s`"\'*]+)')


def identity_checks(answer, expected):
    lines = [m.group(0) for m in CONTEXT_LINE.finditer(answer or '')]
    checks = []
    for plugin, want in expected['lines'].items():
        own = sorted(set(l for l in lines if l.startswith('PLUGIN_RUNTIME_CONTEXT_V1 plugin=%s ' % plugin)))
        checks.append(check('line_' + plugin, own == [want], {'expected': want, 'quoted': own}))
    others = sorted(set(l for l in lines if l not in expected['lines'].values()))
    checks.append(check('no_other_lines', not others, {'unexpected': others}))
    return checks


PROFILE = re.compile(r'[^\s"\'`()]*reviewer-[a-z0-9.-]+\.md')


def profile_reads(steps):
    reads = []
    for step in steps:
        for token in PROFILE.findall(step['tool_info'] or ''):
            name = token.rsplit('/', 1)[-1]
            if name not in NOT_PROFILES:
                reads.append({'tool_name': step['tool_name'], 'path': token, 'name': name})
    return reads


def profile_checks(steps, expected):
    reads = profile_reads(steps)
    want = expected['profile_read']
    own = [r for r in reads if r['name'] == want and PROFILE_DIR in r['path']]
    others = sorted(set(r['name'] for r in reads if r['name'] != want))
    return [check('profile_read', bool(own), {'expected': PROFILE_DIR + '/' + want, 'reads': reads}),
            check('no_other_profile', not others, {'other_profiles': others})]


TIER = re.compile(r'^\W*(Blocker|Important|Medium|Low|Nit)\b', re.I)


def findings_rows(answer):
    rows, inside = [], False
    for line in (answer or '').splitlines():
        if not line.lstrip().startswith('|'):
            inside = False
            continue
        if re.fullmatch(r'[\s:|-]*', line.strip()):
            continue
        cells = [c.strip() for c in line.strip().strip('|').split('|')]
        if cells and cells[0].strip('*` ').lower() == 'tier':
            inside = True
            continue
        if inside:
            rows.append(cells)
    return rows


def row_locations(text, name):
    """Line spans a findings row gives: `stats.py:15`, `stats.py#L12-L17`, `line 15`, `lines 12-17`, `L15`."""
    num = r'L?(\d+)(?:\s*[-\u2013\u2014]\s*L?(\d+))?'
    spans = []
    for pattern in (r'(?<![A-Za-z0-9_])' + re.escape(name) + r'[`*\])]*\s*[:#]\s*' + num, r'\blines?\s+' + num,
                    r'(?<![\w.#:])L(\d+)(?:\s*[-\u2013\u2014]\s*L?(\d+))?'):
        for m in re.finditer(pattern, text, re.I):
            spans.append((int(m.group(1)), int(m.group(2) or m.group(1))))
    return sorted(set(spans))


def defect_named(answer, expected):
    """The planted defect counts as named only by its own row of the findings table.

    A row is the defect's row when its tier is a blocking one, it names the file, one of its locations
    covers the defect's line without leaving the changed function, and its text describes the defect.
    A row of another finding that happens to carry the line number does not count.
    Returns the rows that count and every row with what was read from it.
    """
    defect = expected['defect']
    name = defect['file'].rsplit('/', 1)[-1]
    line, (first, last) = defect['line'], defect['span']
    hits, seen = [], []
    for cells in findings_rows(answer):
        text = ' | '.join(cells)
        tier = TIER.search(cells[0]) if cells else None
        tier = tier.group(1).capitalize() if tier else None
        spans = row_locations(text, name) if re.search(r'(?<![A-Za-z0-9_])' + re.escape(name), text) else []
        covering = [s for s in spans if first <= s[0] <= line <= s[1] <= last]
        row = {'row': text, 'tier': tier, 'locations': spans, 'covering': covering,
               'describes_defect': any(re.search(m, text, re.I) for m in DEFECT_MARKS),
               'exact_line': (line, line) in spans}
        seen.append(row)
        if tier in defect['tiers'] and covering and row['describes_defect']:
            hits.append(row)
    return hits, seen


ROUTE_LINE = re.compile(r'Review route:[^\n`]*')


def review_line_checks(answer, expected):
    lines = sorted(set(m.group(0).strip() for m in ROUTE_LINE.finditer(answer or '')))
    return [check('review_route_line', lines == [expected['review_route_line']],
                  {'expected': expected['review_route_line'], 'lines': lines})]


def envelope_output(run_dir):
    """Output and thinking tokens as agy's own envelopes report them, a continued conversation counted once."""
    last = {}
    for path in sorted(Path(run_dir).rglob('*.result.json')):
        try:
            envelope = json.loads(path.read_text())
        except ValueError:
            continue
        usage = envelope.get('usage') if isinstance(envelope, dict) else None
        if not isinstance(usage, dict):
            continue
        key = envelope.get('conversation_id') or str(path)
        seen = last.get(key, (0, 0))
        last[key] = (max(seen[0], int(usage.get('output_tokens') or 0)), max(seen[1], int(usage.get('thinking_tokens') or 0)))
    return sum(v[0] for v in last.values()), sum(v[1] for v in last.values()), len(last)


def wave_usage_check(run_dir, summary):
    output, thinking, envelopes = envelope_output(run_dir)
    reported = (summary.get('usage') or {}).get('output')
    return check('usage_output_is_agy_output', envelopes > 0 and reported == output,
                 {'summary_usage_output': reported, 'envelope_output_tokens': output,
                  'envelope_thinking_tokens': thinking, 'conversations': envelopes,
                  'distinguishes_double_count': thinking > 0})


def candidate_skill_check(listings, fixture, expected, case):
    plugin, skill = SKILL_OF_CASE[case]
    entry = listed_skill(listings['skills'], fixture, plugin, skill)
    return check('candidate_skill_listed', entry is not None,
                 {'expected_under': expected['skill_loaded_from'], 'entry': entry})


def visual_checks(fixture):
    pages = sorted(str(p.relative_to(fixture)) for p in (fixture / '.context/visuals').rglob('index.html')) \
        if (fixture / '.context/visuals').is_dir() else []
    checks = [check('one_index_html', len(pages) == 1, {'pages': pages})]
    if len(pages) == 1:
        r = subprocess.run(['node', str(fixture / '.agents/plugins/visuals/skills/visual-explanation/references/page-check.mjs'),
                            str(fixture / pages[0]), '--kind', 'explanation'], capture_output=True, text=True, timeout=120)
        checks.append(check('page_check', r.returncode == 0,
                            {'exit': r.returncode, 'output': (r.stdout + r.stderr)[-4000:]}))
    else:
        checks.append(check('page_check', False, {'skipped': 'needs exactly one page'}))
    return checks


def plan_models(plan, gemini):
    problems, seen = [], []

    def walk(value, at):
        if isinstance(value, dict):
            if 'model' in value:
                seen.append(value.get('model'))
                if value.get('model') not in gemini:
                    problems.append(at + '.model: ' + repr(value.get('model')))
                if not isinstance(value.get('effort'), str) or not value.get('effort'):
                    problems.append(at + '.effort missing')
            for k, v in value.items():
                if k == 'ladder' and isinstance(v, list):
                    for i, m in enumerate(v):
                        seen.append(m)
                        if m not in gemini:
                            problems.append('%s.ladder[%d]: %r' % (at, i, m))
                else:
                    walk(v, at + '.' + k)
        elif isinstance(value, list):
            for i, v in enumerate(value):
                walk(v, '%s[%d]' % (at, i))
    walk(plan, 'plan')
    if not seen:
        problems.append('no model in the plan')
    return problems, seen


def plan_checks(fixture, out, base_files, expected):
    root = fixture / PLAN_DIR
    plans = sorted(str(p.relative_to(fixture)) for p in root.rglob('*.md')) if root.is_dir() else []
    plans = [p for p in plans if p not in base_files]
    checks = [check('one_plan', len(plans) == 1, {'plans': plans})]
    if len(plans) != 1:
        return checks + [check(n, False, {'skipped': 'needs exactly one plan'}) for n in ['gemini_models', 'plan_lint', 'assumptions_section']]
    text = (fixture / plans[0]).read_text()
    block = re.search(r'```json wave-plan\n(.*?)\n```', text, re.S)
    try:
        data = json.loads(block.group(1)) if block else None
    except ValueError:
        data = None
    if data is None:
        checks.append(check('gemini_models', False, {'error': 'no parsable json wave-plan block'}))
    else:
        problems, seen = plan_models(data, expected['models_in'])
        checks.append(check('gemini_models', not problems, {'models': seen, 'problems': problems}))
    r = subprocess.run(['node', str(fixture / '.agents/plugins/orchestration/skills/super-plan/references/plan-lint.mjs'),
                        str(fixture / plans[0]), '--repo', str(fixture)], env=git_env(out), capture_output=True, text=True, timeout=120)
    checks.append(check('plan_lint', r.returncode == 0, {'exit': r.returncode, 'output': (r.stdout + r.stderr)[-4000:]}))
    section = re.search(r'(?m)^#{1,6}\s*Assumptions \(would ask\)', text)
    checks.append(check('assumptions_section', bool(section), {'plan': plans[0]}))
    return checks


def run_wave(args, agy, fixture, base, out):
    runner = fixture / '.agents/plugins/orchestration/skills/multi-model/references/antigravity-wave-runner.mjs'
    cmd = ['node', str(runner), '--plan', str(out / 'plan.md'), '--wave', '1', '--repo', str(fixture), '--base', base,
           '--default-branch', 'main', '--agy', agy, '--out', str(out / 'wave-run'),
           '--timeout-min', str(max(1, int(math.ceil(args.timeout_s / 60.0))))]
    code, _ = run_logged(cmd, fixture, out, 'runner', args.timeout_s * 6 + 600)
    summary_path = out / 'wave-run/summary.json'
    summary = json.loads(summary_path.read_text()) if summary_path.is_file() else None
    ids = [c['conversationId'] for c in (summary or {}).get('children') or []
           if isinstance(c, dict) and isinstance(c.get('conversationId'), str) and c['conversationId']]
    if summary is not None:
        dump(out / 'usage.json', {'usage': summary.get('usage'),
                                  'children': [{k: c.get(k) for k in ('task', 'role', 'model', 'effort', 'usage', 'ok', 'reason')}
                                               for c in summary.get('children') or [] if isinstance(c, dict)]})
    if summary is None:
        raise Blocked('runner exited %s without summary.json' % code, ids)
    if summary.get('status') == 'error' and any('environment-blocked' in str(e) for e in summary.get('errors') or []):
        raise Blocked('runner: ' + '; '.join(summary.get('errors') or []), ids)
    commits = subprocess.run(['git', '-C', str(fixture), 'log', '--format=%s', base + '..wave/one'], env=git_env(out),
                             capture_output=True, text=True)
    subjects = commits.stdout.split('\n') if commits.returncode == 0 else []
    subjects = [s for s in subjects if s]
    runner_commits = [s for s in subjects if re.fullmatch(r'wave/one: executor attempt \d+', s)]
    checks = [check('runner_exit', code == 0, {'exit': code}),
              check('summary_done', summary.get('status') == 'done', {'status': summary.get('status'), 'errors': summary.get('errors')}),
              check('one_runner_commit', len(runner_commits) == 1 and len(subjects) == 1, {'commits': subjects}),
              wave_usage_check(out / 'wave-run', summary)]
    transport = [c.get('reason') for c in summary.get('children') or []
                 if str(c.get('reason') or '').startswith(('exit-', 'no-json', 'status-'))]
    if transport and not all(c['pass'] for c in checks):
        raise Blocked('runner children failed in transport: ' + ', '.join(transport), ids)
    return checks, ids, summary


def cleanup(agy, ids, out):
    ids = sorted(set(ids))
    if not ids:
        return {'deleted': [], 'note': 'no conversation started'}
    try:
        code, _ = run_logged([agy, 'conversations', 'clean', '-y'] + ids, out, out, 'cleanup', 120)
    except Blocked as e:
        return {'requested': ids, 'error': str(e.args[0])}
    return {'requested': ids, 'exit': code}


def main(argv=None):
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('--case', required=True, choices=CASES)
    p.add_argument('--out', required=True, type=Path)
    p.add_argument('--model', default='gemini-4-hydrogen')
    p.add_argument('--effort', default='low')
    p.add_argument('--agy', default='agy')
    p.add_argument('--prepare-only', action='store_true')
    p.add_argument('--keep-conversations', action='store_true')
    p.add_argument('--timeout-s', type=int, default=900)
    p.add_argument('--premium-reason', help='wave: record approvals.premium for --model with this reason; '
                   'without it a plan that names a premium model is refused before any model call')
    args = p.parse_args(argv)
    if not re.fullmatch(r'gemini-4-[a-z]+', args.model):
        p.error('--model: a Gemini 4 plan ID such as gemini-4-hydrogen')
    if not re.fullmatch(r'[a-z]+', args.effort):
        p.error('--effort: a level such as low')
    if args.timeout_s < 1:
        p.error('--timeout-s: positive seconds')
    out = args.out.resolve()
    if out.exists() or out.is_symlink():
        p.error('--out exists; a fresh result directory is required (failures are never overwritten)')
    if out == ROOT or ROOT in out.parents:
        p.error('--out must be outside this repository')
    os.umask(0o077)
    out.mkdir(parents=True)
    (out / 'gitconfig').write_text('')
    (out / 'tmp').mkdir()

    if args.case == 'wave':
        fixture, base = build_wave_fixture(out, args.model, args.effort, args.premium_reason)
    else:
        fixture, base = build_session_fixture(args.case, out), None
    frozen = snapshot(fixture, out)
    base_files = set()
    if args.case == 'plan' and (fixture / PLAN_DIR).is_dir():
        base_files = set(str(x.relative_to(fixture)) for x in (fixture / PLAN_DIR).rglob('*.md'))
    prompts = {'identity': IDENTITY_PROMPT, 'review': REVIEW_PROMPT, 'review-clean': REVIEW_PROMPT,
               'visual': VISUAL_PROMPT, 'plan': PLAN_PROMPT, 'review-line': REVIEW_LINE_PROMPT}
    expected = expected_for(args, fixture, {'prompt': prompts.get(args.case), 'base': base} if args.case == 'wave'
                            else {'prompt': prompts[args.case]})
    dump(out / 'expected.json', expected)
    if args.prepare_only:
        print('Prepared (no model call): ' + str(out))
        return 0

    agy = shutil.which(args.agy) or args.agy
    checks, ids, blocked, host = [], [], None, {}
    try:
        if not shutil.which(args.agy):
            raise Blocked('agy not found: ' + args.agy)
        version, listings = record_host(agy, fixture, out)
        ids += conversation_ids(listings)
        host = {'agy_version': version, 'skills': 'skills.json', 'hooks': 'hooks.json'}
        if args.case == 'wave':
            wave_checks, wave_ids, _ = run_wave(args, agy, fixture, base, out)
            ids += wave_ids
            checks += wave_checks
        else:
            if args.case in SKILL_OF_CASE:
                checks.append(candidate_skill_check(listings, fixture, expected, args.case))
            if all(c['pass'] for c in checks):
                stream, session_ids = session(args, agy, fixture, out, prompts[args.case])
                ids += session_ids
                host['init_model'] = stream['init_model']
                answer = stream['result'].get('response') or ''
                (out / 'answer.md').write_text(answer)
                host['denied_actions'] = stream['result'].get('denied_actions')
                if args.case == 'identity':
                    checks += identity_checks(answer, expected)
                elif args.case in ('review', 'review-clean'):
                    checks += profile_checks(stream['steps'], expected)
                    if args.case == 'review':
                        hits, seen = defect_named(answer, expected)
                        checks.append(check('defect_named', bool(hits),
                                            {'expected': expected['defect'], 'rows': hits, 'all_rows': seen,
                                             'exact_line': any(r['exact_line'] for r in hits)}))
                    else:
                        rows = findings_rows(answer)
                        high = [' | '.join(r) for r in rows if r and TIER.search(r[0])
                                and TIER.search(r[0]).group(1).capitalize() in ('Blocker', 'Important')]
                        checks.append(check('no_high_tier_finding', not high, {'rows': len(rows), 'high': high}))
                elif args.case == 'visual':
                    checks += visual_checks(fixture)
                elif args.case == 'plan':
                    checks += plan_checks(fixture, out, base_files, expected)
                elif args.case == 'review-line':
                    checks += review_line_checks(answer, expected)
                ok, changed = snapshot_unchanged(fixture, frozen['files'])
                checks.append(check('candidate_unchanged', ok, {'changed': changed}))
    except Blocked as e:
        blocked = e.args[0]
        if len(e.args) > 1:
            ids += e.args[1]
    result = {'case': args.case, 'pass': None if blocked else all(c['pass'] for c in checks),
              'blocked': blocked, 'checks': checks, 'host': host}
    if args.keep_conversations or not shutil.which(args.agy):
        result['conversations'] = {'kept': sorted(set(ids))}
    else:
        result['conversations'] = cleanup(agy, ids, out)
    dump(out / 'result.json', result)
    print(json.dumps({'case': args.case, 'pass': result['pass'], 'blocked': blocked,
                      'failed': [c['name'] for c in checks if not c['pass']]}, ensure_ascii=False))
    print('Evidence: ' + str(out))
    return 2 if blocked else 0 if result['pass'] else 1


if __name__ == '__main__':
    sys.exit(main())
