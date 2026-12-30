#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
notes=${1:?请传入版本说明 Markdown 文件路径}
tag="v$(plutil -extract CFBundleShortVersionString raw Resources/Info.plist)"
test "$(git rev-parse HEAD)" = "$(git rev-parse "$tag")"
git diff --quiet HEAD --
git ls-remote --exit-code origin "refs/tags/$tag" | grep -F "$(git rev-parse HEAD)"
bash package.sh
dir=$(mktemp -d)
git worktree add --detach "$dir" HEAD
trap 'git worktree remove "$dir"' EXIT
if git ls-remote --exit-code --heads origin distribution >/dev/null; then
    git fetch origin distribution
    git -C "$dir" merge -s ours --no-edit "$(git rev-parse FETCH_HEAD)"
fi
mkdir -p "$dir/release"
cp build/Yuantiao-macos.zip{,.sig} "$dir/release/"
cp "$notes" "$dir/release/notes.md"
echo "$tag" > "$dir/release/version"
git -C "$dir" add release
git -C "$dir" commit -m "Publish $tag"
git -C "$dir" push origin HEAD:refs/heads/distribution
