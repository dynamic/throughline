#!/bin/sh
# throughline — SessionStart orientation.
#
# When a project is throughline-active, inject a short context block at session
# start: a pointer to the durable HANDOFF.md plus live git state. This automates
# the cheap half of orientation; it complements Claude Code's native MEMORY.md
# auto-load (global durable facts) with project-level state. Cheap, offline.
#
# An empty SessionStart matcher fires on every source, including `compact`, so
# this also runs right after a context compaction. On that path it points Claude
# back at the on-disk action buffer for the CURRENT session, which survives the
# compaction even though the conversation was summarized. Always exits 0.

DIR=$(unset CDPATH; cd -- "$(dirname -- "$0")" && pwd)
. "${CLAUDE_PLUGIN_ROOT:-$DIR/..}/hooks/_lib.sh" 2>/dev/null || . "$DIR/_lib.sh"

# --doctor (issue #71): a read-only diagnostic report for "why isn't capture
# firing" / "where does my data live", so answering that no longer requires
# reading _lib.sh and reasoning through the precedence rules by hand. Checked
# before the THROUGHLINE_DISABLE kill switch below (not after): the disable
# being set is exactly the state someone runs --doctor to discover, so the
# kill switch must not swallow this path the way it swallows normal
# SessionStart output. Reads no stdin, writes nothing (in particular, never
# calls tl_active() - that function's job is to bootstrap the data dir as a
# side effect, which a diagnostic must not do), and exits before any of the
# normal SessionStart flow below runs.
if [ "${1:-}" = "--doctor" ]; then
  root=$(tl_root)
  tl_resolve_data_root
  droot="$_tl_data_root"
  data=$(tl_data_dir)

  # Same canonicalize-then-compare the worktree-sharing notice below uses
  # (issue #42) - $root is deliberately non-canonical (tl_root()'s doc
  # comment), so comparing it to $droot raw would false-positive "shared" on
  # every macOS project via the /tmp -> /private/tmp symlink alone.
  if [ "$droot" = "$(_tl_canonicalize_path "$root")" ]; then
    shared="no"
  else
    shared="yes (this is a linked worktree; data is shared with the main working tree)"
  fi

  if tl_disabled; then
    state="disabled"
    reason="THROUGHLINE_DISABLE=${THROUGHLINE_DISABLE}"
  elif [ -f "$droot/.throughlineignore" ] || [ -f "$root/.throughlineignore" ]; then
    state="ignored"
    reason=".throughlineignore present"
  elif tl_data_exists; then
    state="active"
    reason="data directory already exists"
  else
    state="would-bootstrap"
    reason="no data directory yet - the next hook run will create one"
    # Walk up to the nearest existing ancestor and probe its writability -
    # without this, --doctor could not distinguish an ordinary not-yet-
    # activated project from the one state a real hook run treats as
    # bootstrap-failed (permissions, disk full; see the warning below at
    # $_tl_active_reason = "bootstrap-failed"), in exactly the scenario
    # ("why isn't capture firing") this diagnostic exists to explain. Pure
    # parameter expansion, not dirname, for the same no-extra-deps reason as
    # the buffer-count loop below - safe to loop unbounded since $data is
    # always absolute (derived from tl_root(), which is always the cwd or
    # $CLAUDE_PROJECT_DIR), so stripping one path segment at a time always
    # terminates at "" (treated as "/") in a bounded number of steps.
    _tl_p="$data"
    while [ ! -d "$_tl_p" ] && [ -n "$_tl_p" ]; do
      _tl_p="${_tl_p%/*}"
    done
    [ -z "$_tl_p" ] && _tl_p="/"
    if [ ! -w "$_tl_p" ]; then
      state="would-bootstrap (LIKELY TO FAIL)"
      reason="\`$_tl_p\` is not writable - bootstrap will fail"
    fi
  fi

  if tl_have_jq; then
    jq_state="present"
  else
    jq_state="MISSING - capture cannot parse hook payloads and will not run"
  fi

  # Plain glob-and-count rather than find | wc: this is a diagnostic meant to
  # work in exactly the degraded environments someone reaches for --doctor to
  # investigate, and neither find nor wc is a POSIX-sh-guaranteed dependency
  # the way plain globbing and arithmetic are.
  live=0
  if [ -d "$data/buffer" ]; then
    for _tl_f in "$data/buffer"/session-*.md; do
      [ -f "$_tl_f" ] && live=$((live + 1))
    done
  fi
  archived=0
  if [ -d "$data/buffer/archive" ]; then
    for _tl_f in "$data/buffer/archive"/session-*.md; do
      [ -f "$_tl_f" ] && archived=$((archived + 1))
    done
  fi

  echo "throughline doctor"
  echo "==================="
  echo "root:              $root"
  echo "data root:         $droot"
  echo "worktree-shared:   $shared"
  # issue #218: a worktree's own data dir that the main tree's now shadows.
  if [ "$shared" != "no" ] && [ -d "$(_tl_dir_under "$root")" ] && [ "$(_tl_dir_under "$root")" != "$data" ]; then
    _n=$(find "$(_tl_dir_under "$root")/buffer" -maxdepth 1 -name 'session-*.md' -type f 2>/dev/null | wc -l | tr -d ' ')
    echo "worktree-copy:     $(_tl_dir_under "$root") (shadowed by the main tree's; not read; $_n unconsumed buffer(s))"
  fi
  echo "data dir:          $data"
  echo "activation:        $state ($reason)"
  echo "jq:                $jq_state"
  echo "buffers:           $live live, $archived archived"
  # Installed versions per harness (issue #181). Read-only and offline: each
  # harness's own install record on disk, nothing fetched. A harness with no
  # throughline install prints nothing. "older" compares against the version of
  # the scripts running this doctor, so a doctor from an old install cannot flag
  # a newer one; run it from the newest copy for a full picture.
  #
  # _tl_json_ver FILE: the top-level "version" of a package.json-shaped file,
  # through jq when present and a first-match sed otherwise, so the doctor still
  # reads versions in the jq-missing environment it exists to diagnose.
  _tl_json_ver() {
    [ -r "$1" ] || return 0
    if tl_have_jq; then
      jq -r '.version // empty' "$1" 2>/dev/null | tr -d '\r'
    else
      sed -n 's/.*"version"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' "$1" 2>/dev/null | head -n 1
    fi
  }
  # _tl_yaml_ver FILE: the `version:` line of a plugin.yaml, quotes and CR stripped.
  _tl_yaml_ver() {
    sed -n 's/^version:[[:space:]]*//p' "$1" 2>/dev/null | tr -d '\r"'"'" | head -n 1
  }
  _tl_self=$(_tl_yaml_ver "$DIR/../plugin.yaml")
  [ -n "$_tl_self" ] || _tl_self=$(_tl_json_ver "$DIR/../.claude-plugin/plugin.json")
  # _tl_older A B: true when version A sorts before B (numeric x.y.z; a
  # pre-release or build suffix is ignored).
  _tl_older() {
    _tl_a=${1%%[-+]*}; _tl_b=${2%%[-+]*}
    for _tl_i in 1 2 3; do
      _tl_x=${_tl_a%%.*}; _tl_y=${_tl_b%%.*}
      case "$_tl_x" in ''|*[!0-9]*) _tl_x=0 ;; esac
      case "$_tl_y" in ''|*[!0-9]*) _tl_y=0 ;; esac
      [ "$_tl_x" -lt "$_tl_y" ] && return 0
      [ "$_tl_x" -gt "$_tl_y" ] && return 1
      case "$_tl_a" in *.*) _tl_a=${_tl_a#*.} ;; *) _tl_a=0 ;; esac
      case "$_tl_b" in *.*) _tl_b=${_tl_b#*.} ;; *) _tl_b=0 ;; esac
    done
    return 1
  }
  _tl_vers=""
  # _tl_note LABEL TEXT: append a report line that carries no version to compare.
  _tl_note() {
    _tl_vers="$_tl_vers$(printf '  %-13s %s' "$1:" "$2")
"
  }
  # _tl_ver LABEL VERSION [DETAIL]: append one report line.
  _tl_ver() {
    [ -n "$2" ] || return 0
    _tl_line=$(printf '  %-13s %s' "$1:" "$2")
    [ -n "${3:-}" ] && _tl_line="$_tl_line ($3)"
    if [ -n "$_tl_self" ] && _tl_older "$2" "$_tl_self"; then
      _tl_line="$_tl_line  OLDER than $_tl_self"
    fi
    _tl_vers="$_tl_vers$_tl_line
"
  }
  # _tl_registry LABEL FILE DETAIL: every throughline@* entry of an
  # installed_plugins.json (Claude Code's, and OMP's marketplace installs, which
  # use the same shape). DETAIL replaces an entry's scope when given.
  _tl_registry() {
    [ -f "$2" ] || return 0
    if ! tl_have_jq; then
      _tl_note "$1" "installed, version not read (jq missing)"
      return 0
    fi
    _tl_rows=$(jq -r '.plugins // {} | to_entries[] | select(.key | startswith("throughline@")) | .value[]? | "\(.version // "?")|\(.scope // "")"' "$2" 2>/dev/null)
    while IFS='|' read -r _tl_v _tl_s; do
      [ -n "$_tl_v" ] || continue
      _tl_ver "$1" "$_tl_v" "${3:-$_tl_s}"
    done <<EOF
$_tl_rows
EOF
  }
  _tl_registry "claude code" "${CLAUDE_CONFIG_DIR:-$HOME/.claude}/plugins/installed_plugins.json"
  # Codex keeps one cache directory per installed version; the newest is reported.
  _tl_cx=""
  for _tl_d in "${CODEX_HOME:-$HOME/.codex}"/plugins/cache/throughline/throughline/*/; do
    [ -d "$_tl_d" ] || continue
    _tl_d=${_tl_d%/}; _tl_d=${_tl_d##*/}
    if [ -z "$_tl_cx" ] || _tl_older "$_tl_cx" "$_tl_d"; then _tl_cx=$_tl_d; fi
  done
  _tl_ver "codex" "$_tl_cx"
  # OpenCode caches one install per plugin spec (`@dynamicagency/throughline-opencode`,
  # `...@latest`, a pinned version); each spec resolves on its own, so each is listed.
  for _tl_d in "${XDG_CACHE_HOME:-$HOME/.cache}"/opencode/packages/@dynamicagency/throughline-opencode*; do
    _tl_p="$_tl_d/node_modules/@dynamicagency/throughline-opencode/package.json"
    [ -f "$_tl_p" ] || continue
    _tl_ver "opencode" "$(_tl_json_ver "$_tl_p")" "@dynamicagency/${_tl_d##*/}"
  done
  # OMP has two install paths, and both can be present at once (which fires every
  # capture twice; INSTALL.md warns against it), so each is reported. A link
  # install tracks a checkout, so the linked package.json is the truth and the
  # lock file's version, recorded at link time, is not; the lock is read only for
  # an npm install with no link. A marketplace install records itself in OMP's
  # own installed_plugins.json instead.
  _tl_om="$HOME/.omp/plugins"
  _tl_omv="" _tl_omd="" _tl_oml=""
  for _tl_n in throughline throughline-omp; do
    _tl_l="$_tl_om/node_modules/@dynamicagency/$_tl_n"
    [ -L "$_tl_l" ] || continue
    _tl_oml=$_tl_l
    if [ -r "$_tl_l/package.json" ]; then
      _tl_omv=$(_tl_json_ver "$_tl_l/package.json")
      _tl_omd="link -> $(cd -P -- "$_tl_l" 2>/dev/null && pwd)"
    fi
    break
  done
  if [ -n "$_tl_oml" ] && [ -z "$_tl_omd" ]; then
    _tl_note "omp" "link broken: $_tl_oml points at a checkout that is gone"
  elif [ -n "$_tl_omd" ]; then
    _tl_ver "omp" "$_tl_omv" "$_tl_omd"
  elif [ -f "$_tl_om/omp-plugins.lock.json" ]; then
    if tl_have_jq; then
      _tl_ver "omp" "$(jq -r '(.plugins["@dynamicagency/throughline"] // .plugins["@dynamicagency/throughline-omp"] // {}).version // empty' "$_tl_om/omp-plugins.lock.json" 2>/dev/null)" "npm"
    elif grep -q '"@dynamicagency/throughline' "$_tl_om/omp-plugins.lock.json" 2>/dev/null; then
      _tl_note "omp" "installed, version not read (jq missing)"
    fi
  fi
  _tl_registry "omp" "$_tl_om/installed_plugins.json" "marketplace"
  # Pi records each package in its agent dir's settings.json, as a string source
  # or an object with a `source`. A git source is cloned under <agent-dir>/git/
  # <host>/<path>; a local source is a path, relative to the agent dir when not
  # absolute, that Pi loads in place. Each is a separate line, because having
  # both loads the shim twice (INSTALL.md warns against it).
  _tl_pa="${PI_CODING_AGENT_DIR:-$HOME/.pi/agent}"
  # A local source's path need not contain "throughline", so the jq path reads
  # every entry; the jq-missing path can only look for the word.
  if [ -f "$_tl_pa/settings.json" ]; then
    if ! tl_have_jq; then
      grep -q 'throughline' "$_tl_pa/settings.json" 2>/dev/null \
        && _tl_note "pi" "installed, version not read (jq missing)"
    else
      _tl_rows=$(jq -r '.packages // [] | .[] | if type == "object" then .source // empty else . end | select(type == "string")' "$_tl_pa/settings.json" 2>/dev/null | tr -d '\r')
      while IFS= read -r _tl_s; do
        case "$_tl_s" in
          npm:*) continue ;;
          git:*|http://*|https://*|ssh://*)
            case "$_tl_s" in *throughline*) ;; *) continue ;; esac
            _tl_g=${_tl_s#git:}; _tl_g=${_tl_g#*://}; _tl_g=${_tl_g#git@}
            _tl_g=$(printf '%s' "$_tl_g" | tr ':' '/')
            # A ref (`@v1`) follows the last path segment; drop it and `.git`.
            case "${_tl_g##*/}" in *@*) _tl_g=${_tl_g%@*} ;; esac
            _tl_g=${_tl_g%.git}
            if [ -r "$_tl_pa/git/$_tl_g/package.json" ]; then
              _tl_ver "pi" "$(_tl_json_ver "$_tl_pa/git/$_tl_g/package.json")" "$_tl_s"
            else
              _tl_note "pi" "$_tl_s configured, not cloned yet"
            fi
            ;;
          '') ;;
          *)
            case "$_tl_s" in /*) _tl_lp=$_tl_s ;; *) _tl_lp="$_tl_pa/$_tl_s" ;; esac
            [ -r "$_tl_lp/package.json" ] || continue
            [ "$(jq -r '.name // empty' "$_tl_lp/package.json" 2>/dev/null | tr -d '\r')" = "@dynamicagency/throughline" ] || continue
            _tl_ver "pi" "$(_tl_json_ver "$_tl_lp/package.json")" "local -> $(cd -P -- "$_tl_lp" 2>/dev/null && pwd)"
            ;;
        esac
      done <<EOF
$_tl_rows
EOF
    fi
  fi
  _tl_ver "hermes" "$(_tl_yaml_ver "${HERMES_HOME:-$HOME/.hermes}/plugins/throughline/plugin.yaml")"

  echo
  echo "installed versions (this doctor: ${_tl_self:-unknown}):"
  if [ -n "$_tl_vers" ]; then
    printf '%s' "$_tl_vers"
  else
    echo "  none found"
  fi
  echo
  echo "env vars:"
  echo "  THROUGHLINE_DATA_DIR=${THROUGHLINE_DATA_DIR:-<unset>}"
  echo "  THROUGHLINE_WORKTREE_SHARED=${THROUGHLINE_WORKTREE_SHARED:-<unset>}"
  echo "  THROUGHLINE_DISABLE=${THROUGHLINE_DISABLE:-<unset>}"
  # THROUGHLINE_REFLECT is read by the handoff skill, not by a hook, but it is part of
  # the env this session sees and "why did the reflection not offer?" is the same
  # question --doctor answers. Same line shape as the lines above.
  echo "  THROUGHLINE_REFLECT=${THROUGHLINE_REFLECT:-<unset>}"
  exit 0
fi

# Machine-wide kill switch: fully silent, even about existing data. The
# per-project .throughlineignore keeps orienting toward existing content;
# the global disable does not - "off" must mean off.
tl_disabled && exit 0

root=$(tl_root)
# Bare call, not $(tl_data_root): caches into $_tl_data_root in THIS shell (not
# a discarded subshell), so the tl_data_dir() and tl_active()/tl_data_exists()
# calls below - each still individually subshelled or not - inherit the
# already-resolved value instead of re-running the git-worktree resolution
# from scratch. See tl_resolve_data_root()'s comment in _lib.sh.
tl_resolve_data_root
droot="$_tl_data_root"
data=$(tl_data_dir)

# tl_data_exists (not tl_active) gates whether there is anything to report:
# existing state deserves orientation even when .throughlineignore is present
# - the opt-out means "stop adding new content," not "stop telling me what
# already exists" (a mid-life opt-out on an already-tracked project used to
# silence the HANDOFF.md pointer, capture-errors, and unconsumed-buffer
# warnings too, which was never the intent). Only fall through to tl_active
# (which does honor the opt-out, and bootstraps) when there is nothing yet.
if ! tl_data_exists && ! tl_active; then
  # Distinguish a deliberate .throughlineignore opt-out (stay silent, as
  # designed) from a failed auto-activation bootstrap (permissions, disk
  # full) - the latter must not look identical to the former, or the very
  # "no more silent chicken-and-egg trap" this auto-activation exists to fix
  # becomes a new, harder-to-diagnose silent failure of its own.
  if [ "${_tl_active_reason:-}" = "bootstrap-failed" ]; then
    echo "⚠️ throughline could not create its data directory (\`${data#"$droot"/}\`) - check permissions/disk space on the project root. Capture will not run until this is resolved."
  fi
  exit 0
fi
hf="$data/HANDOFF.md"
bufdir="$data/buffer"
# Computed once and reused below (the gitignore nudge and the live-git-state
# block both need it) rather than spawning git twice per SessionStart.
if git -C "$root" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  in_worktree=1
else
  in_worktree=0
fi

# Parse the SessionStart payload (best-effort; jq may be absent). `source` is one
# of startup|resume|clear|compact; `session_id` keys this session's buffer.
input=$(cat 2>/dev/null)
src=""
if tl_have_jq; then
  src=$(printf '%s' "$input" | jq -r '.source // ""' 2>/dev/null)
fi
# tl_resolve_sid (also used by capture/flush/precompact) handles the
# missing-jq case itself, returning "".
sid=$(tl_resolve_sid "$input")

# Surface the running plugin version so a stale installed copy is visible at a
# glance (plugins are installed as snapshots; they do not self-update - an old
# cache can silently run without newer redaction/activation fixes). Best-effort:
# jq may be absent or the manifest unreadable, in which case the header stays
# version-less rather than failing.
ver=""
if tl_have_jq; then
  ver=$(jq -r '.version // ""' "${CLAUDE_PLUGIN_ROOT:-$DIR/..}/.claude-plugin/plugin.json" 2>/dev/null)
  # The OpenCode npm package ships hooks/ beside its package.json, not .claude-plugin/.
  [ -n "$ver" ] || ver=$(jq -r '.version // ""' "${CLAUDE_PLUGIN_ROOT:-$DIR/..}/package.json" 2>/dev/null)
fi
if [ -n "$ver" ]; then
  echo "## throughline v$ver - project session context"
else
  echo "## throughline - project session context"
fi
echo

# Make worktree-sharing (issue #31) non-silent: when this session is a linked
# worktree and its data anchored to the main tree instead, say so plainly
# rather than leaving it to be inferred from where HANDOFF.md happens to live.
#
# $droot is canonicalized (see _tl_compute_data_root in _lib.sh); $root is
# deliberately NOT (tl_root()'s own doc comment - it anchors file-path
# relativization elsewhere in this script and must match tool input paths
# exactly). Comparing them directly is therefore a symlink false-positive
# waiting to happen: on any project whose raw path passes through a symlink
# (macOS's /tmp -> /private/tmp being the everyday case), $root and $droot
# differ even for the literal main working tree, wrongly claiming sharing on
# every single session there. Canonicalize $root ONLY for this comparison -
# not the variable itself - so the "is this actually a different location"
# check compares like with like without disturbing $root's other uses below
# (issue #42 investigation; the CI-only worktree-fixture bug it was filed
# for was unrelated to this and is fixed separately in tests/run.sh).
if [ "$droot" != "$(_tl_canonicalize_path "$root")" ]; then
  echo "🔗 throughline data is shared with the main working tree at \`$droot\` (this is a linked worktree)."
  echo
  # A worktree's own data dir is shadowed once the main tree has one (issue #218):
  # usually a copy of the main tree's gitignored .claude/ made by some tool. Name it,
  # so anything written only there is not stranded silently.
  # Skipped on compact: the session already saw it at startup.
  _tl_wt_copy=$(_tl_dir_under "$root")
  if [ "$src" != "compact" ] && [ "$_tl_wt_copy" != "$data" ] && [ -d "$_tl_wt_copy" ]; then
    _tl_wt_upd=$(sed -n 's/^\*\*Last Updated:\*\* *//p' "$_tl_wt_copy/HANDOFF.md" 2>/dev/null | head -n 1)
    _tl_wt_bufs=$(find "$_tl_wt_copy/buffer" -maxdepth 1 -name 'session-*.md' -type f 2>/dev/null | wc -l | tr -d ' ')
    echo "⚠️ This worktree also has its own data dir at \`${_tl_wt_copy#"$root"/}\`${_tl_wt_upd:+ (its HANDOFF.md says Last Updated $_tl_wt_upd)}. It is not read: the main working tree's is in use."
    if [ "${_tl_wt_bufs:-0}" -gt 0 ]; then
      echo "It holds $_tl_wt_bufs unconsumed buffer(s) in \`${_tl_wt_copy#"$root"/}/buffer/\`: move them into \`$data/buffer/\` so the next handoff reads them, then fold anything else you need into the main HANDOFF.md before deleting the copy."
    else
      echo "Fold anything you need from it into the main HANDOFF.md, then delete it."
    fi
    echo
  fi
