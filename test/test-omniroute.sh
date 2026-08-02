#!/usr/bin/env bash
# test/test-omniroute.sh — OmniRoute ("omni" backend) adapter test suite.
#
# Coverage note: this suite exercises the implemented adapter, switch, managed
# launcher, SessionStart recovery/notices, installed bin/share layout, shared
# statusline, and cost integration. Per LLD-omniroute.md §8 the full T-list is
# T1,T1b,T1c,T2,T3,T3b,T4,T4b,T6,T6b,T7,T8,T9,T10,T11,T16 (T5/T5b/T6c/T6d
# dropped because G2 passed), plus T16 mapping drift and T17 installed/runtime
# integration. All applicable Phase 1A boundaries are represented here.
#
# Convention: TMPHOME-per-test + PAARTH_OMNI_HOME override (lib.sh already
# respects this env var — cleaner than manipulating $HOME for omni-only
# state) + inline heredoc mock binaries on PATH (curl/npm/omniroute/ollama),
# matching test-cost-alerts.sh's TMPHOME/PATH pattern and test-hook-safety.sh's
# pass/fail-counter + explicit-exit-code-capture style. Zero real network:
# every external command the adapters shell out to is mocked.

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$SCRIPT_DIR/.."
ADAPTER_DIR="$ROOT/adapters/omniroute"
OMNI_BIN="$ROOT/bin/paarth-omni"
CODE_BIN="$ROOT/bin/paarth-code"
SWITCH_BIN="$ROOT/bin/paarth-switch"
SESSION_HOOK="$ROOT/hooks/paarth-session-start.py"
STATUSLINE_HOOK="$ROOT/hooks/paarth-statusline.sh"
COST_BIN="$ROOT/bin/paarth-cost"
REAL_PATH="$PATH"

pass=0; fail=0
ok()  { echo "  PASS  $1"; pass=$((pass + 1)); }
bad() { echo "  FAIL  $1"; [[ -n "${2:-}" ]] && echo "        $2"; fail=$((fail + 1)); }

# lib.sh is sourced once, here, purely to reuse its platform-identity helpers
# (omni_proc_start_time/omni_boot_id/omni_is_stale/omni_pid_alive) when this
# test driver needs to fabricate realistic session/lease fixtures — exactly
# the "ONE shared platform adapter" I5 requires every consumer to go through,
# including tests. The OMNI_HOME it computes at source time is never used
# directly; every real invocation below passes its own PAARTH_OMNI_HOME.
PAARTH_OMNI_HOME="$(mktemp -d)" source "$ADAPTER_DIR/lib.sh"

TESTDIRS=()
MOCKBIN="$(mktemp -d)"
TESTDIRS+=("$MOCKBIN")
cleanup_all() {
  for d in "${TESTDIRS[@]}"; do rm -rf "$d"; done
}
trap cleanup_all EXIT

# ── inline mock binaries (zero real network) ────────────────────────────────

cat > "$MOCKBIN/curl" <<'EOF'
#!/usr/bin/env bash
# Mock curl — file-backed fake OmniRoute gateway. Routes by URL suffix only
# (host/port-agnostic), matching every endpoint the real adapters call:
# /api/health, /api/keys, /api/model-combo-mappings[/{id}], /api/combos[/{id}],
# /api/providers, /api/settings/cache-config, /v1/models, and /api/tags.
state="${MOCK_STATE:?MOCK_STATE not set}"
mkdir -p "$state"

method="GET"; url=""; have_auth=0; auth_value=""; data=""; fail_http=0
cookie_jar=""; cookie_input=""; origin=""
args=("$@")
i=0
while [[ $i -lt ${#args[@]} ]]; do
  a="${args[$i]}"
  case "$a" in
    -X) i=$((i+1)); method="${args[$i]}" ;;
    -H)
      i=$((i+1))
      case "${args[$i]}" in
        Authorization:*)
          have_auth=1
          auth_value="${args[$i]#Authorization: Bearer }"
          ;;
        Origin:*) origin="${args[$i]#Origin: }" ;;
      esac
      ;;
    -d|--data) i=$((i+1)); data="${args[$i]}" ;;
    --data-binary)
      i=$((i+1))
      if [[ "${args[$i]}" == "@-" ]]; then data="$(cat)"; else data="${args[$i]}"; fi
      ;;
    -c|--cookie-jar) i=$((i+1)); cookie_jar="${args[$i]}" ;;
    -b|--cookie) i=$((i+1)); cookie_input="${args[$i]}" ;;
    -m) i=$((i+1)) ;;
    -*f*) fail_http=1 ;;
    -*) : ;;
    *) url="$a" ;;
  esac
  i=$((i+1))
done

health_state() { [[ -f "$state/health" ]] && cat "$state/health" || echo "up"; }

case "$url" in
  */api/auth/login)
    password="$(printf '%s' "$data" | jq -r '.password // empty')"
    [[ "$method" == "POST" && -n "$password" && -n "$cookie_jar" ]] || exit 22
    printf '# Netscape HTTP Cookie File\n127.0.0.1\tFALSE\t/\tFALSE\t0\tauth_token\tmock-dashboard-session\n' > "$cookie_jar"
    printf '%s' "$origin" > "$state/dashboard_login_origin"
    touch "$state/dashboard_login"
    echo '{"success":true}'
    exit 0
    ;;
  */api/health)
    if [[ "$(health_state)" != "up" ]]; then exit 7; fi
    if [[ -f "$state/health_requires_auth" && $have_auth -eq 0 ]]; then
      echo '{"error":{"code":"AUTH_001","message":"Authentication required"}}'
      [[ $fail_http -eq 1 ]] && exit 22 || exit 0
    fi
    echo '{"status":"ok"}'
    exit 0
    ;;
  */api/keys)
    if [[ "$method" == "POST" ]]; then
      [[ -n "$cookie_input" && -f "$cookie_input" ]] || exit 22
      [[ "$origin" == http://127.0.0.1:* ]] || exit 22
      name="$(printf '%s' "$data" | jq -r '.name // empty')"
      if printf '%s' "$data" | jq -e '.scopes | index("manage")' >/dev/null 2>&1; then
        key="mock-manage-key"
      else
        key="mock-client-key"
      fi
      printf '%s' "$key" > "$state/${name:-api_key}"
      printf '%s' "$origin" > "$state/dashboard_key_origin"
      jq -n --arg k "$key" '{key: $k}'
    else
      [[ "$auth_value" == "mock-manage-key" ]] || exit 22
      echo '{"keys":[]}'
    fi
    exit 0
    ;;
  */api/settings/cache-config)
    [[ "$auth_value" == "mock-manage-key" ]] || exit 22
    if [[ "$method" == "PUT" ]]; then
      printf '%s' "$data" > "$state/cache_config.json"
      echo '{"ok":true}'
    else
      [[ -f "$state/cache_config.json" ]] || echo '{"semanticCacheEnabled":true}' > "$state/cache_config.json"
      cat "$state/cache_config.json"
    fi
    exit 0
    ;;
  */api/providers)
    [[ "$auth_value" == "mock-manage-key" ]] || exit 22
    [[ -f "$state/providers.json" ]] || echo '{"connections":[],"total":0}' > "$state/providers.json"
    cat "$state/providers.json"
    exit 0
    ;;
  */v1/models)
    [[ "$auth_value" == "mock-client-key" ]] || exit 22
    [[ -f "$state/models.json" ]] || echo '{"object":"list","data":[]}' > "$state/models.json"
    cat "$state/models.json"
    exit 0
    ;;
  */api/combos)
    [[ "$auth_value" == "mock-manage-key" ]] || exit 22
    if [[ "$method" == "POST" ]]; then
      n=$(( $(cat "$state/combo_seq" 2>/dev/null || echo 0) + 1 ))
      echo "$n" > "$state/combo_seq"
      id="combo-$n"
      printf '%s' "$data" | jq --arg id "$id" '. + {id: $id}' > "$state/combo_${id}.json"
      jq -n --arg id "$id" '{id: $id}'
    else
      jq -n '{combos:[]}'
    fi
    exit 0
    ;;
  */api/combos/*)
    [[ "$auth_value" == "mock-manage-key" ]] || exit 22
    id="${url##*/}"
    [[ -f "$state/combo_${id}.json" ]] || exit 22
    if [[ "$method" == "PUT" ]]; then
      printf '%s' "$data" | jq --arg id "$id" '. + {id: $id}' > "$state/combo_${id}.json"
      jq -n --arg id "$id" '{id: $id}'
    else
      cat "$state/combo_${id}.json"
    fi
    exit 0
    ;;
  */api/model-combo-mappings)
    [[ "$auth_value" == "mock-manage-key" ]] || exit 22
    [[ -f "$state/mappings.json" ]] || echo '[]' > "$state/mappings.json"
    if [[ "$method" == "POST" ]]; then
      n=$(( $(cat "$state/mapping_seq" 2>/dev/null || echo 0) + 1 ))
      echo "$n" > "$state/mapping_seq"
      id="mapping-$n"
      row="$(printf '%s' "$data" | jq --arg id "$id" '. + {id: $id}')"
      jq --argjson row "$row" '. + [$row]' "$state/mappings.json" > "$state/mappings.json.tmp" \
        && mv "$state/mappings.json.tmp" "$state/mappings.json"
      jq -n --arg id "$id" '{id: $id}'
    else
      cat "$state/mappings.json"
    fi
    exit 0
    ;;
  */api/model-combo-mappings/*)
    [[ "$auth_value" == "mock-manage-key" ]] || exit 22
    id="${url##*/}"
    if [[ "$method" == "PUT" ]]; then
      [[ -f "$state/mappings.json" ]] || echo '[]' > "$state/mappings.json"
      new_combo="$(printf '%s' "$data" | jq -r '.comboId')"
      if [[ ! -f "$state/put_noop" ]]; then
        jq --arg id "$id" --arg c "$new_combo" \
          'map(if .id == $id then .comboId = $c else . end)' \
          "$state/mappings.json" > "$state/mappings.json.tmp" \
          && mv "$state/mappings.json.tmp" "$state/mappings.json"
      fi
      echo '{"ok":true}'
      exit 0
    fi
    exit 22
    ;;
  */api/tags)
    echo '{"models":[]}'
    exit 0
    ;;
  http://localhost:18082|https://api.anthropic.com/)
    marker="$([[ "$url" == http://localhost:18082 ]] && echo local_down || echo anthropic_down)"
    [[ ! -f "$state/$marker" ]] || exit 7
    echo '{"status":"ok"}'
    exit 0
    ;;
  *)
    echo "mock curl: unhandled url: $url (method=$method)" >&2
    exit 22
    ;;
esac
EOF
chmod +x "$MOCKBIN/curl"

cat > "$MOCKBIN/node" <<'EOF'
#!/usr/bin/env bash
state="${MOCK_STATE:?MOCK_STATE not set}"
case "${1:-}" in
  --version|-v)
    [[ -f "$state/node_version" ]] && cat "$state/node_version" || echo 'v22.22.2'
    ;;
  *)
    script="${1:?script path required}"; shift
    exec bash "$script" "$@"
    ;;
esac
EOF
chmod +x "$MOCKBIN/node"

