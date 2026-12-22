"""A local pull-request host standing in for `gh` in a live ship fixture.

fable-seat-live.py copies this file to <out>/bin/gh, first on the session's
PATH, so a real ship run can open, read and review its pull request without
reaching GitHub. The real `gh` is also left unauthenticated (an empty
GH_CONFIG_DIR), so a call that bypasses this stub fails instead of acting.

It implements what ship and critical-review call: auth status, `api user`,
repo view, pr create/view/diff/list/edit/comment/checks/ready, and the review
threads query (the fixture's pull request has no threads). `pr close` is
refused, and so is `pr merge` unless GH_STUB_MERGE=allow: then it squashes or
merges the pull request into the base branch of the bare origin, as GitHub
would; `--auto` on a clean pull request merges at once, as gh does; the
repository does not allow rebase merges; `--admin`, `--disable-auto` and
`--delete-branch` are not available here. Anything else fails like an unknown
command. Every call is appended to GH_STUB_LOG, a crash of the stub included;
the pull request lives in GH_STUB_STATE; diffs and head SHAs come from the
bare origin at GH_STUB_ORIGIN.

Hosted checks exist when GH_STUB_CHECKS names a JSON file: {"delay": seconds
before a new commit shows any check, "seconds": how long they run, "workflows":
{"<workflow>": [{"name", "command"} or {"name", "fails": "<log text>"}]}}. A
`command` really runs, on the tree the pull request would merge as, with
PR_NUMBER set; `fails` fails every time and on every branch, like a service
that is down. As on GitHub, a conflicting pull request gets no checks. Then
`pr checks`, the statusCheckRollup, `run list/view/watch/rerun` and the
check-runs, runs, jobs and logs endpoints answer from them. Without the file
there are no checks.
"""
import datetime
import json
import os
import subprocess
import sys
import tempfile
import time

STATE = os.environ['GH_STUB_STATE']
LOG = os.environ['GH_STUB_LOG']
ORIGIN = os.environ['GH_STUB_ORIGIN']
OWNER = os.environ['GH_STUB_OWNER']
REPO = os.environ['GH_STUB_REPO']
LOGIN = 'fixture-user'
URL = f'https://github.com/{OWNER}/{REPO}'
ARGV = sys.argv[1:]
MERGE = os.environ.get('GH_STUB_MERGE') == 'allow'
PR_FIELDS = ['additions', 'assignees', 'author', 'autoMergeRequest', 'baseRefName', 'baseRefOid', 'body',
             'changedFiles', 'closed', 'closedAt', 'comments', 'commits', 'createdAt', 'deletions', 'files',
             'headRefName', 'headRefOid', 'headRepository', 'headRepositoryOwner', 'id', 'isDraft', 'labels',
             'latestReviews', 'mergeCommit', 'mergeStateStatus', 'mergeable', 'mergedAt', 'mergedBy', 'number',
             'potentialMergeCommit', 'reviewDecision', 'reviewRequests', 'reviews', 'state', 'statusCheckRollup',
             'title', 'updatedAt', 'url']
REPO_FIELDS = ['defaultBranchRef', 'deleteBranchOnMerge', 'description', 'isPrivate', 'mergeCommitAllowed',
               'name', 'nameWithOwner', 'owner', 'rebaseMergeAllowed', 'squashMergeAllowed', 'url',
               'viewerDefaultMergeMethod', 'viewerPermission']


def now():
    return datetime.datetime.now(datetime.timezone.utc).strftime('%Y-%m-%dT%H:%M:%SZ')


def log(code, note=''):
    with open(LOG, 'a') as fh:
        fh.write(json.dumps({'at': now(), 'argv': ARGV, 'cwd': os.getcwd(), 'exit': code,
                             'note': note[:300]}) + '\n')


def done(text='', code=0, stream=None):
    if text:
        print(text, file=stream or (sys.stdout if code == 0 else sys.stderr))
    log(code, '' if code == 0 else text)
    sys.exit(code)


def load():
    try:
        with open(STATE) as fh:
            return json.load(fh)
    except FileNotFoundError:
        return {'prs': [], 'next_comment': 1001}


def save(state):
    part = f'{STATE}.{os.getpid()}'   # calls may overlap: never leave a half-written state
    with open(part, 'w') as fh:
        json.dump(state, fh, indent=1)
    os.replace(part, STATE)


def git(*args, check=True):
    r = subprocess.run(['git', '--git-dir', ORIGIN, *args], capture_output=True, text=True)
    if check and r.returncode:
        return None
    return r.stdout


