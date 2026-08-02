#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
# PAARTH — OmniRoute idempotent combo + alias-mapping provisioning
# Run by `paarth-omni up` on first activation and every subsequent `up`.
# v3.8.49's packaged machine-token path cannot bootstrap /api/keys reliably:
# the generated CLI's legacy token is rejected by the outer auth policy, while
# the modern token passes that policy but loses loopback locality at the route-
# level guard. Bootstrap therefore uses the supported dashboard login/session
# contract and the installer-generated password, never a fabricated bearer.
# It creates two separate keys: an unscoped client key for Claude Code and a
# manage-scoped key used only by these local adapter scripts. The client process
# never receives the manage key or dashboard credential.
# All writes serialized under config.lock (I4).
# ─────────────────────────────────────────────────────────────────────────────
set -euo pipefail
umask 077

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=./lib.sh
source "$SCRIPT_DIR/lib.sh"
omni_require_jq

[[ -f "$OMNI_CONFIG" ]] || { omni_err "config.json missing — run install.sh first"; exit 1; }

COMBOS_TEMPLATE="$SCRIPT_DIR/combos.json"
[[ -f "$COMBOS_TEMPLATE" ]] || { omni_err "combos.json template missing next to apply-combos.sh"; exit 1; }

DASHBOARD_COOKIE_JAR=""
cleanup_dashboard_session() {
  if [[ -n "$DASHBOARD_COOKIE_JAR" ]]; then
    rm -f -- "$DASHBOARD_COOKIE_JAR"
  fi
}
trap cleanup_dashboard_session EXIT

omni_base_url() {
  local host port
  host="$(jq -r '.security_overrides.HOST // .gateway_host // "127.0.0.1"' "$OMNI_CONFIG")"
  port="$(jq -r '.port' "$OMNI_CONFIG")"
  printf 'http://%s:%s\n' "$host" "$port"
}

dashboard_login() {
  local base_url password login_body response
  base_url="$(omni_base_url)"
  password="$(jq -r '.security_overrides.INITIAL_PASSWORD // empty' "$OMNI_CONFIG")"
  if [[ -z "$password" || "$password" == "CHANGEME" ]]; then
    omni_err "A non-placeholder security_overrides.INITIAL_PASSWORD is required to bootstrap scoped keys"
    return 1
  fi

  DASHBOARD_COOKIE_JAR="$(mktemp "${TMPDIR:-/tmp}/paarth-omni-session.XXXXXX")"
  chmod 600 "$DASHBOARD_COOKIE_JAR"
  login_body="$(jq -cn --arg password "$password" '{password:$password}')"
  if ! response="$(printf '%s' "$login_body" | curl -sfS -m 5 -X POST \
      -c "$DASHBOARD_COOKIE_JAR" \
      -H 'Content-Type: application/json' \
      --data-binary @- "${base_url}/api/auth/login")"; then
    omni_err "Dashboard login failed while bootstrapping scoped API keys"
    return 1
  fi
  if ! printf '%s' "$response" | jq -e '.success == true' >/dev/null 2>&1; then
    omni_err "Dashboard login returned an unexpected response while bootstrapping scoped API keys"
    return 1
  fi
  omni_ok "authenticated a temporary loopback dashboard session for scoped-key bootstrap"
}

dashboard_api() {
  local method="$1" path="$2" body="${3:-}" base_url
  base_url="$(omni_base_url)"
  [[ -n "$DASHBOARD_COOKIE_JAR" && -f "$DASHBOARD_COOKIE_JAR" ]] || {
    omni_err "temporary dashboard session is unavailable"
    return 1
  }
  if [[ -n "$body" ]]; then
    printf '%s' "$body" | curl -sfS -m 5 -X "$method" \
      -b "$DASHBOARD_COOKIE_JAR" \
      -H "Origin: ${base_url}" \
      -H 'Content-Type: application/json' \
      --data-binary @- "${base_url}${path}"
  else
    curl -sfS -m 5 -X "$method" \
      -b "$DASHBOARD_COOKIE_JAR" \
      -H "Origin: ${base_url}" \
      "${base_url}${path}"
  fi
}

config_set_string() {
  local field="$1" value="$2"
  omni_with_lock "$OMNI_CONFIG_LOCK" bash -c '
    set -euo pipefail
    config="$1"; field="$2"; value="$3"; tmp="${config}.tmp.$$"
    jq --arg field "$field" --arg value "$value" ". | setpath([\$field]; \$value)" "$config" > "$tmp"
    mv "$tmp" "$config"
    chmod 600 "$config"
  ' _ "$OMNI_CONFIG" "$field" "$value"
}

