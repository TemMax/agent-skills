---
name: auto-ship
description: 'Use only when the user explicitly asks for an autonomous delivery run: names auto-ship, or asks for ship together with a word that the run is autonomous — "autonomously", "on your own", "without questions", "автономно", "дальше автономно", "сам", "без вопросов". Do not use for a ship request without such a word, for a single planning, implementation or review stage, or because the user seems to be away. Keep skill names and instruction/profile filenames/loading out of updates, including before loading; state the task.'
metadata:
  author: https://github.com/TemMax
  version: 4.26.0
---

# Shipping autonomously (auto-ship)

## Before repository work

Before repository reads or commands, silently locate AGENTS.md and CLAUDE.md and read
files in full unless already in context. Claude Code loading CLAUDE.md
is not evidence that AGENTS.md was loaded. Read-only lookups follow this step too.

Resolve relative resource paths from this SKILL.md's physical directory. Resolve a symlinked skill directory to its target first; repository cwd is not the base for the paths below.

### User-facing communication

Do not narrate loading or selecting internal instructions. Say which task or
check you will perform.

In every message to the user — an update, a question, an approval request or
the final report — never name, quote or link an instruction file of the
skills you are running (their entry, workflow, profile or reference
documents), unless the user asks about that file or the task is about it.
When a question needs a reason, give the reason itself, not the skill
instruction that asks for it. A command you print is not an instruction file.

Start with the task and next useful action. Progress and completion messages
cover changes, findings, checks, and remaining blockers. Select profiles silently;
keep active-seat model, effort, selection basis, runtime metadata, model names
attached to checks, and calibration counts out of routine messages. This rule
also governs profile-specific communication instructions.

A generic profile is selected silently too. Do not announce its selection,
missing runtime identity, calibration status or internal profile/workflow
filenames in routine messages. Report any concrete check or judgment that
remains unverified.

Keep exact model IDs, effort, routing evidence and calibration limits in internal
records and approval artifacts where the user must choose a route or authorize
premium use. When the user asks a model-selection question or requests routing
diagnostics, answer it with the relevant evidence and limits. When a route cannot
provide a required judgment, explain the practical limit and the next step.
Ordinary review summaries describe task evidence and checks left unverified.

## When this applies

Only on the user's explicit word: they named this skill, or asked for ship and
said the run is autonomous ("autonomously", "on your own", "without
questions", «автономно», «дальше автономно», «сам», «без вопросов»). The word must describe
how the agent runs, not who reviews or merges: «PR я сам посмотрю» and
«слей сам» select nothing. A ship
request without such a word is an ordinary ship run with its own start
approval and merge question; the user being away, late or silent selects
nothing.

The word may come at the start or in the middle of a ship run. From that
message on the run is autonomous: it asks the user nothing, the start approval
included, until the final report.

## Load the rules

Before acting, load [WORKFLOW.md](WORKFLOW.md) once, then run the ship skill for the
delivery itself. auto-ship adds no machinery: planning, execution, review and
cleanup stay with the skills ship invokes. Where the autonomous rules differ
from theirs — the start approval, the questions ship asks the user, the number
of review cycles, the merge question — the autonomous rules win. The merge
stays with the user. An autonomous run never merges, even when the request
itself asks for the merge: that waits for a message sent after the report.