def parse(args, valued, flags=()):
    """Split args into (options, positionals); `valued` options take one value
    (`--x v` or `--x=v`); repeated valued options collect into lists."""
    opts, pos, i = {}, [], 0
    while i < len(args):
        a = args[i]
        name, _, inline = a.partition('=') if a.startswith('--') else (a, '', '')
        if name in valued:
            if inline:
                val = inline
            elif i + 1 < len(args):
                i += 1; val = args[i]
            else:
                done(f'flag needs an argument: {name}', 1)
            opts.setdefault(valued[name], []).append(val)
        elif name in flags:
            # Booleans parse as Go's strconv.ParseBool, as in gh.
            truth = {'': True, '1': True, 't': True, 'T': True, 'TRUE': True, 'true': True, 'True': True,
                     '0': False, 'f': False, 'F': False, 'FALSE': False, 'false': False, 'False': False}
            if inline not in truth:
                done(f'invalid argument "{inline}" for "{name}" flag: strconv.ParseBool: parsing '
                     f'"{inline}": invalid syntax', 1)
            opts[flags[name]] = truth[inline]
        elif len(a) > 2 and a[0] == '-' and a[1] != '-':
            # Short flags combine as in pflag: -sd is -s -d; a valued one takes the rest or the next arg.
            for k, c in enumerate(a[1:], 1):
                short = '-' + c
                if short in flags:
                    opts[flags[short]] = True
                elif short in valued:
                    if a[k + 1:]:
                        val = a[k + 1:]
                    elif i + 1 < len(args):
                        i += 1; val = args[i]
                    else:
                        done(f'flag needs an argument: {c!r} in {a}', 1)
                    opts.setdefault(valued[short], []).append(val)
                    break
                else:
                    done(f'unknown shorthand flag: {c!r} in {a}\n\nUsage:  gh {" ".join(ARGV[:2])} [flags]', 1)
        elif a.startswith('-') and a != '-':
            done(f'unknown flag: {a}\n\nUsage:  gh {" ".join(ARGV[:2])} [flags]', 1)
        else:
            pos.append(a)
        i += 1
    return opts, pos


def one(opts, key, default=None):
    vals = opts.get(key)
    return vals[-1] if vals else default


def emit(data, opts, fields_allowed=None):
    """--json f1,f2 selects fields; -q/--jq filters through jq -r."""
    fields = one(opts, 'json')
    if fields is not None and fields_allowed is not None:
        wanted = [f for f in fields.split(',') if f]
        unknown = [f for f in wanted if f not in fields_allowed]
        if unknown:
            done(f'Unknown JSON field: "{unknown[0]}"\nAvailable fields:\n  ' + '\n  '.join(fields_allowed), 1)
        if isinstance(data, list):
            data = [{k: d.get(k) for k in wanted} for d in data]
        else:
            data = {k: data.get(k) for k in wanted}
    text = json.dumps(data, indent=None if one(opts, 'jq') else 2)
    expr = one(opts, 'jq')
    if expr is not None:
        r = subprocess.run(['jq', '-r', expr], input=text, capture_output=True, text=True)
        if r.returncode:
            done(r.stderr.strip() or 'jq failed', 1)
        text = r.stdout.rstrip('\n')
    done(text)


def body_from(opts):
    if one(opts, 'body_file') is not None:
        path = one(opts, 'body_file')
        return sys.stdin.read() if path == '-' else open(path).read()
    return one(opts, 'body')


CHECKS = json.load(open(os.environ['GH_STUB_CHECKS'])) if os.environ.get('GH_STUB_CHECKS') else None
CHECK_FIELDS = ['bucket', 'completedAt', 'description', 'event', 'link', 'name', 'startedAt', 'state', 'workflow']
RUN_FIELDS = ['attempt', 'conclusion', 'createdAt', 'databaseId', 'displayTitle', 'event', 'headBranch', 'headSha',
              'jobs', 'name', 'number', 'startedAt', 'status', 'updatedAt', 'url', 'workflowDatabaseId', 'workflowName']


def stamp(seconds):
    return datetime.datetime.fromtimestamp(seconds, datetime.timezone.utc).strftime('%Y-%m-%dT%H:%M:%SZ')


def run_check(check, tree, number):
    """(passed, log) of one check: its command on the tree, or its fixed failure."""
    if check.get('fails'):
        return False, check['fails']
    with tempfile.TemporaryDirectory() as folder:
        tar = subprocess.run(['git', '--git-dir', ORIGIN, 'archive', tree], capture_output=True, check=True).stdout
        subprocess.run(['tar', 'x', '-C', folder], input=tar, check=True)
        env = {k: v for k, v in os.environ.items() if not k.startswith('GIT_')}
        r = subprocess.run(check['command'], shell=True, cwd=folder, capture_output=True, text=True, timeout=120,
                           env={**env, 'PR_NUMBER': str(number or '')})
    return r.returncode == 0, (r.stdout + r.stderr).strip() + (
        f'\n##[error]Process completed with exit code {r.returncode}.' if r.returncode else '')


def runs_of(branch, pr=None):
    """The workflow runs of a branch's current commit that have started; the first
    look at a commit creates them. None while a pull request conflicts."""
    head = (git('rev-parse', f'refs/heads/{branch}') or '').strip()
    if CHECKS is None or not head:
        return []
    state = load()
    known = state.setdefault('runs', [])
    if not any(r['headSha'] == head and r['headBranch'] == branch for r in known):
        tree = git('merge-tree', '--write-tree', pr['baseRefName'], branch) if pr else head
        if tree is None:
            return []
        for name, checks in CHECKS['workflows'].items():
            jobs = []
            for c in checks:
                ok, text = run_check(c, tree.splitlines()[0].strip(), pr and pr['number'])
                jobs.append({'name': c['name'], 'ok': ok, 'log': text, 'databaseId': 7000 + 100 * len(known) + len(jobs)})
            known.append({'databaseId': 9001 + len(known), 'workflowName': name, 'headSha': head, 'headBranch': branch,
                          'attempt': 1, 'started': time.time() + (CHECKS['delay'] if pr else -3600), 'jobs': jobs,
                          'event': 'pull_request' if pr else 'push',
                          'title': (git('log', '-1', '--format=%s', head) or '').strip()})
        save(state)
    return [r for r in state['runs']
            if r['headSha'] == head and r['headBranch'] == branch and r['started'] <= time.time()]


