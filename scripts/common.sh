#!/usr/bin/env bash
# Shared paths and defaults for the build scripts.

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=../config.env
source "$ROOT/config.env"

WORK="${WORK:-$ROOT/work}"
OUT="${OUT:-$ROOT/out}"
JOBS="${JOBS:-$(nproc)}"
KERNEL_SRC="${KERNEL_SRC:-$WORK/kernel}"
KERNEL_OUT="${KERNEL_OUT:-$KERNEL_SRC/out}"

mkdir -p "$WORK" "$OUT"
export GIT_TERMINAL_PROMPT=0

clone_at_ref() {
    local repo="$1" branch="$2" ref="$3" dest="$4"

    rm -rf "$dest"
    if [ -n "$branch" ]; then
        git clone --depth 1 --branch "$branch" "$repo" "$dest"
        if [ -n "$ref" ]; then
            git -C "$dest" fetch --depth 1 origin "$ref"
            git -C "$dest" checkout --detach FETCH_HEAD
        fi
        return
    fi

    # No branch given: try the ref directly (branch, tag or commit).
    if git clone --depth 1 --branch "$ref" "$repo" "$dest" 2>/dev/null; then
        return
    fi
    rm -rf "$dest"
    git clone --depth 1 "$repo" "$dest"
    git -C "$dest" fetch --depth 1 origin "$ref"
    git -C "$dest" checkout --detach FETCH_HEAD
}

write_source_info() {
    local kernel_sha
    kernel_sha="$(git -C "$KERNEL_SRC" rev-parse HEAD 2>/dev/null || echo unknown)"

    {
        echo "built_at_utc=$(date -u +%Y-%m-%dT%H:%M:%SZ)"
        echo "kernel_repo=$KERNEL_REPO"
        echo "kernel_branch=$KERNEL_BRANCH"
        echo "kernel_commit=$kernel_sha"
        echo "localversion=$LOCALVERSION"
    } > "$OUT/source-info.txt"
}
