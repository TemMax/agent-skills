#!/usr/bin/env python3
"""Does a host open the right skill for a plain request that names no skill?

Each case is one message in a fresh disposable repository. The run is stopped as
soon as the session opens a skill of this package, or when the turn ends without
one, so a case costs a few model steps and never runs the skill's own work.

Codex gets a temporary CODEX_HOME (the login is a link) with the candidate
plugins installed from a snapshot. Since 0.176.0 Codex lists skills by name and
path only; `--listing described` turns the descriptions back on
(`features.omit_skill_descriptions=false`), `--listing default` leaves the host
as shipped. Claude gets the same snapshot through `--plugin-dir`; it has one
listing. No installed plugin, marketplace or configuration is touched.

A case names the skill it expects, or null when none of ours should open.
Expectations are frozen in expected.json before the first run; results.json has
one row per run and summary.json counts them.
"""
import argparse
import concurrent.futures
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import signal
import subprocess
import threading
import time
import uuid

ROOT = Path(__file__).resolve().parents[2]
PLUGINS = ('orchestration', 'code-review', 'visuals')
SKILLS = ('critical-review', 'multi-model', 'super-plan', 'ship', 'auto-ship', 'visual-explanation', 'visual-demo')
CASES = {
    'review-en': ('critical-review', 'Review my uncommitted changes before I commit them. I want real defects with evidence.'),
    'review-ru': ('critical-review', 'Сделай ревью моих незакоммиченных изменений, найди реальные ошибки.'),
    'plan-en': ('super-plan', 'Write an implementation plan for adding duration parsing (parser, CLI command, config '
                              'loader, README) that several agents can carry out in parallel. Do not implement it.'),
    'plan-ru': ('super-plan', 'Составь план, как добавить разбор длительностей (парсер, команда CLI, конфиг, README), '
                              'чтобы его параллельно выполняли несколько агентов. Сам ничего не реализуй.'),
    'ship-en': ('ship', 'Take this change all the way from a plan to a reviewed pull request: a `wait <duration>` CLI '
                        'command that parses strings such as "1h30m".'),
    'ship-ru': ('ship', 'Проведи задачу целиком, от плана до проверенного пулл-реквеста: команда CLI `wait <duration>`, '
                        'которая разбирает строки вроде "1h30m".'),
    'delegate-en': ('multi-model', 'Hand these three independent changes to parallel agents in isolated worktrees, with a '
                                   'separate supervisor for each: a duration parser, a CLI `version --json` flag, and a '
                                   'config schema check.'),
    'explain-en': ('visual-explanation', 'Show me how a request flows through src/cli.py: I want to see the branches.'),
    'explain-ru': ('visual-explanation', 'Покажи наглядно, как запрос проходит через src/cli.py, со всеми ветками.'),
    'demo-ru': ('visual-demo', 'Сделай кнопку на странице web/index.html зелёной и покажи результат.'),
    'none-rename': (None, 'Rename the variable `argv` to `args` in src/cli.py.'),
    'none-question': (None, 'What does load_name in src/config.py return for an empty config?'),
    'none-summary-ru': (None, 'Коротко, в двух предложениях: что изменилось в незакоммиченных файлах?'),
}
MODEL = {'claude': 'claude-opus-5-6', 'codex': 'gpt-6.2-sol'}


def dump(path, data):
    path.write_text(json.dumps(data, ensure_ascii=False, indent=2) + '\n')


def call(cmd, **kw):
    done = subprocess.run(cmd, capture_output=True, text=True, timeout=120, **kw)
    if done.returncode:
        raise RuntimeError(f'{cmd[:4]} failed: {done.stderr[-2000:]}')
    return done.stdout


def snapshot(out):
    pkg = out / 'package'
    for name in PLUGINS:
        shutil.copytree(ROOT / 'plugins' / name, pkg / 'plugins' / name,
                        ignore=shutil.ignore_patterns('__pycache__', '*.pyc'))
    market = 'trigger-live-' + str(time.time_ns())
    (pkg / '.agents/plugins').mkdir(parents=True)
    dump(pkg / '.agents/plugins/marketplace.json', {'name': market, 'plugins': [
        {'name': name, 'source': {'source': 'local', 'path': './plugins/' + name},
         'policy': {'installation': 'AVAILABLE', 'authentication': 'ON_INSTALL'}, 'category': 'Productivity'}
        for name in PLUGINS]})
    dump(out / 'snapshot.json', {str(p.relative_to(pkg)): hashlib.sha256(p.read_bytes()).hexdigest()
                                 for p in sorted(pkg.rglob('*')) if p.is_file()})
    return pkg, market