fi

# jq is required for action capture. If it is missing, capture silently no-ops,
# so say so loudly here (the one place throughline has a visible voice).
if ! tl_have_jq; then
  echo "⚠️ \`jq\` not found on PATH - throughline action capture is DISABLED this session (nothing will be written to the buffer). Install jq to restore capture."
  echo
fi

# Surface any breadcrumbed capture failures (mkdir/jq/write) from the swallowed
# failure paths in session-capture.sh — that hook must never block a tool, so it
# fails silently except for this trace file. Lives at the data-dir root (not
# under buffer/) so it survives even the failure mode where bufdir itself
# couldn't be created.
if [ -f "$data/.capture-errors" ]; then
  errn=$(grep -c '.' "$data/.capture-errors" 2>/dev/null | tr -d ' ')
  echo "⚠️ $errn capture failure(s) recorded in \`${data#"$droot"/}/.capture-errors\` - some actions may be missing from the buffer. Check disk space / permissions on \`${data#"$droot"/}/\`, then clear the file once resolved."
  echo
fi

if [ -f "$hf" ]; then
  echo "Durable handoff exists at \`${hf#"$droot"/}\` - read it before starting."
  grep -m1 -i "last updated" "$hf" 2>/dev/null
else
  echo "No HANDOFF.md yet for this project. One will be written at the next handoff."