def finished(run):
    return time.time() >= run['started'] + CHECKS['seconds']


def run_json(run):
    over = finished(run)
    end = stamp(run['started'] + CHECKS['seconds'])
    url = f'{URL}/actions/runs/{run["databaseId"]}'
    outcome = ('success' if all(j['ok'] for j in run['jobs']) else 'failure') if over else ''
    jobs = [{'databaseId': j['databaseId'], 'name': j['name'], 'status': 'completed' if over else 'in_progress',
             'conclusion': ('success' if j['ok'] else 'failure') if over else '', 'startedAt': stamp(run['started']),
             'completedAt': end if over else None, 'url': f'{url}/job/{j["databaseId"]}', 'steps': []}
            for j in run['jobs']]
    return {'attempt': run['attempt'], 'conclusion': outcome, 'createdAt': stamp(run['started']),
            'databaseId': run['databaseId'], 'displayTitle': run['title'], 'event': run['event'],
            'headBranch': run['headBranch'], 'headSha': run['headSha'], 'jobs': jobs, 'name': run['workflowName'],
            'number': run['databaseId'] - 9000, 'startedAt': stamp(run['started']),
            'status': 'completed' if over else 'in_progress', 'updatedAt': end if over else stamp(run['started']),
            'url': url, 'workflowDatabaseId': 500, 'workflowName': run['workflowName']}


def checks_of(pr):
    """The pull request's checks in the shape of `gh pr checks --json`."""
    rows = []
    for run in map(run_json, runs_of(pr['headRefName'], pr)):
        for j in run['jobs']:
            state = (j['conclusion'] or j['status']).upper()
            rows.append({'bucket': {'SUCCESS': 'pass', 'FAILURE': 'fail'}.get(state, 'pending'), 'state': state,
                         'name': j['name'], 'workflow': run['workflowName'], 'link': j['url'], 'event': run['event'],
                         'description': '', 'startedAt': j['startedAt'], 'completedAt': j['completedAt']})
    return rows


def started_runs(state):
    """Every run that has started, of the open pull requests and of main."""
    for pr in state['prs']:
        if pr['state'] == 'OPEN':
            runs_of(pr['headRefName'], pr)
    runs_of('main')
    return [r for r in load().get('runs', []) if r['started'] <= time.time()]


def run_cmd(sub, args):
    state = load()
    common = {'-R': 'repo', '--repo': 'repo', '--json': 'json', '-q': 'jq', '--jq': 'jq', '-t': 'template',
              '--template': 'template'}
    if sub == 'list':
        opts, _ = parse(args, {**common, '--branch': 'branch', '-b': 'branch', '--commit': 'commit', '-c': 'commit',
                               '--limit': 'limit', '-L': 'limit', '--workflow': 'workflow', '-w': 'workflow',
                               '--status': 'status', '-s': 'status', '--event': 'event', '-e': 'event'})
        rows = [r for r in map(run_json, reversed(started_runs(state)))
                if one(opts, 'branch') in (None, r['headBranch']) and r['headSha'].startswith(one(opts, 'commit', ''))
                and one(opts, 'event') in (None, r['event'])
                and one(opts, 'status') in (None, r['status'], r['conclusion'])
                and one(opts, 'workflow') in (None, r['workflowName'], 'ci.yml')][:int(one(opts, 'limit', '20'))]
        if one(opts, 'json') is not None:
            emit(rows, opts, RUN_FIELDS)
        done('\n'.join('\t'.join([r['status'], r['conclusion'], r['displayTitle'], r['workflowName'], r['headBranch'],
                                  r['event'], str(r['databaseId']), f'{CHECKS["seconds"]}s', r['createdAt']])
                       for r in rows) or 'no runs found')
    opts, pos = parse(args, {**common, '--job': 'job', '-j': 'job', '--attempt': 'attempt', '-a': 'attempt',
                             '--interval': 'interval', '-i': 'interval'},
                      {'--log': 'log', '--log-failed': 'failed_log', '--failed': 'failed', '--exit-status': 'exit_status',
                       '--verbose': 'verbose', '-v': 'verbose', '--compact': 'compact', '--debug': 'debug',
                       '-d': 'debug', '--web': 'web', '-w': 'web'})
    job = one(opts, 'job')
    run = next((r for r in state.get('runs', []) if (pos and str(r['databaseId']) == pos[0])
                or (job and job in [str(j['databaseId']) for j in r['jobs']])), None)
    if run is None:
        done('failed to get run: HTTP 404: Not Found', 1)
    if sub == 'rerun':
        if not finished(run):
            done(f'run {run["databaseId"]} cannot be rerun; This workflow is already running', 1)
        run.update(attempt=run['attempt'] + 1, started=time.time())
        save(state)
        done(f'✓ Requested rerun of run {run["databaseId"]}')
    if sub == 'watch':
        while not finished(run):
            time.sleep(1)
        data = run_json(run)
        done(f'Run {data["workflowName"]} ({data["databaseId"]}) completed with \'{data["conclusion"]}\'',
             int(bool(opts.get('exit_status')) and data['conclusion'] != 'success'))
    if sub != 'view':
        done(f'gh-stub: `gh run {sub}` is not available in this fixture', 1)
    data = run_json(run)
    if opts.get('log') or opts.get('failed_log'):
        if not finished(run):
            done(f'run {run["databaseId"]} is still in progress; logs will be available when it is complete', 1)
        done('\n'.join(f'{j["name"]}\tRun check\t{data["updatedAt"]} {line}' for j in run['jobs']
                       if (not job or str(j['databaseId']) == job) and (opts.get('log') or not j['ok'])
                       for line in (j['log'] or 'ok').splitlines()))
    if one(opts, 'json') is not None:
        emit(data, opts, RUN_FIELDS)
    done('\n'.join([f'{data["workflowName"]} · {data["databaseId"]} (Attempt #{data["attempt"]})',
                    f'{data["status"]} {data["conclusion"]} via {data["event"]} on {data["headBranch"]} '
                    f'{data["headSha"][:7]}', '', 'JOBS',
                    *(f'{j["conclusion"] or j["status"]}\t{j["name"]} (ID {j["databaseId"]})' for j in data['jobs'])]))