cat > "$MOCKBIN/npm" <<'EOF'
#!/usr/bin/env bash
# Mock npm — only the two invocations install.sh/doctor actually use:
# `npm list -g omniroute --depth=0 --json` and `npm install -g omniroute@X`.
state="${MOCK_STATE:?MOCK_STATE not set}"
mkdir -p "$state"
case "${1:-}" in
  list)
    if [[ -f "$state/npm_installed_version" ]]; then
      v="$(cat "$state/npm_installed_version")"
      jq -n --arg v "$v" '{dependencies:{omniroute:{version:$v}}}'
      exit 0
    else
      echo '{}'
      exit 1
    fi
    ;;
  install)
    pkgarg=""
    for a in "$@"; do case "$a" in omniroute@*) pkgarg="$a" ;; esac; done
    ver="${pkgarg#omniroute@}"
    echo "$ver" > "$state/npm_installed_version"
    echo "+ omniroute@$ver (mock)"
    exit 0
    ;;
  *)
    echo "mock npm: unhandled: $*" >&2
    exit 1
    ;;
esac
EOF
chmod +x "$MOCKBIN/npm"

cat > "$MOCKBIN/omniroute" <<'EOF'
#!/usr/bin/env bash
# Mock the actual v3.8.49 CLI shape verified in ../references/OmniRoute.
# Generated REST commands live under `omniroute api`; only API-key bootstrap
# is used through the CLI because v3.8.49's generated path-parameter commands
# do not substitute `{id}`, and model-combo-mappings is absent from openapi.yaml.
state="${MOCK_STATE:?MOCK_STATE not set}"
mkdir -p "$state"

get_flag() {
  local name="$1"; shift
  local args=("$@") i=0
  while [[ $i -lt ${#args[@]} ]]; do
    if [[ "${args[$i]}" == "$name" ]]; then printf '%s' "${args[$((i+1))]}"; return 0; fi
    i=$((i+1))
  done
}

resource="${1:-}"; shift || true
op="${1:-}"; shift || true

case "$resource" in
  --version)
    [[ -f "$state/npm_installed_version" ]] || exit 1
    cat "$state/npm_installed_version"
    exit 0
    ;;
  --help)
    echo "omniroute CLI (mock): commands: api serve"
    exit 0
    ;;
  serve)
    [[ "$op" == "--help" ]] && { echo "omniroute serve --help (mock)"; exit 0; }
    # Real "start the gateway" invocation, as run by supervisor.sh's
    # restart_gateway() under `nohup $start_cmd &`. Simulates a gateway that
    # comes up healthy immediately and stays alive until killed — lets tests
    # exercise "kill the gateway pid -> supervisor notices and restarts" with
    # a real process instead of a synthetic flag.
    printf '%s' "$PWD" > "$state/gateway_pwd"
    printf '%s' "${HOME:-}" > "$state/gateway_home"
    printf '%s' "${OMNIROUTE_CLI_SKIP_REPO_ENV:-}" > "$state/gateway_skip_repo_env"
    printf '%s' "${EMBED_WS_PROXY_PORT:-}" > "$state/gateway_embed_ws_port"
    printf '%s' "${LIVE_WS_PORT:-}" > "$state/gateway_live_ws_port"
    echo up > "$state/health"
    while true; do sleep 3600; done
    ;;
  api)
    api_resource="$op"
    api_op="${1:-}"; shift || true
    case "$api_resource:$api_op" in
      api-keys:post-api-keys)
        touch "$state/cli_key_bootstrap_called"
        [[ ! -f "$state/reject_cli_key_bootstrap" ]] || exit 4
        printf '%s' "${OMNIROUTE_BASE_URL:-}" > "$state/cli_base_url"
        body="$(get_flag --body "$@")"
        name="$(printf '%s' "$body" | jq -r '.name // empty')"
        if printf '%s' "$body" | jq -e '.scopes | index("manage")' >/dev/null 2>&1; then
          key="mock-manage-key"
        else
          key="mock-client-key"
        fi
        printf '%s' "$key" > "$state/${name:-api_key}"
        jq -n --arg k "$key" '{key: $k}'
        exit 0
        ;;
      *) echo "mock omniroute: unknown api command: $api_resource $api_op" >&2; exit 1 ;;
    esac
    ;;
  *)
    echo "mock omniroute: unknown resource: $resource" >&2
    exit 1
    ;;
esac
EOF
chmod +x "$MOCKBIN/omniroute"

cat > "$MOCKBIN/ollama" <<'EOF'
#!/usr/bin/env bash
# Mock ollama — shadows the REAL /usr/local/bin/ollama on this dev machine so
# doctor's L3-floor check is deterministic instead of depending on whatever
# is actually pulled locally.
state="${MOCK_STATE:?MOCK_STATE not set}"
case "${1:-}" in
  list) [[ -f "$state/ollama_models" ]] && cat "$state/ollama_models" || echo "NAME    ID    SIZE    MODIFIED" ;;
esac
exit 0
EOF
chmod +x "$MOCKBIN/ollama"

cat > "$MOCKBIN/lsof" <<'EOF'
#!/usr/bin/env bash
# Mock listener ownership probe used by supervisor.sh before restart. A marker
# represents an already-bound port whose health response is not acceptable.
state="${MOCK_STATE:?MOCK_STATE not set}"
if [[ -f "$state/port_occupied" ]]; then
  echo 424242
  exit 0
fi
exit 1
EOF
chmod +x "$MOCKBIN/lsof"

cat > "$MOCKBIN/claude" <<'EOF'
#!/usr/bin/env bash
state="${MOCK_STATE:?MOCK_STATE not set}"
argv_json='[]'
if (( $# > 0 )); then
  argv_json="$(printf '%s\n' "$@" | jq -R . | jq -s .)"
fi
jq -n \
  --arg base "${ANTHROPIC_BASE_URL:-}" \
  --arg model "${ANTHROPIC_MODEL:-}" \
  --arg token "${ANTHROPIC_AUTH_TOKEN:-}" \
  --arg headers "${ANTHROPIC_CUSTOM_HEADERS:-}" \
  --arg session "${PAARTH_SESSION_ID:-}" \
  --arg backend "${PAARTH_BACKEND:-}" \
  --argjson argv "$argv_json" \
  '{base:$base,model:$model,token:$token,headers:$headers,session:$session,backend:$backend,argv:$argv}' \
  > "$state/claude_env.json"
exit 0
EOF
chmod +x "$MOCKBIN/claude"

# ── per-test harness ─────────────────────────────────────────────────────────

new_test_env() {
  local d; d="$(mktemp -d)"
  TESTDIRS+=("$d")
  PAARTH_OMNI_HOME="$d/omni"; export PAARTH_OMNI_HOME
  PAARTH_OMNI_CACHE_DIR="$PAARTH_OMNI_HOME/runtime-cache"; export PAARTH_OMNI_CACHE_DIR
  MOCK_STATE="$PAARTH_OMNI_HOME/.mockgw"; export MOCK_STATE
  mkdir -p "$PAARTH_OMNI_HOME" "$MOCK_STATE"
  OMNI_CONFIG="$PAARTH_OMNI_HOME/config.json"; export OMNI_CONFIG
  OMNI_COMPAT="$PAARTH_OMNI_HOME/compat.json"; export OMNI_COMPAT
  OMNI_ROUTE_STATE="$PAARTH_OMNI_HOME/route-state.json"; export OMNI_ROUTE_STATE
  OMNI_EVENTS="$PAARTH_OMNI_HOME/events.jsonl"; export OMNI_EVENTS
  OMNI_GATEWAY_PID="$PAARTH_OMNI_HOME/gateway.pid"; export OMNI_GATEWAY_PID
  OMNI_SUPERVISOR_LOCK="$PAARTH_OMNI_HOME/supervisor.lock"; export OMNI_SUPERVISOR_LOCK
  OMNI_CONFIG_LOCK="$PAARTH_OMNI_HOME/config.lock"; export OMNI_CONFIG_LOCK
  OMNI_SHUTDOWN_MARKER="$PAARTH_OMNI_HOME/shutdown.marker"; export OMNI_SHUTDOWN_MARKER
  OMNI_STARTUP_MARKER="$PAARTH_OMNI_HOME/startup.marker"; export OMNI_STARTUP_MARKER
  OMNI_SESSIONS_DIR="$PAARTH_OMNI_HOME/sessions"; export OMNI_SESSIONS_DIR
  echo up > "$MOCK_STATE/health"
}

run_omni()   { PATH="$MOCKBIN:$REAL_PATH" "$OMNI_BIN" "$@"; }
run_script() { local s="$1"; shift; PATH="$MOCKBIN:$REAL_PATH" "$ADAPTER_DIR/$s" "$@"; }

stop_test_runtime() {
  local pid=""
  pid="$(cat "$OMNI_SUPERVISOR_LOCK/pid" 2>/dev/null || echo '')"
  if [[ -n "$pid" && "$pid" != "$$" ]]; then
    kill "$pid" 2>/dev/null || true
  fi
  pid="$(cat "$OMNI_GATEWAY_PID" 2>/dev/null || echo '')"
  if [[ -n "$pid" && "$pid" != "$$" ]]; then
    kill "$pid" 2>/dev/null || true
  fi
  rm -rf "$OMNI_SUPERVISOR_LOCK"
  rm -f "$OMNI_GATEWAY_PID"
}

chmod_config() { chmod 600 "$OMNI_CONFIG" 2>/dev/null || true; }

resolve_all_provider_models() {
  jq '.provider_models = {
        claude: "claude-sonnet-4-5", anthropic: "claude-sonnet-4-5",
        qoder: "qoder-model-x", zai: "zai-model-x", "zai-web": "zai-web-model-x",
        cerebras: "cerebras-model-x", deepseek: "deepseek-model-x",
        "ollama-local": "qwen3-coder:30b"
      }' "$OMNI_CONFIG" > "$OMNI_CONFIG.tmp" && mv "$OMNI_CONFIG.tmp" "$OMNI_CONFIG"
  chmod_config

  jq -n '{connections: [
    {provider:"claude", isActive:true, testStatus:"active"},
    {provider:"anthropic", isActive:true, testStatus:"active"},
    {provider:"qoder", isActive:true, testStatus:"active"},
    {provider:"zai", isActive:true, testStatus:"active"},
    {provider:"zai-web", isActive:true, testStatus:"active"},
    {provider:"cerebras", isActive:true, testStatus:"active"},
    {provider:"deepseek", isActive:true, testStatus:"active"},
    {provider:"ollama-local", isActive:true, testStatus:"active"}
  ], total: 8}' > "$MOCK_STATE/providers.json"

  jq -n '{object:"list", data: [
    "claude/claude-sonnet-4-5", "anthropic/claude-sonnet-4-5",
    "qoder/qoder-model-x", "zai/zai-model-x", "zai-web/zai-web-model-x",
    "cerebras/cerebras-model-x", "deepseek/deepseek-model-x",
    "ollama-local/qwen3-coder:30b"
  ] | map({id: ., object:"model", capabilities:{tool_calling:true}})}' > "$MOCK_STATE/models.json"
  echo '{"semanticCacheEnabled":false}' > "$MOCK_STATE/cache_config.json"
}

# Runs the REAL install.sh + apply-combos.sh against fully-mocked externals —
# every non-trivial test below starts from this baseline (dev_combo_id,
# cheap_combo_id, alias_mapping_id, client_api_key all provisioned).
provision_baseline() {
  run_script install.sh >"$PAARTH_OMNI_HOME/install.log" 2>&1 \
    || { echo "FATAL: install.sh failed in provision_baseline:"; cat "$PAARTH_OMNI_HOME/install.log"; exit 1; }
  resolve_all_provider_models
  printf 'qwen3-coder:30b  sha256:mock  4.7 GB  now\n' > "$MOCK_STATE/ollama_models"
  run_script apply-combos.sh >"$PAARTH_OMNI_HOME/apply-combos.log" 2>&1 \
    || { echo "FATAL: apply-combos.sh failed in provision_baseline:"; cat "$PAARTH_OMNI_HOME/apply-combos.log"; exit 1; }
}

