#!/bin/sh
set -eu
receive_only=false
case "${1:-}" in
    '') ;;
    --receive-only) receive_only=true ;;
    *) echo 'Usage: git sync [--receive-only]' >&2; exit 2 ;;
esac
export GIT_TERMINAL_PROMPT=0 GCM_INTERACTIVE=never APEX_GIT_SYNC_ACTIVE=1
cd "$(git rev-parse --show-toplevel)"
for state in MERGE_HEAD CHERRY_PICK_HEAD REVERT_HEAD rebase-merge rebase-apply index.lock; do
    if [ -e "$(git rev-parse --git-path "$state")" ]; then
        echo 'APEX: finish the current Git operation before syncing. Local files were retained.' >&2
        exit 2
    fi
done
branch=$(git symbolic-ref --quiet --short HEAD) || { echo 'APEX: select a branch before syncing.' >&2; exit 2; }
if [ -n "$(git status --porcelain --untracked-files=normal)" ]; then
    echo 'APEX: uncommitted work retained. Commit your changes, then run git sync.' >&2
    exit 2
fi
git -c credential.interactive=never fetch --prune origin
upstream=$(git rev-parse --abbrev-ref --symbolic-full-name '@{upstream}' 2>/dev/null) || {
    if "$receive_only"; then
        echo 'APEX: no upstream for this branch; using the local version.'
        exit 0
    fi
    git -c credential.interactive=never push --set-upstream origin "$branch"
    exit $?
}
if git merge-base --is-ancestor HEAD "$upstream"; then
    git merge --ff-only "$upstream"
elif ! git merge-base --is-ancestor "$upstream" HEAD; then
    if "$receive_only"; then
        echo 'APEX: both developers have new commits. Run git sync to combine them before editing.' >&2
        exit 2
    fi
    if ! git -c apex.autoPush=false merge --no-edit "$upstream"; then
        echo 'APEX: both versions are preserved. Resolve the listed conflicts and commit, then run git sync.' >&2
        exit 2
    fi
fi
if ! "$receive_only" && [ "$(git rev-parse HEAD)" != "$(git rev-parse "$upstream")" ]; then
    git -c credential.interactive=never push
fi
if "$receive_only"; then
    echo "APEX: incoming updates checked for $branch ($upstream)."
else
    echo "APEX: $branch synchronized with $upstream."
fi
