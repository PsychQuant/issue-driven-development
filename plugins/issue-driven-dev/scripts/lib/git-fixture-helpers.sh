#!/usr/bin/env bash
# Test-only Git sandbox (#452). Source, then call git_fixture_setup BEFORE any
# Git command. It changes only this suite's process environment, never the
# invoking shell or its repository. See tests/git-fixture-isolation/README.md.

git_fixture_die() {
  printf 'FATAL: Git fixture %s\n' "$1" >&2
  exit 1
}

git_fixture_clear_environment() {
  # No Git invocation before this loop: even rev-parse can reject malformed
  # GIT_CONFIG_COUNT/PARAMETERS. Clear ALL GIT_* names (including config pairs,
  # templates, trace destinations, identity, object storage and future names).
  # Expand names only; never read or print the caller's values. Bash 3.2-safe.
  local fixture_name
  for fixture_name in ${!GIT_@}; do
    unset "$fixture_name" || git_fixture_die 'cannot clear inherited environment'
  done
}

git_fixture_mktemp() { # [absolute mktemp template]; stdout = existing directory
  local fixture_dir
  if [ "$#" -eq 0 ]; then
    set -- "${IDD_GIT_FIXTURE_ROOT:?call git_fixture_setup first}/repo-XXXXXX"
  fi
  fixture_dir=$(command mktemp -d "$@") || git_fixture_die 'mktemp -d failed'
  case "$fixture_dir" in
    /*) [ "$fixture_dir" != / ] && [ -d "$fixture_dir" ] && [ ! -L "$fixture_dir" ] \
          || git_fixture_die 'mktemp returned an invalid directory' ;;
    *) git_fixture_die 'mktemp returned an invalid directory' ;;
  esac
  (cd -- "$fixture_dir" && pwd -P) || git_fixture_die 'cannot resolve temp directory'
}

git_fixture_cleanup() {
  # setup owns this path; callers must not overwrite it. No global EXIT trap is
  # exported to child shells. A suite with its own trap must call this as well.
  if [ -n "${IDD_GIT_FIXTURE_ROOT:-}" ] && [ -d "$IDD_GIT_FIXTURE_ROOT" ]; then
    /bin/chmod -R u+rwX "$IDD_GIT_FIXTURE_ROOT" 2>/dev/null || :
    rm -rf -- "$IDD_GIT_FIXTURE_ROOT"
  fi
}

git_fixture_setup() {
  git_fixture_clear_environment
  IDD_GIT_FIXTURE_ROOT=$(git_fixture_mktemp "${TMPDIR:-/tmp}/idd-git-fixtures-XXXXXX") || exit 1
  trap git_fixture_cleanup EXIT
  # TMPDIR can itself live inside a checkout. A deliberately non-Git fixture
  # must not discover that ancestor repository when Git walks upwards.
  case "$IDD_GIT_FIXTURE_ROOT" in
    *:*) git_fixture_die 'temp path contains the Git ceiling separator' ;;
  esac
  export GIT_CEILING_DIRECTORIES="$IDD_GIT_FIXTURE_ROOT"
  # Temporary files of the programs under test land below the ceiling too, and
  # go with the root. (`mktemp -d` without a template ignores TMPDIR on macOS:
  # a suite uses git_fixture_mktemp.)
  export TMPDIR="$IDD_GIT_FIXTURE_ROOT/tmp"
  # Everything Git reads outside a repository is private and empty. These are
  # replacements, not settings: a setting such as core.hooksPath=/dev/null or
  # core.attributesFile=/dev/null would also switch off the hook or the
  # attributes file that a test of that very thing puts in place, and the test
  # would go on passing. HOME and the real config files are never changed.
  export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_SYSTEM=/dev/null GIT_ATTR_NOSYSTEM=1
  export GIT_CONFIG_GLOBAL="$IDD_GIT_FIXTURE_ROOT/config"
  export XDG_CONFIG_HOME="$IDD_GIT_FIXTURE_ROOT/xdg"   # its git/ignore and git/attributes are read by default
  export GIT_TEMPLATE_DIR="$IDD_GIT_FIXTURE_ROOT/template"
  # The template brings no hook; it has the two directories tests write into, and a config that every repository
  # made from it starts with (#838): no background maintenance and no auto gc. `git commit` can otherwise start
  # `git maintenance run --auto`, whose lock file under .git/objects comes and goes while a suite copies the
  # repository with `cp -R`. The template reaches `git init` and `git clone` alike, and a suite that empties or
  # replaces the global config below (rest-queue does) does not undo it.
  { mkdir -p -- "$TMPDIR" "$XDG_CONFIG_HOME" "$GIT_TEMPLATE_DIR/info" "$GIT_TEMPLATE_DIR/hooks" &&
    : > "$GIT_TEMPLATE_DIR/info/exclude" &&
    printf '[maintenance]\n\tauto = false\n[gc]\n\tauto = 0\n' > "$GIT_TEMPLATE_DIR/config"; } \
    || git_fixture_die 'cannot create private directories'
  printf '[user]\n\tname = IDD Fixture\n\temail = fixture@example.invalid\n[maintenance]\n\tauto = false\n[gc]\n\tauto = 0\n' \
    > "$GIT_CONFIG_GLOBAL" || git_fixture_die 'cannot write private config'
}

git_fixture_place() { # path that may not exist yet → FIXTURE_PLACE: the same path with every link resolved
  # The existing part is resolved before anything is created, so a link that
  # leads out of the sandbox is refused before a directory is made behind it.
  # "x" keeps a newline at the end of a directory name.
  local fixture_have="$1" fixture_rest=""
  case "/$1/" in */../*) git_fixture_die 'path has a parent component' ;; esac
  while [ ! -d "$fixture_have" ]; do
    { [ ! -e "$fixture_have" ] && [ ! -L "$fixture_have" ]; } || git_fixture_die 'path is not a directory'
    fixture_rest="/${fixture_have##*/}$fixture_rest"
    case "$fixture_have" in
      */*) fixture_have="${fixture_have%/*}"; [ -n "$fixture_have" ] || fixture_have=/ ;;
      *) fixture_have=. ;;
    esac
  done
  fixture_have=$(cd -- "$fixture_have" && pwd -P && printf x) || git_fixture_die 'cannot resolve path'
  FIXTURE_PLACE="${fixture_have%?x}$fixture_rest"
  case "$FIXTURE_PLACE" in
    "${IDD_GIT_FIXTURE_ROOT:?call git_fixture_setup first}"/*) ;;
    *) git_fixture_die 'init path is outside the sandbox' ;;
  esac
}

git_fixture_init() { # directory under the sandbox root (made when missing), then init options
  local fixture_path fixture_bare="" fixture_separate="" fixture_value="" fixture_arg FIXTURE_PLACE=""
  { [ "$#" -ge 1 ] && [ -n "$1" ]; } || git_fixture_die 'init requires a nonempty path'
  # setup cleared these; one that is set again would send init to another repository
  [ -z "${GIT_DIR+x}${GIT_WORK_TREE+x}${GIT_COMMON_DIR+x}${GIT_INDEX_FILE+x}${GIT_OBJECT_DIRECTORY+x}" ] \
    || git_fixture_die 'init with a repository location in the environment'
  git_fixture_place "$1"; fixture_path="$FIXTURE_PLACE"
  shift
  # Only what the suites use reaches git. Anything else is refused, a second path above all: git init takes its
  # last argument for the repository, whatever -C says, and would make (or reinitialize) that one unchecked.
  for fixture_arg in "$@"; do
    if [ -n "$fixture_value" ]; then
      case "$fixture_arg" in
        ''|-*) git_fixture_die 'init option -b needs a branch name' ;;
      esac
      fixture_value=""
      continue
    fi
    case "$fixture_arg" in
      -b) fixture_value=1 ;;
      --bare) fixture_bare=1 ;;
      --object-format=sha1|--object-format=sha256) ;;
      --separate-git-dir=/*)
        [ -z "$fixture_separate" ] || git_fixture_die 'init takes one --separate-git-dir'
        git_fixture_place "${fixture_arg#*=}"; fixture_separate="$FIXTURE_PLACE" ;;
      *) git_fixture_die 'init takes -b <name>, --bare, --object-format=<sha1|sha256>, --separate-git-dir=<absolute directory>' ;;
    esac
  done
  [ -z "$fixture_value" ] || git_fixture_die 'init option -b needs a branch name'
  # Do not reinitialize a checkout or follow a .git symlink/gitfile, including a
  # linked worktree. An ordinary fixture may already contain non-Git files.
  if [ -e "$fixture_path/.git" ] || [ -L "$fixture_path/.git" ] || [ -e "$fixture_path/HEAD" ] \
    || { [ -n "$fixture_separate" ] && [ -e "$fixture_separate/HEAD" ]; }; then
    git_fixture_die 'init target already has Git metadata'
  fi
  # The directory that becomes the Git directory holds none of its parts yet: an `objects` that is a link would
  # send every later object to where it leads.
  local fixture_gitdir="${fixture_separate:-${fixture_bare:+$fixture_path}}" fixture_part
  for fixture_part in objects refs hooks info config packed-refs; do
    [ -n "$fixture_gitdir" ] || break
    { [ ! -e "$fixture_gitdir/$fixture_part" ] && [ ! -L "$fixture_gitdir/$fixture_part" ]; } \
      || git_fixture_die 'init target already has Git metadata'
  done
  mkdir -p -- "$fixture_path" || git_fixture_die 'cannot create init path'
  git -C "$fixture_path" init -q "$@" || git_fixture_die 'init failed'
  if [ -n "$fixture_separate" ]; then [ -f "$fixture_path/.git" ] && [ -f "$fixture_separate/HEAD" ]
  elif [ -n "$fixture_bare" ]; then [ -f "$fixture_path/HEAD" ]
  else [ -f "$fixture_path/.git/HEAD" ]
  fi || git_fixture_die 'init did not make the requested repository'
}
