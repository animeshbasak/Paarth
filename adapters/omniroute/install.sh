#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
# PAARTH — OmniRoute adapter installer
# Pinned-version npm install + ~/.paarth/omni scaffold. Idempotent.
# Does NOT start the gateway (that's supervisor.sh, driven by `paarth-omni up`)
# and does NOT create combos/mappings/keys (that's apply-combos.sh) — this
# script only gets the binary on disk and the local state directory ready.
# See architecture/LLD-omniroute.md §2, §3b.
# ─────────────────────────────────────────────────────────────────────────────
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=./lib.sh
source "$SCRIPT_DIR/lib.sh"

PINNED_VERSION="3.8.49"

# ── Step 1: prerequisites ───────────────────────────────────────────────────
command -v node >/dev/null 2>&1 || { omni_err "node is required"; exit 1; }
command -v npm  >/dev/null 2>&1 || { omni_err "npm is required"; exit 1; }
omni_require_jq
command -v curl >/dev/null 2>&1 || { omni_err "curl is required"; exit 1; }
command -v openssl >/dev/null 2>&1 || { omni_err "openssl is required (for INITIAL_PASSWORD generation)"; exit 1; }

NODE_BIN="$(command -v node)"
NODE_VERSION="$($NODE_BIN --version 2>/dev/null || true)"
node_engine_supported() {
  local raw="${1#v}" major minor patch
  IFS=. read -r major minor patch <<<"$raw"
  [[ "$major" =~ ^[0-9]+$ && "$minor" =~ ^[0-9]+$ && "$patch" =~ ^[0-9]+$ ]] || return 1
  if (( major == 22 )); then
    (( minor > 22 || (minor == 22 && patch >= 2) ))
    return
  fi
  (( major >= 24 && major < 27 ))
}
if ! node_engine_supported "$NODE_VERSION"; then
  omni_err "OmniRoute $PINNED_VERSION requires Node >=22.22.2 <23 or >=24 <27; active runtime is ${NODE_VERSION:-unknown} ($NODE_BIN)."
  omni_err "Activate a supported Node runtime, then rerun this installer. npm's EBADENGINE warning is not a safe success condition."
  exit 1
fi
omni_ok "Node engine supported ($NODE_VERSION at $NODE_BIN)"

PORT_OVERRIDE="${PAARTH_OMNI_PORT:-}"
if [[ -n "$PORT_OVERRIDE" ]] && { [[ ! "$PORT_OVERRIDE" =~ ^[0-9]+$ ]] \
    || (( PORT_OVERRIDE < 1 || PORT_OVERRIDE > 65535 )); }; then
  omni_err "PAARTH_OMNI_PORT must be an integer from 1 through 65535 (got: $PORT_OVERRIDE)"
  exit 1
fi

validate_aux_port() {
  local name="$1" value="$2"
  if [[ ! "$value" =~ ^[0-9]+$ ]] || (( value < 1 || value > 65535 )); then
    omni_err "$name must be an integer from 1 through 65535 (got: $value)"
    exit 1
  fi
}

# ── Step 2: pinned, idempotent npm install ──────────────────────────────────
cli_version() {
  local candidate="$1"
  [[ -f "$candidate" || -x "$candidate" ]] || return 1
  "$NODE_BIN" "$candidate" --version 2>/dev/null | head -1
}

resolve_pinned_cli() {
  local candidate npm_root=""
  local -a candidates=()
  candidate="$(command -v omniroute 2>/dev/null || true)"
  [[ -n "$candidate" ]] && candidates+=("$candidate")
  npm_root="$(npm root -g 2>/dev/null || true)"
  [[ -n "$npm_root" ]] && candidates+=("$npm_root/omniroute/bin/omniroute.mjs")
  for candidate in "${candidates[@]}"; do
    if [[ "$(cli_version "$candidate" || true)" == "$PINNED_VERSION" ]]; then
      printf '%s\n' "$candidate"
      return 0
    fi
  done
  return 1
}

OMNIROUTE_BIN="$(resolve_pinned_cli || true)"
if [[ -n "$OMNIROUTE_BIN" ]]; then
  omni_ok "omniroute@$PINNED_VERSION already installed"
