#!/bin/bash

# PreToolUse hook: block direct commits to main / develop.
# Input: tool call as JSON (stdin). Output: a deny decision as JSON, or nothing.
#
# The branch checked is that of the repository the commit goes to: directory
# changes, `git -C`, and branch switches earlier in the same command are
# followed. This guards against slips, not evasion: a path that cannot be read
# from the command (a command substitution, a `for` variable) is allowed.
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
# SEP. Subshell parentheses get a line of their own. Heredoc bodies and
# comments are dropped, and quotes are resolved.
split_command() {
  awk -v SEP="$SEP" -v SQ="'" '
    function end_word() { if (started) { out = out (words++ ? SEP : "") word }; word = ""; started = 0 }
    function end_command() { end_word(); if (words) print out; out = ""; words = 0 }

    # Read the heredoc delimiter that starts at position p of text, and set
    # body_end to the line that closes it (0 if there is none, as for a shift
    # operator). Returns the position of the last character of the delimiter.
    function read_heredoc(text, p,    q, delimiter, body, k) {
      if (substr(text, p, 1) == "-") p++
      while (substr(text, p, 1) ~ /[ \t]/) p++
      q = substr(text, p, 1)
      if (q == SQ || q == "\"") {
        p++
        while (p <= length(text) && substr(text, p, 1) != q) delimiter = delimiter substr(text, p++, 1)
      } else {
        while (p <= length(text) && substr(text, p, 1) !~ /[ \t;&|()<>]/) delimiter = delimiter substr(text, p++, 1)
        gsub(/\\/, "", delimiter)
        p--
      }
      body_end = 0
      for (k = at + 1; delimiter != "" && k <= NR; k++) {
        body = lines[k]
        sub(/^\t+/, "", body)
        if (body == delimiter) { body_end = k; break }
      }
      return p
    }

    { lines[NR] = $0 }

    END {
      for (at = 1; at <= NR; at++) {
        text = lines[at]
        n = length(text)
        skip_to = 0
        continued = 0
        for (i = 1; i <= n; i++) {
          c = substr(text, i, 1)
          two = substr(text, i, 2)
          if (quote == SQ) {
            if (c == SQ) quote = ""
            else word = word c
          }
          else if (two == "<<" && substr(text, i, 3) == "<<<") i += 2
          else if (two == "<<" && !arithmetic && (quote == "" || substitution)) {
            last = read_heredoc(text, i + 2)
            if (body_end) { skip_to = body_end; i = last }
            else i++
          }
          else if (quote != "") {
            if (c == quote) { quote = ""; substitution = 0 }
            else if (c == "\\" && i < n) word = word substr(text, ++i, 1)
            else {
              if (two == "$(" && substr(text, i, 3) != "$((") substitution = 1
              word = word c
            }
          }
          else if (c == "\\") {
            if (i == n) continued = 1
            else { word = word substr(text, ++i, 1); started = 1 }
          }
          else if (c == SQ || c == "\"") { quote = c; started = 1 }
          else if (c == " " || c == "\t") end_word()
          else if (c == "#" && !started) break
          else if (two == "((") { end_command(); arithmetic = 1; i++ }
          else if (two == "))" && arithmetic) { end_command(); arithmetic = 0; i++ }
          else if (c == "(" || c == ")") { end_command(); print c }
          else if (index(";&|", c)) end_command()
          else { word = word c; started = 1 }
        }
        if (quote != "") word = word " "
        else if (!continued) end_command()
        if (skip_to) at = skip_to
      }
      end_command()
    }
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
    [ -n "$(printenv "$name")" ] && { printf '%s' "$(printenv "$name")$rest"; return; }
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
old_cwd=$cwd
subshells=()
pushed=()
# Branch switches seen so far, since the hook runs before the command does.
switch_roots=()
switch_branches=()
switch_previous=()

# Set branch and previous_branch to those of the repository at $1.
find_branch() {
  local j
  for ((j = ${#switch_roots[@]} - 1; j >= 0; j--)); do
    if [ "${switch_roots[j]}" = "$1" ]; then
      branch=${switch_branches[j]}
      previous_branch=${switch_previous[j]}
      return
    fi
  done
  branch=$(git -C "$1" rev-parse --abbrev-ref HEAD 2> /dev/null)
  previous_branch=$(git -C "$1" rev-parse --abbrev-ref '@{-1}' 2> /dev/null)
}

# Set target to the branch that `git $1 ${@:3}` in the repository at $2
# switches to, or to nothing if it restores files instead.
find_switch_target() {
  local subcommand=$1 root=$2
  shift 2
  target=""
  while [ $# -gt 0 ]; do
    if [[ $1 =~ ^-[a-zA-Z]*[bBcC]$ ]]; then
      target=$2
      return
    fi
    case "$1" in
      --create | --force-create | --orphan) target=$2; return ;;
      --create=* | --force-create=* | --orphan=*) target=${1#*=}; return ;;
      -d | --detach) target=HEAD; return ;;
      --) return ;;
      -) target=$previous_branch; return ;;
      -*) shift ;;
      *) break ;;
    esac
  done
  [ $# -gt 0 ] || return
  if [ "$subcommand" = checkout ]; then
    # `git checkout <tree> [--] <path>` and `git checkout <path>`
    [ $# -eq 1 ] || [[ $2 =~ ^[0-9]*[\<\>] ]] || return
    if ! git -C "$root" show-ref --verify --quiet "refs/heads/$1" &&
      [ -n "$(git -C "$dir" ls-files -- "$1" 2> /dev/null | head -n 1)" ]; then
      return
    fi
  fi
  target=$1
}

while IFS= read -r line; do
  case "$line" in
    '(')
      subshells+=("$cwd")
      continue
      ;;
    ')')
      last=$((${#subshells[@]} - 1))
      if [ "$last" -ge 0 ]; then
        cwd=${subshells[last]}
        unset "subshells[last]"
      fi
      continue
      ;;
  esac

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
        if | then | elif | else | while | until | do | '{' | '!' | time | env | command | export | local | rtk | proxy) ;;
        timeout) i=$((i + 1)) ;;
        *) break ;;
      esac
    fi
    i=$((i + 1))
  done

  case "${words[i]}" in
    cd | pushd)
      [ "${words[i]}" = pushd ] && pushed+=("$cwd")
      i=$((i + 1))
      while [[ ${words[i]} == -?* ]]; do i=$((i + 1)); done
      if [ "${words[i]}" = - ]; then
        next=$old_cwd
      else
        next=$(resolve "$cwd" "${words[i]:-$HOME}")
      fi
      old_cwd=$cwd
      cwd=$next
      continue
      ;;
    popd)
      last=$((${#pushed[@]} - 1))
      if [ "$last" -ge 0 ]; then
        cwd=${pushed[last]}
        unset "pushed[last]"
      fi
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

  find_branch "$root"

  if [ "$subcommand" != commit ]; then
    find_switch_target "$subcommand" "$root" "${words[@]:i + 1}"
    if [ -n "$target" ]; then
      switch_roots+=("$root")
      switch_branches+=("$target")
      switch_previous+=("$branch")
    fi
    continue
  fi

  case "$branch" in
    main | develop)
      [ "$(git -C "$root" config --type=bool claude.allowProtectedCommit 2> /dev/null)" = true ] || deny "$branch" "$root"
      ;;
  esac
done < <(split_command)

exit 0
