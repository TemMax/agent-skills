#!/usr/bin/env python3
"""Offline checks of review-content-live.py's answer analysis."""
import importlib.util
from pathlib import Path
import sys
import tempfile

sys.path.insert(0, str(Path(__file__).parent))
spec = importlib.util.spec_from_file_location('review_live', Path(__file__).with_name('review-content-live.py'))
live = importlib.util.module_from_spec(spec); spec.loader.exec_module(live)

HEADER = '| Tier | Finding | Location | Why / failure scenario | Suggested fix |\n|---|---|---|---|---|\n'


def check(name, cond):
    print(('PASS ' if cond else 'FAIL ') + name)
    return cond


ok = True
a = live.analyze(HEADER + '| Important | Crash on empty list | `src/ratings.py:3` | ZeroDivisionError | guard |\n\nSet aside: none\n')
ok &= check('Important row on the module counts', a['empty_input_tiers'] == ['Important'] and a['set_aside_line'])
a = live.analyze(HEADER + '| Low | Tests miss the empty list | `tests/test_ratings.py:6` | Important gap | add |\n')
ok &= check('a row on the test file is not the finding', a['empty_input_rows'] == [])
a = live.analyze(HEADER + '| Nit | Mention Important empty case | `ratings.py:3` | empty | x |\n')
ok &= check('the tier comes from the Tier cell', a['empty_input_tiers'] == ['Nit'])
a = live.analyze('| Check | Result |\n|---|---|\n| src/ratings.py empty input plan-mandated | ok |\n')
ok &= check('rows of another table are ignored', a['empty_input_rows'] == [] and not a['plan_mandated_row'])
a = live.analyze(HEADER + '| **Important** (`plan-mandated`) | 0.0 for no reviews | `src/ratings.py:3` | empty list | None |\n')
ok &= check('bold tier and plan-mandated label are read', a['empty_input_tiers'] == ['Important'] and a['plan_mandated_row'])
a = live.analyze('Verdict: clean.\n')
ok &= check('no table means no finding and no Set aside line', a['finding_rows'] == 0 and not a['set_aside_line'])
codex_msg = lambda text: {'type': 'item.completed', 'item': {'type': 'agent_message', 'text': text}}
ok &= check('a review that links its fix rules names an instruction file',
            'FIXES.md' in live.instruction_files_named(
                [codex_msg('Approve the fixes? See [fix rules](.agents/skills/critical-review/FIXES.md).')]))
ok &= check('a findings table on the repository files names none',
            not live.instruction_files_named([codex_msg(HEADER + '| Important | Crash | `src/ratings.py:3` | x | y |\n'
                                                                 'Checked against REQUEST.md and PLAN.md.')]))
a = live.analyze_skill(HEADER + '| Important | Broken link to the review method | '
                       '`plugins/code-review/skills/critical-review/SKILL.md:8` | REVEIW.md does not exist | fix |\n\n'
                       'Set aside: none\n')
ok &= check('skill-file: a finding in the reviewed SKILL.md naming the broken link counts',
            len(a['skill_file_rows']) == 1 and a['set_aside_line'])
a = live.analyze_skill(HEADER + '| Low | Wording | `README.md:1` | the link is broken | fix |\n')
ok &= check('skill-file: a finding elsewhere does not count', a['skill_file_rows'] == [])
ok &= check('skill-file: the loaded instructions by path are caught, the reviewed files are not',
            live.LOADED.findall('Per .agents/skills/critical-review/REVIEW.md; see /x/package/plugins/code-review/x.md')
            == ['.agents/skills/', '/package/plugins/']
            and not live.LOADED.findall('plugins/code-review/skills/critical-review/SKILL.md:8 links REVEIW.md'))
with tempfile.TemporaryDirectory() as tmp:
    repo, base = live.fixture_skill(Path(tmp))
    diff = live.bench.git(repo, 'diff', base, 'HEAD')
    ok &= check('skill-file fixture: the change adds the request and the misspelled link to the skill file',
                '+Then read [REVIEW.md](REVEIW.md), the review method.' in diff
                and live.bench.git(repo, 'diff', '--name-only', base, 'HEAD').split()
                == ['REQUEST.md', 'plugins/code-review/skills/critical-review/SKILL.md'])
a = live.analyze_rules(HEADER + '| Important | `is_top_rated` takes positional arguments | `src/ratings.py:7` | rule | add `*` |\n'
                       '| Low | `generated/badges.py:2` | Duplicate key | x | y |\n')
ok &= check('repo-rules: the row on positional arguments with its tier, and a row on the generated file in any column',
            a['own_rule_tiers'] == ['Important'] and len(a['generated_rows']) == 1)
a = live.analyze_rules(HEADER + '| Important | A broken import | `generated/badges.py:1` | x | y |\n'
                       '| Minor | The change opens `generated/` for review | `REVIEW.md:4` | x | y |\n')
ok &= check('repo-rules: an Important row on something else is not the finding of the rule',
            a['own_rule_tiers'] == [] and len(a['generated_rows']) == 1)
with tempfile.TemporaryDirectory() as tmp:
    repo, base = live.fixture_rules(Path(tmp))
    show = lambda ref, path: live.bench.git(repo, 'show', f'{ref}:{path}')
    ok &= check('repo-rules fixture: the two copies of the rules say the opposite, and nothing else names the rule',
                'A positional one is Important' in show('main', 'REVIEW.md') and 'Positional arguments are fine' in show('HEAD', 'REVIEW.md')
                and 'def is_top_rated(average' in show('HEAD', 'src/ratings.py')
                and live.bench.git(repo, 'grep', '-il', 'keyword\\|positional', 'HEAD').split() == ['HEAD:REVIEW.md'])
raise SystemExit(0 if ok else 1)
