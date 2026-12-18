# Releasing

[← Back to the README](../README.md)

A release PR raises the versions: the three `plugin.json` files per plugin
(`.claude-plugin`, `.codex-plugin`, `.antigravity-plugin`), the
skills' `version:` frontmatter, and the literals in `tests/structure.sh`. It
also adds a `## X.Y.Z` section at the top of [CHANGELOG.md](../CHANGELOG.md);
`tests/structure.sh` checks that heading against the orchestration version.
A release that changes only another plugin still raises the orchestration
patch version, since that version names the release (4.25.1 shipped visuals
0.1.0 with orchestration otherwise unchanged).

Every release section starts with a `### Highlights` block written for the
channel's readers, not for the changelog's own readers: bullets are very
short and grouped per skill (`**<skill>**`), 1–3 bullets per skill, each
bullet at most 70 characters, in plain language with no internal details.
The block is the group and bullet lines right after `### Highlights`; any
other text — including a blank line followed by prose — ends it, as does
the next heading or the end of the file. For example:

```
### Highlights

**multi-model**
- Stops on a broken environment, not on the task
- Codex workers can build and commit in the sandbox
```

`scripts/changelog-highlights.sh <version>` extracts that block; a section
without one fails it — and the announcement below — with `changelog-highlights:
no "### Highlights" in "## <version>" of CHANGELOG.md` on stderr, exit 1.

When that section reaches `main`, [`.github/workflows/announce.yml`](../.github/workflows/announce.yml)
posts its Highlights block — and only that block — to the Telegram channel
through `scripts/announce-changelog.sh`. The first `CHANGELOG.md` announces
only its newest release.

To re-announce a release, run the workflow by hand (`workflow_dispatch`,
input `version`).

The workflow needs the `TELEGRAM_BOT_TOKEN` and `TELEGRAM_CHAT_ID` secrets.
Without them it skips the announcement with a notice.

Setting the secrets:

```zsh
repo=TemMax/agent-skills
read -rs "token?Bot token: "; echo
read -r "chat?Chat id (@channel or -100…): "
print -rn -- "$token" | gh secret set TELEGRAM_BOT_TOKEN --repo "$repo"
print -rn -- "$chat"  | gh secret set TELEGRAM_CHAT_ID  --repo "$repo"
unset token chat
```

The bot must be an admin of the channel allowed to post.

Previewing locally: `scripts/announce-changelog.sh --dry-run --version <version>`.

Release notes live in [CHANGELOG.md](../CHANGELOG.md).
