#!/bin/sh
set -eu
receive_only=false
check_only=false
checked=
case "${1:-}" in
    '') ;;
    --receive-only) receive_only=true ;;
    --check-only) receive_only=true; check_only=true ;;
    --apply-checked)
        receive_only=true
        checked=${2:-}
        printf '%s\n' "$checked" | grep -Eq '^[0-9a-f]{40}$' || exit 2
        ;;
    *) echo 'Usage: git sync [--receive-only|--check-only|--apply-checked SHA]' >&2; exit 2 ;;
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
refuse_changes() {
    echo 'APEX: uncommitted work retained. Commit your changes, then run git sync.' >&2
    exit 2
}
dirty=$(git status --porcelain --untracked-files=normal)
if [ -n "$dirty" ]; then
    # Only the launcher can accept an unstaged deletion that is also
    # present in the incoming fast-forward. Never revert or stage files.
    "$receive_only" || refuse_changes
    if printf '%s\n' "$dirty" | grep -qv '^ D '; then refuse_changes; fi
fi
# A menu check and the subsequent fast-forward share one fetch. The game
# needs only main. Keep normal developer sync and other branches unchanged.
if [ -n "$checked" ]; then
    [ "$branch" = main ] || exit 2
elif "$receive_only" && [ "$branch" = main ]; then
    git -c credential.interactive=never fetch --no-tags --no-recurse-submodules origin \
        refs/heads/main:refs/remotes/origin/main || exit 3
else
    git -c credential.interactive=never fetch --prune origin || exit 3
fi
upstream=$(git rev-parse --abbrev-ref --symbolic-full-name '@{upstream}' 2>/dev/null) || {
    [ -z "$checked" ] || exit 2
    if "$receive_only"; then
        echo 'APEX: no upstream for this branch; using the local version.'
        exit 0
    fi
    git -c credential.interactive=never push --set-upstream origin "$branch"
    exit $?
}
if [ -n "$checked" ]; then
    [ "$upstream" = origin/main ] && [ "$(git rev-parse "$upstream")" = "$checked" ] || exit 2
    git merge-base --is-ancestor HEAD "$checked" || exit 2
    upstream=$checked
fi
if [ -n "$dirty" ]; then
    git merge-base --is-ancestor HEAD "$upstream" || refuse_changes
    removed=$(git diff --no-renames --name-only --diff-filter=D HEAD "$upstream" --)
    printf '%s\n' "$dirty" | while IFS= read -r line; do
        printf '%s\n' "$removed" | grep -Fqx -e "${line# D }" || refuse_changes
    done
fi
if "$check_only"; then
    git merge-base --is-ancestor HEAD "$upstream" || exit 2
    exit 0
fi
if git merge-base --is-ancestor HEAD "$upstream"; then
    if "$receive_only"; then
        git merge --ff-only --no-stat "$upstream"
    else
        git merge --ff-only "$upstream"
    fi
    if "$receive_only" && [ -n "$(git status --porcelain --untracked-files=normal)" ]; then refuse_changes; fi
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
