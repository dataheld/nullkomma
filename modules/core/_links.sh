# shellcheck shell=bash
# Links each file of `$bundle` at the same path, in real directories, as tools such as Quarto
# don't follow linked ones, after removing the links into the previous bundle that this one lacks.
# Whatever else is in the way is the project's, so it is reported, or deleted on request.
bundle="${bundle:?the bundle of links must be set by the caller}"
previous=.nullkomma/gcroots/links
status=0
unignored=()
conflicts=()
conflicting=()
replacing=()
if [ "${1-}" = --replace ] && [ "$#" -gt 1 ]; then
  replacing=("${@:2}")
elif [ "$#" != 0 ]; then
  echo "Usage: link-files [--replace <path>...]" >&2
  exit 1
fi
# Links without their record could not be pruned, so none are made until Git ignores it too.
blocked=
if ! git check-ignore -q -- "$previous"; then
  unignored+=("/$(dirname -- "$previous")/")
  blocked=1
fi

ours() { [[ "$(readlink -- "$1")" == /nix/store/*-nullkomma-links/"$1" ]]; }

# A path that changes between file and directory is pruned too, so it can be linked again.
prune() {
  local old path
  [ -z "$blocked" ] && old="$(readlink -- "$previous")" && [ "$old" != "$bundle" ] && [ -d "$old" ] || return 0
  while IFS= read -r -d '' path; do
    if [ ! -f "$bundle/$path" ] && [ -L "$path" ] && ours "$path"; then
      # `-f`: shells entered at once may prune the same links.
      rm -f -- "$path"
      echo "removed $path"
      rmdir -p --ignore-fail-on-non-empty -- "$(dirname -- "$path")" 2>/dev/null || true
    fi
  done < <(find -L "$old" -type f -printf '%P\0')
}

# Deletes what is in the way of the paths named by `--replace`, before any is linked.
replace() {
  local path obstacle reason
  for path in "${replacing[@]}"; do
    if [ ! -f "$bundle/$path" ]; then
      echo "Not replaced: $path, as nullkomma links no file there." >&2
      status=1
    elif in_the_way "$path"; then
      git rm -rqf --cached --ignore-unmatch -- "$obstacle"
      rm -rf -- "$obstacle"
      echo "removed $obstacle"
    fi
  done
}

# Usage: link <declared path>, a file or directory.
link() {
  local file
  while IFS= read -r -d '' file; do
    link_file "$1" "$1${file:+/$file}"
  done < <(find -L "$bundle/$1" -type f -printf '%P\0')
}

link_file() {
  local declared="$1" path="$2" obstacle reason
  if in_the_way "$path"; then
    conflicts+=("$path$reason")
    conflicting+=("$path")
  elif ! git check-ignore -q -- "$path"; then
    unignored+=("/$declared")
  elif [ -z "$blocked" ] && [ "$(readlink -- "$path")" != "$bundle/$path" ]; then
    [ -L "$path" ] || echo "linked $path"
    mkdir -p -- "$(dirname -- "$path")"
    ln -sfn -- "$bundle/$path" "$path"
  fi
}

# Sets the caller's `obstacle` to the project's file in the way of a link at $1, if any,
# and `reason` to a note on it for the report.
in_the_way() {
  local parent
  obstacle='' reason=''
  parent="$(dirname -- "$1")"
  # The topmost, so that deleting it deletes nothing outside the project.
  while [ "$parent" != . ]; do
    if [ -L "$parent" ] || { [ -e "$parent" ] && [ ! -d "$parent" ]; }; then
      obstacle="$parent"
    fi
    parent="$(dirname -- "$parent")"
  done
  if [ -n "$obstacle" ]; then
    reason=" ($obstacle is not a directory)"
  elif git ls-files --error-unmatch -- "$1" >/dev/null 2>&1; then
    obstacle="$1" reason=" (Git tracks it)"
  elif { [ -e "$1" ] || [ -L "$1" ]; } && ! ours "$1"; then
    obstacle="$1"
  fi
  [ -n "$obstacle" ]
}

finish() {
  # The record is also a garbage collector root, so links outlive `nix store gc`.
  if [ -z "$blocked" ]; then
    mkdir -p -- "$(dirname -- "$previous")"
    if command -v nix-store >/dev/null; then
      nix-store --add-root "$previous" --realise "$bundle" >/dev/null
    else
      ln -sfn -- "$bundle" "$previous"
    fi
  fi
  if [ "${#conflicts[@]}" != 0 ]; then
    {
      echo "Not linked, as files of yours are in the way:"
      printf '  %s\n' "${conflicts[@]}"
      echo "To delete what is in the way and link nullkomma's files there, run:"
      echo "  nk link-files --replace$(printf ' %q' "${conflicting[@]}")"
      echo "To keep yours, set perSystem.nullkomma.links.<path>.enable = false."
    } >&2
    status=1
  fi
  if [ "${#unignored[@]}" != 0 ]; then
    printf 'Not linked, as Git does not ignore them; add them to .gitignore:\n' >&2
    printf '%s\n' "${unignored[@]}" | sort -u >&2
    status=1
  fi
  exit "$status"
}