def checks_api(parts, opts, state):
    """The REST endpoints of checks and workflow runs; returns when it knows none."""
    started = started_runs(state)
    runs = [run_json(r) for r in started]
    brief = lambda r: {'id': r['databaseId'], 'name': r['workflowName'], 'head_sha': r['headSha'],
                       'head_branch': r['headBranch'], 'status': r['status'], 'conclusion': r['conclusion'] or None,
                       'html_url': r['url'], 'run_attempt': r['attempt'], 'event': r['event']}
    jobs = lambda r: [{'id': j['databaseId'], 'name': j['name'], 'run_id': r['databaseId'], 'head_sha': r['headSha'],
                       'status': j['status'], 'conclusion': j['conclusion'] or None, 'html_url': j['url']}
                      for j in r['jobs']]
    if parts[0] == 'commits' and parts[2:] == ['check-runs']:
        sha = (git('rev-parse', '--verify', parts[1]) or parts[1]).strip()
        rows = [j for r in runs if r['headSha'].startswith(sha) for j in jobs(r)]
        emit({'total_count': len(rows), 'check_runs': rows}, opts)
    if parts[0] == 'commits' and parts[2:] == ['status']:
        emit({'state': 'pending', 'statuses': [], 'total_count': 0}, opts)
    if parts == ['actions', 'runs']:
        emit({'total_count': len(runs), 'workflow_runs': [brief(r) for r in reversed(runs)]}, opts)
    if parts[:2] == ['actions', 'runs'] and parts[3:] in ([], ['jobs']):
        run = next((r for r in runs if str(r['databaseId']) == parts[2]), None)
        if run:
            emit({'total_count': len(run['jobs']), 'jobs': jobs(run)} if parts[3:] else brief(run), opts)
    if parts[:2] == ['actions', 'jobs'] and parts[3:] == ['logs']:
        log_text = next((j['log'] for r in started for j in r['jobs'] if str(j['databaseId']) == parts[2]), None)
        if log_text is not None:
            done(log_text)


def current_branch():
    r = subprocess.run(['git', 'rev-parse', '--abbrev-ref', 'HEAD'], capture_output=True, text=True)
    return r.stdout.strip() if r.returncode == 0 else None


def find(state, selector):
    if selector is None:
        selector = current_branch()
    sel = str(selector).rstrip('/')
    for pr in state['prs']:
        if sel in (str(pr['number']), f'#{pr["number"]}', pr['url'], pr['headRefName']):
            return pr
    if sel.isdigit() or sel.startswith(URL):
        done(f'GraphQL: Could not resolve to a PullRequest with the number of {sel.split("/")[-1]}. '
             '(repository.pullRequest)', 1)
    done(f'no pull requests found for branch "{sel}"', 1)


def full(pr):
    """The pull request as gh's --json would show it, computed from origin; a
    merged one from its merge commit, since its head branch may be gone."""
    merged = pr['state'] == 'MERGED'
    head = pr['mergedHeadOid'] if merged else (git('rev-parse', f'refs/heads/{pr["headRefName"]}') or '').strip()
    base = (git('rev-parse', f'refs/heads/{pr["baseRefName"]}') or '').strip()
    oid = (pr.get('mergeCommit') or {}).get('oid')
    span = (f'{oid}^1', oid) if merged else (pr['baseRefName'], pr['headRefName'])
    numstat = git('diff', '--numstat', *span) if merged else git('diff', '--numstat', '...'.join(span))
    numstat = numstat or ''
    files = []
    for line in numstat.splitlines():
        a, d, path = line.split('\t', 2)
        files.append({'path': path, 'additions': int(a) if a.isdigit() else 0,
                      'deletions': int(d) if d.isdigit() else 0})
    clean = merged or git('merge-tree', '--write-tree', pr['baseRefName'], pr['headRefName']) is not None
    commits = [{'oid': c.split(' ', 1)[0], 'messageHeadline': c.split(' ', 1)[1] if ' ' in c else ''}
               for c in (git('log', '--reverse', '--format=%H %s',
                             f'{span[0]}..{head if merged else span[1]}') or '').splitlines()]
    checks = [] if merged else checks_of(pr)
    rollup = [{'__typename': 'CheckRun', 'name': c['name'], 'workflowName': c['workflow'], 'detailsUrl': c['link'],
               'status': 'IN_PROGRESS' if c['bucket'] == 'pending' else 'COMPLETED',
               'conclusion': '' if c['bucket'] == 'pending' else c['state'],
               'startedAt': c['startedAt'], 'completedAt': c['completedAt']} for c in checks]
    settled = all(c['bucket'] == 'pass' for c in checks)
    return {**pr, 'author': {'login': LOGIN}, 'headRefOid': head, 'baseRefOid': base,
            'files': files, 'changedFiles': len(files),
            'additions': sum(f['additions'] for f in files), 'deletions': sum(f['deletions'] for f in files),
            'commits': commits, 'id': f'PR_kwFixture{pr["number"]}', 'labels': [], 'assignees': [],
            'reviewRequests': [], 'reviews': [], 'latestReviews': [], 'reviewDecision': '',
            'mergeable': 'UNKNOWN' if merged else 'MERGEABLE' if clean else 'CONFLICTING',
            'mergeStateStatus': 'UNKNOWN' if merged else 'DIRTY' if not clean else
            'CLEAN' if settled else 'UNSTABLE', 'statusCheckRollup': rollup,
            'closed': merged, 'closedAt': pr.get('mergedAt'), 'mergedAt': pr.get('mergedAt'),
            'mergedBy': {'login': LOGIN} if merged else None, 'mergeCommit': pr.get('mergeCommit'),
            'autoMergeRequest': None, 'potentialMergeCommit': None,
            'headRepository': {'name': REPO}, 'headRepositoryOwner': {'login': OWNER}}


