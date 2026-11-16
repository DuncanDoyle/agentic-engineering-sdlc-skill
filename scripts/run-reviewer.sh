#!/usr/bin/env bash
# run-reviewer.sh — run one read-only review or advisory in a separate claude/codex
# process with an explicit model. Used for mandatory cross-model reviews and for
# authorized frontier advisories alike. Never retries.
#
#   run-reviewer.sh --cli claude|codex --model <id|default> --prompt-file <f> --out <f>
#                   [--base <sha>] [--expect-model <id>]
#
# --base         append `git diff <base>..HEAD` to the prompt (omit for design reviews)
# --expect-model fail if the model that ran differs (an alias resolved elsewhere)
#
# Prints key: value lines (cli, requested_model, resolved_model, provider, usage, status).
# The report reaches --out only on success. Exit codes:
#   0 ok · 2 usage · 3 CLI not found · 4 CLI failed or empty report
#   5 repository changed during the run · 6 resolved model != --expect-model
set -euo pipefail

usage() { sed -n '2,16p' "$0" >&2; exit 2; }

cli= model= prompt_file= out= base= expect=
while [ $# -gt 0 ]; do
  case "$1" in
    --cli) cli=${2:-}; shift 2 ;;
    --model) model=${2:-}; shift 2 ;;
    --prompt-file) prompt_file=${2:-}; shift 2 ;;
    --out) out=${2:-}; shift 2 ;;
    --base) base=${2:-}; shift 2 ;;
    --expect-model) expect=${2:-}; shift 2 ;;
    *) usage ;;
  esac
done
[ -n "$cli" ] && [ -n "$model" ] && [ -n "$prompt_file" ] && [ -n "$out" ] || usage
[ -f "$prompt_file" ] || { echo "status: prompt file not found: $prompt_file" >&2; exit 2; }
case "$cli" in claude|codex) ;; *) usage ;; esac

command -v "$cli" >/dev/null 2>&1 || { echo "cli: $cli"; echo "status: failed — $cli not on PATH"; exit 3; }

repo=$(git rev-parse --show-toplevel)
work=$(mktemp -d "${TMPDIR:-/tmp}/run-reviewer.XXXXXX")

# Prompt and diff travel on stdin: no argv length limit, and the reviewer needs no shell.
input="$work/input.md"
cp "$prompt_file" "$input"
if [ -n "$base" ]; then
  { printf '\n\n## Diff under review: %s..HEAD\n\n```diff\n' "$base"; git -C "$repo" diff "$base..HEAD"; printf '```\n'; } >> "$input"
fi

# HEAD, status, and the contents of changed and untracked files, so edits to already-dirty files count.
state() {
  git -C "$repo" rev-parse HEAD
  git -C "$repo" status --porcelain=v1 --untracked-files=all
  git -C "$repo" diff HEAD --binary | cksum
  git -C "$repo" ls-files -o --exclude-standard -z | while IFS= read -r -d '' f; do cksum "$repo/$f"; done
}
state > "$work/before"

model_args=()
[ "$model" = default ] || model_args=(--model "$model")

rc=0
case "$cli" in
  claude)
    # File-read tools only, no MCP servers, no hooks, no saved session. JSON reports the model that ran.
    ( cd "$repo" && claude -p ${model_args[@]+"${model_args[@]}"} --tools "Read,Grep,Glob" --strict-mcp-config \
        --settings '{"disableAllHooks":true}' --no-session-persistence --output-format json < "$input" ) \
        > "$work/out.json" 2> "$work/stderr" || rc=$?
    python3 -I - "$work" <<'PY' || true
import json, sys, pathlib
w = pathlib.Path(sys.argv[1])
try:
    d = json.loads((w / "out.json").read_text())
except Exception:
    sys.exit(0)
if not d.get("is_error") and d.get("subtype") == "success":
    (w / "report.md").write_text(d.get("result") or "")
models = list((d.get("modelUsage") or {}).keys())
(w / "model").write_text(",".join(models))
(w / "provider").write_text("anthropic")
u = d.get("usage") or {}
cost = d.get("total_cost_usd")
(w / "usage").write_text(f"in={u.get('input_tokens')} out={u.get('output_tokens')} "
                         f"cache_read={u.get('cache_read_input_tokens')} list_cost_usd={cost}")
PY
    ;;
  codex)
    # Read-only sandbox, no saved session, no user config (its MCP servers, hooks), connectors/browser/web off.
    ( cd "$repo" && codex exec ${model_args[@]+"${model_args[@]}"} -s read-only --ephemeral --ignore-user-config \
        --disable apps --disable plugins --disable browser_use --disable computer_use \
        --disable multi_agent -c 'web_search="disabled"' \
        -o "$work/report.md" - < "$input" ) > "$work/stdout" 2> "$work/stderr" || rc=$?
    # Codex prints its session header (model:, provider:) and token use on stderr.
    sed -n 's/^model: //p' "$work/stderr" | head -1 > "$work/model" || true
    sed -n 's/^provider: //p' "$work/stderr" | head -1 > "$work/provider" || true
    awk '/^tokens used/{getline; print "tokens=" $0; exit}' "$work/stderr" > "$work/usage" || true
    ;;
esac

state > "$work/after"
resolved=$(cat "$work/model" 2>/dev/null || true)
echo "cli: $cli"
echo "requested_model: $model"
echo "resolved_model: ${resolved:-unknown}"
echo "provider: $(cat "$work/provider" 2>/dev/null || echo unknown)"
echo "usage: $(cat "$work/usage" 2>/dev/null || echo unknown)"
echo "diagnostics: $work"

if ! cmp -s "$work/before" "$work/after"; then
  echo "status: failed — repository changed during the run; inspect with git status (nothing was reverted)"
  exit 5
fi
if [ "$rc" -ne 0 ] || [ ! -s "$work/report.md" ]; then
  echo "status: failed — $cli exit $rc$([ -s "$work/report.md" ] || echo ', empty report'); see $work/stderr"
  exit 4
fi
if [ -n "$expect" ] && [ "$resolved" != "$expect" ]; then
  echo "status: failed — ran $resolved, expected $expect; report kept at $work/report.md, not written to --out"
  exit 6
fi

mkdir -p "$(dirname "$out")"
cp "$work/report.md" "$out"
echo "status: ok — report written to $out"