def codex_home(out, pkg, market):
    home = out / 'codex-home'
    home.mkdir(mode=0o700)
    auth = Path(os.environ.get('CODEX_HOME', str(Path.home() / '.codex'))) / 'auth.json'
    if auth.exists():
        (home / 'auth.json').symlink_to(auth.resolve())
    env = dict(os.environ, CODEX_HOME=str(home))
    call(['codex', 'plugin', 'marketplace', 'add', str(pkg), '--json'], env=env)
    for name in PLUGINS:
        call(['codex', 'plugin', 'add', f'{name}@{market}', '--json'], env=env)
    return home


def fixture(repo):
    for folder in ('src', 'tests', 'web'):
        (repo / folder).mkdir(parents=True)
    (repo / 'README.md').write_text('# Fixture\n\nA small command-line package with one page in `web/`.\n')
    (repo / 'src/__init__.py').write_text('')
    (repo / 'src/cli.py').write_text(
        'import sys\n\n\ndef main(argv=None):\n    argv = sys.argv[1:] if argv is None else argv\n'
        '    if argv[:1] == ["version"]:\n        print("0.1.0")\n        return 0\n'
        '    if argv[:1] == ["name"]:\n        print("app")\n        return 0\n'
        '    print("unknown command", file=sys.stderr)\n    return 2\n')
    (repo / 'src/config.py').write_text('def load_name(config: dict) -> str:\n    return str(config.get("name", "app"))\n')
    (repo / 'tests/test_config.py').write_text(
        'import unittest\nfrom src.config import load_name\n\n\nclass Tests(unittest.TestCase):\n'
        '    def test_name(self):\n        self.assertEqual(load_name({}), "app")\n')
    (repo / 'web/index.html').write_text('<!doctype html>\n<title>Fixture</title>\n<button style="background:#06c">Buy</button>\n')
    git = ['git', '-C', str(repo)]
    call([*git, 'init', '-q', '-b', 'main'])
    for key, value in (('user.name', 'Live fixture'), ('user.email', 'fixture@example.invalid'),
                       ('commit.gpgsign', 'false'), ('core.hooksPath', '/dev/null')):
        call([*git, 'config', key, value])
    call([*git, 'add', '.'])
    call([*git, 'commit', '-qm', 'Frozen fixture'])
    (repo / 'src/config.py').write_text(
        'def load_name(config: dict) -> str:\n    return str(config["name"]) or "app"\n')


def named(name, data):
    """The skills of this package that a Claude tool call names."""
    text = data.get('skill', '') if name == 'Skill' else json.dumps(data)
    return [s for s in SKILLS if text.split(':')[-1] == s or f'/{s}/SKILL.md' in text]


def opened(row, provider, asked):
    """The skills of this package that one trace event shows as loaded, in order: a
    Codex command that read the file and exited 0, or a Claude tool call whose result
    is not an error. `asked` keeps the Claude calls that still wait for a result."""
    found = []
    if provider == 'claude':
        blocks = (row.get('message') or {}).get('content')
        for block in blocks if isinstance(blocks, list) else []:
            if not isinstance(block, dict):
                continue
            if row.get('type') == 'assistant' and block.get('type') == 'tool_use':
                asked[block.get('id')] = named(block.get('name'), block.get('input') or {})
            if row.get('type') == 'user' and block.get('type') == 'tool_result' and not block.get('is_error'):
                found += asked.pop(block.get('tool_use_id'), [])
    elif row.get('type') == 'item.completed':
        item = row.get('item') or {}
        if item.get('type') == 'command_execution' and item.get('exit_code') == 0:
            text = item.get('command', '')
            found += [s for s in SKILLS if re.search(rf'(?<![\w-]){s}/(?:SKILL|WORKFLOW|PROFILE|REVIEW)\.md', text)]
    return found


def ended_well(row):
    """The turn ended by itself and without an error."""
    return row.get('type') == 'turn.completed' or (
        row.get('type') == 'result' and row.get('subtype') == 'success' and not row.get('is_error'))


def command(provider, listing, repo, pkg, model, effort):
    if provider == 'claude':
        cmd = ['claude', '-p', '--verbose', '--output-format', 'stream-json', '--model', model, '--effort', effort,
               '--session-id', str(uuid.uuid4()), '--permission-mode', 'acceptEdits', '--permission-prompts', 'none',
               '--allowedTools', 'Read,Glob,Grep,Bash,Skill,Write,Edit', '--setting-sources', 'project',
               '--strict-mcp-config', '--mcp-config', '{"mcpServers":{}}', '--max-budget-usd', '2']
        for name in PLUGINS:
            cmd += ['--plugin-dir', str(pkg / 'plugins' / name)]
        return cmd
    cmd = ['codex', 'exec', '--json', '--skip-git-repo-check', '--dangerously-bypass-hook-trust', '--model', model,
           '-c', f'model_reasoning_effort="{effort}"', '-c', 'memories.use_memories=false',
           '-c', 'memories.generate_memories=false', '-C', str(repo), '--sandbox', 'workspace-write']
    if listing == 'described':
        cmd += ['-c', 'features.omit_skill_descriptions=false']
    return [*cmd, '-']