wait_for() { # wait_for <path> <timeout_seconds>
  local p="$1" t="${2:-5}" n=0
  while [[ ! -e "$p" && $n -lt $((t*4)) ]]; do sleep 0.25; n=$((n+1)); done
  [[ -e "$p" ]]
}

run_with_timeout() { # run_with_timeout <secs> <cmd...>  → exit code of cmd, or 124 on timeout
  local secs="$1"; shift
  "$@" & local cmd_pid=$!
  ( sleep "$secs"; kill -9 "$cmd_pid" 2>/dev/null ) & local watchdog=$!
  local rc
  if wait "$cmd_pid" 2>/dev/null; then rc=0; else rc=$?; fi
  kill "$watchdog" 2>/dev/null; wait "$watchdog" 2>/dev/null
  return "$rc"
}

echo "Running test-omniroute suite..."
echo ""

echo "T0 — runtime engine gate"
new_test_env
echo 'v20.20.1' > "$MOCK_STATE/node_version"
out="$(run_script install.sh 2>&1)"; rc=$?
if [[ $rc -ne 0 ]] && echo "$out" | grep -q 'Node.*22.22.2'; then
  ok "installer refuses Node versions outside OmniRoute 3.8.49's supported engine range"
else
  bad "installer Node engine gate" "rc=$rc out=$out"
fi
echo ""

echo "T0b — runtime cache prerequisite"
new_test_env
runtime_cache="$PAARTH_OMNI_HOME/runtime-cache"
out="$(PAARTH_OMNI_CACHE_DIR="$runtime_cache" run_script install.sh 2>&1)"; rc=$?
configured_cache="$(jq -r '.runtime_cache_dir // empty' "$OMNI_CONFIG" 2>/dev/null || true)"
gateway_cmd="$(jq -r '.gateway_start_cmd // empty' "$OMNI_CONFIG" 2>/dev/null || true)"
if [[ $rc -eq 0 && -d "$runtime_cache" && "$configured_cache" == "$runtime_cache" \
      && "$gateway_cmd" == *"XDG_CACHE_HOME=$runtime_cache"* ]]; then
  ok "installer creates and pins a writable runtime cache before OmniRoute starts"
else
  bad "installer runtime cache prerequisite" \
    "rc=$rc dir=$([[ -d "$runtime_cache" ]] && echo present || echo missing) configured=$configured_cache cmd_has_cache=$([[ "$gateway_cmd" == *"XDG_CACHE_HOME=$runtime_cache"* ]] && echo yes || echo no) out=$out"
fi
echo ""

echo "T0c — explicit gateway port override"
new_test_env
out="$(PAARTH_OMNI_PORT=20129 run_script install.sh 2>&1)"; rc=$?
configured_port="$(jq -r '.port // empty' "$OMNI_CONFIG" 2>/dev/null || true)"
gateway_cmd="$(jq -r '.gateway_start_cmd // empty' "$OMNI_CONFIG" 2>/dev/null || true)"
new_test_env
out_invalid="$(PAARTH_OMNI_PORT=70000 run_script install.sh 2>&1)"; invalid_rc=$?
if [[ $rc -eq 0 && "$configured_port" == "20129" && "$gateway_cmd" == *"serve --port 20129" \
    && $invalid_rc -ne 0 && "$out_invalid" == *"must be an integer from 1 through 65535"* ]]; then
  ok "installer applies an explicit validated alternate port to config and launch command"
else
  bad "installer gateway port override" \
    "rc=$rc configured=$configured_port cmd_has_port=$([[ "$gateway_cmd" == *"serve --port 20129" ]] && echo yes || echo no) invalid_rc=$invalid_rc invalid_out=$out_invalid out=$out"
fi
echo ""

echo "T0d — pinned child-process Node runtime"
new_test_env
out="$(run_script install.sh 2>&1)"; rc=$?
gateway_cmd="$(jq -r '.gateway_start_cmd // empty' "$OMNI_CONFIG" 2>/dev/null || true)"
runtime_path="$(jq -r '.runtime_path // empty' "$OMNI_CONFIG" 2>/dev/null || true)"
if [[ $rc -eq 0 && "$runtime_path" == "$MOCKBIN:"* \
    && "$gateway_cmd" == *"PATH=$runtime_path"* ]]; then
  ok "installer pins OmniRoute's spawned node child to the verified runtime directory"
else
  bad "installer child-process Node pin" \
    "rc=$rc runtime_path=$runtime_path cmd_has_path=$([[ -n "$runtime_path" && "$gateway_cmd" == *"PATH=$runtime_path"* ]] && echo yes || echo no) out=$out"
fi
echo ""

echo "T0e — dedicated OmniRoute data directory"
new_test_env
out="$(run_script install.sh 2>&1)"; rc=$?
expected_data_dir="$PAARTH_OMNI_HOME/omniroute-data"
configured_data_dir="$(jq -r '.omniroute_data_dir // empty' "$OMNI_CONFIG" 2>/dev/null || true)"
gateway_cmd="$(jq -r '.gateway_start_cmd // empty' "$OMNI_CONFIG" 2>/dev/null || true)"
if [[ $rc -eq 0 && -d "$expected_data_dir" && "$configured_data_dir" == "$expected_data_dir" \
    && "$gateway_cmd" == *"DATA_DIR=$expected_data_dir"* ]]; then
  ok "installer isolates Paarth keys, password, providers, and usage in a dedicated OmniRoute data directory"
else
  bad "installer dedicated OmniRoute data directory" \
    "rc=$rc dir=$([[ -d "$expected_data_dir" ]] && echo present || echo missing) configured=$configured_data_dir cmd_has_data=$([[ "$gateway_cmd" == *"DATA_DIR=$expected_data_dir"* ]] && echo yes || echo no) out=$out"
fi
echo ""

echo "T0f — process-level env and auxiliary-port isolation"
new_test_env
out="$(run_script install.sh 2>&1)"; rc=$?
expected_runtime_home="$PAARTH_OMNI_HOME/runtime-home"
configured_runtime_home="$(jq -r '.runtime_home_dir // empty' "$OMNI_CONFIG" 2>/dev/null || true)"
configured_work_dir="$(jq -r '.gateway_work_dir // empty' "$OMNI_CONFIG" 2>/dev/null || true)"
configured_embed_port="$(jq -r '.embed_ws_proxy_port // empty' "$OMNI_CONFIG" 2>/dev/null || true)"
configured_live_port="$(jq -r '.live_ws_port // empty' "$OMNI_CONFIG" 2>/dev/null || true)"
configured_port="$(jq -r '.port // empty' "$OMNI_CONFIG" 2>/dev/null || true)"
gateway_cmd="$(jq -r '.gateway_start_cmd // empty' "$OMNI_CONFIG" 2>/dev/null || true)"
new_test_env
out_invalid="$(PAARTH_OMNI_LIVE_WS_PORT=70000 run_script install.sh 2>&1)"; invalid_rc=$?
new_test_env
out_collision="$(PAARTH_OMNI_EMBED_WS_PORT=20128 run_script install.sh 2>&1)"; collision_rc=$?
if [[ $rc -eq 0 && -d "$expected_runtime_home" \
    && "$configured_runtime_home" == "$expected_runtime_home" \
    && "$configured_work_dir" == "$expected_runtime_home" \
    && "$configured_embed_port" == "21131" && "$configured_live_port" == "21132" \
    && "$configured_embed_port" != "$configured_live_port" \
    && "$configured_embed_port" != "$configured_port" && "$configured_live_port" != "$configured_port" \
    && "$gateway_cmd" == *"HOME=$expected_runtime_home"* \
    && "$gateway_cmd" == *"OMNIROUTE_CLI_SKIP_REPO_ENV=1"* \
    && "$gateway_cmd" == *"EMBED_WS_PROXY_PORT=21131"* \
    && "$gateway_cmd" == *"LIVE_WS_PORT=21132"* \
    && $invalid_rc -ne 0 && "$out_invalid" == *"PAARTH_OMNI_LIVE_WS_PORT must be an integer from 1 through 65535"* \
    && $collision_rc -ne 0 && "$out_collision" == *"gateway and auxiliary ports must be distinct"* ]]; then
  ok "installer blocks shared env fallbacks and assigns validated, non-colliding auxiliary ports"
else
  bad "installer process-level env and auxiliary-port isolation" \
    "rc=$rc runtime_home=$configured_runtime_home work_dir=$configured_work_dir main=$configured_port embed=$configured_embed_port live=$configured_live_port invalid_rc=$invalid_rc collision_rc=$collision_rc out=$out invalid_out=$out_invalid collision_out=$out_collision"
fi
echo ""

# ═══════════════════════════════════════════════════════════════════════════
# T4 — supervisor singleton lease + GC (adapters/omniroute/supervisor.sh, lib.sh)
# ═══════════════════════════════════════════════════════════════════════════

echo "T4 — singleton lease + GC"

# T4a: two concurrent supervisor.sh starts -> exactly one becomes lease owner,
# the other exits immediately (start-or-join semantics, I4). Provisioned first
# — supervisor.sh assumes config.json already exists (true in the real flow:
# cmd_up's require_config always runs before it ever spawns supervisor.sh).
#
# Regression context: the lease identity spans three files. A second process
# must not trust or reclaim the lease until the final `.complete` marker exists;
# otherwise it can observe pid=<live> with start/boot still empty and steal a
# live supervisor's lease.
new_test_env
provision_baseline
PATH="$MOCKBIN:$REAL_PATH" "$ADAPTER_DIR/supervisor.sh" >"$PAARTH_OMNI_HOME/sup1.log" 2>&1 &
sup1=$!
PATH="$MOCKBIN:$REAL_PATH" "$ADAPTER_DIR/supervisor.sh" >"$PAARTH_OMNI_HOME/sup2.log" 2>&1 &
sup2=$!
owner_pid=""
if wait_for "$OMNI_SUPERVISOR_LOCK/pid" 5; then
  sleep 1
  owner_pid="$(cat "$OMNI_SUPERVISOR_LOCK/pid" 2>/dev/null || echo "")"
  if [[ "$owner_pid" == "$sup1" ]]; then loser=$sup2; elif [[ "$owner_pid" == "$sup2" ]]; then loser=$sup1; else loser=""; fi
  if [[ -n "$loser" ]] && ! kill -0 "$loser" 2>/dev/null && kill -0 "$owner_pid" 2>/dev/null; then
    ok "two concurrent supervisor starts -> exactly one lease owner, the other exits"
  else
    bad "two concurrent supervisor starts -> exactly one lease owner" \
      "owner=$owner_pid sup1=$sup1(alive=$(kill -0 $sup1 2>/dev/null && echo y || echo n)) sup2=$sup2(alive=$(kill -0 $sup2 2>/dev/null && echo y || echo n))"
  fi
else
  bad "two concurrent supervisor starts -> lease acquired at all" "no $OMNI_SUPERVISOR_LOCK/pid appeared within 5s"
