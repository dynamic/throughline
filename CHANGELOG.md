# Changelog

All notable changes to throughline are documented here. Format loosely follows
[Keep a Changelog](https://keepachangelog.com/); this project uses semantic versioning.

## [Unreleased]

### Added
- Plain Pi (the `pi` command) as a supported harness: `pi install
  git:github.com/dynamic/throughline` loads the capture hooks and the skills in one step.
  The root `package.json` gains a `pi` key naming the existing OMP shim and `skills/`;
  OMP reads its `omp` key first, so it does not load the shim twice.
  `scripts/check-manifests.sh` fails when a path the `pi` key lists is gone. #240.
- `--doctor` lists each Pi package install among the harness versions: a git source
  read from its clone under the agent dir, a local checkout with its resolved path, one
  line each. It honors `PI_CODING_AGENT_DIR`. #242.
- `tests/harness/pi.sh`: the Pi harness leg. It installs the checkout with `pi install`
  into a temp agent dir, runs one `pi -p` session driven by a scripted model (pi-ai's
  faux provider, no API key, no tokens), checks the buffer for the prompt line, the
  bash line and the end stamp, then removes the package and checks that capture stops.
  CI runs it on every pull request with a pinned Pi version. #242.
- `handoff` step 9: an optional reflection at the end of a handoff that backs every item
  with evidence, routes it to the skill, tool or instructions file that owns it, and acts
  only on a yes for that item. `THROUGHLINE_REFLECT=ask|always|off` (default `ask`); the
  step runs after the artifacts are written, so it never gates a handoff. #163.
- `skills/consolidate-memory/memory-routing.md`: where `handoff`, `consolidate` and
  `consolidate-memory` write durable facts per harness. Claude Code keeps its native
  memory; Codex CLI, OpenCode, OMP and Hermes route to an operator-approved `AGENTS.md`
  section instead of a Claude-shaped directory nobody reads. #194.
- `hooks/rescan.sh`: re-applies the current redaction rules in place to a buffer, archive
  or draft written before them, record-aware (prose-safe rules on prompt, websearch and
  agent records), and prints one line per changed file with counts by class, never a
  value. #176.
- SessionStart suggests the `consolidate` skill once `THROUGHLINE_CONSOLIDATE_AFTER`
  (default 8) session logs have been written since its last pass, read from the
  `through handoff-....md` marker #136 introduced. Same in the OpenCode plugin. #192.
- `tests/skill-lint.sh`, run by `tests/run.sh`: every SKILL.md's frontmatter (`name`
  matches its directory, a description of at most 300 characters), a per-skill byte
  budget that only ratchets down, and that every repo path a skill names exists. #195.
- `tests/redaction-sweep.sh`: a generated sweep (about 42,000 prefix x keyword x separator
  x value inputs plus keyword chains) that counts seeded secrets surviving `redact`, and
  fails CI when it leaks more than its pinned baseline. #174.
