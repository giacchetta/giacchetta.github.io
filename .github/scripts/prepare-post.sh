#!/usr/bin/env bash
# prepare-post.sh — clean the AI-generated post and derive its target path.
#
# NO YAML PARSING. The frontmatter is generated from a template we control,
# and the model occasionally injects code fences inside/around it that crash
# yaml.safe_load (ScannerError on '`') — parsing the whole document was the
# fragile part, so we don't. Instead we read a single `slug:` line out of the
# frontmatter with a targeted grep/sed (bounded to between the two `---`
# fences), validate it against a strict charset, and fall back to a
# slugified PR_TITLE (from gather, never from the model) if it's missing or
# invalid. That slug IS the filename, and the filename is the post's public
# URL (src/content/blog/<slug>.md -> /blog/<slug>), so title/date/description
# still come only from gather / the frontmatter template — never trusted for
# routing beyond that one grepped line.
#
# The AI response is only cleaned textually: CRLF -> LF, leading/trailing code
# fences stripped, leading blank lines removed. The frontmatter is otherwise
# left untouched (the CODEOWNER reviews the PR before merge and catches any
# model formatting drift at build time on the personal repo).
#
# The body then goes through sanitize-post.py, which backtick-wraps any bare
# `<word>` / `<word>__<word>` run left in the body. Un-backticked `<word>` is
# parsed as raw, unclosed inline HTML in Markdown; it silently corrupted the
# site's astro-llms-md build step in production (PR #13: querySelector('main')
# returned null after an un-escaped `bundle-mcp:<server>__<tool>`, emptying
# the post's .md/llms.txt output with no build error). The sanitizer fixes
# and warns rather than failing the job — see sanitize-post.py's header.
#
# The frontmatter `pr:` field is handled the same way, for the same reason:
# rather than trust the model to know source_repo vs target_repo and build a
# correct URL, we strip whatever `pr:` line the model wrote (if any) and
# inject a script-computed `pr: "https://github.com/<source_repo>/pull/<N>"`
# right after the opening `---` fence.
#
# PROJECT PREFIX (SEO): the slug and the frontmatter `title:` are forced to
# carry the source repo's name — slug `<repo>-...`, title `<Repo>: ...` (e.g.
# giacchetta/ansina -> `ansina-...` / `Ansina: ...`) — so search engines tie
# each post to its project. The model is told to do this (system prompt), but
# like `pr:` it is enforced here, since the model gets it wrong sometimes. A
# standalone repo-name token elsewhere in the slug is moved to the front
# (`building-ansina-x` -> `ansina-building-x`). The frontmatter `slug:` line is
# rewritten to match the final slug (and inserted if missing), so file name
# and frontmatter can't drift apart.
#
# Inputs (env):
#   RESPONSE_FILE  — path to the model response (from actions/ai-inference output)
#   PR_TITLE       — the PR title (from gather; slug fallback + commit msg)
#   PR_NUMBER      — the PR number (for idempotency metadata + slug fallback)
#   SOURCE_REPO    — owner/name the PR lives in (for the frontmatter `pr:` URL)
#   POST_DIR       — target directory in the target repo (default: src/content/blog)
#
# Outputs (GITHUB_ENV-style, written to $GITHUB_OUTPUT):
#   path          — target path in the personal repo: src/content/blog/<slug>.md
#   filename      — <slug>.md
#   title         — PR title (for the commit message)
#   slug          — the post's slug (from frontmatter, or slugified PR title)
#   cleaned_file  — stable path to the cleaned content (frontmatter + body)
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

: "${RESPONSE_FILE:?RESPONSE_FILE env is required}"
: "${PR_TITLE:?PR_TITLE env is required}"
: "${PR_NUMBER:?PR_NUMBER env is required}"
: "${SOURCE_REPO:?SOURCE_REPO env is required}"

PR_URL="https://github.com/${SOURCE_REPO}/pull/${PR_NUMBER}"

