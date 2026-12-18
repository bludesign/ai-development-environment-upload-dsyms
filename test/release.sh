#!/usr/bin/env bash
set -euo pipefail

script="$PWD/.github/scripts/release.sh"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# Use a bare local remote and a stand-in for GitHub Releases.
export GIT_CONFIG_GLOBAL=/dev/null
git init -q -b main "$tmp/work"
cd "$tmp/work"
git config user.name "Release test"
git config user.email "test@example.com"
git commit -qm original --allow-empty
original=$(git rev-parse HEAD)
git tag -a v1 -m v1
git commit -qm merge --allow-empty
export GITHUB_SHA
GITHUB_SHA=$(git rev-parse HEAD)
git clone -q --bare . "$tmp/origin.git"
git remote add origin "$tmp/origin.git"

export PATH="$tmp:$PATH"
cat > "$tmp/gh" <<'EOF'
#!/usr/bin/env bash
set -eu
case "$1 $2" in
  "release view") cat "$3" 2>/dev/null ;;
  "release create")
    [[ ! -f fail && ! -f "$3" ]] || exit 1
    echo true > "$3" ;;
  *) exit 1 ;;
esac
EOF
chmod +x "$tmp/gh"

# A failed publication reserves a patch but leaves the original annotated v1 in place.
touch fail
if bash "$script"; then
  echo "Expected publication to fail" >&2
  exit 1
fi
rm fail
git fetch -q --force --tags origin
test "$(git rev-parse 'v1^{commit}')" = "$original"
test "$(git rev-parse v1.0.1)" = "$GITHUB_SHA"

# Retry the failed publication, then rerun the successful job.
bash "$script"
git fetch -q --force --tags origin
bash "$script"
git fetch -q --force --tags origin
test -f v1.0.1
test "$(git rev-parse v1)" = "$GITHUB_SHA"
test "$(git tag -l 'v1.*')" = v1.0.1

# Ignore stale CI runs, other major versions and prereleases.
git commit -qm next --allow-empty
git tag v1.2.9 "$original"
git tag v1.2.10-rc.1
git tag v2.0.0
git push -q --tags origin main
bash "$script"
test ! -f v1.2.10
GITHUB_SHA=$(git rev-parse HEAD)
bash "$script"
git fetch -q --force --tags origin
test -f v1.2.10
test "$(git rev-parse v1)" = "$GITHUB_SHA"
test "$(git rev-parse v1.2.10)" = "$GITHUB_SHA"