fi

# Stale-handoff detection (issue #66): HANDOFF.md's own "Last Updated" date
# compared against the latest commit on this branch. A handoff-file design
# has one built-in blind spot: the file only reflects what was written, so
# it can look current - still present, still readable - while work has
# quietly moved past it. This project's own handoff went 5+ weeks stale this
# way before anyone noticed (nested-workspace gap: a parent-directory
# session's work on this repo never reached this repo's own HANDOFF.md).
# Live commit history is the one signal available here to catch that
# silently, so use it - skipped on `compact` (same reasoning as the
# gitignore nudge above: informational, not worth repeating mid-session) and
# whenever either date is unavailable or unparseable, in which case this
# says nothing rather than guessing.
TL_STALE_HANDOFF_DAYS=14
if [ "$src" != "compact" ] && [ "$in_worktree" = "1" ] && [ -f "$hf" ]; then
  hf_date=$(grep -m1 -i "last updated" "$hf" 2>/dev/null | grep -oE '[0-9]{4}-[0-9]{2}-[0-9]{2}' | head -1)
  commit_date=$(git -C "$root" log -1 --format=%cd --date=short 2>/dev/null)
  if [ -n "$hf_date" ] && [ -n "$commit_date" ]; then
    # Plain-integer civil-calendar day count (Howard Hinnant's days_from_civil),
    # not `date -d`/`date -j`: those flags differ between GNU and BSD date, and
    # this needs to run unmodified on macOS, Linux, and (per issue #67) Windows
    # Git Bash alike. Independently diffed against Python's calendar for every
    # date from 1899-01-01 to 2100-12-31 (including every ÷100/÷400 leap-year
    # boundary) before landing here - zero mismatches.
    #
    # The regex above only checks that hf_date/commit_date are digit-shaped,
    # not that they're a real calendar date - a hand-edited HANDOFF.md with
    # "**Last Updated:** 2026-00-00" would otherwise compute a confident wrong
    # answer instead of the "say nothing" this hook promises elsewhere. `days()`
    # range-checks month/day/leap-February itself and sets `bad` rather than
    # silently returning a number for garbage input.
    stale_days=$(awk -v hf="$hf_date" -v co="$commit_date" '
      function is_leap(y) { return (y % 4 == 0 && y % 100 != 0) || y % 400 == 0 }
      function days(ds,   y,m,d,era,yoe,doy,doe,maxd) {
        y = substr(ds,1,4)+0; m = substr(ds,6,2)+0; d = substr(ds,9,2)+0
        if (m < 1 || m > 12) { bad = 1; return 0 }
        if (m==1||m==3||m==5||m==7||m==8||m==10||m==12) maxd=31
        else if (m==4||m==6||m==9||m==11) maxd=30
        else maxd = is_leap(y) ? 29 : 28
        if (d < 1 || d > maxd) { bad = 1; return 0 }
        if (m <= 2) y -= 1
        era = int((y >= 0 ? y : y-399) / 400)
        yoe = y - era*400
        doy = int((153*(m + (m>2?-3:9)) + 2)/5) + d - 1
        doe = yoe*365 + int(yoe/4) - int(yoe/100) + doy
        return era*146097 + doe - 719468
      }
      BEGIN { n = days(co) - days(hf); if (!bad) print n }
    ' 2>/dev/null)
    # Strip a leading '-' before the digit-only check so a HANDOFF.md newer
    # than the latest commit (a negative gap - describing in-flight,
    # uncommitted state, which is normal) isn't blanked out as "unparseable"
    # the way genuinely non-numeric awk output would be.
    _tl_check=${stale_days#-}
    case "$_tl_check" in
      ''|*[!0-9]*) stale_days="" ;;
    esac
    if [ -n "$stale_days" ] && [ "$stale_days" -ge "$TL_STALE_HANDOFF_DAYS" ]; then
      echo "⚠️ HANDOFF.md was last updated $hf_date, $stale_days day(s) before the most recent commit ($commit_date) - it may be stale."
    fi
  fi
fi

# Nudge toward gitignoring bufdir/ - the one subdir that must ALWAYS stay
# untracked regardless of policy, since it can hold raw, only best-effort-
# redacted command/path text. Checks bufdir/ specifically rather than $data/
# (the whole data dir) deliberately: an earlier version of this check used
# $data/, reasoning that throughline is local-only by default (see README
# "Local by default") so the whole dir should normally be covered - but
# `git check-ignore -q "$data/"` can return "ignored" (a directory-glob
# pattern like `.claude/throughline/*` matches the bare directory path with
# a trailing slash too) even when a specific file inside it - like the
# buffer - is genuinely untracked and stageable via `git status`. Checking
# the coarser ancestor as a proxy for the leaf resource that actually
# matters is unsound; check-ignore only reliably answers for the exact path
# you care about. bufdir/ is that path: it is the one thing that must never
# be exposed even on a project that has deliberately opted in to tracking
# HANDOFF.md/logs/ (see README "Opting in to tracking" - buffer/ and
# .capture-errors stay ignored even then).
# Deliberately NOT gated on "no HANDOFF.md yet": that used to be its only
# guard, which meant the nudge permanently stopped firing the moment the
# first handoff ran, even if the buffer was still never actually gitignored.
# Auto-activation means this can now be the very first thing to happen in a
# project, with no manual opt-in step that would have naturally prompted the
# user to set this up first. Skipped on `compact` re-fires so it does not
# repeat within one already-running session as it compacts - it still fires
# on every new session start until the buffer is actually covered. Uses git's
# own ignore resolution (a trailing slash lets it match a directory pattern
# even before the buffer dir itself exists) rather than a hand-rolled pattern
# match, so this only fires when it is actually needed. Skipped entirely when
# $data lives outside the data root's own git tree (an absolute
# THROUGHLINE_DATA_DIR pointed at a shared, cross-harness location - a
# documented, supported configuration): `git check-ignore` on a path outside
# the repo fails with a fatal error rather than "not ignored", which the
# negated check here would otherwise treat identically to "not gitignored" -
# printing an unsatisfiable warning on every single SessionStart forever,
# since a path outside the repo can never be matched by that repo's
# .gitignore in the way check-ignore verifies. Checked (and check-ignore run)
# against $droot, not $root: in a linked worktree $data lives under the MAIN
# tree (tl_data_root), so that main tree's .gitignore is the one that actually
# governs it - $root's own working directory has no bearing on that lookup.
case "$data" in
  "$droot"/*)
    if [ "$src" != "compact" ] && [ "$in_worktree" = "1" ] \
      && ! git -C "$droot" check-ignore -q "$bufdir/" 2>/dev/null; then
      echo
      echo "⚠️ \`${bufdir#"$droot"/}/\` is not gitignored yet - it can contain raw command/path text (best-effort redacted only) and must stay untracked. throughline is local-only by default - typically the whole data dir should be gitignored (see README \"Local by default\"), not just this subdir."
    fi
    ;;
esac

# Live git state, deliberately placed early (issue #64): it's bounded on
# BOTH axes - `head -20` caps the line count, and TL_GIT_STATUS_LINE_CHARS
# below caps each line's width - unlike the post-compaction buffer-tail
# inline further down, whose total size depends on how much was captured. A
# `head -20` line-count cap alone is not a size cap: `git status -s` prints
# one line per modified tracked file regardless of path depth, and a
# deep-path monorepo with 20 modified files measured over 2KB here with
# nothing but the line-count bound - line WIDTH needed capping too, the same
# discipline the buffer tail already applies to its own lines. If truncation
# happens, it should cut into the buffer tail - which already carries its
# own "full history is at <path>" fallback pointer - not into this, which
# has none.
TL_GIT_STATUS_LINE_CHARS=200
if [ "$in_worktree" = "1" ]; then
  echo
  echo "### Live git state"
  echo '```'
  echo "branch: $(git -C "$root" rev-parse --abbrev-ref HEAD 2>/dev/null)"
  git -C "$root" status -s 2>/dev/null | head -20 | awk -v max="$TL_GIT_STATUS_LINE_CHARS" '
    { if (length($0) > max) print substr($0, 1, max) " …[line truncated]"
      else print
    }' 2>/dev/null
  echo '```'
fi

# Consolidate trigger (issue #192). The consolidate skill only ran when asked, and in
# practice never did. Count the session logs written since its last pass - its
# marker is the greatest `through handoff-....md` on a `(session logs)` line under
# HANDOFF.md's "Consolidation passes" (issue #136) - and suggest it once enough have
# piled up. No marker means every log counts. Fresh startups only, so a resume,
# clear or compaction does not repeat it.
if [ "$src" = "startup" ] && [ -d "$data/logs" ]; then
  _tl_after=${THROUGHLINE_CONSOLIDATE_AFTER:-8}
  case "$_tl_after" in ''|*[!0-9]*|??????????*) _tl_after=8 ;; esac
  _tl_marker=""
  if [ -f "$hf" ]; then
    _tl_marker=$(awk '
      /^#+[[:space:]]*Consolidation passes/ { inside = 1; next }
      /^#+[[:space:]]/ { inside = 0 }
      inside && /\(session logs\)/ { print }
    ' "$hf" 2>/dev/null | grep -o 'through handoff-[0-9-]*\.md' | sed 's/^through //' | sort | tail -n 1)
  fi
  _tl_unread=$(for _tl_log in "$data"/logs/handoff-*.md; do
      [ -f "$_tl_log" ] && printf '%s\n' "${_tl_log##*/}"
    done | awk -v m="$_tl_marker" '$0 > m { n++ } END { print n + 0 }')
  if [ "$_tl_after" -gt 0 ] && [ "${_tl_unread:-0}" -ge "$_tl_after" ]; then
    echo
    if [ -n "$_tl_marker" ]; then
      echo "💡 $_tl_unread session logs since the last consolidate pass (through \`$_tl_marker\`). Consider running the consolidate skill to promote lessons that recur across them."
    else
      echo "💡 $_tl_unread session logs and no recorded consolidate pass. Consider running the consolidate skill to promote lessons that recur across them."
    fi
  fi