else
  current=""
  existing_cli="$(command -v omniroute 2>/dev/null || true)"
  [[ -n "$existing_cli" ]] && current="$(cli_version "$existing_cli" || true)"
  if [[ -n "$current" ]]; then
    omni_warn "omniroute@$current installed, pinning to @$PINNED_VERSION (I9)"
  else
    omni_info "installing omniroute@$PINNED_VERSION"
  fi
  npm install -g "omniroute@$PINNED_VERSION"
  OMNIROUTE_BIN="$(resolve_pinned_cli || true)"
  [[ -n "$OMNIROUTE_BIN" ]] || { omni_err "post-install version check failed under $NODE_BIN"; exit 1; }
  omni_ok "omniroute@$PINNED_VERSION installed"
fi

RUNTIME_CACHE_DIR="${PAARTH_OMNI_CACHE_DIR:-${XDG_CACHE_HOME:-$HOME/.cache}}"
CONFIGURED_PORT=""
CONFIGURED_DATA_DIR=""
CONFIGURED_RUNTIME_HOME=""
CONFIGURED_EMBED_WS_PORT=""
CONFIGURED_LIVE_WS_PORT=""
if [[ -f "$OMNI_CONFIG" ]]; then
  CONFIGURED_PORT="$(jq -r '.port // empty' "$OMNI_CONFIG")"
  CONFIGURED_DATA_DIR="$(jq -r '.omniroute_data_dir // empty' "$OMNI_CONFIG")"
  CONFIGURED_RUNTIME_HOME="$(jq -r '.runtime_home_dir // empty' "$OMNI_CONFIG")"
  CONFIGURED_EMBED_WS_PORT="$(jq -r '.embed_ws_proxy_port // empty' "$OMNI_CONFIG")"
  CONFIGURED_LIVE_WS_PORT="$(jq -r '.live_ws_port // empty' "$OMNI_CONFIG")"
fi
port="${PORT_OVERRIDE:-${CONFIGURED_PORT:-20128}}"
if [[ ! "$port" =~ ^[0-9]+$ ]] || (( port < 1 || port > 65535 )); then
  omni_err "configured OmniRoute port must be an integer from 1 through 65535 (got: $port)"
  exit 1
fi
OMNIROUTE_DATA_DIR="${PAARTH_OMNI_DATA_DIR:-${CONFIGURED_DATA_DIR:-$OMNI_HOME/omniroute-data}}"
RUNTIME_HOME_DIR="${PAARTH_OMNI_RUNTIME_HOME:-${CONFIGURED_RUNTIME_HOME:-$OMNI_HOME/runtime-home}}"
EMBED_WS_PROXY_PORT="${PAARTH_OMNI_EMBED_WS_PORT:-${CONFIGURED_EMBED_WS_PORT:-21131}}"
LIVE_WS_PORT="${PAARTH_OMNI_LIVE_WS_PORT:-${CONFIGURED_LIVE_WS_PORT:-21132}}"
validate_aux_port "PAARTH_OMNI_EMBED_WS_PORT" "$EMBED_WS_PROXY_PORT"
validate_aux_port "PAARTH_OMNI_LIVE_WS_PORT" "$LIVE_WS_PORT"
if [[ "$port" == "$EMBED_WS_PROXY_PORT" || "$port" == "$LIVE_WS_PORT" \
    || "$EMBED_WS_PROXY_PORT" == "$LIVE_WS_PORT" ]]; then
  omni_err "gateway and auxiliary ports must be distinct (gateway=$port, embed=$EMBED_WS_PROXY_PORT, live=$LIVE_WS_PORT)"
  exit 1