- `docs/ROADMAP.md` (epics #166-#172) and `docs/AUDIT-v0.17.0.md`, the audit behind it.
- `scripts/check-manifests.sh` (manifest validity, version agreement, CHANGELOG top heading)
  and `scripts/check-typography.sh` (outward-docs typography gate). CI and `.local-ci.json`
  both call them, and `.local-ci.json` gained CI's shellcheck step. #205, #206, #207.
- `tests/run.sh` isolation guard: the suite runs from inside its temp root and fails
  if a fixture-shaped buffer (or a whole new data dir) appears in this checkout's
  real data dirs during the run. REFERENCE.md says to set `THROUGHLINE_DISABLE=1`
  for scripted headless runs. #189.

### Changed
- **The OpenCode plugin now runs the shared `hooks/*.sh` scripts** instead of its own
  TypeScript port. Each OpenCode event becomes a Claude Code-shaped payload for the
  matching script (bundled in the npm package), so capture, redaction, data-dir
  resolution and the session-start block are one implementation across all five
  harnesses. OpenCode now needs `jq` and a POSIX `sh`, like the others. Capture runs
  through a per-session queue, so records keep their order and land before that
  session's compaction boundary and idle stamp. The idle end-stamp is appended per active
  turn (`session-flush.sh`) rather than rewritten in place. A failed or aborted bash
  call is now marked from OpenCode's `exit` field. `src/utils/redaction.ts` and the
  sweep's `--port` mode are gone. #179.
- The handoff skill runs `hooks/rescan.sh` over the capture buffers before reading them
  and quotes its summary lines, so a secret captured before a redaction rule existed is
  masked and reported. Where the script fails or is absent (OpenCode, skills-only
  installs) it falls back to the manual re-scan, which also covers text brought from the
  conversation. #177, #91.
- The SessionStart unconsumed-buffer warning reports each buffer once and only counts
  buffers with at least 3 action records (`THROUGHLINE_UNCONSUMED_MIN`); it then says how
  many are new and how large the largest is. It used to appear in 86% of sessions,
  re-reporting the same pile every time. Same behaviour in the OpenCode plugin. Runs whose
  block may be discarded (Hermes' precomputed startup block, OpenCode subagent sessions)
  and opted-out projects do not mark buffers as reported. #191.
- `--doctor` lists the installed throughline version per harness (Claude Code, Codex,
  OpenCode, OMP, Hermes) from each harness's own install record, and marks the ones
  older than the copy running it. #181.
- INSTALL.md has update commands for all five harnesses, checked against each CLI
  (Claude Code and Codex marketplace refresh plus update, OpenCode pin or cache clear,
  OMP marketplace upgrade, Hermes), and the OMP uninstall lines name what
  `omp plugin uninstall` keys on: the npm package for a link, the marketplace id for a
  marketplace install. #182.
- REFERENCE.md documents `THROUGHLINE_HERMES_SURFACES` in Configuration; README describes
  consolidate as on demand or when HANDOFF.md is bloated, matching the skill. #208.

### Fixed
- Capture clamps each tool field raw to 2000 characters before redacting, as prompt
  capture already did. Redaction is superlinear on keyword-dense text: a 63 KB command
  took 6 s, past the OpenCode, OMP and Hermes bridges' 5 s hook timeout, so the record
  was dropped. #179.
- Redaction: a non-ASCII letter glued before a scheme word (`éBasic X`, `éToken X`)
  no longer hides the value, since the Basic, Token and SendGrid rules anchor on an
  ASCII lookbehind instead of `\b`. Basic's value stops before an `=` that starts
  another scheme word (`basic token=basic X` no longer leaves X visible). The generated
  sweep is at 0 leaks (baseline was 106). #220.
- A linked worktree with its own `.claude/throughline/` uses the main working tree's data
  dir once that has a HANDOFF.md, instead of staying pinned to its own (usually a copy
  some tool made of the main tree's gitignored `.claude/`). The session-start block and
  `--doctor` name the shadowed copy and count its unconsumed buffers. Same rule in the
  OpenCode plugin. #218.
- A buffer counts as "ended" for the SessionStart warning only if no record follows its
  last end-stamp. OpenCode stamps on every idle turn, so a session that kept going after
  a stamp was reported as ended instead of possibly live. `session-flush.sh` stamps again
  when a resumed session (same id, records after an earlier stamp) ends, so a cleanly
  ended resumed session still reads as ended. #180.
- `consolidate` and `consolidate-memory` no longer share a pass record. `consolidate-memory`
  writes "Memory hygiene passes"; `consolidate` tags its "Consolidation passes" entries
  `(session logs)` and reads only tagged entries as its last-pass marker, so a memory sweep
  can no longer move that marker forward and hide unread logs. A legacy section with no
  tagged entry is not read as a marker: every log is in scope. #136.
- Capture redaction masks a JWT pasted after `basic` past its first `.`, and the value
  after two scheme words in a row (`bearer basic X`). The redaction sweep's leak
  baselines drop from 162 to 106 (jq) and from 82 to 10 (OpenCode port). #220.
- The handoff skill checks that the project root is a git work tree before its commit/push
  offer and skips the offer silently when it is not, instead of running git commands that
  fail with `fatal: not a git repository`. #193.
- A second handoff in the same session no longer overwrites the first run's archived
  buffer. `hooks/archive-buffer.sh` appends to an existing archive under an
  `<!-- archive-append -->` marker, and the handoff skill archives through it (with a
  collision-checked manual fallback). #79, #185, #186.
- Capture redaction no longer leaves a secret in cleartext when a rule swallowed the
  keyword a later rule needed: `token password: X`, `Bearer secret=X`, `auth password: X`
  and keyword chains such as `token token token: X` used to store `X`. A value backstop
  (`_backstop`, and its port in the OpenCode plugin) reads the original text, takes the
  value after every keyword head on its own, and masks any value the pipeline left
  visible as a whole token. It only adds masks; the rule pipeline is unchanged. The
  OpenCode plugin also stops leaking the three non-ASCII inputs it had pinned as known
  leaks. #173.
- GitLab tokens beyond `glpat-` are masked: every prefix in GitLab's token table
  (`gloas-`, `gldt-`, `glrt-`/`glrtr-`, `glcbt-`, `glptt-`, `glft-`, `glimt-`, `glagent-`,
  `glwt-`, `glsoat-`, `glffct-`), a routable token's `.<version>.<length+crc32>` tail,
  and the `_gitlab_session` cookie. Same rules in the OpenCode port. #175.
- The OpenCode port's value backstop treats a hyphenated keyword (`access-key`, `api-key`,
  `client-id`) as one head, as jq does; `Authorization: access-key: X` stored `X`. #174.

## [0.17.0] - 2026-10-23

### Added
- **Hermes Agent plugin (#161).** A root `plugin.yaml` and `__init__.py` load a thin
  Python bridge (`hooks/post/hermes.py`) that maps six Hermes hooks onto the existing
  `hooks/*.sh` scripts and registers the four skills as `throughline:<name>`. Install
  with `hermes plugins install dynamic/throughline`. `plugin.yaml` joins the version
  agreement check and must be bumped with the other manifests at release.

### Changed
- **OMP manifest moved to the repo root.** The `omp` field now lives in a root
  `package.json` and the `.omp-plugin/hooks` and `.omp-plugin/skills` symlinks are
  gone (OMP resolves `skills/` and `hooks/` as siblings of the manifest, with no
  path override). Install with `omp plugin link .` from the repo root; re-run it on
  any machine that linked `.omp-plugin` before. `.omp-plugin/` remains the bun
  test and typecheck harness.
- **Test fixtures use placeholder credentials.** Vendor-token and PEM fixtures
  keep their prefix (and length where a rule has an exact or minimum one) but carry `EXAMPLE` bodies, and `tests/run.sh`
  fails if a tracked file holds a credential-shaped literal.

### Added
- A 1024x1024 plugin icon for the Claude plugin directory listing.
- **`consolidate-memory` fifth scan: dangling wikilinks** (issue #82): a
  `[[target]]` in any memory file is now resolved against the set of frontmatter
  `name:` values in the memory directory, with the links themselves collected
  from every `*.md` including `MEMORY.md` - the four
  existing scans all look at files and the index, so a sweep that split an
  oversized file and deleted the original left inbound `[[original-name]]` links
  dangling with every scan reporting clean. Added as a post-operation re-scan
  after any merge or delete performed in the same sweep (this skill's own phases
  split and rename no file - the only rename it performs is a frontmatter
  `name:` value from an approved `Duplicate name:` row, which is itself a
  re-scan trigger), plus a Phase 4 step that repoints every link an approved
  Phase 3 row names - the dead links, plus the inbound links a `Duplicate
  name:` rename carries (healthy before and after the rename, so a rule worded
  as "each dead link" silently drops the approved repoint) and the inbound
  links of an approved merge - written as that file's `name:`: to the canonical
  file on a merge, to the half the operator named on a split (always a
  pre-existing dangle here), or listed for the operator when that is
  ambiguous. A repoint only ever applies a target the operator approved; a
  link whose approved row names no target is listed, not guessed, and every
  merge or rename row must carry its inbound links so the delete it proposes
  never outruns its own approval. Carries the `#anchor` across and flags
  carried anchors for review.
  Three rule gaps closed in the same entry: a plain delete of a *Stale* file now
  resolves every inbound link first (unlink to plain text, repoint, or block the
  delete; all or nothing per row);
  the shared-original delete check runs on the memory directory path as Phase 1
  found it, not on an already-resolved path where `pwd -P` and `pwd -L` agree;
  and `MEMORY.md` is never given a frontmatter block by the missing-`name:` rule.
- **`consolidate-memory` scan edge cases** (issue #82): alias and anchor forms
  resolve to their target (`[[slug|display]]`, `[[slug#heading]]`), an
  extension-carrying `[[slug.md]]` is reduced to a stem that every later lookup
  uses - the name-set re-test, the filename inventory and the uniqueness rule -
  so a link that reaches an existing `name:` only through that strip is
  rewritten to the extension-less name whether or not a file of that basename
  exists (when the stem is two files' `name:` it is listed, not guessed), a
  table-escaped pipe and its trailing backslash are stripped and preserved on
  rewrite, same-file `[[#Heading]]` anchors and links inside fenced, inline or
  indented code are skipped, fences close by the CommonMark rule (same
  character, at least as long, no info string) and the 4-space indented-code
  threshold is measured from the enclosing list item's content column rather
  than from column 0, targets match only against the inventoried basenames and
  `name:` values (never a path built from a target, never a filesystem test, so
  a case-insensitive volume cannot hide a broken link), the filename rules only
  ever run on targets the name-set lookup already missed, a target file with no
  usable `name:` is reported as missing `name:` rather than repointed, only the
  top-level `name:` key counts and a quoted scalar is unquoted when collected,
  duplicated `name:` values are reported with their own proposal row, and every
  `name:` a sweep proposes to add or rename to has to be unique across that succeed
  so two independently written rows cannot mint a fresh duplicate. A `missing
  name:` row carries the rewrite for any inbound link whose text is not the name
  being added, so the post-operation re-scan does not hand the operator the same
  link twice. Obsidian resolves wikilinks by filename rather than by `name:`,
  so a directory opened as a vault needs the operator to pick which convention a
  repoint should follow.
- **`consolidate-memory` safety guidelines** (issue #82): resolve a symlinked
  edit target with `readlink -f` before editing, since the agent harness's Edit
  tool may refuse to write through a symbolic link and memory files are
  routinely symlinked into shared config repos - and note that repointing a
  link in such a shared file can break it in every other project that links the
  same original; before a delete, test the file with `[ -L ]` and compare the
  directory's physical and logical paths from inside it (`pwd -P` against
  `pwd -L`), so a symlinked directory or a symlinked parent is never mistaken
  for a real one (in that case every file in it is the shared original), with a
  failed `cd`, an empty capture or an unexpanded `~` in the path all routed to
  the same approval rather than read as "a real directory"; and treat link
  targets as data - compared in process, passed after `--` to tools with a
  fixed-string flag, never substituted into a command string and never used to
  build a path.

### Changed
- **`handoff` no longer announces a skipped commit offer** (issue #80): Phase 4 step 8
  told the agent to say so when both `DATA/HANDOFF.md` and the new session log turn out
  to be gitignored, so every handoff of a default-layout project ended with a line about
  a commit offer that did not happen - the step's own preamble already said the default
  layout will "skip silently" and that "nothing offered" is not a bug, which the
  announcement contradicted. Both-ignored now skips the offer silently, and the Reminders
  "Report, then let the user review" bullet words the commit/push offer as conditional on
  something being committable. Added for the narrower, genuinely surprising case: when
  only one of the two artifacts is ignored the staged set is partial, so the skill now
  names the file being left out.
- **`consolidate` states its store up front, and redirects memory-file requests at
  Phase 0** (issue #83): `consolidate` and `consolidate-memory` share a name and
  touch different stores, and they ship side by side from the same plugin, so a
  handoff briefing the next session to "run `consolidate`" for a memory-file job
  invoked the wrong skill and caught itself only at Phase 1 - after reading logs it
  should never have opened. The `description:` now names the handoff session logs in
  its first clause and says outright that memory files are `consolidate-memory`'s
  store, and a new Phase 0 decides the store from the request before any file is
  read: a request that is only about the memory dir gets one line pointing at
  `consolidate-memory` and ends the turn without touching a log, a request naming
  both stores does this sweep and hands the memory half over instead of dropping it,
  and a request that names no log - a bare "consolidate", or just "consolidation
  sweep" / "promote lessons", which the other skill can equally mean - states which
  store it is reading in its first line, unconditionally, whatever the request came
  from, rather than only when it looks handoff-shaped. The old "Scope boundary"
  paragraph no longer
  restates the store rule, keeping only its mid-sweep half (write one new memory
  entry, leave the reflective cleanup of the memory dir to the other skill), so the
  store itself is decided in exactly one place. `consolidate-memory` is left
  unchanged - its description already leads with "Memory file hygiene" - and
  `handoff` is left unchanged too: its `consolidate` mentions are all instructions
  to the handoff agent itself - the "Consolidation passes" section and its
  size-discipline step - not next-session output.

### Fixed

- **jq capture hooks no longer drop events on long word runs** (issue #130): the generic
  keyword=value rule in `hooks/_lib.sh` is anchored and atomic, so an unbroken run of about
  6 KB no longer exhausts the regex retry limit and aborts the capture filter.
- **Skill docs: dead README pointers, description length, staleness test**: `handoff`, `consolidate` and `onboard` cited README sections ("Git worktrees", "Local by default", "Housekeeping", the `THROUGHLINE_DATA_DIR` convention) that live in `docs/REFERENCE.md`; pointers fixed. `handoff`'s "Phase 1 step 4 below" now reads "above". `consolidate-memory` states one duplicate threshold (>90% flag, 80-90% manual review) and tests staleness by file modification time, not `originSessionId` (a session id). The four skill descriptions are trimmed to 300 characters or fewer, triggers kept except the "consolidation sweep" phrase on `consolidate` (it collided with `consolidate-memory`).
- **OpenCode plugin port of the issue #81 rules, plus a parity test** (issue #90):
  the OpenCode plugin carries its own TypeScript port of the jq redaction defs, and the
  rules added for issue #81 were not ported at the same time - an OpenCode session running
  `mysql -h db -u app -pS3cretPw dbname` masked nothing while the Claude Code hooks did,
  and `xapp-`, `sk_live_`/`rk_test_`, `glpat-`, `npm_` and `SG.x.y` tokens were stored
  verbatim. Both rule sets are now single tables in
  `.opencode-plugin/src/utils/redaction.ts`, and `redaction.test.ts` parses `hooks/_lib.sh`
  and compares against `jq` itself: every `_prefix_tokens` row and every `_mysql_pw*` rule
  by pattern text and behaviour, the generic keyword=value rule's keyword and copula lists
  by list equality plus a probe per keyword, and the def chain of both pipelines by name
  and order, so a compared rule added, removed, reordered or edited on the jq side fails
  the suite whether or not any test input mentions it. Not compared as text: the arguments
  to `_basic_scheme`, the Token-word value class, the generic rule's value class, and steps
  inside `_auth_scheme` / `_auth_scheme_prose`; a change there is caught only by a corpus
  input that exercises it.
  Because JS and Oniguruma read identical regex text differently, four differences are
  spelled around rather than copied: `.` (JS also refuses CR, U+2028 and U+2029, so a span
  jq writes as `\.` is written `[^\n]`), `\s` (the two engines' whitespace sets differ in
  both directions, so the class is written out as `JS_WS_CHARS`, 25 code points measured
  against jq), `(?i)` (Oniguruma folds U+017F, U+212A, U+00DF and U+1E9E, JS folds none of
  them, so the keyword literals carry those partners and a mutation test substitutes each
  one into every `s`, `k` and `ss` position), and `\w` (Oniguruma's is Unicode-aware, which
  does not shift a boundary but stops the generic keyword rule firing at all, so that rule
  runs jq's ASCII affixes first and an over-approximated word class second. The second sweep
  masks a match only where its keyword is one the ASCII sweep could not have matched - not
  merely one that contains a non-ASCII character, because the case-fold partners live in the
  keyword alternation itself, so `pa\u017f\u017fword` is non-ASCII and was already masked by the
  first sweep, and re-masking it made the port diverge from jq on its own output; over-masking
  a keyword the first sweep already had would apply the rule twice to its own output, and the
  widened suffix is kept off the leading affix because a star there costs the length of the
  run at every position of a spaceless run. Widening the single rule instead of running it
  twice matched earlier and ate keywords the next match needed).
  Known divergences, each pinned by direction in `ENGINE_DIVERGENCES` so a flip fails:
  Oniguruma's Unicode-aware `\b` has no JS equivalent (three inputs where this port masks a
  command jq leaves visible, and three inputs where an over-match swallows a keyword the
  next rule needs, so a secret survives - of those three leaks, only one already leaks on
  `main` too; the other two are secrets the rules this port adds make survive, which `main`
  masks, and both are accepted as rare because they need a non-ASCII letter glued directly
  in front of an `SG.` token or a MySQL client name that is itself glued to a
  `keyword=value` pair. Closing them is one `\b` decision for both engines, filed as
  dynamic/throughline#116. All three are pinned with both engines' outputs, and the two new
  ones say so on the row, so the count and the shape of a pinned leak cannot grow without a
  test naming it); the generic keyword rule's two-sweep word class leaks two further inputs
  where its ASCII sweep consumes a keyword jq's single Unicode-aware sweep would have matched
  (both leak on `main` as well, so they are not regressions, and they are pinned for the
  same reason); one input where the second sweep masks one ASCII character more than jq does,
  `token\u00e9token="a b"c`, where the first sweep masks the second `token` and the second sweep -
  whose widened suffix crosses the accent inside the keyword - then masks the first sweep's
  `***` plus the `c` glued to it (pinned with both outputs, because no keyword guard reaches
  this case and a value guard that skips values beginning `***` would also skip
  `password\u00e9=***S3cretPw`, which this port must mask, so the residue is accepted and
  watched rather than guarded around); and the URL userinfo rule anchored on
  `//` where jq's `_url` then anchored on `://`, masking scheme-relative userinfo like
  `//user:pw@host` that the hooks left verbatim - the anchor stayed wide, because a
  credential in userinfo position is a credential, and the gap was closed by widening
  `_url` in the hooks rather than by narrowing this port (see the issue #115 entry
  below). The generic keyword rule is quadratic in the length of a long unbroken run
  of text, on both engines, on the full unclamped bash command. What changed on the plugin
  side is what it hands to that rule: stage 6a is driven from one scan of the word runs
  (issue #129) and stage 6b now is driven from one scan too (issue #134), so neither plugin
  word sweep asks the regex for the whole rule over a run any more - see the issue #129 and
  #134 entries below.
  (`.omp-plugin` never had this gap: its shim shells out to the same `hooks/*.sh` scripts.)
- **OpenCode plugin redaction stage 6a driven from one scan** (issue #129): the port's
  ASCII word sweep was quadratic in the length of a single unbroken word run - one scan
  start per run, and each start re-walked the run once per keyword it held - so a
  base64-ish blob that happens to contain `token` cost 147 ms at 24 KB and climbing,
  in-process on the full unclamped bash command, and an input repeating a
  sentinel-plus-keyword pair was worse than quadratic (no completion inside 300 s at
  88 KB). The sweep is now driven from one left-to-right scan of the word runs in
  `.opencode-plugin/src/utils/redaction.ts`: a run is adjudicated by asking at most two
  run ends with the rule's own separator and value groups made sticky, keyword
  occurrences are enumerated by one cursor that remembers both its current hit and its
  exhaustion, and the mask is byte-identical to the global replace's - single-digit
  milliseconds at 160 KB on this machine. Two properties of the driven sweep are pinned
  rather than assumed: the resume after a sentinel-valued match is case-insensitive, so a
  keyword opening on a case-fold character directly after a lowercase `tlredactsentinel`
  value is still masked, and a keyword far ahead of the current position is found once and
  reused, so a long command whose secret sits at the end costs the same as one whose secret
  sits at the front. The remaining #114 quadratic - measured at ~460 ms for a 40 KB
  ASCII run with a single accented character, which admits the widened sweep through its
  whole-string gate - is fixed in the entry below.
- **OpenCode plugin: redaction stage 6b's attempt was quadratic on a long ASCII run**
  (issue #134): the widened sweep is driven from one scan of the word runs, so a run gets a
  bounded number of attempts, but each attempt ran the WHOLE rule - jq's unbounded `\w*` lead
  plus the widened suffix - so one long ASCII word run carrying many keywords and no separator
  still cost (keyword hits in the run) x (run length): `('token').repeat(k) + 'é'`, which is
  one run plus the single non-ASCII character that lets stage 6b run at all, took 29.1 ms at
  k=2,000 and 460.0 ms at k=8,000 - 15.8x for a 4x-longer run - in-process on the full
  unclamped bash command. The attempt is
  now anchored at the END of the keyword group, the way issue #129 anchored stage 6a: the driver
  asks the rule's own separator and value groups, made sticky, at the end of the word run that
  contains the keyword's end, and one attempt per run decides it - a keyword can leave its run
  only through the hyphen of `api-key` / `access-key` / `client-id`, and that hyphen sits
  exactly AT the run end, so the crossing keyword is the run's last occurrence and the other
  group end is doomed. Output is byte-identical to the previous driver: measured over 1.26 M
  generated inputs (random pieces, crossing-keyword shapes, and 10-20-segment long strings)
  against a build of the pre-#134 sweep, and the #114 / #118 / #129 latency guards, the seeded jq
  differential and the `ENGINE_DIVERGENCES` pins all stay green. Byte-identical holds only
  because the group START is still the position the rule's own ASCII lead stops at: the keyword
  group is written back verbatim, but it is also what the widened sweep's guard decides on, so a
  start further back - one that pulls a non-ASCII character into the group - re-masks on top of
  stage 6a. `tokenéapi-key="a b"c` must come back `tokenéapi-key=***c`, the same string `main`
  and the jq hooks give; a start taken from the earlier in-run anchor instead eats the trailing
  `c`. That row and three like it pin the group START in `redaction.test.ts`, and two more -
  `tokenéapi-key漢=S3cret` and its ` is ` form, where stage 6a cannot reach the separator at all -
  pin the crossing group END.
- **Capture hook dropped every event on Windows** (issue #81 review): the jq program
  is one command-line argument (`redaction defs + capture filter`) and Windows caps a
  command line at 32,767 characters; the explanatory comments inside the defs had grown
  that argument to 33,071. Full-line comments are now stripped as the defs are emitted
  (about 28,000 characters down to about 3,000), so the doc-comments carry no size cost,
  and two tests pin it.
- **Capture-buffer credential misses** (issue #81): two real captures in one
  project's buffers got through the capture-time filter - a production MySQL
  password attached to the bare `-p` flag, and a third-party API key whose
  vendor prefix was not in the allowlist. `_lib.sh` now redacts `-p<password>`
  when a known MySQL/MariaDB client name appears earlier on the same line and
  no unquoted shell command separator (`|`, `;`, `&`) sits between them. The
  client list is the whole family (`mysql`, `mysqldump`, `mysqladmin`,
  `mysqlimport`, `mysqlcheck`, `mysqlshow`, `mysqlpump`, `mysqlbinlog`,
  `mysqlslap`, `mysqlsh`, `mysql_upgrade`, and any `mariadb-*` client), the
  span is quote-aware so an idiomatic `mysql -e "show databases;" -p<pw>` is
  still caught, and the value is consumed whole through the shell shapes a
  password can legitimately be wrapped in (quotes, `$(...)`, escaped spaces) -
  including the container-entrypoint form where the WHOLE argument is quoted
  (`mysql -uroot "-p<pw>" db`, in either quote style and with spaces in the
  value), which that span cannot step into. That quoted-argument rule is
  anchored to the same client name as the span, so `grep "-pattern" f` and
  `rsync "-pavz" src dst` are left alone. The span crosses the things that look
  like command separators but are not - a backslash-newline continuation, a
  `2>&1` file-descriptor redirect and bash's `&>`/`&>>` redirect - and stops at
  the ones that are: a bare `&`, `&&`, `|`, `;` and a newline that does not
  continue the line - including a continuation line that starts at column 0, so
  there is no whitespace left between the joined backslash-newline and the flag.
  An escaped quote is stepped over wherever a real shell would step over it: inside
  `-e "..."` (`mysql -uroot -e "select \"it's\"" -p<pw>`), inside a quoted `-p`
  value (`"-pSE\"CRET"`), and on both sides of a whole-argument quoted `-p` that
  sits inside an outer double-quoted command (`ssh prod "mysqldump -uroot
  \"-p<pw>\" app"`, `docker exec db sh -c "mysql -uroot \"-p<pw>\" app"`). A value
  glued on after a closing quote is consumed as part of the same argument
  (`"-p"S3cretPw`, `"-pS3c"retPw`), so the mask never leaves a bare tail looking
  like a redacted line. One shape stays a known miss: a double-quoted `-p`
  value holding an *unescaped* inner quote (`"-p$(echo "S3cret")"`) masks only up
  to that inner quote, because letting the value span a nested `"..."` run instead
  swallows unrelated quoted text from ordinary commands.
  `ssh -p 2222`, `docker run -u 1000:1000` and the interactive `mysql -p <db>`
  form are untouched. The known cost is over-redaction: a line that only
  mentions a mysql path or name and then carries an unrelated attached `-p` gets
  that `-p` masked too (`find /var/lib/mysql ... -print`, `docker run --name mysql
  -p3306:3306 ...`); both are pinned by tests as a documented trade.
- **Vendor token prefixes** (issue #81): `_prefix_tokens` gains `glpat-`,
  `sk_live_`/`rk_test_`, `xapp-`, `npm_` and `SG.x.y`. Because they live in the
  shared def they protect prompts as well as commands, and each is word-anchored
  and length-floored so identifiers that merely end in a prefix (`MSG.etc`,
  `xapp-config-generator`) are not masked. Remaining bare-flag gaps (e.g.
  `curl -u user:sweep`) are unchanged and still rely on the handoff skill's
  re-scan.
- **Scheme-relative URL credentials** (issue #115): `_url` in `hooks/_lib.sh`
  anchored on `://`, so a credential in a scheme-relative reference was stored
  in cleartext - `git clone //bob:hunter2@example.com/r` and a copy-pasted
  `//user:token@host/x` both reach the capture hook as bash command text, and
  the hooks wrote them to the buffer verbatim while the OpenCode plugin's
  TypeScript port (anchored on `//`) masked them. The anchor is widened to `//`
  so both engines mask the shape; the common `scheme://user:pw@host` spelling is
  unchanged, because the `:` before the `//` stays outside the match and
  `https://user:pw@h` masks exactly as before. Two scheme-ful spellings gain a
  mask, never lose one: `file:///u:p@h` (the old `://` anchor stopped at the third
  slash) and a second `//v:q@w` reference glued to the end of a URL. The two `over` rows in `ENGINE_DIVERGENCES` that recorded this
  disagreement are deleted - the differential test fails until both sides really
  do agree - and the inputs are now asserted directly, in the differential
  corpus, and as a hook test in `tests/run.sh`. Not addressed, left open by the
  issue itself: userinfo carrying an escaped `@`, and whether the password class
  should refuse a scheme-looking tail (`//user:pw@@host`).

### Tests
- **Direct test for the OpenCode plugin's `tlDisabled()` kill switch** (issue #126):
  `.opencode-plugin/src/integration.test.ts` now calls the plugin's own TypeScript
  copy of the switch with the variable unset, `"0"`, `""`, `"1"` and `"yes"`, so a
  dropped `val !== "0"` or `val !== ""` clause in `lib.ts` - which would disable
  capture for every operator who exports the variable at all - fails a test instead
  of only showing up in the field. Pins that the previous environment is restored
  after each case (the suite's module-load clear must survive the block). Three
  behavior cases under `"1"`: a fresh project, where `sessionCreated` must return
  nothing and must not even bootstrap the data directory; an already-active project
  whose data dir exists - there the hook's own `tlDisabled()` guard is the only
  thing that can suppress the onboarding block, so removing that guard now fails a
  test; and `chatMessage` on an active project, which pins the other half of the
  switch - `chatMessage` and `toolExecuteAfter` carry no guard of their own, so
  `tlActive()`'s `active: false` is their only kill switch and deleting it no
  longer leaves the suite green. Every case runs the enabled call first so the
  absence assertions are not vacuous. The shell hooks' copy stays
  covered by case 12m of `tests/run.sh`; the OMP plugin is unchanged, it calls the
  shell hooks and has no separate copy of the check.

## [0.16.0]

### Added
- **OMP (Oh My Pi) support** (issue #85): a 4th delivery format, `.omp-plugin/`.
  OMP's hooks are in-process TypeScript event handlers rather than subprocess
  hooks, so a thin shim (`hooks/post/throughline.ts`) registers against six of
  OMP's own events (`session_start`, `before_agent_start`, `tool_result`,
  `session_before_compact`, `session_compact`, `session_shutdown`) and shells
  out to the identical `hooks/*.sh` scripts Claude Code and Codex CLI run -
  no capture/redaction logic is duplicated. Skills are auto-discovered via a
  symlink (`.omp-plugin/skills` -> `../skills`), zero extra step. Install via
  `omp plugin link .omp-plugin` from a checkout of this repo.
- `session-onboard.sh --doctor` (issue #71): a read-only diagnostic that
  prints the resolved data root, activation state and reason, `jq`
  availability, live/archived buffer counts, and the three env vars'
  current values - so diagnosing "why isn't capture firing" no longer means
  reading `_lib.sh` and reasoning through the precedence rules by hand.
- **CI typography gate** (issue #72): a `git grep` step fails the build on
  em/en-dashes or curly quotes in outward-facing files (`README.md`,
  `docs/*.md`, `docs/index.html`, the plugin marketplace description) -
  mechanizes the existing no-em-dash writing-style rule instead of relying
  on review to catch a regression. Mirrored in `.local-ci.json`. Fixed one
  live violation in `.claude-plugin/marketplace.json`'s description.

## [0.15.0]

### Added
- CI now runs the shell test suite on `windows-latest` and `macos-latest` in
  addition to `ubuntu-latest` (issue #67) - previously an unmade platform
  claim for hooks that are pure POSIX `sh`. A `.gitattributes` forces LF line
  endings on `*.sh` regardless of the Windows runner's `core.autocrlf`
  default, and a handful of permission-based test assertions that stage a
  POSIX mode bit (000/444/555) are skipped on Windows/NTFS, same as the
  existing root-bypasses-permissions skip, with the skip count reported in
  the final summary.
- **Stale-handoff warning** (issue #66): `SessionStart` now compares
  `HANDOFF.md`'s `Last Updated` date against the branch's latest commit and
  warns past a 14-day gap. Every handoff-file design shares this blind spot
  by construction - the file only reflects what was written - and this
  project's own handoff went 5+ weeks stale this way before anyone noticed.
- A `demo/homelab/` fictional project with a real, populated
  `.claude/throughline/` already in it, wired via `demo/setup.sh`, so someone
  can try throughline in under a minute without installing into a real repo.
- A `Related` section in `README.md` naming 9 alternative session-memory
  tools and how throughline differs from each.

### Changed
- Publishing `@dynamicagency/throughline-opencode` to npm is now automated from a
  `v*` tag push via npm Trusted Publishing (OIDC) in
  `.github/workflows/release.yml`, with provenance attestation and no
  long-lived npm token (issue #61).
- `README.md` split: per-harness install detail moved to `docs/INSTALL.md`,
  and Configuration/worktrees/opt-out/housekeeping/layout moved to
  `docs/REFERENCE.md` (which now also documents the trust boundary a tracked
  `HANDOFF.md` implies - it's input the agent acts on, not passive
  documentation). README drops from 492 to 231 lines.
- `session-onboard.sh`'s `SessionStart` output is now budgeted more
  defensively against Claude Code's undocumented size limit on that output
  (issue #64): the post-compaction buffer-tail inline shrank from 30/300 to
  20/200 lines/chars-per-line and now renders last (after live git state and
  the unconsumed-buffer scan, both small and bounded), and live git state's
  `git status` lines are now also capped in width, not just count - a
  realistic worst case measured 11,026 characters before this change, 5,818
  after.

## [0.14.0]

### Added
- **OpenCode plugin published to npm as `@dynamicagency/throughline-opencode`**
  (issue #59). `opencode.json`'s `plugin` array now takes the package name
  directly - `{ "plugin": ["@dynamicagency/throughline-opencode"] }` - matching the
  one-line install Claude Code and Codex already have. The published tarball
  ships compiled `dist/`, not TypeScript source, so an OpenCode install is now
  a versioned snapshot like Claude Code's rather than a live checkout; the
  local-path install (pointing at a `.opencode-plugin` checkout) remains
  documented as a fallback for testing unreleased changes, and now needs
  `npm ci && npm run build` first since `main` points at gitignored build
  output instead of `src/index.ts`.

### Fixed
- **Corrects v0.13.0's Codex framing below.** Codex automatic capture works out of
  the box on both Codex CLI and Codex Desktop, gated only by a one-time hook-trust
  step Codex itself prompts for (CLI) or grants silently (Desktop) - not the
  unwired, skills-only state v0.13.0 shipped believing was true. No code changed;
  the shipped `.codex-plugin/plugin.json` already worked this way. See the README's
  "Codex CLI" section for current behavior.
- **OpenCode: session-start context injection never reached a real conversation
  (issue #56).** Live-verified for the first time since the plugin shipped in
  v0.13.0. OpenCode calls `experimental.chat.system.transform` more than once per
  turn - once for its own small-model title-generation sweep, once for the real
  primary-agent call, both with the same session id and nothing else to tell them
  apart. The plugin's delete-on-first-read design let the title call, which fires
  first, consume and destroy the injected block before the real, user-facing call
  ever saw it - so the HANDOFF.md pointer, live git state, and worktree-sharing
  note were silently absent from every real session. Fixed by pushing the block on
  every transform call while it's pending and clearing it only at `session.idle`
  (the true end of the turn), instead of consuming it on first read.
- **OpenCode: MCP tool calls were silently dropped from capture (issue #56).** The
  capture switch only recognized Claude Code's `mcp__server__tool` naming
  convention. OpenCode's real MCP tool ids use a single underscore (confirmed live
  as `perplexity-ask_perplexity_ask`), matching neither the `mcp__` prefix nor the
  `__` substring check, so every MCP tool call was invisible to the buffer. Fixed:
  any tool id not otherwise matched is now captured by name (except the
  deliberately-excluded noisy `read`/`glob`/`list`/`todowrite`), with zero
  assumptions about its argument shape either way.
- **OpenCode: `.opencode-plugin/package.json` was at `1.0.0`** while the Claude Code
  and Codex plugin manifests were both `0.13.0` - the CI/`local-ci`
  version-agreement check only ever compared the latter two. Set to `0.13.0`;
  the check now compares all three.
- **OpenCode: post-compaction recovery pointed at a broken path.** The recovery
  block's "full history is at" pointer was relative to the data *directory*
  (`buffer/session-x.md`) instead of the data *root* like every other injected
  path in the plugin (`.claude/throughline/buffer/session-x.md`) - fixed to match.
- **OpenCode: several new failure paths (a corrupt `package.json`, an unreadable
  buffer file, a failed compaction-recovery read) swallowed their errors instead
  of breadcrumbing them** to `.capture-errors`, the plugin's one existing
  diagnostic surface for exactly this class of degraded-but-not-crashed state.
  All now report through it, matching the convention every other hook already
  follows.

### Added
- **OpenCode: post-compaction recovery.** `session.created` doesn't re-fire after a
  compaction the way Claude Code's `SessionStart` does with `source=compact`, so
  there was no channel to recover anything post-compaction. `session.compacted` now
  queues a recovery block (the buffer's tail, same bounds as Claude Code's) that
  rides the same injection path, so a compacted OpenCode session gets its recent
  history back in context, matching Claude Code and Codex.
- **OpenCode: session-start now reports the running plugin version**
  (`## throughline vX.Y.Z`), warns about unconsumed session buffers from other
  sessions, and nudges toward gitignoring `buffer/` when it isn't - three
  diagnostics ported from the shell hooks that OpenCode's TypeScript port had never
  carried. Also fixed a symlink false-positive in the worktree-sharing note (macOS's
  `/tmp` → `/private/tmp` used to make every session claim data-sharing even when it
  wasn't one) and bounded the injected `git status` output to 20 lines.
- `local-ci` now runs `.opencode-plugin`'s `npm ci`/typecheck/test as a fourth
  custom check, closing the parity gap between `local-ci` and what CI already ran
  (issue #49).
- `README.md` restructured so Claude Code, Codex CLI, and OpenCode read as peer
  harnesses (same Install/Requirements/What you get/Updating shape each) rather
  than Codex and OpenCode being orphaned sections bolted onto a Claude-Code-first
  doc; "How it works" and the compaction section rewritten in harness-neutral
  language with a per-harness mechanism mapping. `docs/index.html` updated to
  match.

## [0.13.0]

Two delivery formats, a fourth skill, and a documentation sweep: OpenCode plugin,
Codex CLI plugin (skills only), `consolidate-memory`, and a redesigned promo site
with per-harness install instructions across all four formats.

### Added
- **OpenCode plugin** as 3rd delivery format (alongside Claude Code plugin and NPX skills).
  TypeScript port of all 5 hooks: `session-created`, `chat-message`, `tool-execute-after`,
  `session-compacted`, `session-idle`. Provides the same session capture functionality
  within the OpenCode ecosystem.
- Redaction logic ported from jq to TypeScript — no `jq` dependency for OpenCode users
  (TypeScript uses native JSON parsing).
- Worktree-aware data directory resolution — shares main tree data across worktrees,
  matching the Claude Code plugin behavior.
- Comprehensive test suite: 83 tests passing (51 unit + 32 integration) covering
  redaction logic, hook implementations, and plugin entry point — driven through
  real `@opencode-ai/sdk` payload shapes (event envelopes, `UserMessage`/`parts`,
  lowercase tool ids), not hand-shaped fixtures that could drift from the actual
  wire format.
- **Codex CLI plugin** as a 4th delivery format. Repo-root `.codex-plugin/plugin.json`
  and `.agents/plugins/marketplace.json` make the 4 skills (`handoff`, `onboard`,
  `consolidate`, `consolidate-memory`) installable via `codex plugin marketplace add
  dynamic/throughline` → `codex plugin add throughline@throughline`, verified
  end-to-end: install, marketplace listing, and skill loading all confirmed against
  a real Codex CLI install. *(Believed skills-only at the time - see
  [Unreleased] above: automatic capture was working all along.)*
- **`consolidate-memory` skill** (issue #36) — native-memory file hygiene: detects
  duplicate, stale, unindexed, and orphaned entries in a project's memory store.
  `consolidate/SKILL.md` had referenced it since introduction; it didn't exist yet.
- `license` frontmatter added to all 4 SKILL.md files (`gh skill publish --dry-run`
  now passes clean).
- CI and `local-ci` now validate `.codex-plugin/plugin.json` and
  `.agents/plugins/marketplace.json` (previously unvalidated since the Codex plugin
  shipped), plus a check that `.claude-plugin/plugin.json` and
  `.codex-plugin/plugin.json` agree on version — the two are independently
  hand-maintained with nothing else keeping them in sync.
- `docs/index.html` fully redesigned: a per-harness install section (Claude Code /
  Codex CLI / OpenCode / npx skills) with real copy-paste commands and an honest
  per-harness capability matrix, replacing the prior Claude-Code-only page. `README.md`
  restructured around the same comparison, adding the previously-missing npx skills
  install instructions. `.github/FUNDING.yml` added.

### Investigated
- **Codex automatic-capture hooks (issue #47), closed without wiring.** A live probe
  hook under real `codex exec` confirmed hooks *can* fire (SessionStart, PostToolUse,
  UserPromptSubmit, SessionEnd all verified, no double-registration for an explicit
  single-file declaration) and that `CLAUDE_PLUGIN_ROOT`/`PLUGIN_ROOT` are set correctly
  for hook processes. The blocker at the time: hooks appeared to require a persisted
  trust grant with no non-interactive path — a headless `codex exec` session silently
  no-ops without `--dangerously-bypass-hook-trust`. *(Superseded the same day - see
  [Unreleased] above: Codex's own interactive trust flow, untested until issue #52,
  turned out to cover this without any workaround.)*

### Fixed
- `hooks/session-precompact.sh` was missing its executable bit (unlike its four
  sibling scripts) - a real, pre-existing bug that broke this hook on both Claude
  Code and the new Codex delivery, since executing a non-executable file's path
  fails at the OS level before the script's own logic ever runs.
- Path canonicalization on macOS (issue #33) — git returns canonical paths
  (`/private/tmp/...`) while the shell's logical cwd uses symlinked paths (`/tmp/...`), which caused
  worktree resolution to disagree with itself depending on which path form a given
  code path used.
- Shell hook test suite failed with no ambient git identity or on a symlinked path
  (issue #42, PR #43) — two independent bugs in the test fixtures themselves, not the
  hooks under test.

## [0.12.0]

Fixes `HANDOFF.md` outgrowing its own budget on Claude 5 (issue #34). The prior
per-entry guidance ("1-2 lines", "cap Resolved Issues to ~8-10 rows") had already
failed once in production (issue #26, closed, then regrown to 97KB on a real
consuming project) because nothing measured the result.

### Changed
- `handoff` Phase 2 now splits synthesized updates by durability, not just
  signal-vs-noise: anything that would "still be true in three months" goes to
  native memory, never to `HANDOFF.md`. Only in-flight state (resolved issues,
  pending items, current state) stays in the handoff doc.
- `handoff` Phase 4 replaces the per-entry size guidance with a **measured**
  stop condition, run only after the file's content is otherwise final: count
  `HANDOFF.md` with both `wc -l` and `wc -c` (the byte count is binding - the
  file is table-heavy, so line count alone can succeed while running well over
  budget in tokens), target 150 lines/~8KB (~2,000 tokens), hard stop at
  200 lines/~11KB. If over, cut before finishing the phase rather than
  deferring to the next `consolidate` sweep.
- "Resolved Issues" tightened from ~8-10 rows to ~5.
- The Phase 5 `HANDOFF.md` template drops its five durable-fact sections
  (Architecture & Services, Environment & Infrastructure, Tools & Integrations,
  Authentication & Secrets, Key Files & Resources) entirely - that content now
  belongs in native memory topic files, which `handoff` already knew how to
  write but treated as optional. "Consolidation Passes" is kept - it's
  `consolidate`'s own scope-tracking record, not a durable-vs-in-flight fact,
  and `handoff` never touches it.
- Memory topic files get an explicit (unenforced, by-hand) ~400-word ceiling,
  since only the `MEMORY.md` index has a real limit and the topic-file half of
  the store was starting to show the same unbounded growth (one observed at
  5,678 words).
- `consolidate` Phase 1.4, Phase 3, and Phase 4 updated in lockstep: the new
  200-line/~11KB cap, memory topic files (not `HANDOFF.md`) as the durable
  destination for a promoted lesson, and `CHANGELOG.md` only as a destination
  where the project already maintains one - never created solely for this.

### Migration
Existing `HANDOFF.md` files keep their old sections until the next `handoff`
run, which sorts any Architecture/Environment/Tools/Auth/Key-Files content into
memory topic files, reports the diff, then drops those sections.

## [0.11.0]

Shares the data dir across git worktrees (issue #31). Claude Code's
auto-worktree-per-branch workflow (`<project>/.claude/worktrees/<name>`) points
`CLAUDE_PROJECT_DIR` at the linked worktree, which previously made every
worktree accumulate its own `HANDOFF.md`/`logs/`/`buffer/` - a fresh session in
one worktree had no visibility into a handoff written minutes earlier in
another. Now, in a linked worktree, the data dir resolves to the **main**
working tree's `.claude/throughline/` by default, so every worktree of a repo
plus its main checkout share one durable handoff.

### Added
- `tl_data_root()` in `hooks/_lib.sh`: resolves to the main working tree when
  the session is a linked git worktree (via `git rev-parse --git-dir` vs.
  `--git-common-dir` to detect it, then `git worktree list` to find the main
  tree's path), else falls through to `tl_root()` unchanged. Used only for the
  data-dir anchor - file-path relativization and live git state in
  `session-onboard.sh`/`session-capture.sh` stay anchored to `tl_root()` (the
  session's own working tree), since those should describe where the session
  is actually working, not the main tree.
- Migration safety: a worktree that already accumulated its own data dir
  before this default existed keeps resolving to its own root, permanently -
  sharing only applies to worktrees that had no prior throughline data, so
  upgrading never silently strands a pre-existing `HANDOFF.md`.
- The `.throughlineignore` opt-out check honors a marker at *either* the
  shared main root or the session's own worktree root, so a marker placed in
  a worktree before this default existed keeps being honored there too.
- `THROUGHLINE_WORKTREE_SHARED=0` (or `false`/`no`/`off`) opts back into the
  previous per-worktree isolation, for users who want parallel worktrees to
  keep independent handoffs.
- `session-onboard.sh` prints a one-line note (`🔗 throughline data is shared
  with the main working tree at ...`) whenever the redirect is active, so the
  sharing is visible rather than only inferable from where `HANDOFF.md`
  happens to live.
- Falls back to per-worktree behavior (unchanged) for non-git directories and
  git < 2.31 (no `--path-format` flag). **Known, narrow gap** (verified
  against git 2.55.0, not expected to be fixable at the shell-script level):
  a main checkout created via a *fresh* `git init --separate-git-dir=<elsewhere>`
  (git-dir relocated before any `git worktree add` ever ran) leaves
  `core.worktree` unset, and in that state `git worktree list` itself - not
  just this heuristic - misreports the git-dir's own container as the "main"
  worktree. This is git's own worktree-tracking model, not a gap this script
  can close with a better query; it does not affect the ordinary case (`git
  worktree add` off a normal repo) issue #31 and Claude Code's own
  auto-worktree workflow actually produce. `THROUGHLINE_WORKTREE_SHARED=0` or
  an absolute `THROUGHLINE_DATA_DIR` sidesteps it if ever hit.

### Changed
- `tl_data_dir()` and the `.throughlineignore` opt-out check now anchor to
  `tl_data_root()` (plus `tl_root()` for the opt-out, see above) instead of
  `tl_root()` alone.
- `session-onboard.sh`'s data-path display strips (`HANDOFF.md` pointer,
  capture-errors, unconsumed-buffer warnings, the gitignore nudge) now
  relativize against the resolved data root, not the session's working tree.
- `tl_data_root()`'s resolution is memoized per hook-script run via
  `tl_resolve_data_root()`, an out-parameter helper (same convention as
  `$_tl_active_reason`) called as a bare statement rather than through command
  substitution - a naive cache inside `tl_data_root()` itself does not survive
  `$(...)`'s subshell, so without this the two hottest hooks
  (`session-capture.sh`, `session-prompt.sh`) forked git 6 times per tool
  call/prompt instead of 2.
- `skills/handoff/SKILL.md`'s Phase 4 commit-offer step now runs `git
  check-ignore` against the directory that actually contains `DATA` (which
  may be the main tree, not the session's own worktree) to avoid a fatal
  "outside repository" error, and `README.md`'s opt-out instructions now
  restate the worktree caveat at the point of use.

## [0.10.0]

Renames the three skills to drop the redundant `throughline-` prefix (issue
#29): `throughline-handoff` → `handoff`, `throughline-onboard` → `onboard`,
`throughline-consolidate` → `consolidate`. The plugin is already namespaced
`throughline`, so invoking a skill produced an awkward double-prefix
(`throughline:throughline-handoff`); the skill's own name shouldn't duplicate
what the plugin namespace already carries. No backward-compatibility path -
the sole consumer of this plugin approved a clean break while there's still
time to settle the invocation surface before anyone else depends on it.
Skill-content and documentation only - no hook, test, or plugin-config change
(skill discovery is purely directory-based).

### Changed
- Directory renames: `skills/throughline-{handoff,onboard,consolidate}/` →
  `skills/{handoff,onboard,consolidate}/` (via `git mv`, history preserved).
- `name:` frontmatter in each `SKILL.md` updated to match. `description:`
  bodies untouched - their "handoff"/"onboard"/"consolidate" mentions are
  natural-language trigger phrases, not the identifier.
- The two places the skills reference each other by name (`consolidate`'s
  Phase 1.4, `handoff`'s Phase 4) updated to the short form.
- `README.md` (10 references, including the file-tree diagram) and
  `docs/index.html` (2 references) updated to match.
- Historical mentions in `CHANGELOG.md` and `docs/REVIEW-v0.1.0.md` left
  untouched - they accurately describe repo state at the time, same principle
  already applied to every past entry here.

## [0.9.0]

Token-efficiency batch (issue #26), driven by a usage audit in a consuming project:
`HANDOFF.md` is read in full by every session's onboard sweep, so it is resident
context paid for on every turn, not a one-time write - it had grown to ~5.3K
resident tokens (measured at ~12% of that project's total session token usage),
~105 of its ~199 content lines duplicating history already captured verbatim in
`CHANGELOG.md` and `logs/`. Nothing previously capped its growth: `handoff` only
appends (Pending → Resolved), and `consolidate` promotes lessons *out* but left
HANDOFF.md's own accumulated history untouched. Skill-content only - no hook
behavior change, verified by the unchanged assertion suite plus shellcheck.

### Changed
- **`skills/throughline-handoff/SKILL.md` Phase 4** - adds explicit size
  discipline: "Architecture & Services" is current-state only, never a
  per-version changelog (that narrative belongs in `CHANGELOG.md`); "Resolved
  Issues" is capped to the most recent ~8-10 rows, with older rows relocated
  (not deleted) to `CHANGELOG.md`/`logs/` as the cap is enforced.
- **`skills/throughline-consolidate/SKILL.md`** - Phase 1 gains a step that
  checks `HANDOFF.md`'s own size discipline (separate from mining the session
  logs), and Phase 3's promotion-home table gains a new home, "(e) HANDOFF-diet
  (trim, don't add)", for when per-edit discipline alone has drifted over many
  small handoffs. Closes the gap where consolidate's periodic sweep never
  looked at HANDOFF.md's own bloat.

### Fixed (found during review, before merge)
- **Consolidate Phase 4 instructed writing relocated content into a session
  log**, directly contradicting the same file's own "leave session logs
  untouched" rule three lines later and its Reminders section ("session logs
  are evidence, not scratch - prune nothing from them"). Both skills also
  assumed every consuming project has a maintained `CHANGELOG.md` mirroring
  HANDOFF.md's history - true only in throughline's own dogfooded repo. Fixed
  by gating HANDOFF-diet (home e) on an explicit durable-copy check for each
  line proposed for removal - an existing `CHANGELOG.md` entry, an existing
  session-log citation (never an edit), or a new `CHANGELOG.md` entry written
  as part of the same promotion (creating the file if the project has none) -
  and refusing to trim anything whose only copy would otherwise be HANDOFF.md
  itself.

## [0.8.0]

Flips the default handoff policy: throughline's data is now **local-only by
default** (per-operator working memory, not a shared team artifact), with
tracking as a deliberate opt-in - reversal of prior guidance ("meant to be
committed so teammates get oriented"). Driver: on a multi-developer project
where other devs don't use throughline, or run their own memory tooling,
committing HANDOFF.md/logs/ into the shared tree causes churn, merge
conflicts on the single mutable HANDOFF.md, and review noise. throughline
already made this call for its own repo; this makes it the recommended
default for consuming projects too. Review (xhigh, run twice) caught three
real bugs before merge - see "Fixed" - including a wrong first-draft change
to the onboard nudge's `check-ignore` target that would have silently missed
a genuine buffer exposure; that target is unchanged from v0.7.0 in the
shipped version. Verified by the test suite (see `tests/run.sh` - it prints
its own total; 156 assertions as of this release) plus shellcheck.

### Changed
- **README "Commit policy" → "Local by default"** - rewritten to state the
  local-only default, added a "Team projects" section explaining the
  multi-developer rationale, and an explicit "Opting in to tracking" section
  for solo repos or teams that have all adopted throughline.
- **`hooks/session-onboard.sh` gitignore nudge** - message reworded for the
  new local-only-by-default framing. The `check-ignore` target stays
  `buffer/` specifically (see "Fixed" below for why a whole-data-dir target
  was tried and reverted).
- **`skills/throughline-handoff/SKILL.md` Phase 4 step 7** (commit/push
  offer) - reframed as relevant only once a project has opted in to tracking;
  on the (now default) local-only layout it correctly finds nothing
  committable and skips silently - documented as expected, not a bug.
- **`docs/index.html`** and the README comparison table - "team-shareable"
  positioning replaced with "local by default, commit when you choose."
- **`plugin.json` description** - "committable artifacts" → "local-first
  artifacts (commit them if you choose)".

### Fixed
- A first-draft change re-targeted the onboard nudge's `check-ignore` from
  `buffer/` to the whole data dir, reasoning the whole dir should normally be
  covered under the new default. Reverted: `check-ignore` on a directory path
  can report "ignored" via a directory-glob pattern (`.claude/throughline/*`
  matches the bare directory too) even when a specific file inside it -
  including the buffer, which must *always* stay untracked regardless of
  opt-in status - is genuinely exposed per `git status`. Checking a coarser
  ancestor as a proxy for the leaf path that actually matters was unsound;
  reverted to checking `buffer/` directly, which correctly catches this case
  (added as a regression test).
- The README's allowlist-style-`.gitignore` opt-in guidance re-included only
  the two leaf paths (`!/.claude/throughline/HANDOFF.md`, `!/.claude/throughline/logs/`),
  which does not work - git prunes an excluded directory before evaluating
  negation patterns for paths inside it, so re-including a leaf file whose
  ancestor directory is still excluded is a no-op. Rewritten with the correct
  ancestor-negation chain (verified against a real repo) and
  `THROUGHLINE_DATA_DIR=.agent/handoff` given as the simpler alternative.
- `hooks/_lib.sh`'s redaction comment still claimed committed logs as a
  defense-in-depth barrier, contradicting the new local-by-default policy
  (that file was outside the first commit's changed-file list).

## [0.7.0]

Closes the loop at the end of `throughline-handoff` Phase 4 (issue #21, found
while dogfooding the skill in a consuming project). No hook behavior change -
skill-content only, verified by the unchanged 154-assertion suite plus
shellcheck.

### Added
- **Issue #21** - Phase 4 now offers (never auto-runs) to stage exactly
  `HANDOFF.md` and the new session log by their literal paths (never a glob,
  which could sweep in older, previously-declined logs) and commit/push them.
  Guarded by `git check-ignore`, checked **independently per file** so a
  partially-ignored layout still offers to commit whichever file is actually
  committable, and skipped entirely when `THROUGHLINE_DATA_DIR` points outside
  the project's git tree (check-ignore is fatal on an out-of-tree path, the
  same case `session-onboard.sh`'s gitignore nudge already special-cases).
  Never stages `buffer/` or `.capture-errors`; push is a separate,
  remote-affecting confirmation that defers to whatever push-gate/branch
  conventions the calling agent already follows.
- **Issue #21** - Phase 4 also emits a compact, copy-pasteable "next session
  briefing" - a pre-written kickoff prompt rendered from the session log's
  existing `## Next steps`/`## Objective`/`## Key learnings & gotchas`, aimed
  at priming a brand-new agent or session rather than documenting for a human
  reader. Emit-only: not persisted to a file, no new `throughline-onboard`
  wiring.

## [0.6.1]

Docs/skill polish batch from the v0.4.0 audit (docs/AUDIT-v0.4.0.md, P2, items
#8/#10/#11). No hook behavior change - verified by the unchanged
154-assertion suite plus shellcheck under both Homebrew and an
`apt-get install shellcheck` Ubuntu container.

### Added
- **Issue #8** - the session-log template (`throughline-handoff` Phase 3) gains
  a "What we tried (including what failed)" section, with guidance to record
  real evidence (the actual command/error/number), not a summary - a failed
  approach is the most expensive thing for a future session to rediscover from
  scratch. A **Follows** line lets a log name its predecessor in the same work
  stream, so a reader can walk the decision history log-to-log without
  HANDOFF.md having to carry it.
- **Issue #10** - a new README "Housekeeping" section documents what's safe to
  delete (old archived buffers, a resolved `.capture-errors`) versus what
  isn't (`logs/`, `HANDOFF.md`, unarchived buffers) - deliberately a
  documented convention, not automated tooling, matching the plugin's
  zero-infrastructure identity. The handoff skill (Phase 4) now also clears
  `.capture-errors` once its contents have been surfaced in a session log,
  instead of leaving it to nag on every future onboard indefinitely.

### Changed
- **Issue #11 polish batch**: the handoff skill's Phase 4.4 no longer offers
  "(or delete)" for consumed buffers - archive-only removes an unguarded
  data-loss affordance. Phase 4.3's memory-binding step now cites the actual
  native auto-memory layout (`MEMORY.md` as a 200-line-truncated index, one
  topic file per entry under `~/.claude/projects/<slug>/memory/`) and inlines
  a one-line frontmatter example, so an executing model can't produce a
  malformed entry. `plugin.json` keywords gained `git-state`,
  `cross-harness`, `resume`, `onboarding` - the prior list under-sold the
  differentiators. `tests/run.sh`'s header now states it is the single
  source of truth for the current assertion count (it prints its own total),
  after prose counts drifted across releases before (71/83/88/95 at
  different points).

### Fixed (found during review, before merge)
- **The memory-binding frontmatter example didn't match reality**: every
  actual memory topic file (`~/.claude/projects/<slug>/memory/*.md`) carries
  `node_type: memory` and `originSessionId` under `metadata`, both omitted
  from the template this release added - so an agent following it verbatim
  would have written a schema-inconsistent entry, the exact failure the
  change claimed to prevent. Verified against every real memory file in the
  harness (100% carried both fields); the template now matches.
- **Em-dashes in new content**: the new Housekeeping section (README) and
  session-log/Phase-4 additions (`throughline-handoff` SKILL.md) used
  em-dashes, violating this user's global no-em-dash writing-style rule -
  in `handoffs`, a category the rule names explicitly. Replaced with commas,
  colons, periods, or spaced hyphens per the rule.

## [0.6.0]

Issue #9 from the v0.4.0 audit (docs/AUDIT-v0.4.0.md, P2): inline post-compaction
recovery content instead of a pointer. Feature bump - onboard's compact-path
output now carries actual buffer content, not just a filename. An independent
code-review sweep on this release caught two gaps in the initial
implementation's bounded-output claim, both closed before merge. Verified by
the full 154-assertion suite (11 new) plus shellcheck under both Homebrew and
an `apt-get install shellcheck` Ubuntu container.

### Added
- **Inlined post-compaction recovery** (`session-onboard.sh`): on
  `source=compact`, the last 30 lines of the current session's action
  buffer - including any trailing `compaction-boundary` marker, which lands
  there naturally since no captured action can land between PreCompact
  stamping it and this SessionStart firing - are now printed directly into
  the SessionStart block, fenced in a code block. Previously this path only
  printed a pointer ("your buffer survived at `<path>`, read it"), which cost
  the model a tool call it might not make, at exactly the point where
  post-compaction recall is weakest. The pointer to the full file is kept
  alongside the inlined tail for sessions that ran longer than the window.
  `startup`/`resume`/`clear` sources are unaffected - only `compact` inlines
  buffer content.

### Fixed (found during review, before merge)
- **The bounded-output claim was false for two unclamped fields**: a Bash
  record's `description` and an Edit/Write/NotebookEdit record's `file_path`
  are never length-clamped in `session-capture.sh` (only `command` and the
  other free-text fields are), so an unusually long one of either would still
  inline verbatim despite the 30-line cap. Rather than clamp every
  capture-side field (a change to `session-capture.sh`'s existing, separate
  design, out of scope here), the inline-tail block now caps each line to 300
  characters itself, via an `awk` sweep - the bound this feature's own claim
  depends on is now enforced at the point the claim is made, not assumed from
  upstream.
- **A stamped `trigger`/`reason` value could break the new markdown fence**:
  `tl_clean_ctrl` (shared by `session-flush.sh`/`session-precompact.sh` to
  sanitize those fields before stamping) only stripped control characters, not
  backticks - a run of 3+ backticks in one of those fields could prematurely
  close the ``` fence this release introduces. Not reachable today (both
  fields are fixed enum strings from the harness), but cheap to close at the
  source: `tl_clean_ctrl` now strips backticks too, matching what the jq-side
  `clean` def already does for capture-side fields.

## [0.5.2]

Hot-path perf batch plus issue #15, which turned out to have a second,
un-cosmetic bug underneath it - caught by an independent code-review sweep on
this release before merge. Verified by the full 143-assertion suite plus
shellcheck under both Homebrew and an `apt-get install shellcheck` Ubuntu
container.

### Changed
- **One jq invocation per capture/prompt fire, not two**: `session-capture.sh`
  and `session-prompt.sh` (the hottest hooks - every matched tool call and
  every prompt submit) each separately resolved `session_id` via
  `tl_resolve_sid` and then re-ran a full jq program to build the record line.
  Both are now produced by a single jq call (`session_id` and the line joined
  by a tab), removing the per-fire process. This matters most for
  `session-prompt.sh`, which runs synchronously ahead of prompt processing.
  The id is piped through the shared `clean` def (control-char/backtick
  stripping) before joining, so the split is unambiguous even for a
  session_id containing a literal tab; `tl_safe_sid` still runs exactly once,
  as the single sanitizer. The split-and-sanitize step itself is a new shared
  `tl_split_sid_line` helper in `_lib.sh`, not hand-duplicated between the two
  hooks (an initial version did duplicate it verbatim - flagged by review and
  factored out before merge, since that duplication is exactly the drift
  class `tl_resolve_sid` itself exists to prevent). Cold-path hooks
  (flush/precompact/onboard) are unchanged.

### Fixed
- **Issue #15**: `redact()`'s generic keyword+separator rule left an orphaned
  trailing quote on a quoted secret value (`password="X"` redacted to
  `password=***"` instead of `password=***`). No security impact on its own -
  the secret itself was always masked - purely malformed output. The
  value-capture group now distinguishes a balanced quoted value (`"..."`, both
  quotes consumed) from an unterminated one (opening quote with no matching
  close) from a bare unquoted run.
- **Multi-word unterminated-quote leak** (pre-existing, found by review while
  fixing #15 above): the unterminated-quote case's first fix stopped at the
  first whitespace, like the bare-unquoted case - so a multi-word unterminated
  secret (`password="open sesame`, no closing quote) only masked its first
  word and left the rest in cleartext (`password=*** sesame`). This gap
  predates #15 and was never specific to this release, but was caught here
  because the new comment/CHANGELOG language claimed the unterminated case was
  fully handled, and the case is now genuinely fully masked to match.

## [0.5.1]

Calmer follow-up sweep on the three cleanups v0.5.0's review deferred rather
than fixing under time pressure (issue #16). No behavior change; verified by
the full 136-assertion suite plus shellcheck under both Homebrew and an
`apt-get install shellcheck` Ubuntu container (the exact CI/local mismatch
that broke v0.5.0's first push).

### Changed
- **Shared `tl_now()` helper**: the `date '+%Y-%m-%d %H:%M:%S'` format string
  was spelled out identically in 4 places (`tl_err`, `tl_append_line`,
  `session-flush.sh`, `session-precompact.sh`). Collapsed to one definition in
  `hooks/_lib.sh` so a future format change (e.g. a timezone offset) can't be
  applied to 3 of 4 sites.
- **Single-sweep onboard buffer scan**: `session-onboard.sh`'s per-buffer loop
  ran 3 separate `grep` passes (total, prompt-only, session-ended) over the
  same file. Replaced with one `awk` sweep computing all three counters,
  preserving the exact same silent-on-error defaulting contract (an
  unreadable file still yields "0 0 0" rather than leaking a diagnostic).
- **Parameterized `_auth_scheme`**: the command-path and prose-path Bearer/
  Basic regexes duplicated the same character classes, differing only in
  their length floor. Factored into shared `_bearer_scheme($min)` /
  `_basic_scheme($min)` defs; `_auth_scheme` and `_auth_scheme_prose` now call
  them with their existing, unchanged floors (1/8 vs 16/16). The prose path's
  Token rule and the command path's separately-positioned Token rule are
  untouched - they were never actually duplicated with each other, only the
  Bearer/Basic literals were.

## [0.5.0]

The P1 capture-fidelity batch out of the v0.4.0 audit (docs/AUDIT-v0.4.0.md,
issues #5/#6/#7). The buffer now records *why* (user intent), captures a much
wider slice of what a session actually does, and stamps compaction seams
idempotently. A fifth hook joins the set.

### Added
- **Prompt capture** (`UserPromptSubmit` -> `hooks/session-prompt.sh`, issue #5):
  each user prompt is appended to the session buffer as a redacted, 200-char
  truncated `**prompt**` line. Intent previously lived only in the compactable
  conversation - exactly what a context compaction destroys - so the buffer
  recorded what happened but never why. Shares the same redaction/cleaning
  pipeline as capture, so a pasted credential in a prompt is masked by the same
  rules. Fail-open: every failure path exits 0 (a non-zero UserPromptSubmit hook
  would abort the prompt) and breadcrumbs to `.capture-errors`.
- **Widened action capture** (issue #6): the `PostToolUse` matcher now also
  covers `Grep`, `WebFetch`, `WebSearch`, `Task`/`Agent` (subagents), and MCP
  tools (`mcp__.*`). Each high-signal read-side tool emits one redacted
  one-liner (grep pattern, fetched URL, search query, or subagent type +
  description); MCP tools are captured name-only, making zero assumptions about
  their input schema so no field can leak. `Read` and `Glob` are deliberately
  NOT matched - the noisiest tools, whose capture would swamp the buffer.
  Research-heavy sessions previously left almost no trace. SubagentStop boundary
  markers were considered and deferred (see issue #6).

### Changed
- The jq redaction/cleaning defs (`redact`/`clean`, ~15 gsub rules and their
  full comment history) moved from `session-capture.sh` into a shared
  `tl_jq_redact_defs` helper in `hooks/_lib.sh`, prepended to each capture-side
  hook's jq program so the rule set can't drift between the prompt and action
  hooks. Same consolidation reasoning as `tl_resolve_sid`; each hook stays a
  single jq invocation. The `_tl_err` breadcrumb helper was likewise promoted to
  a shared `tl_err`. This refactor is behavior-neutral - the pre-existing
  redaction suite passes unchanged, proving it.

### Fixed
- **Precompact stamp idempotency** (issue #7): `session-precompact.sh` now skips
  the boundary write when the buffer already ends with a compaction-boundary
  marker (a `tail -n 1` guard, mirroring `session-flush.sh`'s end-stamp guard),
  so a double `PreCompact` fire for one seam writes one marker - while a long
  session with several genuine compactions still stamps each one, because a
  captured action landing between them moves the marker off the last line.

### Review fixes (pre-merge, high-effort code review)
- **Prose-safe prompt redaction**: prompts run through a new `redact_prompt`
  (structural token formats + explicit `key:value`/`key=value` secrets only),
  not the command-tuned `redact` whose copula/bare-space and bearer/token WORD
  rules corrupt and can invert ordinary English ("password is not the problem"
  -> "password is ***"). The command path is unchanged. A bare-word secret with
  no prefix and no colon is deliberately left for the handoff human re-scan.
- **No nag for prompt-only sessions**: `session-prompt.sh` records a line for
  every session, so onboard's unconsumed-buffer counter now skips buffers with
  no captured ACTION line (Q&A / Read-Glob-only sessions have nothing to
  distill), preserving the warning's signal.
- **Prompt latency bound**: the prompt is clamped to 2000 chars before the
  redaction passes (then to 200 for storage), so a multi-MB paste isn't fully
  regex-scanned in the synchronous UserPromptSubmit path.
- **Task empty-description fallback**: an empty-string `description` now falls
  through to `prompt` (jq `//` only skips null), so delegated intent isn't lost.
- **Duplication removed**: shared `tl_append_line` (buffer write + breadcrumb)
  and a jq `clamp($n; $ell)` truncation def, so the write sequence and the
  redact|clean|truncate idiom are single-sourced across capture surfaces.

### Review fixes, round 2 (a second high-effort review of the round-1 fixes)
- **Onboard's prompt-only-buffer skip was a substring search**, not anchored:
  `grep -qv '\*\*prompt\*\*'` matched the literal string anywhere in a line, so
  a real action line whose OWN captured content happened to mention
  `**prompt**` (a grep for that literal pattern, a bash command referencing it
  - routine in this repo) made every line in the buffer match, and the whole
  buffer was silently misclassified as prompt-only and dropped from the
  unconsumed-buffer warning. Fixed by anchoring to the type-marker position
  (`- \`<ts>\` **TYPE** ...`) instead of searching for the substring anywhere.
- **`redact_prompt`'s keyword rule matched substrings**, not whole words: `auth`
  matched inside "author"/"authority", `token` matched inside "tokens", so
  "author: rewrite the intro" -> "author: \*\*\* the intro" - prose corruption
  in the very path introduced to prevent it. Fixed with `\b`-word-boundaries
  (replacing the `\w*...\w*` affixes carried over from the command path, which
  exist there to catch compound ENV-VAR names like `SECRET_KEY=` - a surface
  that never collides with prose).
- **`redact_prompt` dropped the Bearer/Basic scheme rules entirely**, so a
  pasted `Authorization: Bearer <jwt>` leaked the credential body into the
  buffer verbatim. Restored via a new shared `_auth_scheme` def (used by both
  `redact` and `redact_prompt`): these are shape-constrained (fixed scheme word
  + base64-alphabet body), not generic prose words, so they carry far less
  false-positive risk than the bare-`token`-word rule that's deliberately
  excluded.
- **`WebSearch` query and `Task`/`Agent` description were run through
  `redact`**, not `redact_prompt`, despite both being prose - the same
  bare-`token`-word corruption issue #5 exists to fix ("fix token refresh bug"
  -> "fix Token \*\*\* bug"). `Grep` (a regex pattern) and `WebFetch` (a URL)
  correctly stay on `redact` - neither is natural language.

### Review fixes, round 3 (each of round 2's fixes had its own bug)
- **`redact_prompt`'s new `\b` word-boundary silently stopped matching
  SCREAMING_SNAKE_CASE compounds** - the standard real-world credential-naming
  convention (`CLIENT_SECRET`, `ACCESS_TOKEN`, `DB_PASSWORD`), exactly what a
  pasted `.env` file or curl command uses. Underscore is a `\w` character, so
  `\bsecret\b` never matches "secret" inside "client_secret" - those secrets
  passed into the buffer completely unredacted. Fixed by switching to a
  LETTER-only lookaround boundary (`(?<![A-Za-z])`/`(?![A-Za-z])`): an
  underscore still counts as a valid boundary (so the compound matches) while
  an adjacent letter still doesn't (so "author"/"tokens" still don't).
- **Onboard's prompt-only-buffer filter used a grep-into-grep pipe** whose
  "found nothing" and "found nothing because there's nothing to find" are
  indistinguishable - so a buffer with ZERO conforming record lines (a
  truncated/corrupted buffer, or a capture hook whose jq failed on every call)
  silently fell through the same `|| continue` as a genuine prompt-only
  buffer, regressing the pre-existing guarantee that any existing, end-stamped
  buffer gets surfaced regardless of its body. Fixed with an explicit
  total-vs-prompt-count comparison that only skips when there's at least one
  recognized line AND every one of them is a prompt line.
- **The new shared `_auth_scheme` def (added in round 2 to close the
  Bearer/Basic leak) was unconstrained enough to corrupt ordinary prose** -
  "explain the bearer token approach" -> "explain the Bearer \*\*\* approach",
  "basic authentication support" -> "Basic \*\*\* support" (English words are a
  subset of the base64 alphabet the Basic rule allowed, and the Bearer rule had
  no length floor at all) - the exact failure mode `redact_prompt` exists to
  prevent, now reachable through the very rule meant to plug a different gap.
  Split into two variants: `_auth_scheme` (command path, unchanged - commands
  aren't prose) and a new `_auth_scheme_prose` (16+ char length floor on both
  Bearer's value and Basic's body - real tokens/JWTs run far longer than a
  single English word), used only by `redact_prompt`.

### Review fixes, round 4 - structural redesign of `redact_prompt`
A fourth review found four more bugs, two of them ([1]) in the SAME code
round 3 had just patched: the letter-lookaround boundary excluded not just the
intended false-positive cases but EVERY keyword followed by any letter, so
"secrets:"/"passwords:"/"credentials:" (common, real phrasing) silently
stopped being redacted at all - worse than what it fixed. That's three
consecutive rounds where a fix to the same keyword-boundary regex was correct
for its target case but broke a different one, the same shape as the
`redact()` boundary-character rework documented earlier in this changelog
(v0.2.0). Rather than a fourth regex patch, `redact_prompt`'s generic
keyword+separator rule was removed entirely:

- **No boundary rule can admit "secrets:"/"passwords:" (real usage) while
  excluding "author:"/"tokens:" (false positives) - the shapes overlap.**
  `redact_prompt` now masks ONLY unambiguous structural signals: known token
  prefixes (`ghp_`, `sk-`, `AKIA`, ...), PEM blocks, URL-userinfo, and
  length-gated Bearer/Token/Basic scheme values. A colon-form secret with no
  recognizable prefix/scheme ("password: hunter2", `CLIENT_SECRET: xyz`) is
  now a deliberate, documented, and CONSISTENT gap - not fixed differently
  case-by-case - backstopped solely by the handoff skill's human re-scan,
  same class as `redact`'s existing bare-CLI-flag gap.
- **`redact_prompt` had no Token-scheme rule at all** (the DRF/GitLab-style
  `Authorization: Token <value>` header), an oversight from splitting it out
  of `redact` in round 2. Added alongside Bearer/Basic in `_auth_scheme_prose`,
  same 16+ char length floor.
- **The 16-char length floor (round 3's prose-safety fix) also un-redacts
  real 8-15 char Bearer/Basic values**, leaving the credential in plaintext
  next to a `***` that falsely suggests full redaction. Accepted as the same
  deliberate gap as above, rather than tuning the threshold further.
- A pre-existing (not a regression from this PR) cosmetic quote-handling bug
  in the shared value-capture group - an orphaned trailing quote in malformed
  output, no secret leak - was identified in both `redact` and the
  since-removed `redact_prompt` generic rule. It no longer applies to
  `redact_prompt` (that rule is gone); it remains in `redact` (command path,
  unchanged, out of scope for this PR) as a low-priority follow-up.

### Review fixes, round 5 - the redesign held; two smaller bugs elsewhere
A fifth review found the round-4 redesign clean (zero findings against
`redact_prompt` itself - the three-round regex cycle is over) and surfaced two
smaller, unrelated bugs plus deferred cleanup:

- **`session-onboard.sh`'s prompt-only counters leaked a shell diagnostic to
  stderr on an unreadable buffer file.** `grep -c` prints an empty string
  (not "0") when it cannot read the file at all, and the following integer
  test was not guarded against that - the one place in this hook where an
  error path was not `2>/dev/null`'d, breaking its own always-silent contract.
  Fixed by defaulting both counts to 0 when empty.
- **The `mcp__*` fallback branch embedded the raw tool name directly inside
  the `**...**` bold-marker pair** without stripping asterisks (every other
  branch only puts field content AFTER a fixed literal marker, so this is the
  one place where arbitrary text sits inside the delimiters themselves). An
  unusual tool name containing `*` would break the markdown span and desync
  onboard's anchored classifier regex, silently miscounting a real action as
  prompt-only. Fixed by stripping asterisks from the tool name specifically
  (not folded into the shared `clean` def, which other branches rely on to
  preserve a literal `*` in content like a glob pattern).
- The Bash capture branch's hand-rolled truncation was migrated to the shared
  `clamp` def (it was the one call site the round-1 refactor had missed).
- Filed as follow-ups rather than fixed inline (issue #16): a timestamp format
  string duplicated across 4 call sites, `session-onboard.sh` running 3
  separate `grep` passes per buffer file where one would do, and
  `_auth_scheme`/`_auth_scheme_prose` duplicating the same regex literals at
  different length thresholds instead of one parameterized def. None are
  correctness bugs; deferred to a calmer sweep rather than more mechanical
  edits under the same time pressure that caused rounds 2-4.

### Tests
- 44 new assertions (95 -> 136): prompt capture (line shape, prose-safety,
  structural-signal redaction, documented-gap behavior for colon-form/compound
  secrets, Bearer/Token/Basic scheme masking + prose preservation, truncation,
  empty-prompt skip, opt-out/kill-switch, no-session breadcrumb); widened
  capture (grep/webfetch/websearch/task/mcp one-liners, URL-userinfo masking,
  empty-desc task fallback, WebSearch/Task prose preservation, mcp input not
  read, asterisk-stripped tool_name); prompt-only buffers not counted as
  unconsumed, including the zero-conforming-line and unreadable-file edge
  cases; precompact idempotency (double-fire, multi-seam, post-boundary).

## [0.4.1]

P0 fixes out of the v0.4.0 audit (docs/AUDIT-v0.4.0.md). The audit's live finding
drove the headline change: this plugin's own dev machine was silently running a
stale v0.1.0 installed snapshot - none of the 0.2.0 redaction hardening or 0.3.0
auto-activation was actually live - and nothing surfaced that.

### Added
- **Version visibility**: the SessionStart block header now reads
  `## throughline vX.Y.Z - project session context`, with the version read from
  the running plugin's own `.claude-plugin/plugin.json` (best-effort; header
  stays version-less if jq or the manifest is unavailable). A stale installed
  snapshot is now visible at every session start. README gains an "Updating"
  note explaining that installed plugins do not track this repo.
- **Machine-wide kill switch**: `THROUGHLINE_DISABLE` set to anything but `0`
  turns all four hooks into complete no-ops - no capture, no SessionStart
  block (not even about existing data), no end-stamps. Checked first in
  `tl_active` (reason `disabled`) and directly by onboard/flush/precompact,
  since those don't gate on `tl_active`. Stricter than `.throughlineignore`
  by design: the per-project marker keeps orienting toward existing content;
  the global switch means off. Auto-activation in every project made this the
  missing affordance - opting out per-project doesn't scale to "not on this
  machine."

### Fixed
- **Consolidate mined the wrong portable path**: the skill said to mine
  `.agent/handoffs/` (plural) while the README's documented convention is
  `THROUGHLINE_DATA_DIR=.agent/handoff` (singular) - a one-letter mismatch
  that could make a consolidation sweep silently miss a repo's actual logs.
  The skill now checks both forms, skipping whichever is already `DATA`.

### Tests
- New sections 12m (kill switch: silent onboard on fresh and on already-active
  projects, no bootstrap, no capture, no flush stamp, and `0`/unset do NOT
  disable) and 12n (version line present, read dynamically from plugin.json).
  95 assertions total.

## [0.4.0]

Capture and handoff answer "what happened this session?"; nothing answered "what
keeps happening?" A lesson could recur in session log after session log without
ever graduating to the durable layer where it stops needing to be re-learned.
This release adds the missing periodic sweep (#3).

### Added
- **`throughline-consolidate` skill**: a periodic (monthly or on-demand)
  consolidation sweep over the timestamped handoff session logs. Four phases:
  determine scope (logs since the last recorded sweep; the sweep history lives in
  a "Consolidation passes" section of `HANDOFF.md`), extract candidate lessons
  (anything recurring in 2+ sessions - workflow corrections, tool quirks,
  environment gotchas, conventions - each carrying its evidence logs and a
  recurred-N-times confidence), propose promotions (global `CLAUDE.md` rule, an
  issue filed on the owning skill's source repo - never a direct cross-repo
  edit - a durable project `CLAUDE.md`/`HANDOFF.md` section, or an auto-memory
  entry), and apply + record. The gate is **pre-write and per-item**: the full
  promotion list is presented and nothing is applied without explicit approval,
  unlike handoff's post-write review - promotions touch always-loaded files,
  where one wrong line costs every future session. Session logs are never
  pruned; they are historical records and the evidence trail for each
  promotion. Mines `DATA/logs/` plus `.agent/handoffs/` when that portable
  convention is present. Complements (does not duplicate) the anthropic
  `consolidate-memory` skill: that one owns the auto-memory files, this one
  owns the handoff logs.

## [0.3.0]

A deliberate reversal of the "silent until opted in" activation model. Through
v0.2.0, throughline only tracked a project once a data dir already existed - which
in practice meant only once a handoff had already run once. That was a
chicken-and-egg trap (capture never started until a handoff ran, but a handoff had
nothing to distill until capture had run), and it is the exact "activation gate is
a silent chicken-and-egg trap" finding raised in the original v0.1.0 review
(`docs/REVIEW-v0.1.0.md`) - never actually fixed until now.

### Changed
- **throughline now auto-activates in every project.** The first time any hook
  fires, `tl_active` creates the data dir on demand, so continuous capture works
  from the first session with no manual opt-in - whether `THROUGHLINE_DATA_DIR` is
  set or the default `.claude/throughline/` is used. This is a **behavior
  reversal, not a bug fix**: the previous "stays silent in unrelated repos until
  opted in" guarantee (previously advertised in the README) is intentionally
  removed, and this affects every consumer of the published plugin, not just one
  repo. The `SessionStart` onboard block now appears in every non-ignored project.

### Added
- **`.throughlineignore` opt-out marker.** An empty file named
  `.throughlineignore` at the project root disables new activation for that
  project unconditionally - no data dir is created, and `onboard`/`capture` stop
  adding new content - regardless of `THROUGHLINE_DATA_DIR` or any pre-existing
  data dir/`HANDOFF.md`. The opt-out is checked first in `tl_active`, so it wins
  even for a project that was previously active; existing `HANDOFF.md`/`logs/`
  are left untouched, throughline simply stops adding to the project. Documented
  under "Opting a project out" in the README.
- **A failed auto-activation is distinguishable from a deliberate opt-out.** A
  review sweep found that a bootstrap `mkdir` failure (permissions, disk full)
  made `tl_active` return non-zero identically to the `.throughlineignore` path,
  so the very "no more silent chicken-and-egg trap" this release exists to fix
  had a silent failure mode of its own. `tl_active` now sets an internal reason
  the caller can inspect; `onboard` (the one hook with a visible voice) surfaces
  a distinct warning naming the data dir it could not create.
- **Nudges toward gitignoring the buffer.** Auto-activation can now be the very
  first thing that happens in a project, with no manual opt-in step to naturally
  prompt the user to set up `.gitignore` first. `onboard` checks with
  `git check-ignore` (not a hand-rolled pattern match) and warns only when the
  buffer isn't already covered. A follow-up review sweep found this was nested
  only inside the "no `HANDOFF.md` yet" branch, so it permanently stopped firing
  the moment the first handoff ran, whether or not the buffer was ever actually
  gitignored - moved out to fire independently of `HANDOFF.md`'s existence.
  Skipped on `compact` re-fires so it doesn't repeat within one already-running
  session as it compacts; it still fires on every new session start until the
  buffer is actually covered.
- **`flush`/`precompact` no longer let a mid-session `.throughlineignore` corrupt
  an already-tracked session's bookkeeping.** Both used to gate on the same
  `tl_active` as `onboard`/`capture`, so if the opt-out marker appeared between a
  session's start and its end, the end-stamp (or compaction-boundary marker)
  would be silently skipped for a session that had already legitimately
  captured - permanently mislabeling a completed session as "could be live
  elsewhere" instead of "confirmed ended." Both hooks now check only for an
  existing *buffer* directory - narrower than the data dir itself, and
  deliberately not `tl_data_exists`: a data dir that was bootstrapped but never
  actually captured anything (no buffer/ ever created) has nothing to finalize
  either - with no ignore-file veto and no bootstrap, before finalizing
  bookkeeping for a session file that already exists; `capture` is unaffected
  and still stops recording new actions the moment the opt-out appears.
- **A mid-life `.throughlineignore` no longer silences orientation toward
  content that already exists.** A review sweep found that adding the opt-out
  marker to a project that was *already* tracked (had a committed `HANDOFF.md`)
  made `onboard` exit silently before ever reaching the `HANDOFF.md` pointer,
  capture-errors surfacing, or unconsumed-buffer warnings - `.throughlineignore`
  is meant to mean "stop adding new content," not "stop telling me what already
  exists." Split the query from the mutation: a new `tl_data_exists` (existing
  data dir or `HANDOFF.md`, independent of the opt-out) now gates whether
  `onboard` has anything to report; `tl_active` (which does honor the opt-out,
  and bootstraps) is only consulted when there is nothing yet.
- **The gitignore nudge no longer nags forever when the data dir lives outside
  the git tree.** An absolute `THROUGHLINE_DATA_DIR` pointed at a shared,
  cross-harness location (a documented, supported configuration) made
  `git check-ignore` fail with a fatal error instead of "not ignored"; the
  negated check treated that identically to "not gitignored," so the nudge
  printed on every single `SessionStart` forever, with no way to satisfy it (a
  path outside the repo can never be matched by that repo's `.gitignore`). The
  nudge is now skipped entirely when the data dir isn't under the project root.
- **The bootstrap-failure warning no longer leaks the absolute project path.**
  Every other message in `onboard` strips to a repo-relative path before
  printing; this one interpolated the raw (absolute) path, the one place
  throughline's output surfaced local machine/username details into the
  transcript. Fixed to match the rest of the file.
- **17 new test cases** (88 total) covering auto-activation with
  `THROUGHLINE_DATA_DIR` set and unset (via onboard), auto-activation via
  `session-capture.sh` called first (proving the bootstrap lives in the shared
  `tl_active` helper, not one specific hook), the `.throughlineignore` opt-out,
  a failed bootstrap surfacing its distinct warning with a relativized path,
  the gitignore nudge firing only when needed (including after a handoff has
  already run, not repeating on a `compact` re-fire, and not firing when the
  data dir is outside the git tree), `flush`/`precompact` still finalizing an
  already-tracked session despite a mid-session `.throughlineignore`, and
  `onboard` still orienting toward existing content despite a mid-life
  `.throughlineignore`. The v0.2.0 "inactive project stays silent" test is
  rewritten to the new model.

## [0.2.0]

A robustness, privacy, and compaction-survival sweep driven by a four-lens review
(see `docs/REVIEW-v0.1.0.md`), hardened by a follow-up adversarial sweep against
the PR itself (general code review plus silent-failure, test-coverage, and
comment-accuracy specialists) before merge.

### Added (hardening sweep)
- **Redaction now covers every captured field**, not just the Bash command:
  the Bash `description` and the Edit/Write/NotebookEdit `file_path` previously
  bypassed `redact` entirely (only control-char cleanup ran), so a credential in
  either field was stored verbatim. Both are now redacted.
- **`buffer/.capture-errors` breadcrumb**: the `mkdir`, `jq` filter, and final
  buffer-write failure paths in capture were silently swallowed with zero trace
  (a known gap called out, but not fixed, in the original v0.1.0 review). Each
  now best-effort appends a one-line breadcrumb; onboard surfaces its presence
  and count so a run of silent capture loss is no longer invisible.
- **Broader redaction coverage**: the GitHub token class now includes `ghr_`
  refresh tokens (was missing the `r` prefix); the generic keyword alternation
  now also matches `credential`, `auth`/`authorization`, and `client_id`; PEM
  private-key redaction now also catches a key body with no `-----END...-----`
  marker (a truncated or streamed key). Documented limitation, unchanged: this
  is pattern/keyword matching, not entropy analysis: a bare opaque token with
  no recognizable shape still passes through.
- **`[failed]` outcome marking scoped to verified schema**: the `exit_code` /
  `error` / `code` heuristics were only ever validated against the real Bash
  `tool_response` shape; they are now applied only when `tool_name == "Bash"`,
  so an unverified field on Edit/Write/NotebookEdit's response can't
  false-positive a `[failed]` marker onto completed work. `is_error` /
  `interrupted` are still checked for every tool type.
- **onboard's "unconsumed buffer" check distinguishes ended from unsure**: a
  buffer carrying the `session-ended` stamp is reported as a confirmed,
  undistilled, ended session; a buffer with no stamp (could be a session still
  live in another terminal, or one that exited without a clean shutdown) now
  gets hedged wording instead of being asserted as "ended" when that wasn't
  actually known.
- **Session id is derived consistently across all four hooks**: capture
  previously tab-split a combined jq output to recover the session id, which
  could desync from how flush/onboard/precompact derive it (e.g. for a
  session_id containing a tab). Capture now resolves the session id via its own
  dedicated jq call, identical to the other hooks.
- **`.capture-errors` lives at the data-dir root, not under `buffer/`**: a
  second review sweep found that the breadcrumb's own write target depended on
  `buffer/` already existing, so the one failure mode it most needs to report
  (the `mkdir -p` that creates `buffer/` failing) silently defeated the
  breadcrumb along with it. `tl_active` already guarantees the data dir itself
  exists before any hook proceeds, so the breadcrumb now targets that instead.
  README's gitignore guidance updated to match.
- **`[failed]` no longer false-positives on a benign empty-string `error`**: a
  third review sweep found that jq's `//` operator only treats `null`/`false` as
  "absent": a Bash `tool_response` with `exit_code:0` and `error:""` (a
  genuinely successful run) was matched by `(.error? // null) != null` and
  permanently mismarked `[failed]`, exactly the false-positive the prior fix's
  Bash-only scoping was meant to rule out. Now checked as `(.error? // "") !=
  ""`, so only a non-empty error string counts.
- **Control-char stripping shared via a real helper, not just a comment**:
  `session-flush.sh` and `session-precompact.sh` now call a new `tl_clean_ctrl`
  in `_lib.sh` instead of duplicating the same inline jq `gsub`, removing two of
  the three places that rule had to be kept in sync by hand. `session-capture.sh`
  keeps its own inline version (it applies control-char and backtick stripping
  together, per-field, inside the same jq sweep that also redacts).
- **Compound credential variable names are now redacted**: a fourth review
  sweep found that the generic keyword=value rule only matched when the keyword
  was immediately followed by `:`/`=`/whitespace, so `SECRET_KEY=`,
  `API_KEY_VALUE=`, and similar compound names fell through completely
  unredacted (the keyword group had `\w*` before it but not after). Fixed by
  adding a trailing `\w*` to the keyword group.
- **The same rule no longer deletes trailing URL content past a credential**:
  its value-capture group was unbounded except for whitespace/quotes, so when
  a "token"/"secret" substring appeared inside a URL username (e.g.
  `x-access-token` in a clone URL), the rule re-matched text the
  URL-userinfo rule upstream had already safely redacted and then greedily
  consumed everything through `@` and the rest of the path, replacing the
  whole tail with `***` instead of just the credential. The value group now
  also stops at `@`/`/`.
- **`tl_safe_sid`'s lossy-collapse tradeoff is now documented**: two session
  ids differing only in disallowed punctuation sanitize to the same filename.
  Noted as currently unreachable (Claude Code session_ids are UUIDs, already
  all-allowed characters) rather than restructured, since a collision-resistant
  encoding would cost the human-readable filenames for no live attack path.
- **Fixed an over-correction from the previous fix**: bounding the
  keyword=value value-capture at `/` (to stop it re-consuming a URL path past
  an already-redacted credential) also truncated genuine slash-containing
  secrets (e.g. a realistic AWS-shaped key) after their first `/`, leaving most
  of the value exposed. The URL case only ever needed the boundary at `@` -
  the URL-userinfo rule upstream always leaves `***@` right before the
  host/path, so excluding only `@` (not `/`) fixes both cases at once.
- **`sk-` key redaction now covers dashed multi-segment formats** (Anthropic's
  `sk-ant-api03-...`, OpenAI's `sk-proj-...`): the body character class was
  alnum-only, so the first internal dash in these current real-world key
  formats stopped the match entirely and the whole key passed through
  unredacted.
- **Dropped no-session-id actions now breadcrumb too**, for the same
  visibility reason as the mkdir/jq/write failures - currently unreachable
  (Claude Code always supplies a UUID session_id) but no longer untraceable if
  that assumption ever breaks.
- **Handoff skill's re-scan checklist now names two shapes capture's own
  redaction cannot catch mechanically**: a credential attached to a bare CLI
  flag with no keyword (`mysql -p<password>`, `curl -u user:sweep` - flags like
  `-u`/`-p` are too overloaded across tools, e.g. `docker run -u uid:gid`, to
  redact generically without false positives), and the fact that seeing a
  `***` in a captured line doesn't guarantee the *whole* secret was masked.
- **The generic rule now masks the real secret, not an intervening word**: a
  seventh review sweep found two more ways the actual credential could survive
  in plaintext. First, natural-language phrasing like `password is X` masked
  the linking word `is` instead of `X` (the separator group only recognized
  `:`/`=`/bare whitespace) - now also accepts `is`/`was`/`are`. Second,
  `Authorization: Token <key>` (a common DRF/GitLab auth-header style) masked
  the scheme word `Token` itself, leaving the real key exposed right after it
  - now has its own dedicated rule alongside the existing Bearer/Basic ones.
- **Fixed another `@`-boundary over-correction**: the value-capture group
  excluded `@` outright to stop the URL-userinfo edge case, which also
  under-redacted a literal secret that happens to contain `@` (a common shape
  for human-chosen passwords). It now only treats `@` as a boundary when it
  immediately follows an already-redacted `***` (the exact mark the
  URL-userinfo rule leaves), so a genuine `@`-containing secret with no
  preceding `***` still falls through to the fully-masked general case.
- **`[failed]` no longer mis-fires on a string-valued `exit_code`**: jq's `!=`
  never considers a string equal to a number, so `exit_code: "0"` (e.g. from a
  wrapper that JSON-stringifies fields) compared unequal to `0` and falsely
  marked a successful command failed. Both sides are now normalized through
  `tostring` before comparing.
- **24 additional test cases** (68 total) covering the above, plus
  previously-uncovered branches: the `tl_active` silent-exit/opt-in-silence
  path, Write/NotebookEdit capture (only Edit was tested), `tl_safe_sid`'s
  `.`/`..` rejection, `THROUGHLINE_DATA_DIR`'s absolute-path branch, command
  truncation, and the breadcrumb surviving a `buffer/`-creation failure.
- **Structural rework of the URL/generic-rule hand-off, replacing the
  boundary-character guessing game**: across rounds five through seven, the
  generic keyword=value rule's relationship to the URL-userinfo rule was
  patched three times by inferring "already redacted" from a boundary
  character right after the `***` mark - first `@`+`/`, reverted to just `@`,
  each version either deleting real trailing URL content or under-redacting a
  genuine secret that happened to contain that same character. The
  URL-userinfo rule now marks its own output with an internal sentinel
  (`TLREDACTSENTINEL`, never written to the buffer) instead of the literal
  `***`; the generic rule recognizes that sentinel explicitly instead of
  inferring it from context, and a final sweep converts any sentinel - whether
  the generic rule touched it or not - to the user-facing `***`. The value
  group is now fully unbounded except whitespace/quote in every other case, so
  this removes the `@`-vs-`/` tradeoff entirely rather than picking a side.
- **3 additional test cases** (71 total): a URL credential with no nearby
  keyword at all (proving the final sentinel-to-`***` sweep works
  independently of the generic rule), plus a check that the internal sentinel
  itself never leaks into the buffer.
- **Session-id resolution deduplicated into `tl_resolve_sid`**: an eighth
  review sweep flagged that `capture`/`flush`/`onboard`/`precompact` each
  hand-duplicated the same "extract `session_id`, then `tl_safe_sid` it" two
  lines - exactly the kind of duplication that already caused a real desync
  bug once (capture deriving it differently than the other three, fixed
  earlier in this same series). All four now call one shared `_lib.sh`
  helper. The similarly-flagged duplication between `flush`/`precompact`'s
  marker-stamping boilerplate was left alone: the two differ in a real way
  (flush stamps once via a guard, precompact intentionally stamps on every
  compaction), so a shared helper would need a mode parameter rather than
  removing genuine duplication.

### Added
- **PreCompact hook** (`session-precompact.sh`): stamps a `compaction-boundary`
  marker into the live buffer just before a context compaction, so a later
  handoff knows the seam and distills above-the-line actions from the buffer
  text rather than from lost conversation recall.
- **Compaction recovery in onboard**: on `source=compact`, onboard now reads the
  session id and points Claude back at the surviving on-disk buffer for the
  current session.
- **Missing-jq warning**: when `jq` is absent, capture is impossible; onboard now
  says so loudly instead of letting capture no-op in silence.
- **Tool outcome capture**: interrupted actions are marked `[interrupted]` in
  the buffer (from `tool_response.interrupted`); explicit error flags / non-zero
  exit codes are marked `[failed]` where a tool surfaces them. Note: the Claude
  Code Bash result exposes no exit code, so a plain non-zero command exit is not
  markable from a hook and is left for the handoff to cross-reference against the
  conversation. (Found during review: the original synthetic test asserted an
  `is_error` field that the real payload does not have.)
- **Capture-time secret redaction**: common credential shapes (KEY=VALUE tokens,
  `Bearer` tokens, URL userinfo passwords, `ghp_`/`github_pat_`/`xox`/`sk-`/`AKIA`,
  Google `AIza` keys, `Basic` auth payloads, and inline PEM private-key blocks) are
  masked before anything is written to the buffer. Defense in depth alongside the
  handoff skill's "key names only" rule.
- **Test harness** (`tests/run.sh`) and **CI** (`.github/workflows/ci.yml`):
  shellcheck plus fixture-driven hook tests on every push and PR.

### Changed
- **session_id is sanitized** to a safe, flat filename in capture and flush
  (no path traversal, no stray subdirectories).
- **Edit/Write paths are relativized** to the project root before capture, so
  committed logs no longer leak absolute paths or the OS username.
- **Captured commands are sanitized**: control characters and backticks are
  neutralized so a command can never break the buffer's markdown.
- **Long commands** are marked `…[truncated]` instead of being silently cut.
- **onboard "unconsumed buffer" warning** no longer counts the current session
  (which previously made a mid-session compaction look like "a prior session
  ended without a handoff"); wording clarified.
- **flush end-stamp guard** is anchored to the start of a line, so captured text
  containing the marker cannot suppress a real stamp.
- README "compaction-proof" wording qualified: the raw action buffer survives
  compaction; the reasoning behind it survives only if a handoff ran first.

### Fixed
- **Missing session_id no longer poisons** a shared `session-nosession.md` that
  flush never stamped and onboard re-warned about forever. Such records are now
  dropped.
- onboard root-prefix stripping uses POSIX parameter expansion instead of `sed`,
  fixing breakage when the project path contains regex-special characters.

## [0.1.0]

- Initial release: continuous PostToolUse capture, judged handoff skill,
  SessionStart orientation, SessionEnd safety-net flush, onboard skill.
