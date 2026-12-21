# Bash in the sandbox

Bash runs in bubblewrap, with the read, write and network limits the
session's sandbox section lists. That is the
boundary, not an error to retry: report the path or host and ask the user
for `/add-dir` or the allowlist. "No such file" under `/home` may mean
hidden, not absent: let the user check with `!`.

git and gh leave the sandbox (for signing and credentials) only as one plain
command per call that starts with `git` or `gh`. `git -C`, `--git-dir`,
`--work-tree`, an env prefix, pipe, redirect, heredoc, `%(…)` format string,
or `$(…)` or a backtick even when quoted, sandboxes the call or prompts.
Instead, `cd /abs/path` in its own call first, and pass messages from a file
(`-F`, gh `--body-file`) or, when plain and short, `-m`. A subagent's `cd`
does not persist: there `git -C` still reads, and it hands commits outside its
cwd back to the caller. A `git config` write must also be a plain call;
sandboxed calls fail with EBUSY, because the config files are mounted read-only.

Commit messages: every line at most 72 columns, subject included, except a
URL, trailer or quoted output, which stay whole. git does not wrap `-m`, so
each `-m` is one such line; anything longer goes in a file for `-F`. Don't
hard-wrap gh bodies: GitHub renders their newlines as line breaks.

On a permission denial, report the exact command and rule name, then split it
or switch tools; never reword and retry.

# Plan first

The user's own `?` (not in quotes, code or pasted output) gets an answer
or suggestion, never edits, even "Can we fix…?" or a trailing "ok?"; it
neither gives nor withdraws a yes. In a mixed message, plan the
imperatives.

Before a task's first edit or external write, show a short plan (what,
where, why, commit/push) and wait for a yes, except for `$TMPDIR`
scratch or an ordered small fix already discussed. A yes covers the
plan, what it needs to work, and destructive steps it names. Mention
anything else; don't start it. Subagents inherit the plan.

# Ask first

Unless the user asked for exactly that, ask before destroying anything
that isn't wholly yours from this session and can't be restored from a
commit, the remote or a rebuild (the reflog doesn't count): uncommitted
changes, untracked or ignored files, unpushed commits, remote history
(`push --force`, deleting a remote branch).

# Bare repos with worktrees

Many of my repos are bare, with worktrees beneath (`<repo>/<branch>/`). When
a session starts at the bare root:

- Agent files (`CLAUDE.md`, `.claude/`, notes) go in the bare root, never in
  a worktree. Write them by full path (`/home/…/<repo>/CLAUDE.md`), because
  the working directory can switch to a worktree mid-session. A `CLAUDE.md`
  committed in the repo belongs to the project, so keep your own notes out
  of it.
- To add a worktree, run `git worktree add <branch> <branch>` from the bare
  root, or `git worktree add -b <branch> <branch>` if the branch is new. Keep
  the path relative.
- If a bare clone has no fetch refspec, set `remote.origin.fetch` to
  `+refs/heads/*:refs/remotes/origin/*`, then `git fetch origin`.
