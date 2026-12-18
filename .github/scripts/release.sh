#!/usr/bin/env bash
set -euo pipefail

# A rerun of an old CI build must never roll back the floating tag.
main=$(git ls-remote --exit-code origin refs/heads/main | cut -f1)
if [[ "$main" != "$GITHUB_SHA" ]]; then
  echo "Skipping release because main has advanced past $GITHUB_SHA."
  exit 0
fi

# Only stable v1 tags participate. The original 1.0.0 shipped as v1 alone.
latest=$(git tag --list 'v1.*.*' --sort=-version:refname |
  awk '/^v1\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$/ && !found { print; found=1 }')
previous_v1=$(git rev-parse --verify --quiet refs/tags/v1 || true)

if [[ -n "$latest" && "$(git rev-parse "refs/tags/$latest^{commit}")" == "$GITHUB_SHA" ]]; then
  # Resume after a failed release or tag update without allocating another patch.
  tag=$latest
else
  latest=${latest:-v1.0.0}
  tag="${latest%.*}.$((${latest##*.} + 1))"
  git push origin "$GITHUB_SHA:refs/tags/$tag"
fi

if [[ "$tag" == "$latest" ]] &&
  published=$(gh release view "$tag" --json isDraft,isPrerelease --jq '(.isDraft or .isPrerelease) | not'); then
  if [[ "$published" != true ]]; then
    echo "::error::$tag is a draft or prerelease. Refusing to advance v1."
    exit 1
  fi
else
  gh release create "$tag" --verify-tag --title "$tag" --generate-notes --latest
fi

# Compare the raw tag object, since the original v1 is annotated.
git push --force-with-lease="refs/tags/v1:$previous_v1" origin "$GITHUB_SHA:refs/tags/v1"
