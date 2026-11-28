#!/usr/bin/env bash
set -euo pipefail

# Bump the patch version in Chart.yaml for each Helm chart modified in the current working tree,
# or for explicitly passed chart directories.

chart_dirs=()

if [ "$#" -gt 0 ]; then
  chart_dirs=("$@")
else
  while IFS= read -r file; do
    if [[ "$file" =~ ^(charts/[^/]+)/ ]]; then
      chart_dirs+=("${BASH_REMATCH[1]}")
    fi
  done < <(
    {
      git diff --name-only
      git diff --cached --name-only
    } | sort -u
  )
fi

if [ "${#chart_dirs[@]}" -eq 0 ]; then
  echo "No modified Helm charts found; skipping version bump."
  exit 0
fi

# Deduplicate chart directories
unique_dirs=()
while IFS= read -r dir; do
  [ -n "$dir" ] && unique_dirs+=("$dir")
done < <(printf '%s\n' "${chart_dirs[@]}" | sort -u)

for chart_dir in "${unique_dirs[@]}"; do
  chart_file="${chart_dir}/Chart.yaml"
  if [ ! -f "$chart_file" ]; then
    continue
  fi

  current_version=$(awk '/^version:/ { gsub(/["'\'']/, "", $2); print $2; exit }' "$chart_file")
  if [[ ! "$current_version" =~ ^([0-9]+)\.([0-9]+)\.([0-9]+)$ ]]; then
    echo "Unsupported semver format in ${chart_file}: '${current_version}'" >&2
    exit 1
  fi

  major="${BASH_REMATCH[1]}"
  minor="${BASH_REMATCH[2]}"
  patch="${BASH_REMATCH[3]}"
  new_version="${major}.${minor}.$((patch + 1))"

  tmp_file="$(mktemp)"
  awk -v new_ver="$new_version" '
    !done && /^version:/ {
      print "version: " new_ver
      done = 1
      next
    }
    { print }
  ' "$chart_file" > "$tmp_file"
  mv "$tmp_file" "$chart_file"

  echo "Bumped ${chart_file}: ${current_version} -> ${new_version}"
done