if [ ! -s "$RESPONSE_FILE" ]; then
  echo "::error::Generated post is empty."
  exit 1
fi

CONTENT="$(cat "$RESPONSE_FILE")"

# Normalize CRLF -> LF. The Copilot CLI / model can emit Windows line endings,
# which breaks `grep -qx '---'` (the line becomes `---\r`) and YAML parsing.
CONTENT="$(printf '%s\n' "$CONTENT" | tr -d '\r')"

# Strip a leading ```markdown / ``` fence if present (model often wraps output),
# and a trailing ``` fence. Use awk (not sed) for portability across GNU/BSD.
# Tolerate trailing whitespace on the fence lines.
CONTENT="$(printf '%s\n' "$CONTENT" | awk '
  BEGIN { strip_lead=1 }
  strip_lead && /^```(markdown|md)?[[:space:]]*$/ { next }
  { strip_lead=0; print }
' | awk '
  { lines[NR]=$0 }
  END {
    # Drop trailing blank lines, then a trailing ``` fence if present.
    last=NR
    while (last>0 && lines[last] ~ /^[[:space:]]*$/) last--
    if (last>0 && lines[last] ~ /^```[[:space:]]*$/) last--
    for (i=1;i<=last;i++) print lines[i]
  }
')"

# Strip leading blank/whitespace-only lines before the frontmatter fence
# (preserves blank lines in the body).
CONTENT="$(printf '%s\n' "$CONTENT" | awk 'NF { p=1 } p { print }')"

# Strip any model-emitted `pr:` line from the frontmatter (untrusted format
# and value — the model doesn't reliably know source_repo vs target_repo) and
# inject a script-computed one, bounded to the frontmatter block the same way
# the slug read below is.
CONTENT="$(printf '%s\n' "$CONTENT" | awk -v pr_line="pr: \"${PR_URL}\"" '
  NR==1 && /^---[[:space:]]*$/ { print; print pr_line; in_fm=1; next }
  in_fm && /^---[[:space:]]*$/ { in_fm=0; print; next }
  in_fm && /^pr:/ { next }
  { print }
')"

# Try to read the model's own `slug:` line first — it becomes the public
# post URL, so a human-readable, on-topic slug beats the PR-title fallback.
# Bounded to the frontmatter block (between the two leading `---` fences) so
# a stray "slug:"-looking line in the body can't be picked up; this is a
# single targeted line-read, not a YAML parse.
MODEL_SLUG=""
if [ "$(printf '%s' "$CONTENT" | sed -n '1p')" = "---" ]; then
  MODEL_SLUG="$(printf '%s\n' "$CONTENT" \
    | awk 'NR==1{next} /^---[[:space:]]*$/{exit} {print}' \
    | sed -n 's/^slug:[[:space:]]*//p' \
    | head -n1 \
    | sed 's/^["'"'"']//; s/["'"'"'][[:space:]]*$//; s/[[:space:]]*$//' \
    | tr '[:upper:]' '[:lower:]')"
fi
case "$MODEL_SLUG" in
  '' | -* | *-) MODEL_SLUG="" ;;
  *[!a-z0-9-]*) MODEL_SLUG="" ;;
esac

# Fall back to a slug derived from the PR title (deterministic, from gather —
# never parsed back out of the model response). Lowercase, replace every
# non-alphanumeric run with a single '-', strip leading/trailing '-'. Fall
# back further to pr-<N> if the title had no alphanumerics at all.
if [ -n "$MODEL_SLUG" ]; then
  SLUG="$MODEL_SLUG"
else
  SLUG="$(printf '%s' "$PR_TITLE" \
    | tr '[:upper:]' '[:lower:]' \
    | tr -c '[:alnum:]' '-' \
    | sed 's/--*/-/g; s/^-*//; s/-*$//')"
  if [ -z "$SLUG" ]; then
    SLUG="pr-${PR_NUMBER}"
  fi
  echo "::notice::No usable frontmatter slug; falling back to PR-title slug '${SLUG}'."
fi

# --- Project prefix: slug `<repo>-...`, title `<Repo>: ...` -----------------
PROJECT_SLUG="$(printf '%s' "${SOURCE_REPO##*/}" | tr '[:upper:]' '[:lower:]' \
  | tr -c 'a-z0-9\n' '-' | sed 's/--*/-/g; s/^-*//; s/-*$//')"
if [ -n "$PROJECT_SLUG" ]; then
  PROJECT_NAME="$(printf '%s' "${PROJECT_SLUG:0:1}" | tr '[:lower:]' '[:upper:]')${PROJECT_SLUG:1}"
  case "$SLUG" in
    "${PROJECT_SLUG}-"*) ;;
    *)
      # Drop any standalone project token, then prepend the prefix.
      REST="$(printf '%s' "-${SLUG}-" | sed "s/-${PROJECT_SLUG}-/-/g; s/-${PROJECT_SLUG}-/-/g; s/--*/-/g; s/^-*//; s/-*$//")"
      NEW_SLUG="${PROJECT_SLUG}${REST:+-${REST}}"
      echo "::notice::Slug '${SLUG}' -> '${NEW_SLUG}' (project prefix)."
      SLUG="$NEW_SLUG"
      ;;
  esac

  # Rewrite/insert frontmatter slug, and prefix the title if it lacks the name.
  CONTENT="$(printf '%s\n' "$CONTENT" | awk -v slug="$SLUG" -v pname="$PROJECT_NAME" -v pslug="$PROJECT_SLUG" '
    function lc(x) { return tolower(x) }
    NR==1 && /^---[[:space:]]*$/ { print; in_fm=1; next }
    in_fm && /^---[[:space:]]*$/ {
      if (!seen_slug) print "slug: " slug
      in_fm=0; print; next
    }
    in_fm && /^slug:/ { print "slug: " slug; seen_slug=1; next }
    in_fm && /^title:/ {
      val=$0; sub(/^title:[[:space:]]*/, "", val)
      q=""
      if (val ~ /^"/) { q="\""; sub(/^"/, "", val) }
      else if (val ~ /^\x27/) { q="\x27"; sub(/^\x27/, "", val) }
      probe=lc(val); gsub(/[^a-z0-9]+/, "-", probe)
      if (index("-" probe "-", "-" pslug "-") == 0) {
        val=pname ": " val
        # An unquoted scalar containing ": " is invalid YAML -> quote it.
        if (q == "") { gsub(/\\/, "\\\\", val); gsub(/"/, "\\\"", val); val="\"" val "\""}
      }
      print "title: " q val; next
    }
    { print }
  ')"
fi

TITLE="$PR_TITLE"
FILENAME="${SLUG}.md"
POST_DIR="${POST_DIR:-src/content/blog}"
POST_PATH="${POST_DIR}/${FILENAME}"

# Write the cleaned content (frontmatter + body, no code fences) to a stable
# path the push script reads, routing the body through the sanitizer first
# (backtick-wraps any bare `<word>` run; see the header comment above).
TMP_DIR="$(mktemp -d)"
RAW_FILE="${TMP_DIR}/${FILENAME}.raw"
CLEANED_FILE="${TMP_DIR}/${FILENAME}"
printf '%s\n' "$CONTENT" > "$RAW_FILE"
python3 "${SCRIPT_DIR}/sanitize-post.py" "$RAW_FILE" "$CLEANED_FILE"

{
  echo "path=${POST_PATH}"
  echo "filename=${FILENAME}"
  echo "title=${TITLE}"
  echo "slug=${SLUG}"
  echo "cleaned_file=${CLEANED_FILE}"
} >> "$GITHUB_OUTPUT"

echo "::notice::Prepared post -> ${POST_PATH} (title: ${TITLE})"