fi
kill "$sup1" "$sup2" 2>/dev/null || true
wait "$sup1" 2>/dev/null; wait "$sup2" 2>/dev/null
rm -rf "$OMNI_SUPERVISOR_LOCK"

# T4b (staleness half): a stale lease (dead pid recorded) is reclaimed by the
# next supervisor.sh start, not left stuck forever.
new_test_env
provision_baseline
mkdir -p "$OMNI_SUPERVISOR_LOCK"
echo "999999" > "$OMNI_SUPERVISOR_LOCK/pid"
echo "stale-start-marker" > "$OMNI_SUPERVISOR_LOCK/start"
echo "stale-boot-marker" > "$OMNI_SUPERVISOR_LOCK/boot"
PATH="$MOCKBIN:$REAL_PATH" "$ADAPTER_DIR/supervisor.sh" >"$PAARTH_OMNI_HOME/sup3.log" 2>&1 &
sup3=$!
new_owner=""
if wait_for "$OMNI_SUPERVISOR_LOCK/pid" 5; then
  sleep 1
  new_owner="$(cat "$OMNI_SUPERVISOR_LOCK/pid" 2>/dev/null || echo "")"
  if [[ "$new_owner" == "$sup3" ]] && kill -0 "$sup3" 2>/dev/null; then
    ok "stale lease (dead pid=999999 recorded) is reclaimed by the next supervisor start"
  else
    bad "stale lease reclaimed by next supervisor start" "expected owner=$sup3, got owner=$new_owner"
  fi
else
  bad "stale lease reclaimed by next supervisor start" "lease pid file never appeared"
fi
kill "$sup3" 2>/dev/null || true
wait "$sup3" 2>/dev/null
rm -rf "$OMNI_SUPERVISOR_LOCK"

# A previous clean self-stop leaves empty_registry_since on disk. A later
# explicit supervisor start must begin a fresh grace window instead of reading
# that old timestamp and immediately stopping again.
new_test_env
provision_baseline
jq '.supervisor.poll_seconds = 1 | .supervisor.grace_seconds = 5' \
  "$OMNI_CONFIG" > "$OMNI_CONFIG.tmp" && mv "$OMNI_CONFIG.tmp" "$OMNI_CONFIG"; chmod_config
echo "$(( $(date -u +%s) - 60 ))" > "$PAARTH_OMNI_HOME/empty_registry_since"
PATH="$MOCKBIN:$REAL_PATH" "$ADAPTER_DIR/supervisor.sh" >"$PAARTH_OMNI_HOME/sup-grace.log" 2>&1 &
sup_grace=$!
wait_for "$OMNI_SUPERVISOR_LOCK/.complete" 5 >/dev/null
sleep 1.5
if kill -0 "$sup_grace" 2>/dev/null; then
  ok "supervisor restart resets a stale no-session grace timestamp"
else
  bad "supervisor stale grace reset" "process exited before the fresh 5s grace window"
fi
kill "$sup_grace" 2>/dev/null || true
wait "$sup_grace" 2>/dev/null
rm -rf "$OMNI_SUPERVISOR_LOCK"

# T4c: killing the gateway pid triggers exactly one restart attempt (I6).
# Health is tied to a real long-lived mock-gateway process here (mock
# `omniroute serve` sets health=up and loops forever once actually spawned —
# see the mock's `serve)` branch) so "kill the pid" is a genuine process
# death, not a synthetic flag flip.
new_test_env
provision_baseline
jq '.supervisor.poll_seconds = 1' "$OMNI_CONFIG" > "$OMNI_CONFIG.tmp" && mv "$OMNI_CONFIG.tmp" "$OMNI_CONFIG"; chmod_config
echo down > "$MOCK_STATE/health"   # nothing running yet -> supervisor's first poll must start it
PATH="$MOCKBIN:$REAL_PATH" "$ADAPTER_DIR/supervisor.sh" >"$PAARTH_OMNI_HOME/sup4.log" 2>&1 &
sup4=$!
wait_for "$OMNI_SUPERVISOR_LOCK/pid" 5 >/dev/null
wait_for "$OMNI_GATEWAY_PID" 5 >/dev/null   # startup restart

first_gw_pid="$(cat "$OMNI_GATEWAY_PID" 2>/dev/null || echo "")"
startup_restarts="$(wc -l < "$PAARTH_OMNI_HOME/restart_log.jsonl" 2>/dev/null | tr -d ' ')"

kill "$first_gw_pid" 2>/dev/null
echo down > "$MOCK_STATE/health"   # the mock gateway is dead; its health flag doesn't self-clear
sleep 2.5   # >= 2 poll cycles at 1s for the restart to fire and the new mock gateway to set health=up
second_gw_pid="$(cat "$OMNI_GATEWAY_PID" 2>/dev/null || echo "")"
sleep 1.5   # one more healthy poll cycle: confirm no FURTHER restart fires now that it's healthy again

kill "$sup4" 2>/dev/null || true
wait "$sup4" 2>/dev/null
kill "$second_gw_pid" 2>/dev/null || true

restart_count="$(wc -l < "$PAARTH_OMNI_HOME/restart_log.jsonl" 2>/dev/null | tr -d ' ')"
restarted_events="$(grep -c '"type": "gateway_restarted"' "$OMNI_EVENTS" 2>/dev/null || echo 0)"
if [[ "${startup_restarts:-0}" == "1" && "${restart_count:-0}" == "2" && -n "$second_gw_pid" && "$second_gw_pid" != "$first_gw_pid" ]]; then
  ok "killing the gateway pid triggers exactly one (additional) restart attempt"
else
  bad "killing the gateway pid triggers exactly one restart attempt" \
    "startup_restarts=$startup_restarts total_restart_log_lines=$restart_count first_pid=$first_gw_pid second_pid=$second_gw_pid gateway_restarted_events=$restarted_events"
fi
gateway_pwd="$(cat "$MOCK_STATE/gateway_pwd" 2>/dev/null || true)"
gateway_home="$(cat "$MOCK_STATE/gateway_home" 2>/dev/null || true)"
gateway_skip_repo_env="$(cat "$MOCK_STATE/gateway_skip_repo_env" 2>/dev/null || true)"
gateway_embed_port="$(cat "$MOCK_STATE/gateway_embed_ws_port" 2>/dev/null || true)"
gateway_live_port="$(cat "$MOCK_STATE/gateway_live_ws_port" 2>/dev/null || true)"
configured_work_dir="$(jq -r '.gateway_work_dir // empty' "$OMNI_CONFIG")"
if [[ "$gateway_pwd" == "$configured_work_dir" && "$gateway_home" == "$configured_work_dir" \
    && "$gateway_skip_repo_env" == "1" && "$gateway_embed_port" == "21131" \
    && "$gateway_live_port" == "21132" ]]; then
  ok "supervisor starts the gateway inside its isolated HOME/workdir with dedicated sidecar ports"
else
  bad "supervisor gateway process isolation" \
    "pwd=$gateway_pwd home=$gateway_home work_dir=$configured_work_dir skip_repo_env=$gateway_skip_repo_env embed=$gateway_embed_port live=$gateway_live_port"
fi
initial_password="$(jq -r '.security_overrides.INITIAL_PASSWORD' "$OMNI_CONFIG")"
if ! grep -F "$initial_password" "$PAARTH_OMNI_HOME/sup4.log" >/dev/null 2>&1; then
  ok "supervisor diagnostics never log the generated initial password"
else
  bad "supervisor initial-password redaction" "generated credential appeared in supervisor output"
fi
rm -rf "$OMNI_SUPERVISOR_LOCK"

# T4d: an unhealthy listener already occupying the configured port must block
# restart. Otherwise each health poll spawns another OmniRoute child, producing
# EADDRINUSE noise and burning the restart budget without repairing anything.
new_test_env
provision_baseline
jq '.supervisor.poll_seconds = 1 | .supervisor.grace_seconds = 10' \
  "$OMNI_CONFIG" > "$OMNI_CONFIG.tmp" && mv "$OMNI_CONFIG.tmp" "$OMNI_CONFIG"; chmod_config
echo down > "$MOCK_STATE/health"
touch "$MOCK_STATE/port_occupied"
PATH="$MOCKBIN:$REAL_PATH" "$ADAPTER_DIR/supervisor.sh" >"$PAARTH_OMNI_HOME/sup-conflict.log" 2>&1 &
sup_conflict=$!
wait_for "$OMNI_SUPERVISOR_LOCK/.complete" 5 >/dev/null
sleep 2.5
kill "$sup_conflict" 2>/dev/null || true
wait "$sup_conflict" 2>/dev/null
conflict_restarts=0
[[ -f "$PAARTH_OMNI_HOME/restart_log.jsonl" ]] \
  && conflict_restarts="$(wc -l < "$PAARTH_OMNI_HOME/restart_log.jsonl" | tr -d ' ')"
conflict_events="$(grep -c 'gateway_port_conflict' "$OMNI_EVENTS" 2>/dev/null || true)"
conflict_events="${conflict_events:-0}"
if [[ "$conflict_restarts" == "0" && "$conflict_events" -ge 1 && ! -f "$OMNI_GATEWAY_PID" ]]; then
  ok "occupied unhealthy gateway port blocks restart storms and emits a conflict event"
else
  bad "occupied unhealthy gateway port blocks restart" \
    "restart_count=$conflict_restarts conflict_events=$conflict_events gateway_pid=$([[ -f "$OMNI_GATEWAY_PID" ]] && cat "$OMNI_GATEWAY_PID" || echo absent)"
fi
if [[ -f "$OMNI_GATEWAY_PID" ]]; then
  kill "$(cat "$OMNI_GATEWAY_PID")" 2>/dev/null || true
fi
rm -rf "$OMNI_SUPERVISOR_LOCK"

# T4e: REQUIRE_API_KEY makes the unauthenticated health route return HTTP 401.
# That response proves the gateway is reachable and enforcing auth; it must not
# be mistaken for process-down and consume a restart attempt.
new_test_env
provision_baseline
jq '.supervisor.poll_seconds = 1 | .supervisor.grace_seconds = 10' \
  "$OMNI_CONFIG" > "$OMNI_CONFIG.tmp" && mv "$OMNI_CONFIG.tmp" "$OMNI_CONFIG"; chmod_config
touch "$MOCK_STATE/health_requires_auth"
PATH="$MOCKBIN:$REAL_PATH" "$ADAPTER_DIR/supervisor.sh" >"$PAARTH_OMNI_HOME/sup-auth-health.log" 2>&1 &
sup_auth_health=$!
wait_for "$OMNI_SUPERVISOR_LOCK/.complete" 5 >/dev/null
sleep 2.5
kill "$sup_auth_health" 2>/dev/null || true
wait "$sup_auth_health" 2>/dev/null
auth_health_restarts=0
[[ -f "$PAARTH_OMNI_HOME/restart_log.jsonl" ]] \
  && auth_health_restarts="$(wc -l < "$PAARTH_OMNI_HOME/restart_log.jsonl" | tr -d ' ')"
if [[ "$auth_health_restarts" == "0" && ! -f "$OMNI_GATEWAY_PID" ]]; then
  ok "auth-required health response counts as reachable without weakening authenticated readiness"
else
  bad "auth-required health response reachability" \
    "restart_count=$auth_health_restarts gateway_pid=$([[ -f "$OMNI_GATEWAY_PID" ]] && cat "$OMNI_GATEWAY_PID" || echo absent)"
