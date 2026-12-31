#!/usr/bin/env bash
# Create a worktree using the right tool for the current agent host:
#   - In Orca (ORCA_AGENT_SESSION_ID / CLAUDE_CODE_ENTRYPOINT=orca): orca worktree create
#   - Otherwise: git worktree add
set -euo pipefail

usage() {
  cat <<'EOF'
Usage: create-worktree.sh --repo <path> --slug <slug> [options]

Create a worktree for <repo>, using Orca when this agent runs in Orca and
git worktree otherwise.

Options:
  --repo <path>         Path to the git repository (required)
  --slug <slug>         Worktree display name; default branch is feature/<slug> (required)
  --branch <name>       Branch to create (default: feature/<slug>)
  --base-branch <ref>   Base ref (default: repo's origin/HEAD, fallback origin/main or origin/master)
  --worktree-dir <dir>  Parent directory for non-Orca worktrees (default: <repo>/.worktrees)
  --dry-run             Print the command that would run; do not create anything
  -h, --help            Show this help
EOF
}

die() { echo "error: $*" >&2; exit 1; }

REPO=""
SLUG=""
BRANCH=""
BASE_BRANCH=""
WORKTREE_DIR=""
DRY_RUN=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --repo)
      [[ $# -ge 2 ]] || die "missing value for --repo"
      REPO="$2"; shift 2 ;;
    --slug)
      [[ $# -ge 2 ]] || die "missing value for --slug"
      SLUG="$2"; shift 2 ;;
    --branch)
      [[ $# -ge 2 ]] || die "missing value for --branch"
      BRANCH="$2"; shift 2 ;;
    --base-branch)
      [[ $# -ge 2 ]] || die "missing value for --base-branch"
      BASE_BRANCH="$2"; shift 2 ;;
    --worktree-dir)
      [[ $# -ge 2 ]] || die "missing value for --worktree-dir"
      WORKTREE_DIR="$2"; shift 2 ;;
    --dry-run)
      DRY_RUN=1; shift ;;
    -h|--help)
      usage; exit 0 ;;
    *)
      echo "error: unknown option: $1" >&2; usage >&2; exit 2 ;;
  esac
done

[[ -n "$REPO" ]] || die "--repo is required"
[[ -n "$SLUG" ]] || die "--slug is required"
git -C "$REPO" rev-parse --is-inside-work-tree >/dev/null 2>&1 || die "not a git repository: $REPO"
REPO="$(git -C "$REPO" rev-parse --show-toplevel)"
REPO="$(cd "$REPO" && pwd -P)"
BRANCH="${BRANCH:-feature/$SLUG}"

resolve_base() {
  local ref=""
  ref="$(git -C "$REPO" symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null || true)"
  if [[ -z "$ref" ]]; then
    if git -C "$REPO" show-ref --verify --quiet refs/remotes/origin/main; then
      ref="origin/main"
    elif git -C "$REPO" show-ref --verify --quiet refs/remotes/origin/master; then
      ref="origin/master"
    else
      ref="HEAD"
    fi
  fi
  printf '%s\n' "$ref"
}

BASE="${BASE_BRANCH:-$(resolve_base)}"
git -C "$REPO" rev-parse --verify --quiet "${BASE}^{commit}" >/dev/null \
  || die "base ref not found in $REPO: $BASE"

in_orca() {
  [[ -n "${ORCA_AGENT_SESSION_ID:-}" || "${CLAUDE_CODE_ENTRYPOINT:-}" == "orca" ]]
}

if in_orca; then
  command -v orca >/dev/null 2>&1 || die "running in Orca but 'orca' is not on PATH"
  command -v python3 >/dev/null 2>&1 || die "python3 is required to parse Orca JSON output"

  selector="$(orca repo list --json | REPO="$REPO" python3 -c '
import json, os, sys
repo = os.path.realpath(os.environ["REPO"])
data = json.load(sys.stdin)
for r in data.get("result", {}).get("repos", []):
    if os.path.realpath(r.get("path", "")) == repo:
        print("id:" + r["id"])
        break
')"
  [[ -n "$selector" ]] || die "repository is not registered in Orca: run 'orca repo add $REPO' first"

  existing="$(orca worktree list --json | SLUG="$SLUG" BRANCH="$BRANCH" python3 -c '
import json, os, sys
slug = os.environ["SLUG"]
branch = "refs/heads/" + os.environ["BRANCH"]
data = json.load(sys.stdin)
for w in data.get("result", {}).get("worktrees", []):
    if w.get("displayName") == slug or w.get("branch") == branch:
        print("%s|%s|%s" % (w.get("displayName", ""), w.get("branch", ""), w.get("path", "")))
        break
')"
  if [[ -n "$existing" ]]; then
    IFS='|' read -r existing_name existing_branch existing_path <<<"$existing"
    die "Orca worktree collision: name=$existing_name branch=$existing_branch path=$existing_path. Reuse it or remove it with: orca worktree rm --worktree path:$existing_path --json"
  fi

  if git -C "$REPO" show-ref --verify --quiet "refs/heads/$BRANCH"; then
    die "local branch already exists: $BRANCH (Orca would create a suffixed duplicate); reuse it or choose another --branch"
  fi

  cmd=(orca worktree create --repo "$selector" --name "$SLUG" --branch "$BRANCH" --base-branch "$BASE" --json)
  if (( DRY_RUN )); then
    printf 'dry-run:'
    printf ' %q' "${cmd[@]}"
    printf '\n'
    exit 0
  fi

  out="$("${cmd[@]}")"
  printf '%s' "$out" | BRANCH="$BRANCH" python3 -c '
import json, os, sys
data = json.load(sys.stdin)
w = data["result"]["worktree"]
want = os.environ["BRANCH"]
got = w["branch"].removeprefix("refs/heads/")
print("path=" + w["path"])
print("branch=" + got)
print("host=orca")
if got != want:
    print("warning: Orca created branch %r instead of %r (name/branch collision); inspect and remove the duplicate" % (got, want), file=sys.stderr)
    sys.exit(3)
'
else
  if git -C "$REPO" show-ref --verify --quiet "refs/heads/$BRANCH"; then
    die "local branch already exists: $BRANCH; reuse it or choose another --branch"
  fi

  root="${WORKTREE_DIR:-$REPO/.worktrees}"
  wt_path="$root/$BRANCH"
  [[ ! -e "$wt_path" ]] || die "worktree path already exists: $wt_path"

  cmd=(git -C "$REPO" worktree add -b "$BRANCH" "$wt_path" "$BASE")
  if (( DRY_RUN )); then
    printf 'dry-run:'
    printf ' %q' "${cmd[@]}"
    printf '\n'
    exit 0
  fi

  mkdir -p "$(dirname "$wt_path")"
  "${cmd[@]}" >/dev/null
  echo "path=$wt_path"
  echo "branch=$BRANCH"
  echo "host=git"
fi