fi
NODE_DIR="$(dirname "$NODE_BIN")"
# OmniRoute's CLI wrapper starts the Next.js server with spawn("node", ...),
# not process.execPath. A shell whose default PATH still points at an older NVM
# runtime can therefore pass the CLI engine gate and then silently run the real
# server under the wrong Node. Put the verified directory first and keep only
# standard binary locations needed by local providers/runtime helpers.
RUNTIME_PATH="${NODE_DIR}:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
[[ "$NODE_BIN" != *[[:space:]]* && "$OMNIROUTE_BIN" != *[[:space:]]* \
    && "$RUNTIME_CACHE_DIR" != *[[:space:]]* && "$OMNIROUTE_DATA_DIR" != *[[:space:]]* \
    && "$RUNTIME_HOME_DIR" != *[[:space:]]* ]] || {
  omni_err "Node/OmniRoute/cache/data/runtime-home paths containing whitespace are unsupported by gateway_start_cmd"
  exit 1
}

# ── Step 3: verify the pinned CLI/runtime entrypoint is runnable ────────────
# Key bootstrap deliberately does not depend on v3.8.49's packaged machine-
# token path; apply-combos.sh uses a temporary dashboard session instead.
# The CLI still owns the supported `serve` entrypoint, so fail early if the
# installed artifact itself cannot run under the pinned Node binary.
if ! "$NODE_BIN" "$OMNIROUTE_BIN" --help >/dev/null 2>&1; then
  omni_err "omniroute --help failed — binary installed but not runnable"
  exit 1
fi

# ── Step 4: scaffold ~/.paarth/omni + isolated runtime state ────────────────
mkdir -p "$OMNI_HOME" "$OMNI_SESSIONS_DIR" "$OMNIROUTE_DATA_DIR" \
  "$RUNTIME_HOME_DIR" "$RUNTIME_HOME_DIR/.config"
chmod 700 "$OMNI_HOME" "$OMNI_SESSIONS_DIR" "$OMNIROUTE_DATA_DIR" \
  "$RUNTIME_HOME_DIR" "$RUNTIME_HOME_DIR/.config"

# DATA_DIR is an instance boundary, not merely a convenience path. Without a
# Paarth-owned directory, a second OmniRoute checkout on another port still
# shares the dashboard password, keys, providers, usage DB, and migrations in
# ~/.omniroute. Port isolation alone is therefore insufficient.
[[ -w "$OMNIROUTE_DATA_DIR" ]] || {
  omni_err "OmniRoute data directory is not writable: $OMNIROUTE_DATA_DIR"
  exit 1
}
omni_ok "dedicated OmniRoute data directory ready ($OMNIROUTE_DATA_DIR)"

# The v3.8.49 CLI loads multiple fallback env files after DATA_DIR/.env:
# ~/.omniroute/.env, cwd/.env, and the package-root .env. Run with a private
# HOME, skip the package fallback using OmniRoute's supported switch, and have
# supervisor.sh launch from this same empty/private directory. This prevents a
# second OmniRoute installation from silently contributing credentials or
# policy while retaining the normal DATA_DIR/server.env bootstrap flow.
[[ -w "$RUNTIME_HOME_DIR" ]] || {
  omni_err "OmniRoute runtime home is not writable: $RUNTIME_HOME_DIR"
  exit 1
}
omni_ok "isolated OmniRoute runtime home ready ($RUNTIME_HOME_DIR)"

# OmniRoute's Next.js instrumentation requires a writable cache root even on
# macOS. Without it, the server briefly announces readiness and then exits,
# which looks like a supervisor/restart failure rather than an install defect.
# Keep an override for isolated tests and non-standard XDG layouts; production
# defaults to the exact ~/.cache directory named by the pinned runtime's error.
cache_preexisted=false
[[ -d "$RUNTIME_CACHE_DIR" ]] && cache_preexisted=true
mkdir -p "$RUNTIME_CACHE_DIR"
if [[ "$cache_preexisted" == false ]]; then
  chmod 700 "$RUNTIME_CACHE_DIR"
fi
[[ -w "$RUNTIME_CACHE_DIR" ]] || {
  omni_err "OmniRoute runtime cache is not writable: $RUNTIME_CACHE_DIR"
  exit 1
}
omni_ok "runtime cache ready ($RUNTIME_CACHE_DIR)"

