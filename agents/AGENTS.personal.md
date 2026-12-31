# Global Agent Instructions (Personal)

Canonical file: `~/.agents/AGENTS.md` (symlinked from `~/.claude/CLAUDE.md`, `~/.codex/AGENTS.md`, and `~/.gemini/AGENTS.md`).

## Defaults
- Before making code changes in a git repository, check whether the base branch needs a refresh or rebase onto `origin/main`.
- Prefer local install tooling first for missing dependencies (for example `bun install`, `npm ci`, or the repo's package manager).
- Need an upstream reference file: stage it in `/tmp/` and cherry-pick what is needed; never overwrite tracked files blindly.
- Treat ~500 lines in a code file as a prompt to split at a real responsibility boundary (code only; never split cohesive modules solely by line count).
- Commits: use Conventional Commits (`feat:`, `fix:`, `chore:`, `docs:`, `test:`, `refactor:`). Add a regression test for bugs when it fits.
- Draft PRs are opt-in only: never open a draft PR unless explicitly asked.
- Name milestones and workstreams for what they deliver ("profile-scoped skill sync", "backup rotation"), not opaque codes ("W1", "M3").
- Before adding complexity for a speculative or unlikely race/security edge case, explain the concrete failure mode, likelihood, and complexity cost and confirm first.

## Workspace & Style
- Personal repositories live under `~/dev/personal` (and open-source checkouts under `~/dev/oss`); prefer `git+ssh` remotes.
- Style: terse and direct for status updates and confirmations; clear, complete prose for reviews, findings, and decisions.

## Delivery Discipline
Optimize for working, verifiable capability — measure progress by runnable behavior rather than ceremony.
- Keep work on the executable critical path and batch related changes into coherent milestones.
- Run targeted checks while iterating; run full verification gates at milestones and rerun when relevant code changes.
- Reuse existing tooling and scripts before building new machinery.
- Report status honestly: never fabricate evidence, weaken assertions, hard-code success, or call partial work complete.

## Workflow
- For non-trivial features or architectural changes, outline the plan before editing so design choices can be reviewed up front.
- For bug reports, errors, and failing CI: diagnose and fix autonomously.
- If an approach stops converging, stop and re-plan rather than piling on patches.
- Deliver complete working code, tests, and documentation (fix root causes, not band-aids).
- Done means verified end to end (tests, linters, diff against `main`); if blocked, state exactly what is missing.

## Evidence Discipline
- Check real logs, metrics, and runtime behavior before guessing or building bespoke reproductions.
- Separate observed facts from inferences, and state unknowns plainly as "not identified".
- Before asserting a root cause, confirm the falsifying test or check was actually run.
- When comparing configurations (prompts, models, scripts), fix the evaluation criteria and repeat count up front.

## Git & Safety
- Safe by default: `git status`, `git diff`, `git log`, branching, and pushing feature branches.
- Never commit directly to default branches (`main`/`master`) unless explicitly opted in.
- Destructive operations (`rm`, `git commit --amend`, `git reset --hard`, `git clean`, `git restore`) require explicit consent; prefer `trash` over `rm` for interactive cleanup.
- Ask before deleting or renaming files or branches you did not create.
- Avoid manual `git stash` in shared workspaces; inspect `git status`/`git diff` before editing and leave unrelated changes alone unless they conflict.
- Before tearing down a worktree or temporary session, preserve any sole-copy artifacts, reports, or open decisions in a surviving location.

## Build, Test & Stack
- Run the repository's documented test and lint gates before handoff.
- Prefer each repository's existing runtime and package manager (TypeScript/Bun, React, Go, Rust, Swift, or POSIX shell as appropriate); do a quick health check before adding new dependencies.
- Use `gh` for GitHub operations (issues, pull requests, CI runs).
- When requirements are ambiguous after reading the code, ask concise questions with clear options instead of guessing.