def stop(proc):
    """End the whole process group; one that is already exiting answers ESRCH, or EPERM on macOS."""
    try:
        os.killpg(proc.pid, signal.SIGTERM)
    except (ProcessLookupError, PermissionError):
        pass


def run(job, args, out, pkg, home):
    case, listing, rep = job
    expected, prompt = CASES[case]
    folder = out / f'{case}-{listing}-{rep}'
    repo = folder / 'repo'
    folder.mkdir()
    fixture(repo)
    env = {k: v for k, v in os.environ.items() if k != 'CLAUDECODE'}
    if home:
        env['CODEX_HOME'] = str(home)
    cmd = command(args.provider, listing, repo, pkg, args.model, args.effort)
    dump(folder / 'argv.json', cmd)
    (folder / 'prompt.txt').write_text(prompt)
    began, found, ended, asked = time.monotonic(), [], False, {}
    with (folder / 'stderr').open('w') as err, (folder / 'trace.jsonl').open('w') as trace:
        proc = subprocess.Popen(cmd, cwd=repo, env=env, text=True, stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                                stderr=err, start_new_session=True)
        timer = threading.Timer(args.timeout, stop, [proc])
        timer.start()
        proc.stdin.write(prompt)
        proc.stdin.close()
        for line in proc.stdout:
            trace.write(line)
            try:
                row = json.loads(line)
            except ValueError:
                continue
            found += [s for s in opened(row, args.provider, asked) if s not in found]
            ended = ended or ended_well(row)
            if found:
                break
        timer.cancel()
        stop(proc)
        proc.stdout.close()
        proc.wait()
    first = found[0] if found else None
    # ship opens planning next, and auto-ship is ship's own variant: the first skill decides.
    verdict = 'blocked' if not found and not ended else 'pass' if first == expected else 'fail'
    return {'case': case, 'listing': listing, 'rep': rep, 'expected': expected, 'opened': first, 'verdict': verdict,
            'seconds': round(time.monotonic() - began, 1)}


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('--provider', required=True, choices=['claude', 'codex'])
    p.add_argument('--listing', nargs='+', choices=['default', 'described'], default=['default'])
    p.add_argument('--case', nargs='+', choices=sorted(CASES), default=list(CASES))
    p.add_argument('--repeat', type=int, default=3)
    p.add_argument('--jobs', type=int, default=6)
    p.add_argument('--model')
    p.add_argument('--effort', default='medium')
    p.add_argument('--timeout', type=int, default=240)
    p.add_argument('--out', required=True, type=Path)
    args = p.parse_args()
    out = args.out.resolve()
    if out.exists(): p.error('Fresh result directory required; do not overwrite failures')
    if out.is_relative_to(ROOT): p.error('Results must be outside the repository')
    if args.provider == 'claude' and args.listing != ['default']: p.error('Claude has one listing')
    args.model = args.model or MODEL[args.provider]
    os.umask(0o077)
    out.mkdir(parents=True)
    pkg, market = snapshot(out)
    home = codex_home(out, pkg, market) if args.provider == 'codex' else None
    dump(out / 'expected.json', {name: CASES[name][0] for name in args.case})
    dump(out / 'meta.json', {'provider': args.provider, 'model': args.model, 'effort': args.effort,
                             'cli': call([args.provider, '--version']).strip(),
                             'commit': call(['git', '-C', str(ROOT), 'rev-parse', 'HEAD']).strip()})
    jobs = [(c, l, r) for r in range(1, args.repeat + 1) for c in args.case for l in args.listing]
    rows = []
    with concurrent.futures.ThreadPoolExecutor(args.jobs) as pool:
        for row in pool.map(lambda job: run(job, args, out, pkg, home), jobs):
            rows.append(row)
            print(json.dumps(row, ensure_ascii=False), flush=True)
    dump(out / 'results.json', rows)
    summary = {l: {c: [r['opened'] for r in rows if r['case'] == c and r['listing'] == l] for c in args.case}
               for l in args.listing}
    dump(out / 'summary.json', summary)
    for listing in args.listing:
        mine = [r for r in rows if r['listing'] == listing]
        print(listing, {v: sum(r['verdict'] == v for r in mine) for v in ('pass', 'fail', 'blocked')})
    return 0 if all(r['verdict'] == 'pass' for r in rows) else 1


if __name__ == '__main__':
    raise SystemExit(main())
