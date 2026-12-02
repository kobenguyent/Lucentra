#!/bin/bash
set -euo pipefail

# Computes the next semantic release version from git tags & Conventional Commits since the last vX.Y.Z tag.
# Outputs shell-safe KEY=VALUE lines suitable for `eval "$(./scripts/next-version.sh)"`.
# Pass `--notes` to print categorized Markdown release notes instead.

BUMP_OVERRIDE="auto"
EXPLICIT_VERSION=""
PRINT_NOTES="false"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --bump) BUMP_OVERRIDE="$2"; shift 2 ;;
    --version) EXPLICIT_VERSION="${2#v}"; shift 2 ;;
    --notes) PRINT_NOTES="true"; shift ;;
    *) echo "Unknown argument: $1" >&2; exit 1 ;;
  esac
done

PREV_TAG="$(git tag --list 'v[0-9]*.[0-9]*.[0-9]*' --sort=-v:refname | head -n 1 || true)"
HEAD_MSG="$(git log -1 --pretty=%B 2>/dev/null || true)"

if [[ -n "$PREV_TAG" ]]; then
  RANGE="${PREV_TAG}..HEAD"
  BASE_VER="${PREV_TAG#v}"
else
  RANGE="HEAD"
  BASE_VER="0.0.0"
fi

IFS='.' read -r MAJOR MINOR PATCH <<< "${BASE_VER%%-*}"
MAJOR="${MAJOR:-0}"
MINOR="${MINOR:-0}"
PATCH="${PATCH:-0}"

COMMIT_COUNT="$(git rev-list --count "$RANGE" 2>/dev/null || echo 0)"
BUILD_NUMBER="$(git rev-list --count HEAD 2>/dev/null || echo 1)"

if [[ "$PRINT_NOTES" == "true" ]]; then
  NOTES_RANGE="$RANGE"
  if [[ -n "$PREV_TAG" ]]; then
    HEAD_SHA="$(git rev-parse HEAD 2>/dev/null || true)"
    TAG_SHA="$(git rev-parse "${PREV_TAG}^{commit}" 2>/dev/null || true)"
    if [[ -n "$HEAD_SHA" && "$HEAD_SHA" == "$TAG_SHA" ]]; then
      OLDER_TAG="$(git tag --list 'v[0-9]*.[0-9]*.[0-9]*' --sort=-v:refname | sed -n '2p' || true)"
      if [[ -n "$OLDER_TAG" ]]; then
        NOTES_RANGE="${OLDER_TAG}..HEAD"
      else
        NOTES_RANGE="HEAD"
      fi
    fi
  fi

  echo "## What's Changed"
  echo ""
  FEATURES="$(git log "$NOTES_RANGE" --pretty=format:'- %s (%h)' --grep='^feat' --extended-regexp 2>/dev/null || true)"
  FIXES="$(git log "$NOTES_RANGE" --pretty=format:'- %s (%h)' --grep='^fix' --extended-regexp 2>/dev/null || true)"
  OTHER="$(git log "$NOTES_RANGE" --pretty=format:'- %s (%h)' --invert-grep --grep='^(feat|fix|chore\(release\))' --extended-regexp 2>/dev/null || true)"

  if [[ -n "$FEATURES" ]]; then
    echo "### ✨ New Features"
    echo "$FEATURES"
    echo ""
  fi
  if [[ -n "$FIXES" ]]; then
    echo "### 🐛 Bug Fixes"
    echo "$FIXES"
    echo ""
  fi
  if [[ -n "$OTHER" ]]; then
    echo "### 🔧 Improvements & Maintenance"
    echo "$OTHER"
    echo ""
  fi
  if [[ -z "$FEATURES" && -z "$FIXES" && -z "$OTHER" ]]; then
    echo "- Initial Lucentra Studio release."
  fi
  exit 0
fi

SHOULD_RELEASE="true"
BUMP_KIND="none"

if [[ -n "$EXPLICIT_VERSION" ]]; then
  NEXT_VERSION="$EXPLICIT_VERSION"
  BUMP_KIND="explicit"
else
  if [[ "$BUMP_OVERRIDE" == "auto" ]]; then
    if echo "$HEAD_MSG" | grep -qiE '\[skip release\]|\[no release\]'; then
      SHOULD_RELEASE="false"
    elif [[ "$COMMIT_COUNT" -eq 0 && -n "$PREV_TAG" ]]; then
      SHOULD_RELEASE="false"
    fi
  fi

  if [[ "$SHOULD_RELEASE" == "true" ]]; then
    if [[ -z "$PREV_TAG" && "$BUMP_OVERRIDE" == "auto" ]]; then
      MAJOR=1; MINOR=0; PATCH=0
      BUMP_KIND="initial"
    else
      case "$BUMP_OVERRIDE" in
        major)
          MAJOR=$((MAJOR + 1)); MINOR=0; PATCH=0; BUMP_KIND="major" ;;
        minor)
          MINOR=$((MINOR + 1)); PATCH=0; BUMP_KIND="minor" ;;
        patch)
          PATCH=$((PATCH + 1)); BUMP_KIND="patch" ;;
        auto)
          LOG_TEXT="$(git log "$RANGE" --pretty=format:'%s%n%b' 2>/dev/null || true)"
          if echo "$LOG_TEXT" | grep -qE '(^BREAKING CHANGE:|^[a-z]+(\([^)]+\))?!:)'; then
            MAJOR=$((MAJOR + 1)); MINOR=0; PATCH=0; BUMP_KIND="major"
          elif echo "$LOG_TEXT" | grep -qE '^feat(\([^)]+\))?:'; then
            MINOR=$((MINOR + 1)); PATCH=0; BUMP_KIND="minor"
          else
            PATCH=$((PATCH + 1)); BUMP_KIND="patch"
          fi
          ;;
        *)
          echo "Unsupported bump kind: $BUMP_OVERRIDE" >&2; exit 1 ;;
      esac
    fi
  fi
  NEXT_VERSION="${MAJOR}.${MINOR}.${PATCH}"
fi

NEXT_TAG="v${NEXT_VERSION}"

echo "SHOULD_RELEASE=${SHOULD_RELEASE}"
echo "PREV_TAG=${PREV_TAG}"
echo "NEXT_VERSION=${NEXT_VERSION}"
echo "NEXT_TAG=${NEXT_TAG}"
echo "BUMP_KIND=${BUMP_KIND}"
echo "BUILD_NUMBER=${BUILD_NUMBER}"
