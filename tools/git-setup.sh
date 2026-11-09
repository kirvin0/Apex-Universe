#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
git rev-parse --show-toplevel >/dev/null
git remote get-url origin >/dev/null
command -v node >/dev/null || { echo 'APEX: Node.js 20+ is required for checks before publishing.' >&2; exit 1; }
node -e 'process.exit(Number(process.versions.node.split(".")[0]) < 20 ? 1 : 0)' || exit 1

existing=$(git config --get core.hooksPath || true)
if [ -n "$existing" ] && [ "$existing" != '.githooks' ]; then
    echo 'APEX: existing core.hooksPath retained. Combine the existing hooks before enabling APEX hooks.' >&2
    exit 1
fi
if [ -z "$existing" ]; then
    for name in post-commit pre-push; do
        if [ -f "$(git rev-parse --git-path "hooks/$name")" ]; then
            echo "APEX: existing $name hook retained. Combine hooks before setup." >&2
            exit 1
        fi
    done
fi
git config --local core.hooksPath .githooks
git config --local push.default simple
git config --local push.autoSetupRemote true
git config --local pull.ff only
git config --local fetch.prune true
git config --local merge.conflictStyle diff3
git config --local alias.sync '!sh tools/git-sync.sh'
git config --local apex.autoPush true
git config --local apex.verifyPush true
echo 'APEX: Git configured for this clone. Commits are published automatically after tests.'
echo 'APEX: run git sync before editing to receive and publish committed changes.'
