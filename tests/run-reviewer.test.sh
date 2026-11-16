#!/usr/bin/env bash
# Tests for scripts/run-reviewer.sh against stub claude/codex CLIs. No real model calls.
#   tests/run-reviewer.test.sh
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
SCRIPT="$ROOT/scripts/run-reviewer.sh"
T=$(mktemp -d "${TMPDIR:-/tmp}/run-reviewer-test.XXXXXX")
trap 'rm -rf "$T"' EXIT

# PATH holds only the stubs plus the tools the script needs, so the real CLIs stay out of reach.
mkdir -p "$T/bin" "$T/tools"
for tool in git python3 sed awk cmp mktemp cp cat head mkdir dirname rm env bash sh tr wc grep touch cksum; do
  ln -s "$(command -v "$tool")" "$T/tools/$tool"
done
BASEPATH="$T/tools"

# Stub behaviour is chosen per test through STUB_MODE; every call is logged to $T/calls.
cat > "$T/bin/claude" <<'EOF'
#!/usr/bin/env bash
echo "claude $*" >> "$STUB_LOG"
cat > "$STUB_DIR/claude-stdin"
case "${STUB_MODE:-ok}" in
  fail) echo "[claude-code:unrecognized_model]" >&2
        echo '{"is_error":true,"subtype":"error","modelUsage":{}}'; exit 1 ;;
  empty) echo '{"is_error":false,"subtype":"success","result":"","modelUsage":{"claude-x":{}}}' ;;
  write) touch stray.txt
         echo '{"is_error":false,"subtype":"success","result":"report","modelUsage":{"claude-x":{}}}' ;;
  modify) echo more >> f.txt
         echo '{"is_error":false,"subtype":"success","result":"report","modelUsage":{"claude-x":{}}}' ;;
  *) echo '{"is_error":false,"subtype":"success","result":"## Findings\n1. P2 architecture","usage":{"input_tokens":5,"output_tokens":7},"total_cost_usd":0.01,"modelUsage":{"claude-x":{}}}' ;;
esac
EOF
cat > "$T/bin/codex" <<'EOF'
#!/usr/bin/env bash
echo "codex $*" >> "$STUB_LOG"
cat > "$STUB_DIR/codex-stdin"
out=; while [ $# -gt 0 ]; do [ "$1" = -o ] && out=$2; shift; done
printf 'OpenAI Codex\n--------\nmodel: gpt-x\nprovider: openai\n--------\n' >&2
case "${STUB_MODE:-ok}" in
  fail) : > "$out"; echo "ERROR: The 'gpt-x' model is not supported" >&2; exit 1 ;;
  *) echo "## Findings" > "$out"; printf 'tokens used\n1.234\n' >&2 ;;
esac
EOF
chmod +x "$T/bin/claude" "$T/bin/codex"

# Fixture repo with a base commit and one change on top.
R="$T/repo"; mkdir -p "$R"; cd "$R"
git init -q; git config user.email t@t; git config user.name t
echo a > f.txt; git add f.txt; git commit -qm base; BASE=$(git rev-parse HEAD)
echo b >> f.txt; git commit -qam change
echo "Review this." > "$T/prompt.md"

pass=0 fail=0
run() {  # run <expected-exit> <name> <env...> -- <args...>
  local want=$1 name=$2; shift 2
  local envs=(); while [ "$1" != -- ]; do envs+=("$1"); shift; done; shift
  : > "$T/calls"; rm -f "$T/out.md" stray.txt
  set +e
  env PATH="$BASEPATH" STUB_LOG="$T/calls" STUB_DIR="$T" ${envs[@]+"${envs[@]}"} \
    bash "$SCRIPT" "$@" > "$T/stdout" 2>&1
  local got=$?; set -e
  if [ "$got" = "$want" ]; then pass=$((pass+1)); echo "ok   $name";
  else fail=$((fail+1)); echo "FAIL $name (exit $got, want $want)"; sed 's/^/     /' "$T/stdout"; fi
}
check() {  # check <name> <command...>
  local name=$1; shift
  if "$@"; then pass=$((pass+1)); echo "ok   $name"; else fail=$((fail+1)); echo "FAIL $name"; fi
}
calls() { wc -l < "$T/calls" | tr -d ' '; }

