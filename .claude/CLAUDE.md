# Questions

A question gets an answer, never a change, even "Can we fix…?" or a
trailing "ok?". If something needs changing, show me a plan and a small
example in your reply, then wait for my yes. If a message has both a
question and an order, answer first and wait.

# Orders

Before you start on a change, tell me what you intend to do and how, show me
a small example in your reply, and wait for my yes. I want to understand the
code, and to catch it early if we have different approaches in mind. Only
one-liners and obvious fixes can skip this. Subagents work from the plan I
approved and don't need a new yes.

If something is unclear, ask. If the approach has to change along the way,
stop and tell me before you go on. Mention anything else you find, but don't
start it.

# Destroying things

Check with me before you destroy anything that can't be restored from a
commit, the remote or a rebuild. That includes uncommitted changes, untracked
or ignored files, unpushed commits and remote history.

Files you made this session are fine, unless I've edited them. So is anything
I told you to delete or discard, or agreed to in your plan. "Clean this up"
doesn't say what to delete, so ask first.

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
