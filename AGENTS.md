# Shared development workflow

The shared repository is `kirvin0/Apex-Universe`. The common game version is on `main`.

- Before starting requested edits, inspect `git status` and the current branch. If this checkout is clean and no merge/rebase is in progress, run `git sync` to receive the other developer's work. If the alias is not configured, use `git fetch origin` and a fast-forward-only update of the current upstream.
- Preserve existing uncommitted work. Do not reset, clean, force-push, or choose one side of a conflict automatically. Resolve conflicts by retaining the intended behavior from both developers and rerun relevant checks.
- After completing a requested change, run the relevant game tests and inspect the diff. Commit the files belonging to that change with a meaningful message. The configured post-commit hook publishes the commit after checks. Verify the remote branch; if hooks are not configured, perform a normal push explicitly.
- Keep the two games independently runnable. Check affected UI in a browser and verify the old working flow when behavior changes.
- Do not commit credentials, local saves, logs, caches, temporary screenshots, or unrelated changes. Respect `.gitignore`.
- If authentication, network access, a failed test, or a concurrent remote update prevents publishing, retain the local commit and report the exact remaining step. Never report a local commit as already published.

Run `Setup-Git.bat` once on Windows, or `sh tools/git-setup.sh` on Linux/macOS, to enable this clone's hooks and `git sync` command. Native Git configuration is used; no recurring task is required.