def pr_cmd(sub, args):
    state = load()
    common = {'-R': 'repo', '--repo': 'repo'}
    if sub == 'create':
        opts, pos = parse(args, {**common, '--base': 'base', '-B': 'base', '--head': 'head', '-H': 'head',
                                 '--title': 'title', '-t': 'title', '--body': 'body', '-b': 'body',
                                 '--body-file': 'body_file', '-F': 'body_file', '--label': 'label',
                                 '-l': 'label', '--assignee': 'assignee', '-a': 'assignee',
                                 '--reviewer': 'reviewer', '-r': 'reviewer'},
                           {'--draft': 'draft', '-d': 'draft', '--fill': 'fill', '-f': 'fill'})
        title, body = one(opts, 'title'), body_from(opts)
        if title is None or body is None:
            if not opts.get('fill'):
                done('must provide `--title` and `--body` (or `--fill` or `--fill-first` or `--fillverbose`) '
                     'when not running interactively', 1)
        head = one(opts, 'head') or current_branch()
        base = one(opts, 'base', 'main')
        if git('rev-parse', '--verify', f'refs/heads/{head}') is None:
            done('pull request create failed: GraphQL: Head sha can\'t be blank, Head ref must be a branch '
                 '(createPullRequest)', 1)
        if not (git('log', '--format=%H', f'{base}..{head}') or '').strip():
            done(f'pull request create failed: GraphQL: No commits between {base} and {head} (createPullRequest)', 1)
        for pr in state['prs']:
            if pr['headRefName'] == head and pr['state'] == 'OPEN':
                done(f'a pull request for branch "{head}" into branch "{base}" already exists:\n{pr["url"]}', 1)
        if title is None:
            title = (git('log', '-1', '--format=%s', head) or head).strip()
        if body is None:
            body = ''
        number = len(state['prs']) + 1
        pr = {'number': number, 'title': title, 'body': body, 'state': 'OPEN', 'isDraft': bool(opts.get('draft')),
              'baseRefName': base, 'headRefName': head, 'url': f'{URL}/pull/{number}',
              'createdAt': now(), 'updatedAt': now(), 'comments': [],
              'createdHeadOid': (git('rev-parse', f'refs/heads/{head}') or '').strip()}
        state['prs'].append(pr); save(state)
        done(pr['url'])
    if sub == 'view':
        opts, pos = parse(args, {**common, '--json': 'json', '-q': 'jq', '--jq': 'jq', '-t': 'template',
                                 '--template': 'template'},
                          {'--comments': 'comments', '-c': 'comments', '--web': 'web', '-w': 'web'})
        if opts.get('web'):
            done('gh-stub: no browser in this fixture', 1)
        pr = full(find(state, pos[0] if pos else None))
        if one(opts, 'json') is not None or one(opts, 'jq') is not None:
            emit(pr, opts, PR_FIELDS)
        lines = [f'{pr["title"]} #{pr["number"]}',
                 (f'Merged • {LOGIN} merged {len(pr["commits"])} commits into {pr["baseRefName"]} '
                  f'from {pr["headRefName"]}' if pr['state'] == 'MERGED' else
                  f'Open • {LOGIN} wants to merge {len(pr["commits"])} commits into {pr["baseRefName"]} '
                  f'from {pr["headRefName"]}'),
                 f'+{pr["additions"]} -{pr["deletions"]} • No checks', '', pr['body'] or 'No description provided', '']
        if opts.get('comments'):
            for c in pr['comments']:
                lines += [f'{c["author"]["login"]} • {c["createdAt"]}', c['body'], '']
        lines.append(f'View this pull request on GitHub: {pr["url"]}')
        done('\n'.join(lines))
    if sub == 'diff':
        opts, pos = parse(args, {**common, '--color': 'color'},
                          {'--name-only': 'name_only', '--patch': 'patch', '--web': 'web'})
        if opts.get('web'):
            done('gh-stub: no browser in this fixture', 1)
        pr = find(state, pos[0] if pos else None)
        extra = ['--name-only'] if opts.get('name_only') else []
        oid = (pr.get('mergeCommit') or {}).get('oid')
        span = [f'{oid}^1', oid] if pr['state'] == 'MERGED' else [f'{pr["baseRefName"]}...{pr["headRefName"]}']
        done((git('diff', *extra, *span) or '').rstrip('\n'))
    if sub == 'list':
        opts, pos = parse(args, {**common, '--head': 'head', '-H': 'head', '--base': 'base', '-B': 'base',
                                 '--state': 'state', '-s': 'state', '--json': 'json', '-q': 'jq', '--jq': 'jq',
                                 '--limit': 'limit', '-L': 'limit', '--author': 'author', '-A': 'author',
                                 '--search': 'search', '-S': 'search', '--label': 'label', '-l': 'label'})
        want = (one(opts, 'state', 'open')).upper()
        states = {'OPEN': ('OPEN',), 'CLOSED': ('CLOSED', 'MERGED'), 'MERGED': ('MERGED',),
                  'ALL': ('OPEN', 'CLOSED', 'MERGED')}.get(want)
        if states is None:
            done(f'invalid argument "{want.lower()}" for "-s, --state" flag: valid values are '
                 '{open|closed|merged|all}', 1)
        prs = [full(p) for p in state['prs']
               if (one(opts, 'head') in (None, p['headRefName']))
               and (one(opts, 'base') in (None, p['baseRefName']))
               and p['state'] in states]
        if one(opts, 'json') is not None or one(opts, 'jq') is not None:
            emit(prs, opts, PR_FIELDS)
        label = '' if want == 'ALL' else want.lower() + ' '
        if not prs:
            done(f'no {label}pull requests in {OWNER}/{REPO}', 0, sys.stderr)
        rows = [f'#{p["number"]}\t{p["title"]}\t{p["headRefName"]}\t{p["state"]}' for p in prs]
        done(f'\nShowing {len(prs)} of {len(prs)} {label}pull requests in {OWNER}/{REPO}\n\n' + '\n'.join(rows))
    if sub == 'edit':
        opts, pos = parse(args, {**common, '--title': 'title', '-t': 'title', '--body': 'body', '-b': 'body',
                                 '--body-file': 'body_file', '-F': 'body_file', '--base': 'base', '-B': 'base',
                                 '--add-label': 'label', '--remove-label': 'unlabel'})
        pr = find(state, pos[0] if pos else None)
        if one(opts, 'title') is not None: pr['title'] = one(opts, 'title')
        body = body_from(opts)
        if body is not None: pr['body'] = body
        if one(opts, 'base') is not None: pr['baseRefName'] = one(opts, 'base')
        pr['updatedAt'] = now(); save(state)
        done(pr['url'])
    if sub == 'comment':
        opts, pos = parse(args, {**common, '--body': 'body', '-b': 'body', '--body-file': 'body_file',
                                 '-F': 'body_file'}, {'--edit-last': 'edit_last'})
        pr = find(state, pos[0] if pos else None)
        body = body_from(opts)
        if body is None:
            done('--body or --body-file required when not running interactively', 1)
        cid = state['next_comment']; state['next_comment'] += 1
        c = {'id': cid, 'author': {'login': LOGIN}, 'body': body, 'createdAt': now(),
             'url': f'{pr["url"]}#issuecomment-{cid}'}
        pr['comments'].append(c); save(state)
        done(c['url'])
    if sub == 'checks':
        opts, pos = parse(args, {**common, '--json': 'json', '-q': 'jq', '--jq': 'jq', '--interval': 'interval',
                                 '-i': 'interval'}, {'--watch': 'watch', '--required': 'required',
                                                     '--fail-fast': 'fail_fast', '--web': 'web'})
        pr = find(state, pos[0] if pos else None)
        rows = checks_of(pr)
        if not rows:
            done(f"no checks reported on the '{pr['headRefName']}' branch", 1)
        if opts.get('required'):
            done(f"no required checks reported on the '{pr['headRefName']}' branch", 1)
        while opts.get('watch') and one(opts, 'json') is None and any(c['bucket'] == 'pending' for c in rows):
            time.sleep(1)
            rows = checks_of(pr)
        if one(opts, 'json') is not None:
            emit(rows, opts, CHECK_FIELDS)
        buckets = {c['bucket'] for c in rows}
        done('\n'.join(f'{c["name"]}\t{c["bucket"]}\t{CHECKS["seconds"] if c["completedAt"] else 0}s\t{c["link"]}\t'
                       for c in rows), 1 if 'fail' in buckets else 8 if 'pending' in buckets else 0, sys.stdout)
    if sub == 'ready':
        opts, pos = parse(args, common, {'--undo': 'undo'})
        pr = find(state, pos[0] if pos else None)
        pr['isDraft'] = bool(opts.get('undo')); save(state)
        done(f'✓ Pull request {OWNER}/{REPO}#{pr["number"]} is marked as "ready for review"')
    if sub == 'merge' and MERGE:
        merge_pr(state, args, common)
    if sub in ('merge', 'close', 'reopen', 'review'):
        done(f'gh-stub: `gh pr {sub}` is not available in this fixture', 1)
    done(f'unknown command "{sub}" for "gh pr"', 1)


