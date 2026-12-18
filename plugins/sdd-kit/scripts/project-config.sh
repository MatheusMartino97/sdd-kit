#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# sdd-kit: resolve which project config to use (reference/config.md, step 1).
# Usage: project-config.sh [--repo-key | --trusted] [repo dir]   (default: current directory)
# Prints one line:
#   file <path>      a config file exists; load it
#   derived <path>   no file; derive defaults, and <path> is where to save them (outside the repo)
# --repo-key prints instead the repo key used by user-config merge_authorizations:
#   <host>/<owner>/<repo> from the origin remote, lowercased. A repo with no host remote (none, or a local
#   path) has no key: exit 3, and no merge authorization is possible for it.
# --trusted (unattended runs): never the working tree's .sdd-kit.yml (a PR head can edit it). Order:
#   $SDD_KIT_PROJECT_CONFIG; the default branch's committed .sdd-kit.yml (origin/HEAD), copied to
#   <git common dir>/sdd-kit/trusted-config.yml; the user-side file; else derived. Exit 3 when the repo has
#   .sdd-kit.yml but origin/HEAD is unknown (fix: git remote set-head origin --auto).
# User-side path: ${XDG_CONFIG_HOME:-~/.config}/sdd-kit/projects/<host>/<owner>/<repo>.yml.
# A file at the 0.3.x path projects/<owner>/<repo>.yml is still loaded, with a migration notice on stderr.
# Exit 2 when the directory is not inside a git work tree.
set -euo pipefail

key_only=0; trusted=0
if [ "${1:-}" = "--repo-key" ]; then key_only=1; shift; fi
if [ "${1:-}" = "--trusted" ]; then trusted=1; shift; fi
dir="${1:-.}"
root=$(git -C "$dir" rev-parse --show-toplevel 2>/dev/null) || { echo "project-config: not a git work tree: $dir" >&2; exit 2; }
base="${XDG_CONFIG_HOME:-$HOME/.config}/sdd-kit/projects"

url=$(git -C "$root" remote get-url origin 2>/dev/null || true)
legacy=""
if [ -n "$url" ]; then
  # Strip trailing slashes and .git, then split host and path:
  #   git@host:owner/repo | scheme://[user[:pw]@]host[:port]/owner/repo | /local/path/repo
  u=$(printf '%s' "$url" | sed -E 's#/+$##; s#\.git$##; s#/+$##')
  case "$u" in
    *://*)
      rest="${u#*://}"; hostpart="${rest%%/*}"; path="${rest#*/}"
      [ "$hostpart" = "$rest" ] && path=""
      host="${hostpart##*@}"; host="${host%%:*}"
      [ "${u%%://*}" = "file" ] && host="" ;;
    /*|.*) host=""; path="$u" ;;
    *:*)
      hostpart="${u%%:*}"; path="${u#*:}"; host="${hostpart##*@}" ;;
    *) host=""; path="$u" ;;
  esac
  path=$(printf '%s' "$path" | tr 'A-Z' 'a-z' | sed -E 's#^/+##')
  host=$(printf '%s' "$host" | tr 'A-Z' 'a-z')
  if [ -n "$host" ] && [ "${path#*/}" != "$path" ]; then
    slug="$host/$path"
    legacy=$(printf '%s' "$path" | awk -F/ '{print $(NF-1)"/"$NF}')
  else
    slug="local/$(basename "$path")"
  fi
else
  slug="local/$(basename "$root" | tr 'A-Z' 'a-z')"
fi

if [ "$key_only" = 1 ]; then
  case "$slug" in
    local/*) echo "project-config: no host remote (origin): this repo has no key, so no merge authorization is possible" >&2; exit 3 ;;
  esac
  echo "$slug"; exit 0
fi

if [ -n "${SDD_KIT_PROJECT_CONFIG:-}" ]; then
  [ -f "$SDD_KIT_PROJECT_CONFIG" ] || { echo "project-config: SDD_KIT_PROJECT_CONFIG points to a missing file: $SDD_KIT_PROJECT_CONFIG" >&2; exit 1; }
  echo "file $SDD_KIT_PROJECT_CONFIG"; exit 0
fi
if [ "$trusted" = 1 ]; then
  ref=$(git -C "$root" symbolic-ref -q refs/remotes/origin/HEAD 2>/dev/null || true)
  if [ -n "$ref" ] && git -C "$root" cat-file -e "$ref:.sdd-kit.yml" 2>/dev/null; then
    out="$(git -C "$root" rev-parse --path-format=absolute --git-common-dir)/sdd-kit/trusted-config.yml"
    mkdir -p "$(dirname "$out")"
    git -C "$root" show "$ref:.sdd-kit.yml" > "$out"
    echo "project-config: trusted config = .sdd-kit.yml at ${ref#refs/remotes/} $(git -C "$root" rev-parse --short=12 "$ref")" >&2
    echo "file $out"; exit 0
  fi
  if [ -z "$ref" ] && [ -f "$root/.sdd-kit.yml" ]; then
    echo "project-config: origin/HEAD unknown, cannot read the default branch's .sdd-kit.yml (git remote set-head origin --auto)" >&2
    exit 3
  fi
elif [ -f "$root/.sdd-kit.yml" ]; then echo "file $root/.sdd-kit.yml"; exit 0; fi

target="$base/$slug.yml"
if [ -f "$target" ]; then echo "file $target"; exit 0; fi
if [ -n "$legacy" ] && [ -f "$base/$legacy.yml" ]; then
  echo "project-config: loading the 0.3.x path $base/$legacy.yml; move it to $target (mkdir -p \"$(dirname "$target")\" && mv \"$base/$legacy.yml\" \"$target\")" >&2
  echo "file $base/$legacy.yml"; exit 0
fi
echo "derived $target"
