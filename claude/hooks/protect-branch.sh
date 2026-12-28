#!/bin/bash

# PreToolUse hook: block direct commits to main / develop.
# Input: tool call as JSON (stdin). Output: a deny decision as JSON, or nothing.
#
# The branch checked is that of the repository the commit goes to: `cd`,
# `git -C`, and a branch switched to earlier in the same command are followed.
# This guards against slips, not evasion: a path that cannot be read from the
# command (such as one from a command substitution) is allowed.
#
# To allow direct commits in a repository that is meant to be edited on main:
#   git -C <repo> config claude.allowProtectedCommit true

input=$(cat)

[ "$(jq -r '.tool_name // empty' <<< "$input")" = "Bash" ] || exit 0
command=$(jq -r '.tool_input.command // empty' <<< "$input")
case "$command" in
  *git*commit*) ;;
  *) exit 0 ;;
esac

SEP=$'\037'

# Split the command into simple commands, one per line, with words joined by
# SEP. Heredoc bodies and comments are dropped, and quotes are resolved.
split_command() {
  awk -v SEP="$SEP" -v SQ="'" '
    function end_word() { if (started) { line = line (words++ ? SEP : "") word }; word = ""; started = 0 }
    function end_command() { end_word(); if (words) print line; line = ""; words = 0 }
    heredoc != "" {
      body = $0
      sub(/^\t+/, "", body)
      if (body == heredoc) heredoc = ""
      next
    }
    {
      rest = $0
      gsub(/<<</, "", rest)
      if (match(rest, /<<-?[ \t]*["\\\047]?[A-Za-z_][A-Za-z0-9_]*/)) {
        heredoc = substr(rest, RSTART, RLENGTH)
        gsub(/[^A-Za-z0-9_]/, "", heredoc)
      }
      n = length($0)
      continued = 0
      for (i = 1; i <= n; i++) {
        c = substr($0, i, 1)
        if (quote != "") {
          if (c == quote) quote = ""
          else if (c == "\\" && quote == "\"" && i < n) word = word substr($0, ++i, 1)
          else word = word c
        }
        else if (c == "\\") {
          if (i == n) continued = 1
          else { word = word substr($0, ++i, 1); started = 1 }
        }
        else if (c == SQ || c == "\"") { quote = c; started = 1 }
        else if (c == " " || c == "\t") end_word()
        else if (c == "#" && !started) break
        else if (index(";&|()", c)) end_command()
        else { word = word c; started = 1 }
      }
      if (quote != "") word = word " "
      else if (!continued) end_command()
    }
    END { end_command() }
  ' <<< "$command"
}

names=()
values=()

# Print a word with a leading ~ or $NAME expanded.
expand() {
  local word=$1 name rest i
  # shellcheck disable=SC2088  # a literal ~ from the command text
  case "$word" in
    '~' | '~/'*) printf '%s' "$HOME${word#\~}"; return ;;
  esac
  if [[ $word =~ ^\$\{?([A-Za-z_][A-Za-z0-9_]*)\}?(/.*)?$ ]]; then
    name=${BASH_REMATCH[1]}
    rest=${BASH_REMATCH[2]}
    for ((i = ${#names[@]} - 1; i >= 0; i--)); do
      [ "${names[i]}" = "$name" ] && { printf '%s' "${values[i]}$rest"; return; }
    done
    [ -n "${!name}" ] && { printf '%s' "${!name}$rest"; return; }
  fi
  printf '%s' "$word"
}

# Print the directory reached by going to $2 from $1.
resolve() {
  local path
  path=$(expand "$2")
  case "$path" in
    /*) printf '%s' "$path" ;;
    *) printf '%s' "$1/$path" ;;
  esac
}

deny() {
  jq -n --arg r "Direct commits to $1 are not allowed ($2). Create a branch first.

Example: git switch -c feature/your-feature-name" \
    '{hookSpecificOutput:{hookEventName:"PreToolUse",permissionDecision:"deny",permissionDecisionReason:$r}}'
  exit 0
}

cwd=$(jq -r '.cwd // empty' <<< "$input")
cwd=${cwd:-$PWD}
# The last branch switch seen: the hook runs before the command does.
switched_root=""
switched_branch=""

while IFS= read -r line; do
  IFS=$SEP read -r -a words <<< "$line"
  i=0
  while [ "$i" -lt "${#words[@]}" ]; do
    word=${words[i]}
    if [[ $word =~ ^([A-Za-z_][A-Za-z0-9_]*)=(.*)$ ]]; then
      name=${BASH_REMATCH[1]}
      value=$(expand "${BASH_REMATCH[2]}")
      names+=("$name")
      values+=("$value")
    else
      case "$word" in
        if | then | elif | else | while | until | do | '{' | '!' | time | env | command | rtk | proxy) ;;
        *) break ;;
      esac
    fi
    i=$((i + 1))
  done

  case "${words[i]}" in
    cd)
      cwd=$(resolve "$cwd" "${words[i + 1]:-$HOME}")
      continue
      ;;
    git) i=$((i + 1)) ;;
    *) continue ;;
  esac

  dir=$cwd
  while [[ ${words[i]} == -* ]]; do
    case "${words[i]}" in
      -C) dir=$(resolve "$dir" "${words[i + 1]}"); i=$((i + 2)) ;;
      -c | --git-dir | --work-tree | --namespace) i=$((i + 2)) ;;
      *) i=$((i + 1)) ;;
    esac
  done

  subcommand=${words[i]}
  case "$subcommand" in
    commit | switch | checkout) ;;
    *) continue ;;
  esac
  root=$(git -C "$dir" rev-parse --show-toplevel 2> /dev/null) || continue

  if [ "$subcommand" != commit ]; then
    target=""
    for ((j = i + 1; j < ${#words[@]}; j++)); do
      case "${words[j]}" in
        -b | -B | -c | -C | --create | --force-create | --orphan) target=${words[j + 1]}; break ;;
        --) break ;;
        -*) ;;
        *)
          git -C "$root" show-ref --verify --quiet "refs/heads/${words[j]}" && target=${words[j]}
          break
          ;;
      esac
    done
    if [ -n "$target" ]; then
      switched_root=$root
      switched_branch=$target
    fi
    continue
  fi

  if [ "$root" = "$switched_root" ]; then
    branch=$switched_branch
  else
    branch=$(git -C "$root" rev-parse --abbrev-ref HEAD 2> /dev/null)
  fi
  case "$branch" in
    main | develop)
      [ "$(git -C "$root" config --type=bool claude.allowProtectedCommit 2> /dev/null)" = true ] || deny "$branch" "$root"
      ;;
  esac
done < <(split_command)

exit 0