if [[ -f "$OMNI_CONFIG" ]]; then
  gateway_start_cmd="env HOME=${RUNTIME_HOME_DIR} XDG_CONFIG_HOME=${RUNTIME_HOME_DIR}/.config PATH=${RUNTIME_PATH} XDG_CACHE_HOME=${RUNTIME_CACHE_DIR} DATA_DIR=${OMNIROUTE_DATA_DIR} OMNIROUTE_CLI_SKIP_REPO_ENV=1 EMBED_WS_PROXY_PORT=${EMBED_WS_PROXY_PORT} LIVE_WS_PORT=${LIVE_WS_PORT} HOST=127.0.0.1 OMNIROUTE_SERVER_HOST=127.0.0.1 REQUIRE_API_KEY=true INITIAL_PASSWORD=$(jq -r '.security_overrides.INITIAL_PASSWORD' "$OMNI_CONFIG") ${NODE_BIN} ${OMNIROUTE_BIN} serve --port ${port}"
  tmp="$(mktemp "$OMNI_CONFIG.XXXXXX")"
  jq --arg node "$NODE_BIN" --arg omni "$OMNIROUTE_BIN" --arg cache "$RUNTIME_CACHE_DIR" --arg data "$OMNIROUTE_DATA_DIR" --arg runtime_home "$RUNTIME_HOME_DIR" --arg runtime_path "$RUNTIME_PATH" --arg cmd "$gateway_start_cmd" --argjson port "$port" --argjson embed_port "$EMBED_WS_PROXY_PORT" --argjson live_port "$LIVE_WS_PORT" \
    '.node_binary=$node | .omniroute_binary=$omni | .runtime_cache_dir=$cache | .omniroute_data_dir=$data | .runtime_home_dir=$runtime_home | .gateway_work_dir=$runtime_home | .runtime_path=$runtime_path | .port=$port | .embed_ws_proxy_port=$embed_port | .live_ws_port=$live_port | .gateway_start_cmd=$cmd' \
    "$OMNI_CONFIG" > "$tmp"
  mv "$tmp" "$OMNI_CONFIG"
  chmod 600 "$OMNI_CONFIG"
  omni_ok "config.json already exists — preserved user/provider state and reconciled the pinned runtime paths"