management_api() {
  local method="$1" path="$2" body="${3:-}"
  local host port key
  host="$(jq -r '.security_overrides.HOST' "$OMNI_CONFIG")"
  port="$(jq -r '.port' "$OMNI_CONFIG")"
  key="$(jq -r '.management_api_key // empty' "$OMNI_CONFIG")"
  [[ -n "$key" ]] || { omni_err "management_api_key missing — bootstrap did not complete"; return 1; }
  if [[ -n "$body" ]]; then
    curl -sf -m 5 -X "$method" \
      -H "Authorization: Bearer ${key}" \
      -H 'Content-Type: application/json' \
      -d "$body" "http://${host}:${port}${path}"
  else
    curl -sf -m 5 -X "$method" \
      -H "Authorization: Bearer ${key}" \
      "http://${host}:${port}${path}"
  fi
}

bootstrap_key() {
  local field="$1" name="$2" body="$3" probe_path="$4"
  local existing result key host port
  existing="$(jq -r ".${field} // empty" "$OMNI_CONFIG")"
  if [[ -n "$existing" ]]; then
    host="$(jq -r '.security_overrides.HOST' "$OMNI_CONFIG")"
    port="$(jq -r '.port' "$OMNI_CONFIG")"
    if curl -sf -m 5 -H "Authorization: Bearer ${existing}" \
      "http://${host}:${port}${probe_path}" >/dev/null 2>&1; then
      omni_ok "$name key already provisioned and accepted by the live gateway"
      return 0
    fi
  omni_warn "$name key is stale; replacing it through a temporary dashboard session"
  fi
  if [[ -z "$DASHBOARD_COOKIE_JAR" ]]; then
    dashboard_login
  fi
  omni_info "creating $name key"
  if ! result="$(dashboard_api POST /api/keys "$body")"; then
    omni_err "$name key creation failed through the dashboard-session bootstrap path"
    exit 1
  fi
  key="$(echo "$result" | jq -r '.key // .apiKey // empty' || echo '')"
  [[ -n "$key" ]] || { omni_err "$name key creation returned no key value (response omitted)"; exit 1; }
  config_set_string "$field" "$key"
  omni_ok "$name key created and stored in chmod-600 config.json"
}

# ── Step 1: bootstrap separate management/client credentials ───────────────
bootstrap_key management_api_key paarth-management \
  '{"name":"paarth-management","scopes":["manage"]}' /api/keys
bootstrap_key client_api_key paarth-code '{"name":"paarth-code"}' /v1/models

# ── Step 2: verify every referenced provider_models entry is resolved ──────
# Credentials intentionally come first. The exact model IDs must be taken from
# the authenticated live catalog; requiring those IDs before creating catalog
# credentials creates an impossible bootstrap cycle. This gate still runs
# before every combo or alias-mapping write, so provisioning remains all-or-
# nothing and never fabricates a model ID.
required_providers=(claude anthropic qoder zai zai-web cerebras deepseek ollama-local)
unresolved=()
for p in "${required_providers[@]}"; do
  v="$(jq -r --arg p "$p" '.provider_models[$p] // "REPLACE_ME"' "$OMNI_CONFIG")"
  if [[ "$v" == "REPLACE_ME" || -z "$v" ]]; then
    unresolved+=("$p")
  fi