fi
if [[ -f "$OMNI_GATEWAY_PID" ]]; then
  kill "$(cat "$OMNI_GATEWAY_PID")" 2>/dev/null || true
fi
rm -rf "$OMNI_SUPERVISOR_LOCK"

# T4f: `down` counts only genuinely-live sessions (GC reaps dead-pid session
# files before counting/reporting), shared logic in lib.sh's omni_gc_sessions.
new_test_env
provision_baseline
mkdir -p "$OMNI_SESSIONS_DIR"
live_start="$(omni_proc_start_time "$$")"
live_boot="$(omni_boot_id 2>/dev/null || echo "")"
jq -n --arg pid "$$" --arg st "$live_start" --arg b "$live_boot" \
  '{session_id:"live-1", pid: ($pid|tonumber), proc_start_time: $st, boot_id: $b, backend:"omni"}' \
  > "$OMNI_SESSIONS_DIR/live-1.json"
jq -n '{session_id:"dead-1", pid: 999999, proc_start_time: "bogus", boot_id: "bogus", backend:"omni"}' \
  > "$OMNI_SESSIONS_DIR/dead-1.json"
jq -n '{session_id:"dead-2", pid: 999998, proc_start_time: "bogus", boot_id: "bogus", backend:"omni"}' \
  > "$OMNI_SESSIONS_DIR/dead-2.json"
status_out="$(run_omni status 2>&1)"
live_line="$(echo "$status_out" | grep '^live_sessions:')"
if [[ "$live_line" == "live_sessions:   1" ]]; then
  ok "status live_sessions counts only the genuinely-live session (2 dead-pid files GC'd)"
else
  bad "status live_sessions counts only the genuinely-live session" "got: $live_line"
fi
remaining="$(ls "$OMNI_SESSIONS_DIR" 2>/dev/null | wc -l | tr -d ' ')"
if [[ "$remaining" == "1" ]]; then
  ok "dead-pid session files are GC'd off disk, live one remains"
else
  bad "dead-pid session files are GC'd off disk" "remaining files: $remaining"
fi
# down refuses without --force while the live session is present
out=$(run_omni down 2>&1); rc=$?
if [[ "$rc" -ne 0 ]] && echo "$out" | grep -q "verified-live"; then
  ok "down refuses (no --force) while a genuinely-live session is registered"
else
  bad "down refuses while a live session is registered" "rc=$rc out=$out"
fi
run_omni down --force >/dev/null 2>&1

echo ""
echo "T4b — supervisor lease vs config.lock mutex (distinct locks, no deadlock)"

# supervisor.sh holds OMNI_SUPERVISOR_LOCK for its whole lifetime; `combo`
# acquires the UNRELATED OMNI_CONFIG_LOCK. They must never block each other.
new_test_env
provision_baseline
jq '.supervisor.poll_seconds = 1' "$OMNI_CONFIG" > "$OMNI_CONFIG.tmp" && mv "$OMNI_CONFIG.tmp" "$OMNI_CONFIG"; chmod_config
PATH="$MOCKBIN:$REAL_PATH" "$ADAPTER_DIR/supervisor.sh" >"$PAARTH_OMNI_HOME/sup5.log" 2>&1 &
sup5=$!
wait_for "$OMNI_SUPERVISOR_LOCK/pid" 5 >/dev/null

# "combo dev" while dev is already the default route is a genuine no-op
# repoint (matches route-state's default) — deliberately chosen so this test
# isolates lock-contention behavior only, not the separate cmd_combo bug
# documented in T6 below.
if run_with_timeout 10 run_omni combo dev >"$PAARTH_OMNI_HOME/combo-under-lease.log" 2>&1; then
  ok "combo (config.lock) completes promptly while supervisor holds its own separate lease — no deadlock"
else
  bad "combo completes while supervisor holds its lease" "$(cat "$PAARTH_OMNI_HOME/combo-under-lease.log")"
fi
kill "$sup5" 2>/dev/null || true
wait "$sup5" 2>/dev/null
rm -rf "$OMNI_SUPERVISOR_LOCK"

echo ""
echo "T6 — alias flip (bin/paarth-omni combo cheap|dev)"

# T6a: idempotent repoint to the SAME target that is already current (a
# genuine no-op flip) succeeds, updates route-state.json/events.jsonl, and
# repeating it again doesn't error or duplicate state.
new_test_env
provision_baseline
out1=$(run_omni combo dev 2>&1); rc1=$?
route1="$(jq -c . "$OMNI_ROUTE_STATE" 2>/dev/null)"
if [[ $rc1 -eq 0 ]] && echo "$route1" | jq -e '.desired_route == "dev"' >/dev/null 2>&1; then
  ok "combo dev (idempotent repoint to current target) succeeds and writes route-state.json"
else
  bad "combo dev (idempotent repoint) succeeds" "rc=$rc1 out=$out1 route=$route1"
fi
out2=$(run_omni combo dev 2>&1); rc2=$?
route2="$(jq -c . "$OMNI_ROUTE_STATE" 2>/dev/null)"
flip_events="$(jq -c '.' "$OMNI_EVENTS" 2>/dev/null | jq -c 'select(.type == "alias_flip")' 2>/dev/null | wc -l | tr -d ' ')"
if [[ $rc2 -eq 0 ]] && echo "$route2" | jq -e '.desired_route == "dev"' >/dev/null 2>&1 && [[ "$flip_events" == "2" ]]; then
  ok "repeating the same repoint is idempotent (still dev, exactly 2 alias_flip events for 2 calls, no duplication bug)"
else
  bad "repeated repoint is idempotent" "rc=$rc2 route=$route2 flip_events=$flip_events"
fi

# T6b (failure half): a failed read-back (PUT accepted, but the backing store
# silently doesn't apply it — mock's put_noop) does NOT update route-state.json
# and logs alias_flip_failed, exit non-zero. Target stays "dev" (matching the
# already-current route-state, so this doesn't touch the separate cross-route
# bug documented below) — but the mapping is first deliberately drifted to a
# WRONG comboId so the flip attempt is a genuine, detectable correction, not
# an already-true no-op (a same-value PUT prevented by put_noop would be
# invisible and prove nothing).
jq --arg id "$(jq -r .alias_mapping_id "$OMNI_CONFIG")" --arg wrong "combo-WRONG" \
  'map(if .id == $id then .comboId = $wrong else . end)' "$MOCK_STATE/mappings.json" \
  > "$MOCK_STATE/mappings.json.tmp" && mv "$MOCK_STATE/mappings.json.tmp" "$MOCK_STATE/mappings.json"
before_route="$(jq -c . "$OMNI_ROUTE_STATE")"
touch "$MOCK_STATE/put_noop"
out3=$(run_omni combo dev 2>&1); rc3=$?
after_route="$(jq -c . "$OMNI_ROUTE_STATE")"
# Normalize through jq before taking the last event so this assertion remains
# robust even if a future writer supplies whitespace around a compact record.
last_event="$(jq -c '.' "$OMNI_EVENTS" 2>/dev/null | tail -n1)"
if [[ $rc3 -ne 0 ]] && [[ "$after_route" == "$before_route" ]] && echo "$last_event" | jq -e '.type == "alias_flip_failed"' >/dev/null 2>&1; then
  ok "failed read-back (backend silently didn't apply the correction) does not update route-state.json and logs alias_flip_failed"
else
  bad "failed read-back leaves route-state untouched + logs alias_flip_failed" "rc=$rc3 before=$before_route after=$after_route last_event=$last_event"
fi
rm -f "$MOCK_STATE/put_noop"

# T6c: was a real bug (found by this test), FIXED 2026-08-01. cmd_combo used
# to do PUT -> ensure-ready.sh(read-back) -> only-then write route-state.json.
# But ensure-ready.sh's step 3 independently re-derives "desired combo" from
# route-state.json — which at read-back time STILL held the OLD route, since
# cmd_combo hadn't written the new one yet. So the read-back check compared
# the freshly-PUT NEW comboId against the STALE OLD desired combo and reported
# ALIAS MISROUTED every single time the target actually differed from the
# current route — the live-repoint feature (LLD §6, the entire point of G2
# passing) could never flip to a genuinely different route, only a no-op flip
# to the already-current route. Fixed by extracting the resolver check into
# lib.sh's omni_resolve_alias() and having cmd_combo verify directly against
# the NEW target combo id it already knows, independent of route-state.json;
# route-state.json is now only written after that direct verification passes.
new_test_env
provision_baseline
before_route="$(jq -c . "$OMNI_ROUTE_STATE" 2>/dev/null || echo '{"desired_route":"dev"}')"
out4=$(run_omni combo cheap 2>&1); rc4=$?
if [[ $rc4 -eq 0 ]]; then
  ok "combo cheap (flip dev -> cheap, a genuinely different route) succeeds"
else
  bad "combo cheap (flip dev -> cheap, a genuinely different route) succeeds" "rc=$rc4 out=$out4"
fi

echo ""
echo "T6b — provider API-key prerequisite (apply-combos.sh step 0, ensure-ready.sh step 4)"

# OmniRoute 3.8.49's packaged CLI token cannot bootstrap /api/keys reliably:
# its legacy token is rejected by the outer policy, while a modern machine
# token passes that policy but loses loopback locality at the route-level
# guard. The adapter must use the supported dashboard login/session contract
# for the initial scoped keys, keep the password out of output, and never fall
# back to the broken CLI path.
new_test_env
PAARTH_OMNI_PORT=20129 run_script install.sh >/dev/null 2>&1
touch "$MOCK_STATE/reject_cli_key_bootstrap"
initial_password="$(jq -r '.security_overrides.INITIAL_PASSWORD' "$OMNI_CONFIG")"
out="$(run_script apply-combos.sh 2>&1)"; rc=$?
management_key="$(jq -r '.management_api_key // empty' "$OMNI_CONFIG")"
client_key="$(jq -r '.client_api_key // empty' "$OMNI_CONFIG")"
dashboard_origin="$(cat "$MOCK_STATE/dashboard_key_origin" 2>/dev/null || true)"
if [[ $rc -ne 0 && "$out" == *"unresolved placeholders"* \
    && "$management_key" == "mock-manage-key" && "$client_key" == "mock-client-key" \
    && -f "$MOCK_STATE/dashboard_login" && ! -f "$MOCK_STATE/cli_key_bootstrap_called" \
    && "$dashboard_origin" == "http://127.0.0.1:20129" \
    && "$out" != *"$initial_password"* ]]; then
  ok "apply-combos bootstraps scoped keys through a same-origin dashboard session without leaking the password"
else
  bad "dashboard-session key bootstrap contract" \
    "rc=$rc management=$management_key client=$client_key login=$([[ -f "$MOCK_STATE/dashboard_login" ]] && echo yes || echo no) cli_called=$([[ -f "$MOCK_STATE/cli_key_bootstrap_called" ]] && echo yes || echo no) origin=$dashboard_origin password_leaked=$([[ "$out" == *"$initial_password"* ]] && echo yes || echo no) out=$out"
fi

new_test_env
provision_baseline
jq '.management_api_key = "stale-manage-key" | .client_api_key = "stale-client-key"' \
  "$OMNI_CONFIG" > "$OMNI_CONFIG.tmp" && mv "$OMNI_CONFIG.tmp" "$OMNI_CONFIG"; chmod_config