else
  omni_info "generating config.json"
  initial_password="$(openssl rand -base64 24 | tr -d '=+/' | cut -c1-24)"
  # gateway_start_cmd composes the G7 security overrides as an env prefix.
  # `omniroute serve` is verified against the installed pinned CLI below before
  # the command is persisted; stream-recovery flags are added by supervisor.sh
  # from combo_policy at process launch.
  if ! "$NODE_BIN" "$OMNIROUTE_BIN" serve --help >/dev/null 2>&1; then
    omni_err "'omniroute serve --help' failed against the pinned CLI. The installed" \
             "command contract differs from the verified v3.8.49 runtime."
    omni_err "Run 'omniroute --help' to find the real subcommand, then set"
    omni_err "  ~/.paarth/omni/config.json .gateway_start_cmd manually before continuing."
    omni_info "Available top-level commands:"
    "$NODE_BIN" "$OMNIROUTE_BIN" --help 2>&1 | sed 's/^/    /' >&2 || true
    exit 1
  fi

  gateway_start_cmd="env HOME=${RUNTIME_HOME_DIR} XDG_CONFIG_HOME=${RUNTIME_HOME_DIR}/.config PATH=${RUNTIME_PATH} XDG_CACHE_HOME=${RUNTIME_CACHE_DIR} DATA_DIR=${OMNIROUTE_DATA_DIR} OMNIROUTE_CLI_SKIP_REPO_ENV=1 EMBED_WS_PROXY_PORT=${EMBED_WS_PROXY_PORT} LIVE_WS_PORT=${LIVE_WS_PORT} HOST=127.0.0.1 OMNIROUTE_SERVER_HOST=127.0.0.1 REQUIRE_API_KEY=true INITIAL_PASSWORD=${initial_password} ${NODE_BIN} ${OMNIROUTE_BIN} serve --port ${port}"

  jq -n \
    --arg pw "$initial_password" \
    --arg cmd "$gateway_start_cmd" \
    --arg ver "$PINNED_VERSION" \
    --arg node "$NODE_BIN" \
    --arg omni "$OMNIROUTE_BIN" \
    --arg cache "$RUNTIME_CACHE_DIR" \
    --arg data "$OMNIROUTE_DATA_DIR" \
    --arg runtime_home "$RUNTIME_HOME_DIR" \
    --arg runtime_path "$RUNTIME_PATH" \
    --argjson port "$port" \
    --argjson embed_port "$EMBED_WS_PROXY_PORT" \
    --argjson live_port "$LIVE_WS_PORT" \
    '{
      enabled: false,
      port: $port,
      embed_ws_proxy_port: $embed_port,
      live_ws_port: $live_port,
      gateway_host: "127.0.0.1",
      gateway_start_cmd: $cmd,
      gateway_work_dir: $runtime_home,
      node_binary: $node,
      omniroute_binary: $omni,
      runtime_cache_dir: $cache,
      omniroute_data_dir: $data,
      runtime_home_dir: $runtime_home,
      runtime_path: $runtime_path,
      alias_pattern: "paarth-active",
      alias_mapping_id: null,
      dev_combo_id: null,
      cheap_combo_id: null,
      client_api_key: null,
      management_api_key: null,
      pinned_omniroute_version: $ver,
      supervisor: { poll_seconds: 15, max_restarts_per_hour: 4, grace_seconds: 120 },
      security_overrides: {
        HOST: "127.0.0.1",
        OMNIROUTE_SERVER_HOST: "127.0.0.1",
        REQUIRE_API_KEY: true,
        INITIAL_PASSWORD: $pw,
        CLOUD_URL: null,
        semanticCacheEnabled: false
      },
      combo_policy: {
        compressionMode: "off",
        STREAM_RECOVERY_ENABLED: true,
        STREAM_RECOVERY_MIDSTREAM_ENABLED: false
      },
      provider_models: {
        claude: "REPLACE_ME",
        anthropic: "REPLACE_ME",
        qoder: "REPLACE_ME",
        zai: "REPLACE_ME",
        "zai-web": "REPLACE_ME",
        cerebras: "REPLACE_ME",
        deepseek: "REPLACE_ME",
        "ollama-local": "REPLACE_ME"
      },
      ollama_model: "qwen3-coder:30b",
      ollama_fallback_model: "qwen2.5-coder:7b",
      host_allowlist: [],
      personal_device_attested: false
    }' > "$OMNI_CONFIG"

  chmod 600 "$OMNI_CONFIG"
  omni_ok "config.json written and chmod 600 (amendment 4b — masked/protected like the gateway token)"
  omni_warn "provider_models in config.json has REPLACE_ME placeholders — apply-combos.sh will" \
            "refuse to build combos referencing an unresolved provider model. Real model ids were" \
            "not fabricated (see combos.json's _comment)."
fi

# ── Step 5: compat.json (I9) ────────────────────────────────────────────────
jq -n \
  --arg ver "$PINNED_VERSION" \
  --arg node_ver "$NODE_VERSION" \
  --arg node "$NODE_BIN" \
  --arg omni "$OMNIROUTE_BIN" \
  --arg cache "$RUNTIME_CACHE_DIR" \
  --arg data "$OMNIROUTE_DATA_DIR" \
  --arg runtime_path "$RUNTIME_PATH" \
  --arg ts "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
  '{
    omniroute_version: $ver,
    node_version: $node_ver,
    node_binary: $node,
    omniroute_binary: $omni,
    runtime_cache_dir: $cache,
    omniroute_data_dir: $data,
    runtime_path: $runtime_path,
    claude_code_verified_range: "unpinned (verified against live docs 2026-08-01)",
    gate_evidence: {
      note: "full citations in architecture/HLD-omniroute.md §2",
      G1: "pass", G2: "pass (model_combo_mappings)", G3: "pass",
      G4: "pass (derivation function required)", G5: "fail (documented fallback)",
      G6: "pass", G7: "pass (overrides forced)", G8: "pass (install/version only)"
    },
    recorded_at: $ts
  }' > "$OMNI_COMPAT"

omni_ok "compat.json written"
omni_ok "install.sh complete. Next: authenticate providers in the dedicated gateway, resolve provider_models from its live catalog, then run adapters/omniroute/apply-combos.sh."