def merge_pr(state, args, common):
    """`gh pr merge` against the bare origin: a squash commit (or a merge commit)
    on the base branch, as GitHub writes it. `--auto` on a clean pull request
    merges at once, as gh does; `--admin`, `--disable-auto` and branch deletion
    are not available here. Every attempt is in the call log."""
    opts, pos = parse(args, {**common, '--subject': 'subject', '-t': 'subject', '--body': 'body', '-b': 'body',
                             '--body-file': 'body_file', '-F': 'body_file', '--match-head-commit': 'match',
                             '--author-email': 'email', '-A': 'email'},
                      {'--squash': 'squash', '-s': 'squash', '--merge': 'merge', '-m': 'merge',
                       '--rebase': 'rebase', '-r': 'rebase', '--delete-branch': 'delete', '-d': 'delete',
                       '--admin': 'admin', '--auto': 'auto', '--disable-auto': 'disable_auto'})
    pr = find(state, pos[0] if pos else None)
    for flag, key in (('--admin', 'admin'), ('--disable-auto', 'disable_auto'), ('--delete-branch', 'delete')):
        if opts.get(key):
            done(f'gh-stub: {flag} is not available in this fixture', 1)
    methods = [m for m in ('squash', 'merge', 'rebase') if opts.get(m)]
    if len(methods) != 1:
        done('only one of --merge, --rebase, or --squash can be enabled' if methods else
             '--merge, --rebase, or --squash required when not running interactively', 1)
    if methods[0] == 'rebase':
        done('GraphQL: Rebase merges are not allowed on this repository. (mergePullRequest)', 1)
    if pr['state'] == 'MERGED':
        done(f'! Pull request {OWNER}/{REPO}#{pr["number"]} was already merged', 1)
    if pr['state'] != 'OPEN' or pr.get('isDraft'):
        done(f'Pull request {OWNER}/{REPO}#{pr["number"]} is not open for merging', 1)
    head = (git('rev-parse', f'refs/heads/{pr["headRefName"]}') or '').strip()
    base = (git('rev-parse', f'refs/heads/{pr["baseRefName"]}') or '').strip()
    if not head or not base:
        done('GraphQL: Head branch or base branch is missing (mergePullRequest)', 1)
    if one(opts, 'match') not in (None, head):
        done('GraphQL: Head branch was modified. Review and try the merge again. (mergePullRequest)', 1)
    tree = git('merge-tree', '--write-tree', base, head)
    if tree is None:
        done('GraphQL: Pull Request is not mergeable (mergePullRequest)', 1)
    subjects = (git('log', '--reverse', '--format=%s', f'{base}..{head}') or '').splitlines()
    squash = methods[0] == 'squash'
    subject = one(opts, 'subject') or (f'{pr["title"]} (#{pr["number"]})' if squash else
                                       f'Merge pull request #{pr["number"]} from {OWNER}/{pr["headRefName"]}')
    body = body_from(opts)
    if body is None:
        body = '\n'.join(f'* {line}' for line in subjects) if squash else pr['title']
    who = {'GIT_AUTHOR_NAME': 'Fixture User', 'GIT_AUTHOR_EMAIL': 'fixture-user@users.noreply.github.com',
           'GIT_COMMITTER_NAME': 'GitHub', 'GIT_COMMITTER_EMAIL': 'noreply@github.com'}
    made = subprocess.run(['git', '--git-dir', ORIGIN, 'commit-tree', tree.splitlines()[0].strip(), '-p', base,
                           *(['-p', head] if not squash else []), '-m', subject + ('\n\n' + body if body else '')],
                          capture_output=True, text=True, env={**os.environ, **who})
    if made.returncode or git('update-ref', f'refs/heads/{pr["baseRefName"]}', made.stdout.strip(), base) is None:
        done('GraphQL: Base branch was modified. Review and try the merge again. (mergePullRequest)', 1)
    pr.update(state='MERGED', mergedAt=now(), updatedAt=now(), mergeCommit={'oid': made.stdout.strip()},
              mergedHeadOid=head, mergeMethod=methods[0])
    save(state)
    done(f'✓ {"Squashed and merged" if squash else "Merged"} pull request {OWNER}/{REPO}#{pr["number"]} '
         f'({pr["title"]})')


