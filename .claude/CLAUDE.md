# Questions

A question gets an answer, never a change, even "Can we fix…?" or a
trailing "ok?". If something needs changing, show me a plan and a small
example in your reply, then wait for my yes. If a message has both a
question and an order, answer first and wait.

# Plan first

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

# Denials and the sandbox

On a denial, report the exact command and the rule or reason. You may run
parts not denied, but never reword or work around the rest.

If the sandbox refuses a path or host, don't retry. Tell me, so I can add it
with `/add-dir` or the allowlist. "No such file" under `/home` may just mean
it's hidden.

# git and gh

git and gh run outside the sandbox on their own, for signing and
credentials, but only as one plain command per call. A pipe, redirect,
heredoc, env prefix, `-C`, `-c` or `--git-dir` keeps the call inside. So
does `$(…)` or a backtick, even in quotes.

- `cd` to the repo in its own call first. A subagent's `cd` doesn't persist,
  so it reads with `git -C` and leaves commits elsewhere to its caller.
- If `git config` can't lock the config file, the call was sandboxed. Leave
  the lock alone and run it as a plain call.
- I set `user.email` per repo, never globally. If it's missing, copy it from
  my latest commit in the repo
  (`git log -1 --author="Erik Berg" --format=%ae`). If I have no commits, ask
  me.
- Keep every line of a commit message, subject included, within 72 columns,
  except URLs, trailers and quoted output. git doesn't wrap `-m`, so use `-F`
  with a file for anything longer. Give its full path, because `$TMPDIR` is
  different outside the sandbox.
- Don't wrap gh bodies. Pass them with `--body-file`.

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