run 0 "claude: success writes report" PATH="$T/bin:$BASEPATH" -- \
  --cli claude --model claude-x --prompt-file "$T/prompt.md" --out "$T/out.md" --base "$BASE"
check "claude: report content" grep -q "P2 architecture" "$T/out.md"
check "claude: read-only tool set, no MCP, explicit model" \
  grep -q -- '--model claude-x --tools Read,Grep,Glob --strict-mcp-config --settings {"disableAllHooks":true} --no-session-persistence' "$T/calls"
check "claude: diff appended to prompt on stdin" grep -q '^+b' "$T/claude-stdin"
check "claude: resolved model reported" grep -q 'resolved_model: claude-x' "$T/stdout"
check "exactly one invocation" [ "$(calls)" = 1 ]

run 0 "codex: success writes report" PATH="$T/bin:$BASEPATH" -- \
  --cli codex --model gpt-x --prompt-file "$T/prompt.md" --out "$T/out.md" --expect-model gpt-x
check "codex: read-only sandbox, explicit model, connectors off" \
  grep -q -- '--model gpt-x -s read-only --ephemeral --ignore-user-config --disable apps' "$T/calls"
check "codex: no diff without --base" bash -c "! grep -q '^+b' '$T/codex-stdin'"
check "codex: model and provider parsed" grep -q 'resolved_model: gpt-x' "$T/stdout"

run 0 "default model passes no --model flag" PATH="$T/bin:$BASEPATH" -- \
  --cli claude --model default --prompt-file "$T/prompt.md" --out "$T/out.md"
check "default model: no --model in call" bash -c "! grep -q -- '--model' '$T/calls'"

run 3 "missing CLI fails before any call" -- \
  --cli codex --model gpt-x --prompt-file "$T/prompt.md" --out "$T/out.md"
check "missing CLI: no report" [ ! -e "$T/out.md" ]

run 4 "claude: unsupported model fails" PATH="$T/bin:$BASEPATH" STUB_MODE=fail -- \
  --cli claude --model nope --prompt-file "$T/prompt.md" --out "$T/out.md"
check "failure: no report, no retry" bash -c "[ ! -e '$T/out.md' ] && [ \$(wc -l < '$T/calls') -eq 1 ]"

run 4 "codex: failure with empty -o file is not success" PATH="$T/bin:$BASEPATH" STUB_MODE=fail -- \
  --cli codex --model gpt-x --prompt-file "$T/prompt.md" --out "$T/out.md"
check "codex failure: no report" [ ! -e "$T/out.md" ]

run 4 "empty report is not success" PATH="$T/bin:$BASEPATH" STUB_MODE=empty -- \
  --cli claude --model claude-x --prompt-file "$T/prompt.md" --out "$T/out.md"

run 5 "reviewer touching the repo fails" PATH="$T/bin:$BASEPATH" STUB_MODE=write -- \
  --cli claude --model claude-x --prompt-file "$T/prompt.md" --out "$T/out.md"
check "repo change: no report" [ ! -e "$T/out.md" ]

echo dirty >> f.txt  # an already-modified file; status stays " M f.txt" after a further edit
run 5 "reviewer editing an already-dirty file fails" PATH="$T/bin:$BASEPATH" STUB_MODE=modify -- \
  --cli claude --model claude-x --prompt-file "$T/prompt.md" --out "$T/out.md"
git checkout -q f.txt

run 6 "alias resolving to another model fails" PATH="$T/bin:$BASEPATH" -- \
  --cli claude --model fable --prompt-file "$T/prompt.md" --out "$T/out.md" --expect-model claude-fable-9
check "model mismatch: no report at --out" [ ! -e "$T/out.md" ]

run 2 "unknown CLI rejected" PATH="$T/bin:$BASEPATH" -- \
  --cli gemini --model x --prompt-file "$T/prompt.md" --out "$T/out.md"

check "repo untouched by the script itself" bash -c "[ -z \"\$(git -C '$R' status --porcelain)\" ]"

echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