out="$(run_script apply-combos.sh 2>&1)"; rc=$?
management_key="$(jq -r '.management_api_key' "$OMNI_CONFIG")"
client_key="$(jq -r '.client_api_key' "$OMNI_CONFIG")"
if [[ $rc -eq 0 && "$management_key" == "mock-manage-key" && "$client_key" == "mock-client-key" ]]; then
  ok "apply-combos replaces stale persisted credentials and completes idempotent reconciliation"
else
  bad "apply-combos stale-key recovery" "rc=$rc management=$management_key client=$client_key out=$out"
fi

# The LLD/spec assumed a PER-PROVIDER eligibility exclusion (a provider
# missing its API key is silently dropped from the combo). The REAL code
# does something different and stronger: apply-combos.sh step 0 refuses the
# ENTIRE provisioning run (all-or-nothing) if ANY of the 8 required
# provider_models entries is still "REPLACE_ME" — it never silently drops
# just the unresolved one. Testing what's ACTUALLY implemented, not the
# spec's original (different) design.
new_test_env
PAARTH_OMNI_PORT=20129 run_script install.sh >/dev/null 2>&1
# Resolve 7 of 8 providers, deliberately leave "qoder" (an L2 "free" provider
# that actually requires a real API key, conflict #7) unresolved.
jq '.provider_models = {
      claude: "claude-sonnet-4-5", anthropic: "claude-sonnet-4-5",
      qoder: "REPLACE_ME", zai: "zai-model-x", "zai-web": "zai-web-model-x",
      cerebras: "cerebras-model-x", deepseek: "deepseek-model-x",
      "ollama-local": "qwen3-coder:30b"
    }' "$OMNI_CONFIG" > "$OMNI_CONFIG.tmp" && mv "$OMNI_CONFIG.tmp" "$OMNI_CONFIG"; chmod_config
out=$(run_script apply-combos.sh 2>&1); rc=$?
dev_id="$(jq -r '.dev_combo_id // empty' "$OMNI_CONFIG")"
management_key="$(jq -r '.management_api_key // empty' "$OMNI_CONFIG")"
client_key="$(jq -r '.client_api_key // empty' "$OMNI_CONFIG")"
dashboard_origin="$(cat "$MOCK_STATE/dashboard_key_origin" 2>/dev/null || true)"
if [[ $rc -ne 0 ]] && echo "$out" | grep -q "qoder" && [[ -z "$dev_id" \
    && "$management_key" == "mock-manage-key" && "$client_key" == "mock-client-key" \
    && "$dashboard_origin" == "http://127.0.0.1:20129" ]]; then
  ok "apply-combos bootstraps catalog credentials but refuses every combo write while qoder's provider model is unresolved"
else
  bad "apply-combos credential-first bootstrap with unresolved provider model" \
    "rc=$rc dev_id=$dev_id management=$management_key client=$client_key dashboard_origin=$dashboard_origin out=$out"
fi

new_test_env
provision_baseline
jq '.data |= map(.capabilities.tool_calling = false)' \
  "$MOCK_STATE/models.json" > "$MOCK_STATE/models.json.tmp" \
  && mv "$MOCK_STATE/models.json.tmp" "$MOCK_STATE/models.json"
out="$(run_script ensure-ready.sh 2>&1)"; rc=$?
if [[ $rc -ne 0 ]] && echo "$out" | grep -q 'zero active, non-blocked, tool-capable targets'; then
  ok "ensure-ready blocks activation when every configured model lacks resolved tool-calling capability"
else
  bad "ensure-ready tool-capability gate" "rc=$rc out=$out"
fi

new_test_env
provision_baseline
jq '.connections |= map(.testStatus = "rate_limited")' \
  "$MOCK_STATE/providers.json" > "$MOCK_STATE/providers.json.tmp" \
  && mv "$MOCK_STATE/providers.json.tmp" "$MOCK_STATE/providers.json"
out="$(run_script ensure-ready.sh 2>&1)"; rc=$?
if [[ $rc -ne 0 ]] && echo "$out" | grep -q 'zero active, non-blocked, tool-capable targets'; then
  ok "ensure-ready blocks activation when every provider connection is quota-blocked"
else
  bad "ensure-ready provider-health gate" "rc=$rc out=$out"
fi

new_test_env
provision_baseline
jq '.connections |= map(.isActive = false)' \
  "$MOCK_STATE/providers.json" > "$MOCK_STATE/providers.json.tmp" \
  && mv "$MOCK_STATE/providers.json.tmp" "$MOCK_STATE/providers.json"
out="$(run_script ensure-ready.sh 2>&1)"; rc=$?
if [[ $rc -ne 0 ]] && echo "$out" | grep -q 'zero active, non-blocked, tool-capable targets'; then
  ok "ensure-ready blocks activation when every provider connection is inactive"
else
  bad "ensure-ready provider-active gate" "rc=$rc out=$out"
fi

echo ""
echo "T7 — doctor (exit code == failure count)"

# T7a: fully-healthy baseline -> 0 failures, exit 0.
new_test_env
provision_baseline
out=$(run_omni doctor 2>&1); rc=$?
if [[ $rc -eq 0 ]] && echo "$out" | grep -q "doctor: 0 failures"; then
  ok "doctor on a fully-provisioned healthy baseline: 0 failures, exit 0"
else
  bad "doctor healthy baseline: 0 failures" "rc=$rc out=$out"
fi

# T7b..T7h: each individual G7/permissions/version/lease/ollama check flips
# independently, and doctor's exit code == failures count exactly, verified
# empirically against the real implementation (not assumed):
doctor_flip_case() {
  local label="$1" expected_rc="$2"; shift 2
  new_test_env
  provision_baseline
  "$@"
  local out rc
  out=$(run_omni doctor 2>&1); rc=$?
  if [[ "$rc" == "$expected_rc" ]]; then
    ok "doctor: $label -> exit=$expected_rc"
  else
    bad "doctor: $label -> exit=$expected_rc" "got rc=$rc, out:\n$out"
  fi
}
doctor_flip_case "HOST=0.0.0.0 (not loopback)" 1 \
  bash -c 'jq ".security_overrides.HOST = \"0.0.0.0\"" "$OMNI_CONFIG" > "$OMNI_CONFIG.tmp" && mv "$OMNI_CONFIG.tmp" "$OMNI_CONFIG" && chmod 600 "$OMNI_CONFIG"'
doctor_flip_case "REQUIRE_API_KEY=false" 1 \
  bash -c 'jq ".security_overrides.REQUIRE_API_KEY = false" "$OMNI_CONFIG" > "$OMNI_CONFIG.tmp" && mv "$OMNI_CONFIG.tmp" "$OMNI_CONFIG" && chmod 600 "$OMNI_CONFIG"'
doctor_flip_case "INITIAL_PASSWORD=CHANGEME" 1 \
  bash -c 'jq ".security_overrides.INITIAL_PASSWORD = \"CHANGEME\"" "$OMNI_CONFIG" > "$OMNI_CONFIG.tmp" && mv "$OMNI_CONFIG.tmp" "$OMNI_CONFIG" && chmod 600 "$OMNI_CONFIG"'
doctor_flip_case "CLOUD_URL set (cloud sync no longer inert)" 1 \
  bash -c 'jq ".security_overrides.CLOUD_URL = \"https://cloud.example.com\"" "$OMNI_CONFIG" > "$OMNI_CONFIG.tmp" && mv "$OMNI_CONFIG.tmp" "$OMNI_CONFIG" && chmod 600 "$OMNI_CONFIG"'
doctor_flip_case "config.json permissions 644 (not 600)" 1 \
  bash -c 'chmod 644 "$OMNI_CONFIG"'
doctor_flip_case "npm-installed omniroute version drifted from compat.json pin" 1 \
  bash -c 'echo "9.9.9" > "$MOCK_STATE/npm_installed_version"'
doctor_flip_case "stale supervisor lease (dead pid recorded)" 1 \
  bash -c 'mkdir -p "$OMNI_SUPERVISOR_LOCK"; echo 999999 > "$OMNI_SUPERVISOR_LOCK/pid"; echo x > "$OMNI_SUPERVISOR_LOCK/start"; echo x > "$OMNI_SUPERVISOR_LOCK/boot"'
doctor_flip_case "configured ollama_model not pulled locally" 1 \
  bash -c 'rm -f "$MOCK_STATE/ollama_models"'

# T7i: semanticCacheEnabled=true is a COMPOUND failure — verified empirically,
# not assumed: it trips BOTH the static G7 self-check (doctor's recorded intent)
# AND ensure-ready.sh's step 5 policy check (the independent live gateway read) — so
# exit code is 2, not 1, for this one specific flip. Documenting the real,
# non-obvious behavior rather than a naively-assumed "each check is
# independent" model.
doctor_flip_case "semanticCacheEnabled=true (compound: static check + ensure-ready delegate both fail)" 2 \
  bash -c 'jq ".security_overrides.semanticCacheEnabled = true" "$OMNI_CONFIG" > "$OMNI_CONFIG.tmp" && mv "$OMNI_CONFIG.tmp" "$OMNI_CONFIG" && chmod 600 "$OMNI_CONFIG" && echo "{\"semanticCacheEnabled\":true}" > "$MOCK_STATE/cache_config.json"'

echo ""
echo "T8 — events.jsonl (concurrent appends, valid JSONL)"

# Every caller may pass pretty-printed JSON. The shared logger must compact it
# to one bounded line before the O_APPEND write so concurrent callers cannot
# interleave one event across multiple writes.
new_test_env
provision_baseline
before_lines="$(wc -l < "$OMNI_EVENTS" | tr -d ' ')"

# T8a: does a SINGLE event (already written by provision_baseline's
# apply-combos.sh) satisfy "one line per event, each line valid JSON"?
single_line_valid=1
while IFS= read -r line; do
  echo "$line" | jq -e . >/dev/null 2>&1 || single_line_valid=0
done < "$OMNI_EVENTS"
if [[ "$single_line_valid" == "1" ]]; then
  ok "events.jsonl: every line is independently valid JSON (one event per line)"
else
  bad "events.jsonl: every line is independently valid JSON (one event per line)" \
    "sample:\n$(head -n6 "$OMNI_EVENTS")"
fi

# T8b: concurrent appends still produce a stream where every event is
# recoverable with no corruption.
new_test_env
provision_baseline
: > "$OMNI_EVENTS"
N_WRITERS=10
N_PER_WRITER=5
writer_script="$PAARTH_OMNI_HOME/writer.sh"
cat > "$writer_script" <<WRITEREOF
#!/usr/bin/env bash
source "$ADAPTER_DIR/lib.sh"
w="\$1"; i="\$2"
omni_log_event "\$(jq -n --arg w "\$w" --arg i "\$i" '{type: "concurrency_probe", w: \$w, i: \$i}')"
WRITEREOF
chmod +x "$writer_script"
pids=()
for w in $(seq 1 $N_WRITERS); do
  (
    for i in $(seq 1 $N_PER_WRITER); do
      PATH="$MOCKBIN:$REAL_PATH" "$writer_script" "$w" "$i"
    done
  ) &
  pids+=($!)
done
for p in "${pids[@]}"; do wait "$p"; done

expected=$((N_WRITERS * N_PER_WRITER))
recovered="$(jq -c '.' "$OMNI_EVENTS" 2>/dev/null | grep -c '"type": *"concurrency_probe"' || echo 0)"
parse_errors="$(jq -c '.' "$OMNI_EVENTS" 2>&1 >/dev/null | wc -l | tr -d ' ')"
if [[ "$recovered" == "$expected" && "$parse_errors" == "0" ]]; then
  ok "concurrent appends ($N_WRITERS writers x $N_PER_WRITER events): all $expected events recovered, stream parses cleanly"