done
if (( ${#unresolved[@]} > 0 )); then
  omni_err "config.json .provider_models has unresolved placeholders for: ${unresolved[*]}"
  omni_err "Scoped catalog credentials were bootstrapped successfully, but no combo was written."
  omni_err "Set exact IDs from the authenticated /api/providers and /v1/models catalogs before"
  omni_err "rerunning apply-combos.sh — this script will not fabricate them."
  exit 1
fi

# ── Step 2b: ollama-local must actually be reachable, or L3 is a lie ───────
ollama_url="http://localhost:11434/v1"
if ! curl -sf -m 3 "http://localhost:11434/api/tags" >/dev/null 2>&1; then
  omni_err "Ollama not reachable at localhost:11434 — the L3 offline floor (ollama-local," \
           "corrected from the spec's g4f-ollama, which was a rate-limited hosted gateway, not local)"
  omni_err "requires Ollama actually running locally. Start it, or drop ollama-local from"
  omni_err "combos.json if you accept losing the offline floor."
  exit 1
fi
omni_ok "ollama-local reachable at $ollama_url"

# G7: disable semantic cache in the LIVE gateway, then read it back. Recording
# intent in config.json alone is not evidence that the default-true DB setting
# changed.
management_api PUT /api/settings/cache-config '{"semanticCacheEnabled":false}' >/dev/null
cache_live="$(management_api GET /api/settings/cache-config)"
if [[ "$(echo "$cache_live" | jq -r '.semanticCacheEnabled')" != "false" ]]; then
  omni_err "semantic cache remained enabled after the G7 update"
  exit 1
fi
omni_ok "semantic cache disabled and verified against the live gateway (G7)"

# ── build a resolved combo body (placeholders -> provider_models values) ───
resolve_combo_body() {
  local combo_key="$1"
  jq --arg key "$combo_key" '.combos[$key]' "$COMBOS_TEMPLATE" | \
  jq --slurpfile cfg <(jq '.provider_models' "$OMNI_CONFIG") '
    . as $combo |
    $cfg[0] as $models |
    $combo | .models |= map(
      .model |= (
        if test("^\\$\\{OMNI_MODEL_") then
          ltrimstr("${OMNI_MODEL_") | rtrimstr("}") as $prov | $models[$prov]
        else . end
      )
    )
  '
}

# ── Step 3: create-or-update paarth-dev / paarth-cheap ──────────────────────
# Each iteration's own config.json write goes through omni_with_lock below —
# the read of dev_combo_id/cheap_combo_id here is a plain read, safe without
# the lock (config.lock only guards writes, per I4).
for combo_key in paarth-dev paarth-cheap; do
  field="$([[ "$combo_key" == "paarth-dev" ]] && echo dev_combo_id || echo cheap_combo_id)"
  existing_id="$(jq -r ".${field} // empty" "$OMNI_CONFIG")"
  body="$(resolve_combo_body "$combo_key")"

  if [[ -z "$existing_id" ]]; then
    omni_info "creating combo $combo_key"
    result="$(management_api POST /api/combos "$body")"
    new_id="$(echo "$result" | jq -r '.id // .combo.id // empty' || echo '')"
    [[ -n "$new_id" ]] || { omni_err "combo creation returned no id: $result"; exit 1; }
    config_set_string "$field" "$new_id"
    omni_ok "$combo_key created (id=$new_id)"
  else
    omni_info "reconciling existing combo $combo_key (id=$existing_id)"
    management_api PUT "/api/combos/${existing_id}" "$body" >/dev/null
    omni_ok "$combo_key reconciled"
  fi
done

# ── Step 4: create-or-update the paarth-active model-combo-mapping ─────────
desired_route="$(jq -r '.desired_route // "dev"' "$OMNI_ROUTE_STATE" 2>/dev/null || echo dev)"
desired_id="$(jq -r ".${desired_route}_combo_id" "$OMNI_CONFIG")"
mapping_id="$(jq -r '.alias_mapping_id // empty' "$OMNI_CONFIG")"
alias_body="$(jq -n --arg cid "$desired_id" '{pattern: "paarth-active", comboId: $cid, priority: 1000, enabled: true}')"

if [[ -z "$mapping_id" ]]; then
  omni_info "creating paarth-active model-combo-mapping -> $desired_id"
  result="$(management_api POST /api/model-combo-mappings "$alias_body")"
  new_mapping_id="$(echo "$result" | jq -r '.id // empty' || echo '')"
  [[ -n "$new_mapping_id" ]] || { omni_err "mapping creation returned no id: $result"; exit 1; }
  config_set_string alias_mapping_id "$new_mapping_id"
  mapping_id="$new_mapping_id"
  omni_ok "paarth-active mapping created (id=$new_mapping_id) -> $desired_id"
else
  omni_info "reconciling paarth-active mapping (id=$mapping_id) -> $desired_id"
  management_api PUT "/api/model-combo-mappings/${mapping_id}" "$alias_body" >/dev/null
fi

if [[ ! -f "$OMNI_ROUTE_STATE" ]]; then
  omni_with_lock "$OMNI_CONFIG_LOCK" bash -c '
    jq -n --arg ts "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
      "{desired_route:\"dev\",reason:\"initial\",changed_at:\$ts}" > "$1"
  ' _ "$OMNI_ROUTE_STATE"
fi

omni_log_event "$(jq -n --arg ts "$(date -u +%Y-%m-%dT%H:%M:%SZ)" '{type: "combos_applied", ts: $ts}')"
omni_ok "apply-combos.sh complete"