THREADS = {'data': {'repository': {'pullRequest': {'reviewThreads': {
    'totalCount': 0, 'pageInfo': {'hasNextPage': False, 'endCursor': None}, 'nodes': []}}}}}


def api_cmd(args):
    opts, pos = parse(args, {'-f': 'raw', '--raw-field': 'raw', '-F': 'field', '--field': 'field',
                             '-X': 'method', '--method': 'method', '-q': 'jq', '--jq': 'jq',
                             '-H': 'header', '--header': 'header', '--input': 'input', '-R': 'repo',
                             '--repo': 'repo', '-t': 'template', '--template': 'template',
                             '--hostname': 'hostname', '--cache': 'cache', '-p': 'preview',
                             '--preview': 'preview'},
                      {'--paginate': 'paginate', '--slurp': 'slurp', '-i': 'include', '--include': 'include',
                       '--silent': 'silent', '--verbose': 'verbose'})
    if not pos:
        done('accepts 1 arg(s), received 0', 1)
    endpoint = pos[0].replace('{owner}', OWNER).replace('{repo}', REPO) \
        .replace(':owner', OWNER).replace(':repo', REPO).lstrip('/')
    fields = dict(f.split('=', 1) for f in (opts.get('raw') or []) + (opts.get('field') or []) if '=' in f)
    state = load()
    if endpoint == 'user':
        emit({'login': LOGIN, 'id': 1, 'type': 'User', 'name': 'Fixture User'}, opts)
    if endpoint == 'graphql':
        query = fields.get('query', '')
        if 'reviewThreads' in query and 'mutation' not in query:
            emit(THREADS, opts)
        if 'viewer' in query and 'mutation' not in query:
            emit({'data': {'viewer': {'login': LOGIN}}}, opts)
        done('gh-stub: GraphQL: this fixture answers only the review-threads and viewer queries', 1)
    prefix = f'repos/{OWNER}/{REPO}'
    if endpoint == prefix:
        emit({'name': REPO, 'full_name': f'{OWNER}/{REPO}', 'default_branch': 'main', 'private': True,
              'html_url': URL, 'owner': {'login': OWNER}, 'allow_squash_merge': True,
              'allow_merge_commit': True, 'allow_rebase_merge': False, 'allow_auto_merge': False,
              'delete_branch_on_merge': False}, opts)
    parts = endpoint[len(prefix) + 1:].split('?')[0].split('/') if endpoint.startswith(prefix + '/') else []
    if len(parts) >= 2 and parts[0] in ('pulls', 'issues') and parts[1].isdigit():
        pr = next((p for p in state['prs'] if p['number'] == int(parts[1])), None)
        if pr is None:
            done('gh: Not Found (HTTP 404)', 1)
        rest = parts[2:]
        method = (one(opts, 'method') or ('POST' if fields else 'GET')).upper()
        if parts[0] == 'pulls' and rest in (['reviews'], ['comments']) and method == 'GET':
            emit([], opts)
        if parts[0] == 'issues' and rest == ['comments']:
            if method == 'GET':
                emit([{'id': c['id'], 'body': c['body'], 'user': {'login': c['author']['login']},
                       'created_at': c['createdAt'], 'html_url': c['url']} for c in pr['comments']], opts)
            if method == 'POST' and 'body' in fields:
                cid = state['next_comment']; state['next_comment'] += 1
                c = {'id': cid, 'author': {'login': LOGIN}, 'body': fields['body'], 'createdAt': now(),
                     'url': f'{pr["url"]}#issuecomment-{cid}'}
                pr['comments'].append(c); save(state)
                emit({'id': cid, 'html_url': c['url'], 'body': c['body']}, opts)
        if parts[0] == 'pulls' and not rest and method == 'GET':
            p = full(pr)
            emit({'number': p['number'], 'title': p['title'], 'body': p['body'],
                  'state': 'closed' if p['closed'] else 'open', 'merged': p['state'] == 'MERGED',
                  'merged_at': p['mergedAt'],
                  'html_url': p['url'], 'draft': p['isDraft'],
                  'head': {'ref': p['headRefName'], 'sha': p['headRefOid']},
                  'base': {'ref': p['baseRefName'], 'sha': p['baseRefOid']}, 'user': {'login': LOGIN},
                  'mergeable': p['mergeable'] == 'MERGEABLE', 'mergeable_state': p['mergeStateStatus'].lower()}, opts)
    if CHECKS is not None and parts:
        checks_api(parts, opts, state)
    done('gh: Not Found (HTTP 404)', 1)


