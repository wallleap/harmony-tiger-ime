#!/usr/bin/env bash

# Keep the same version-code slots as HarkForward. Stable sorts after all of its betas.
version_parse() {
  local pattern='^v?(0|[1-9][0-9]?)\.(0|[1-9][0-9]{0,2})\.(0|[1-9][0-9]{0,2})(-beta\.([1-9][0-9]?))?$'
  [[ $1 =~ $pattern ]] || return 1

  VERSION_MAJOR=${BASH_REMATCH[1]}
  VERSION_MINOR=${BASH_REMATCH[2]}
  VERSION_PATCH=${BASH_REMATCH[3]}
  VERSION_BETA=${BASH_REMATCH[5]:-}
  VERSION_BASE=$VERSION_MAJOR.$VERSION_MINOR.$VERSION_PATCH
  VERSION_TAG=v$VERSION_BASE
  VERSION_APP_NAME=$VERSION_BASE
  VERSION_STAGE=stable
  local slot=99
  if [[ -n $VERSION_BETA ]]; then
    (( VERSION_BETA <= 98 )) || return 1
    VERSION_TAG+=-beta.$VERSION_BETA
    VERSION_APP_NAME+=.$VERSION_BETA
    VERSION_STAGE=beta
    slot=$VERSION_BETA
  fi
  VERSION_CODE=$(( (VERSION_MAJOR * 1000000 + VERSION_MINOR * 1000 + VERSION_PATCH) * 100 + slot ))
  (( VERSION_CODE <= 2147483647 ))
}

release_baseline() (
  local target=$1 commit=$2 tag
  version_parse "$target" || return 1
  local current_base=$VERSION_BASE current_stage=$VERSION_STAGE current_code=$VERSION_CODE
  local stable='' beta='' stable_code=-1 beta_code=-1
  while IFS= read -r tag; do
    version_parse "$tag" || continue
    (( VERSION_CODE < current_code )) || continue
    if [[ $VERSION_STAGE == stable ]] && (( VERSION_CODE > stable_code )); then
      stable=$tag
      stable_code=$VERSION_CODE
    elif [[ $VERSION_STAGE == beta && $VERSION_BASE == "$current_base" ]] && (( VERSION_CODE > beta_code )); then
      beta=$tag
      beta_code=$VERSION_CODE
    fi
  done < <(git tag --merged "$commit" --list 'v[0-9]*')

  if [[ $current_stage == beta && -n $beta ]]; then
    printf '%s\n' "$beta"
  else
    printf '%s\n' "$stable"
  fi
)