fi

# Surface unconsumed buffers from OTHER sessions. Exclude the current session's
# own live buffer so a mid-session compaction is never mislabeled as "a prior
# session." Among the rest: a buffer whose last session-ended stamp (written by
# session-flush.sh on SessionEnd) has no record after it is a confirmed-ended
# session that was never distilled — report those plainly. A buffer with no
# stamp after its last record could be the same
# (the process was killed and SessionEnd never fired), but it could just as
# easily be a session still running live in another terminal, so it gets hedged
# wording instead of being asserted as "ended" when that isn't actually known.
# Issue #191: the warning used to appear in 86% of sessions, because most sessions end
# without a handoff and every later session re-reported the same pile, so it stopped
# telling the agent anything. Two filters keep it meaningful:
#   - a buffer counts only with at least THROUGHLINE_UNCONSUMED_MIN (default 3) action
#     records - a one-command session has little to distill;
#   - a buffer is reported once: the names reported are kept in
#     `buffer/.unconsumed-reported`, and a class of warning stays quiet until a buffer
#     not on that list appears (the counts then cover the whole pile, with how many
#     are new and how large the largest is, so the reader can judge what is at stake).
if [ -d "$bufdir" ]; then
  ended=0
  unsure=0
  new_ended=0
  new_unsure=0
  largest=0
  _tl_min=${THROUGHLINE_UNCONSUMED_MIN:-3}
  # Digits only, at most 9 of them (a longer value would overflow the shell's integer
  # test and print a diagnostic); anything else falls back to the default.
  case "$_tl_min" in ''|*[!0-9]*|??????????*) _tl_min=3 ;; esac
  _tl_seen="$bufdir/.unconsumed-reported"
  _tl_now_seen=""
  for f in "$bufdir"/session-*.md; do
    [ -f "$f" ] || continue
    [ -n "$sid" ] && [ "$f" = "$bufdir/session-$sid.md" ] && continue
    # Skip prompt-only buffers. A UserPromptSubmit line is recorded for every
    # session (session-prompt.sh fires before any tool), so a session that
    # captured intent but no ACTION - a question answered from context, or
    # Read/Glob-only work, neither of which is a captured tool - leaves a buffer
    # containing only `**prompt**` lines. There is nothing to distill there, so
    # counting it would nag the user to hand off sessions that did no real work,
    # eroding the signal of the warning below. A buffer counts only if it holds
    # at least one capture line that is not a prompt line.
    #
    # The type marker always immediately follows the timestamp backtick + space
    # (every record is `- \`<ts>\` **TYPE** ...`), so the check is anchored
    # there rather than searching for the substring "**prompt**" anywhere in
    # the line - a plain substring search false-matches an action line whose
    # OWN captured content happens to mention "**prompt**" (a grep for that
    # literal pattern, a bash command referencing it, and so on — routine in
    # this very repo), which would silently misclassify a genuinely unconsumed
    # session as prompt-only and drop it from the warning entirely.
    #
    # Counted explicitly (total vs. prompt-marked) rather than via a
    # grep-into-grep pipe: the pipe form's "found nothing" and "found nothing
    # because there's nothing to find" are indistinguishable, so a buffer with
    # ZERO conforming record lines (a truncated/corrupted buffer, or a capture
    # hook's jq failing on every call) silently fell through the SAME `||
    # continue` as a genuine prompt-only buffer - even though pre-existing
    # behavior always counted any existing, end-stamped buffer regardless of
    # its body. Skip ONLY when there is at least one recognized line AND every
    # one of them is a prompt line; zero recognized lines falls through to be
    # counted, matching that prior fail-safe behavior instead of silently
    # dropping a real ended session.
    # An unreadable/unparseable file (permissions, I/O error) makes awk print
    # nothing at all rather than "0 0 0", so all three counts default to 0 here
    # - otherwise the comparisons below get an empty operand and this hook's
    # "always silent on error" contract breaks (every other error path here is
    # 2>/dev/null'd; an unguarded integer test on an empty string is the one
    # way that contract leaks a diagnostic to stderr instead of failing quiet).
    # An empty $_tl_counts also leaves is_ended at its default 0 ("not ended"),
    # which falls through to the unsure branch below - the same fail-safe
    # behavior the prior three-grep version had on an unreadable file.
    #
    # A buffer is "ended" only if no record follows its LAST end-stamp (issue #180):
    # OpenCode stamps on every idle turn, so a stamp with records after it marks a
    # pause in a session that kept going, not its end.
    #
    # Single awk pass replaces three separate grep forks/reads over the same
    # file (issue #16) - total, prompt-only, and session-ended were each their
    # own full read of $f; awk computes all three in one pass.
    # shellcheck disable=SC2016
    _tl_counts=$(awk '
      /^- `[^`]*` \*\*[^*]+\*\*/ { total++; is_ended=0 }
      /^- `[^`]*` \*\*prompt\*\*/ { promptonly++ }
      /^<!-- session-ended/ { is_ended=1 }
      END { printf "%d %d %d", total+0, promptonly+0, is_ended+0 }
    ' "$f" 2>/dev/null)
    # Word splitting here is deliberate: $_tl_counts is awk's own
    # space-separated "%d %d %d" output (or empty on read failure), never
    # arbitrary content, so there is nothing to glob or mis-split.
    # shellcheck disable=SC2086
    set -- $_tl_counts
    total=${1:-0}; promptonly=${2:-0}; is_ended=${3:-0}
    [ "$total" -gt 0 ] && [ "$total" -eq "$promptonly" ] && continue
    actions=$((total - promptonly))
    # Below the size threshold: too little to distill. A buffer with zero conforming
    # lines (total 0) is still counted - see the fail-safe note above.
    [ "$total" -gt 0 ] && [ "$actions" -lt "$_tl_min" ] && continue
    # Keyed by class: a buffer first reported as possibly live (no final stamp) must
    # be reported again once it has ended, so `unsure:` and `ended:` are separate.
    if [ "$is_ended" -eq 1 ]; then _tl_key="ended:${f##*/}"; else _tl_key="unsure:${f##*/}"; fi
    _tl_now_seen="$_tl_now_seen$_tl_key
"
    _tl_is_new=1
    [ -f "$_tl_seen" ] && grep -Fxq "$_tl_key" "$_tl_seen" 2>/dev/null && _tl_is_new=0
    if [ "$is_ended" -eq 1 ]; then
      ended=$((ended + 1))
      new_ended=$((new_ended + _tl_is_new))
      [ "$actions" -gt "$largest" ] && largest=$actions
    else
      unsure=$((unsure + 1))
      new_unsure=$((new_unsure + _tl_is_new))
    fi
  done
  # Remember what was reported. Best-effort: an unwritable buffer dir only means the
  # warning repeats next session, which is the old behaviour.
  # THROUGHLINE_ONBOARD_READONLY=1 is set by a bridge that computes this block ahead
  # of time and may throw it away (Hermes precomputes at on_session_start); it must
  # not mark buffers as reported that nobody saw. The braces make a failed open of
  # the file silent too - a bare `> file 2>/dev/null` reports the open error first.
  # A project opted out with .throughlineignore still gets the warning about what
  # exists, but nothing new is written into its data dir.
  if [ "${THROUGHLINE_ONBOARD_READONLY:-}" != "1" ] && [ ! -f "$droot/.throughlineignore" ] && [ ! -f "$root/.throughlineignore" ]; then
    { printf '%s' "$_tl_now_seen" > "$_tl_seen"; } 2>/dev/null || true
  fi
  if [ "$new_ended" -ne 0 ]; then
    echo
    echo "⚠️ $ended unconsumed session buffer(s) in \`${bufdir#"$droot"/}/\` ($new_ended new since last reported; largest $largest actions) from sessions that ended without being distilled into a handoff. Consider running the handoff to fold them in."
  fi
  if [ "$new_unsure" -ne 0 ]; then
    echo
    echo "ℹ️ $unsure other session buffer(s) in \`${bufdir#"$droot"/}/\` with no end-stamp after their last activity - could be live in another terminal, or could have exited without a clean shutdown. If none are still running, consider running the handoff."
  fi
fi

# Post-compaction recovery (issue #9): the conversation was just summarized,
# but this session's buffer is intact on disk. Inline its TAIL directly into
# this SessionStart block instead of only pointing at the file - a bare
# pointer costs the model a tool call it may not make, right where
# post-compaction recall is weakest. Bounded to the last N lines, EACH also
# capped at TL_COMPACT_TAIL_LINE_CHARS characters (via the awk pass below) -
# not just line count. A record's Bash `description` and Edit/Write/
# NotebookEdit `file_path` fields are never length-clamped in
# session-capture.sh (only `command` and the other free-text fields are), so
# without this hook's OWN cap an unusually long one of those would still
# inline verbatim; capping here, at the point this block's own bounded-size
# claim is made, holds regardless of what any capture-side branch does or
# later stops doing. The full-file pointer is kept for anything older than
# the tail.
#
# Placed LAST in this script (issue #64), not where it used to sit: a
# realistic worst case (a 30-line, near-max-width tail plus a normal header
# and a handful of untracked files) measured at 11KB, over an undocumented
# ~10,000-character cap a competing plugin claims Claude Code enforces on
# SessionStart output (unverified against Claude Code's own docs, which
# specify no limit at all - but an unbounded worst case is worth budgeting
# against regardless of the exact cutoff). 30/300 shrunk to 20/200 to bring
# the worst case for this block alone down to roughly 4-5KB, and it now
# renders after every other block in this script, all of which are small and
# bounded - so if truncation does happen, it eats into the one block that
# already tells you where to find the rest (`session-$sid.md`), not into
# live git state or the HANDOFF pointer, which have no such fallback.
TL_COMPACT_TAIL_LINES=20
TL_COMPACT_TAIL_LINE_CHARS=200
if [ "$src" = "compact" ] && [ -n "$sid" ] && [ -f "$bufdir/session-$sid.md" ]; then
  buf="$bufdir/session-$sid.md"
  echo
  echo "🧷 Context was just compacted. The last $TL_COMPACT_TAIL_LINES line(s) of this session's action buffer are inlined below to recover what you did before the compaction, without an extra read - the raw actions persist even though the conversation summary dropped detail. Full history (if the session ran longer than this tail) is at \`${bufdir#"$droot"/}/session-$sid.md\`."
  echo '```'
  tail -n "$TL_COMPACT_TAIL_LINES" "$buf" 2>/dev/null | awk -v max="$TL_COMPACT_TAIL_LINE_CHARS" '
    { if (length($0) > max) print substr($0, 1, max) " …[line truncated]"
      else print
    }' 2>/dev/null
  echo '```'
fi

exit 0