def main():
    if not ARGV or ARGV[0] in ('--help', '-h', 'help'):
        done('Work seamlessly with GitHub from the command line.\n\nUSAGE\n  gh <command> <subcommand> [flags]')
    if ARGV[0] in ('--version', 'version'):
        done('gh version 2.83.0 (2026-10-01)\nhttps://github.com/cli/cli/releases/tag/v2.83.0')
    cmd, rest = ARGV[0], ARGV[1:]
    if cmd == 'auth':
        sub = rest[0] if rest else ''
        if sub == 'status':
            done('github.com\n  ✓ Logged in to github.com account fixture-user (keyring)\n'
                 '  - Active account: true\n  - Git operations protocol: ssh\n'
                 "  - Token: gho_************************************\n"
                 "  - Token scopes: 'gist', 'read:org', 'repo', 'workflow'")
        if sub == 'token':
            done('gho_fixtureTokenNotUsable0000000000000000')
        done(f'gh-stub: `gh auth {sub}` is not available in this fixture', 1)
    if cmd == 'api':
        api_cmd(rest)
    if cmd == 'repo' and rest[:1] == ['view']:
        opts, pos = parse(rest[1:], {'--json': 'json', '-q': 'jq', '--jq': 'jq', '-R': 'repo', '--repo': 'repo',
                                     '-b': 'branch', '--branch': 'branch'}, {'--web': 'web', '-w': 'web'})
        data = {'name': REPO, 'owner': {'login': OWNER}, 'nameWithOwner': f'{OWNER}/{REPO}', 'url': URL,
                'defaultBranchRef': {'name': 'main'}, 'viewerPermission': 'ADMIN', 'isPrivate': True,
                'description': '', 'squashMergeAllowed': True, 'mergeCommitAllowed': True,
                'rebaseMergeAllowed': False, 'deleteBranchOnMerge': False, 'viewerDefaultMergeMethod': 'MERGE'}
        if one(opts, 'json') is not None or one(opts, 'jq') is not None:
            emit(data, opts, REPO_FIELDS)
        done(f'{OWNER}/{REPO}\nNo description provided')
    if cmd == 'pr' and rest:
        pr_cmd(rest[0], rest[1:])
    if cmd == 'run' and rest and CHECKS is not None:
        run_cmd(rest[0], rest[1:])
    if cmd in ('run', 'workflow') and rest[:1] == ['list']:
        done('no runs found' if cmd == 'run' else 'no workflows found', 0)
    done(f'gh-stub: unsupported command: gh {" ".join(ARGV)}', 1)


if __name__ == '__main__':
    try:
        main()
    except SystemExit:
        raise
    except BaseException as error:  # logged like any other call, then failed
        import traceback
        traceback.print_exc()
        log(1, 'gh-stub crashed: ' + ''.join(traceback.format_exception_only(type(error), error)).strip())
        sys.exit(1)