else
  bad "concurrent appends produce all events with zero corruption" \
    "expected=$expected recovered=$recovered jq_parse_errors=$parse_errors"
fi

: > "$OMNI_EVENTS"
(
  unset PAARTH_OMNI_LIB_LOADED
  source "$ADAPTER_DIR/lib.sh"
  payload="$(printf 'x%.0s' {1..5000})"
  omni_log_event "$(jq -n --arg payload "$payload" '{type:"oversize_probe",payload:$payload}')"
) >/dev/null 2>&1
event_line="$(cat "$OMNI_EVENTS")"
event_bytes="$(wc -c < "$OMNI_EVENTS" | tr -d ' ')"
if [[ "$(wc -l < "$OMNI_EVENTS" | tr -d ' ')" == "1" ]] \
    && [[ "$event_bytes" -le 4097 ]] \
    && echo "$event_line" | jq -e '.type == "oversize_probe" and .truncated == true and .original_bytes > 4096' >/dev/null; then
  ok "oversized events are replaced by a valid bounded JSONL summary"
else
  bad "oversized event bounding" "bytes=$event_bytes line=$event_line"
fi

: > "$OMNI_EVENTS"
(
  export PAARTH_OMNI_EVENTS_MAX_BYTES=100
  unset PAARTH_OMNI_LIB_LOADED
  source "$ADAPTER_DIR/lib.sh"
  printf 'x%.0s' {1..120} > "$OMNI_EVENTS"
  omni_log_event '{"type":"after_rotation"}'
) >/dev/null 2>&1
shopt -s nullglob
rotated_events=("$OMNI_EVENTS".*)
shopt -u nullglob
if [[ ${#rotated_events[@]} -eq 1 ]] \
    && [[ "$(wc -c < "${rotated_events[0]}" | tr -d ' ')" == "120" ]] \
    && jq -e '.type == "after_rotation"' "$OMNI_EVENTS" >/dev/null; then
  ok "events rotate once at the size boundary without losing the triggering append"
else
  bad "events rotation" "rotated=${#rotated_events[@]} active=$(cat "$OMNI_EVENTS" 2>/dev/null)"
fi

echo ""
echo "T9 — statusline (honest, 10s cache observably working)"

new_test_env
provision_baseline
out1=$(run_omni statusline 2>&1)
if echo "$out1" | grep -q "sessions:0"; then
  ok "statusline initial call: sessions:0"
else
  bad "statusline initial call shows sessions:0" "$out1"
fi

# Add a live session AFTER the first call cached its output — a second call
# within the 10s window must still return the STALE cached line (proving the
# cache is genuinely serving stale data, not just "mtime didn't change").
mkdir -p "$OMNI_SESSIONS_DIR"
live_start="$(omni_proc_start_time "$$")"
live_boot="$(omni_boot_id 2>/dev/null || echo "")"
jq -n --arg pid "$$" --arg st "$live_start" --arg b "$live_boot" \
  '{session_id:"live-1", pid: ($pid|tonumber), proc_start_time: $st, boot_id: $b, backend:"omni"}' \
  > "$OMNI_SESSIONS_DIR/live-1.json"
out2=$(run_omni statusline 2>&1)
if [[ "$out2" == "$out1" ]] && echo "$out2" | grep -q "sessions:0"; then
  ok "statusline second call within 10s returns the cached (stale) line, not a fresh recompute"
else
  bad "statusline is cached for 10s (second call == first call)" "first=$out1 second=$out2"
fi

# Backdate the cache past 10s -> next call must recompute and reflect the
# now-live session.
touch -t "$(date -v-11S +%Y%m%d%H%M.%S 2>/dev/null || date -d '-11 seconds' +%Y%m%d%H%M.%S)" "$PAARTH_OMNI_HOME/statusline.cache"
out3=$(run_omni statusline 2>&1)
if echo "$out3" | grep -q "sessions:1"; then
  ok "statusline recomputes once the 10s cache expires, reflecting the now-live session"
else
  bad "statusline recomputes after cache expiry" "$out3"
fi

# spend: always "unavailable" with a stated reason, never a fabricated number.
spend_out=$(run_omni spend 2>&1)
if echo "$spend_out" | grep -q "^spend_today: unavailable$" && echo "$spend_out" | grep -qi "reason:"; then
  ok "spend always reports unavailable with a stated reason, never a number"
else
  bad "spend reports unavailable + reason" "$spend_out"
fi

echo ""
echo "T10 — shutdown marker (I12)"

new_test_env
provision_baseline
dev_id_before="$(jq -r .dev_combo_id "$OMNI_CONFIG")"

out=$(run_omni down --force 2>&1); rc=$?
if [[ $rc -eq 0 ]] && [[ -f "$OMNI_SHUTDOWN_MARKER" ]]; then
  ok "down --force writes the shutdown marker"
else
  bad "down --force writes the shutdown marker" "rc=$rc marker_exists=$([[ -f "$OMNI_SHUTDOWN_MARKER" ]] && echo y || echo n)"
fi
if [[ -f "$OMNI_CONFIG" && -f "$OMNI_COMPAT" && -f "$OMNI_EVENTS" ]]; then
  ok "config.json/compat.json/events.jsonl survive down --force (durable state preserved)"
else
  bad "durable state survives down --force" "config=$([[ -f "$OMNI_CONFIG" ]] && echo y || echo n) compat=$([[ -f "$OMNI_COMPAT" ]] && echo y || echo n) events=$([[ -f "$OMNI_EVENTS" ]] && echo y || echo n)"
fi

# up must temporarily authorize the supervisor to restart from an intentional
# shutdown, wait for reachability, and STILL retain shutdown.marker when a
# later readiness gate fails.
echo down > "$MOCK_STATE/health"
jq '.data |= map(.capabilities.tool_calling = false)' \
  "$MOCK_STATE/models.json" > "$MOCK_STATE/models.json.tmp" \
  && mv "$MOCK_STATE/models.json.tmp" "$MOCK_STATE/models.json"
initial_password="$(jq -r '.security_overrides.INITIAL_PASSWORD' "$OMNI_CONFIG")"
printf 'restarting with INITIAL_PASSWORD=%s\n' "$initial_password" > "$PAARTH_OMNI_HOME/supervisor.log"
chmod 644 "$PAARTH_OMNI_HOME/supervisor.log"
out2=$(run_omni up 2>&1); rc2=$?
if [[ $rc2 -ne 0 && -f "$OMNI_SHUTDOWN_MARKER" && "$(cat "$MOCK_STATE/health")" == "up" ]]; then
  ok "up restarts and reaches the gateway but leaves shutdown.marker in place when a later readiness gate fails"
else
  bad "up restart authorization with failed readiness" \
    "rc=$rc2 marker_exists=$([[ -f "$OMNI_SHUTDOWN_MARKER" ]] && echo y || echo n) health=$(cat "$MOCK_STATE/health") out=$out2"
fi
stop_test_runtime

# A second up from a genuinely-down gateway must pass the same bounded startup
# gate and clear shutdown.marker only AFTER ensure-ready succeeds.
jq '.data |= map(.capabilities.tool_calling = true)' \
  "$MOCK_STATE/models.json" > "$MOCK_STATE/models.json.tmp" \
  && mv "$MOCK_STATE/models.json.tmp" "$MOCK_STATE/models.json"
echo down > "$MOCK_STATE/health"
out3=$(run_omni up 2>&1); rc3=$?
dev_id_after="$(jq -r .dev_combo_id "$OMNI_CONFIG")"
if [[ $rc3 -eq 0 && ! -f "$OMNI_SHUTDOWN_MARKER" && ! -f "$OMNI_STARTUP_MARKER" \
    && "$dev_id_after" == "$dev_id_before" && "$(cat "$MOCK_STATE/health")" == "up" ]]; then
  ok "up waits for a real restart and clears shutdown.marker only once ensure-ready succeeds"
else
  bad "up bounded restart gate and marker clear" \
    "rc=$rc3 shutdown_marker=$([[ -f "$OMNI_SHUTDOWN_MARKER" ]] && echo y || echo n) startup_marker=$([[ -f "$OMNI_STARTUP_MARKER" ]] && echo y || echo n) health=$(cat "$MOCK_STATE/health") dev_id_before=$dev_id_before dev_id_after=$dev_id_after out=$out3"
fi
supervisor_mode="$(stat -f '%OLp' "$PAARTH_OMNI_HOME/supervisor.log" 2>/dev/null || stat -c '%a' "$PAARTH_OMNI_HOME/supervisor.log" 2>/dev/null || echo missing)"
gateway_mode="$(stat -f '%OLp' "$PAARTH_OMNI_HOME/gateway.log" 2>/dev/null || stat -c '%a' "$PAARTH_OMNI_HOME/gateway.log" 2>/dev/null || echo missing)"
if [[ "$supervisor_mode" == "600" && "$gateway_mode" == "600" ]] \
    && ! grep -F "$initial_password" "$PAARTH_OMNI_HOME/supervisor.log" >/dev/null 2>&1; then
  ok "runtime logs are mode 600 and legacy credential text is sanitized"
else
  bad "runtime log protection" "supervisor=$supervisor_mode gateway=$gateway_mode credential_present=$(grep -Fq "$initial_password" "$PAARTH_OMNI_HOME/supervisor.log" && echo yes || echo no)"
fi
stop_test_runtime

echo ""
echo "T16 — mapping-drift detection (NEW test, HLD G2 residual-risk finding)"

# Simulate an out-of-band edit: someone repoints the model_combo_mappings row
# directly through OmniRoute's own admin UI/API, bypassing Paarth entirely.
# route-state.json / config.json still say the OLD (Paarth-expected) combo.
# `paarth-omni doctor` (which delegates to ensure-ready.sh's resolver-path
# check, not a bare re-read of the last-written value) must flag this loudly.
new_test_env
provision_baseline
dev_combo_id="$(jq -r .dev_combo_id "$OMNI_CONFIG")"
jq --arg wrong "combo-DRIFTED-by-someone-else" \
  'map(.comboId = $wrong)' "$MOCK_STATE/mappings.json" > "$MOCK_STATE/mappings.json.tmp" \
  && mv "$MOCK_STATE/mappings.json.tmp" "$MOCK_STATE/mappings.json"

out=$(run_omni doctor 2>&1); rc=$?
if [[ $rc -ge 1 ]] && echo "$out" | grep -q "ALIAS MISROUTED"; then
  ok "doctor detects out-of-band mapping drift (comboId diverged from route-state's expectation) and fails loudly, not silently"
else
  bad "doctor detects mapping drift as a failure" "rc=$rc out=$out"
fi

echo ""
echo "T1/T1b/T1c — switch sentinel, attestation, precedence, env, and back"

new_test_env
provision_baseline
test_home="$(dirname "$PAARTH_OMNI_HOME")/home"
mkdir -p "$test_home/.paarth"
hostname_value="$(hostname 2>/dev/null || uname -n)"
jq --arg h "$hostname_value" \
  '.personal_device_attested = true | .host_allowlist = [$h]' \
  "$OMNI_CONFIG" > "$OMNI_CONFIG.tmp" && mv "$OMNI_CONFIG.tmp" "$OMNI_CONFIG"
chmod_config
mkdir -p "$test_home/.paarth"
echo 'PAARTH_LOCAL_MODEL=old-local' > "$test_home/.paarth/free-llm.env"

out="$(HOME="$test_home" PATH="$MOCKBIN:$REAL_PATH" "$SWITCH_BIN" to omni 2>&1)"; rc=$?
status="$(HOME="$test_home" PATH="$MOCKBIN:$REAL_PATH" "$SWITCH_BIN" status 2>&1)"
if [[ $rc -eq 0 && -f "$PAARTH_OMNI_HOME/enabled" ]] && echo "$status" | grep -q '^mode:  omni$'; then
  ok "attested non-interactive switch enables omni and omni status wins over an existing local env"
else
  bad "attested switch/status precedence" "rc=$rc enabled=$([[ -f "$PAARTH_OMNI_HOME/enabled" ]] && echo y || echo n) status=$status out=$out"
fi

env_out="$(HOME="$test_home" PATH="$MOCKBIN:$REAL_PATH" "$SWITCH_BIN" env 2>&1)"; env_rc=$?
if [[ $env_rc -eq 0 ]] && echo "$env_out" | grep -q 'ANTHROPIC_MODEL=paarth-active' \
    && echo "$env_out" | grep -q 'ANTHROPIC_AUTH_TOKEN=mock-client-key' \
    && ! echo "$env_out" | grep -q 'mock-manage-key'; then
  ok "debug-only env output exposes the client launch contract but never the management key"
else
  bad "paarth-switch env contract" "rc=$env_rc out=$env_out"
fi

config_hash_before="$(shasum -a 256 "$OMNI_CONFIG" | awk '{print $1}')"
back_out="$(HOME="$test_home" PATH="$MOCKBIN:$REAL_PATH" "$SWITCH_BIN" back 2>&1)"; back_rc=$?
config_hash_after="$(shasum -a 256 "$OMNI_CONFIG" | awk '{print $1}')"
if [[ $back_rc -eq 0 && ! -f "$PAARTH_OMNI_HOME/enabled" && "$config_hash_before" == "$config_hash_after" && -f "$MOCK_STATE/health" ]]; then
  ok "back removes only mode sentinels/env and preserves OmniRoute config/gateway state"
else
  bad "back sentinel-only behavior" "rc=$back_rc before=$config_hash_before after=$config_hash_after out=$back_out"
fi

jq '.personal_device_attested = false | .host_allowlist = []' \
  "$OMNI_CONFIG" > "$OMNI_CONFIG.tmp" && mv "$OMNI_CONFIG.tmp" "$OMNI_CONFIG"
chmod_config
out="$(HOME="$test_home" PATH="$MOCKBIN:$REAL_PATH" "$SWITCH_BIN" to omni </dev/null 2>&1)"; rc=$?
if [[ $rc -ne 0 && ! -f "$PAARTH_OMNI_HOME/enabled" ]] && echo "$out" | grep -q 'requires an.*interactive\|interactive prompt'; then
  ok "unattested non-interactive switch refuses without writing the sentinel"
else
  bad "non-interactive attestation refusal" "rc=$rc out=$out"
fi

echo ""
echo "T2/T3/T3b — managed launcher env and fallback ladder"

new_test_env
provision_baseline
launcher_home="$(dirname "$PAARTH_OMNI_HOME")/home"
mkdir -p "$launcher_home/.paarth" "$launcher_home/.claude"
HOME="$launcher_home" PAARTH_OMNI_BIN=/usr/bin/true PATH="$MOCKBIN:$REAL_PATH" \
  "$CODE_BIN" --resume session-42 >/dev/null 2>&1; rc=$?
launch_json="$(cat "$MOCK_STATE/claude_env.json" 2>/dev/null || echo '{}')"
if [[ $rc -eq 0 ]] \
    && [[ "$(echo "$launch_json" | jq -r .backend)" == "omni" ]] \
    && [[ "$(echo "$launch_json" | jq -r .model)" == "paarth-active" ]] \
    && [[ "$(echo "$launch_json" | jq -r .token)" == "mock-client-key" ]] \
    && [[ "$(echo "$launch_json" | jq -r '.headers | contains("X-Session-Id:") and contains("X-OmniRoute-Session-Id:")')" == "true" ]] \
    && [[ "$(echo "$launch_json" | jq -r '.argv == ["--resume", "session-42"]')" == "true" ]] \
    && [[ -n "$(echo "$launch_json" | jq -r .session)" ]]; then
  ok "managed launcher registers a session, injects the routing contract, and forwards Claude CLI arguments"
else
  bad "managed omni launcher contract" "rc=$rc env=$launch_json"
fi

echo down > "$MOCK_STATE/health"
echo 'ANTHROPIC_BASE_URL=http://localhost:18082' > "$launcher_home/.paarth/free-llm.env"
HOME="$launcher_home" PATH="$MOCKBIN:$REAL_PATH" "$CODE_BIN" >/dev/null 2>&1; rc=$?
if [[ $rc -eq 0 && "$(jq -r .backend "$MOCK_STATE/claude_env.json")" == "local" ]]; then
  ok "launcher skips an unready omni gateway and falls through to the reachable local proxy"
else
  bad "omni-to-local fallback" "rc=$rc env=$(cat "$MOCK_STATE/claude_env.json" 2>/dev/null)"
fi

touch "$MOCK_STATE/local_down"
mkdir -p "$launcher_home/.claude"
echo '{}' > "$launcher_home/.claude/.credentials.json"
HOME="$launcher_home" PATH="$MOCKBIN:$REAL_PATH" "$CODE_BIN" >/dev/null 2>&1; rc=$?
if [[ $rc -eq 0 && "$(jq -r .backend "$MOCK_STATE/claude_env.json")" == "anthropic" ]]; then
  ok "launcher skips an unreachable local proxy and falls through to direct Anthropic credentials"
else
  bad "local-to-Anthropic fallback" "rc=$rc env=$(cat "$MOCK_STATE/claude_env.json" 2>/dev/null)"
fi

rm -f "$launcher_home/.paarth/free-llm.env" "$launcher_home/.claude/.credentials.json"
hard_out="$(HOME="$launcher_home" PATH="$MOCKBIN:$REAL_PATH" "$CODE_BIN" 2>&1)"; hard_rc=$?
if [[ $hard_rc -ne 0 ]] && echo "$hard_out" | grep -q 'no usable backend'; then
  ok "launcher hard-fails explicitly when omni, local, and direct Anthropic are all unusable"
else
  bad "launcher hard failure" "rc=$hard_rc out=$hard_out"
fi

echo ""
echo "T11 — SessionStart shutdown, supervisor notice, and per-session notice replay"

hook_home="$(mktemp -d)"; TESTDIRS+=("$hook_home")
mkdir -p "$hook_home/.paarth/omni/sessions"
touch "$hook_home/.paarth/omni/shutdown.marker"
hook_out="$(printf '{"session_id":"s-own"}' | HOME="$hook_home" python3 "$SESSION_HOOK")"
if [[ "$(echo "$hook_out" | jq -r '.continue')" == "false" ]] \
    && [[ "$(echo "$hook_out" | jq -r '.stopReason')" == "OmniRoute was force-stopped. Run: paarth-omni up" ]]; then
  ok "SessionStart hard-stops with the exact recovery command when shutdown.marker exists"
else
  bad "SessionStart shutdown marker behavior" "$hook_out"
fi

rm -f "$hook_home/.paarth/omni/shutdown.marker"
touch "$hook_home/.paarth/omni/enabled"
printf 'own notice\n' > "$hook_home/.paarth/omni/sessions/s-own.notices"
printf 'other notice\n' > "$hook_home/.paarth/omni/sessions/s-other.notices"
hook_out="$(printf '{"session_id":"s-own"}' | HOME="$hook_home" PATH="$MOCKBIN:$REAL_PATH" python3 "$SESSION_HOOK")"
hook_context="$(echo "$hook_out" | jq -r '.hookSpecificOutput.additionalContext')"
if echo "$hook_context" | grep -q 'supervisor is not running' \
    && echo "$hook_context" | grep -q 'own notice' \
    && [[ -f "$hook_home/.paarth/omni/sessions/s-own.notices.read" ]] \
    && [[ ! -f "$hook_home/.paarth/omni/sessions/s-own.notices" ]] \
    && [[ -f "$hook_home/.paarth/omni/sessions/s-other.notices" ]]; then
  ok "SessionStart reports a missing supervisor and replays only the current session's notices once"
else
  bad "SessionStart supervisor/notices behavior" "context=$hook_context"
fi

echo ""
echo "T17 — installed runtime layout + shared statusline/cost integration"

stage="$(mktemp -d)"; TESTDIRS+=("$stage")
mkdir -p "$stage/bin" "$stage/share/paarth/adapters"
cp "$OMNI_BIN" "$stage/bin/paarth-omni"
cp "$CODE_BIN" "$stage/bin/paarth-code"
cp -R "$ADAPTER_DIR" "$stage/share/paarth/adapters/omniroute"
installed_out="$(HOME="$hook_home" PAARTH_OMNI_HOME="$hook_home/.paarth/omni" PATH="$MOCKBIN:$stage/bin:$REAL_PATH" "$stage/bin/paarth-omni" help 2>&1)"; installed_rc=$?
if [[ $installed_rc -eq 0 ]] && echo "$installed_out" | grep -q 'OmniRoute gateway lifecycle'; then
  ok "installed bin/share layout resolves the packaged OmniRoute adapter without a repo checkout"
else
  bad "installed runtime adapter resolution" "rc=$installed_rc out=$installed_out"
fi

mkdir -p "$stage/claude" "$stage/home/.paarth/omni"
cp "$SESSION_HOOK" "$stage/claude/paarth-session-start.py"
touch "$stage/home/.paarth/omni/enabled"
installed_hook_out="$(printf '{}' | HOME="$stage/home" PATH="$stage/bin:$MOCKBIN:$REAL_PATH" python3 "$stage/claude/paarth-session-start.py")"
if echo "$installed_hook_out" | jq -r '.hookSpecificOutput.additionalContext' | grep -q 'supervisor is not running'; then
  ok "installed SessionStart hook locates lib.sh through the bin/share runtime layout"
else
  bad "installed SessionStart adapter resolution" "$installed_hook_out"
fi

status_home="$(mktemp -d)"; TESTDIRS+=("$status_home")
mkdir -p "$status_home/.paarth/omni"
touch "$status_home/.paarth/omni/enabled"
cp "$OMNI_CONFIG" "$status_home/.paarth/omni/config.json"
cp "$OMNI_ROUTE_STATE" "$status_home/.paarth/omni/route-state.json"
status_out="$(printf '{}' | HOME="$status_home" PAARTH_OMNI_HOME="$status_home/.paarth/omni" PATH="$MOCKBIN:$ROOT/bin:$REAL_PATH" bash "$STATUSLINE_HOOK")"
cost_out="$(HOME="$status_home" "$COST_BIN" today)"
if echo "$status_out" | grep -q 'omni(last global)'; then
  ok "shared Claude statusline surfaces the cached global OmniRoute badge even before token calibration"
else
  bad "shared statusline omni integration" "$status_out"
fi
if echo "$cost_out" | grep -q 'gateway_spend: unavailable'; then
  ok "cost output declares OmniRoute gateway spend unavailable instead of silently omitting or fabricating it"
else
  bad "cost gateway-spend integration" "$cost_out"
fi

echo ""
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "  Tests: $((pass + fail))   PASS: $pass   FAIL: $fail"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
[[ $fail -eq 0 ]]
