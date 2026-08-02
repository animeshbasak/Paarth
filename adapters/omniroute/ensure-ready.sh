#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
# PAARTH — OmniRoute ensure-ready (I7 contract)
# Called from paarth-code before every launch, and by the supervisor after
# every restart. NEVER called from the SessionStart hook (LLD §3a — that hook
# stays network-free). Exit 0 = ready, non-zero = not ready (caller decides
# whether to continue the fallback ladder).
# ─────────────────────────────────────────────────────────────────────────────
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=./lib.sh
source "$SCRIPT_DIR/lib.sh"
omni_require_jq

[[ -f "$OMNI_CONFIG" ]] || { omni_err "config.json missing — run install.sh first"; exit 1; }

PORT="$(jq -r '.port' "$OMNI_CONFIG")"
HOST="$(jq -r '.security_overrides.HOST' "$OMNI_CONFIG")"
API_KEY="$(jq -r '.client_api_key // empty' "$OMNI_CONFIG")"
MANAGEMENT_API_KEY="$(jq -r '.management_api_key // empty' "$OMNI_CONFIG")"
ALIAS_MAPPING_ID="$(jq -r '.alias_mapping_id // empty' "$OMNI_CONFIG")"
DESIRED_ROUTE="$(jq -r '.desired_route // "dev"' "$OMNI_ROUTE_STATE" 2>/dev/null || echo "dev")"
DEV_COMBO_ID="$(jq -r '.dev_combo_id // empty' "$OMNI_CONFIG")"
CHEAP_COMBO_ID="$(jq -r '.cheap_combo_id // empty' "$OMNI_CONFIG")"
DESIRED_COMBO_ID="$([[ "$DESIRED_ROUTE" == "cheap" ]] && echo "$CHEAP_COMBO_ID" || echo "$DEV_COMBO_ID")"

BASE_URL="http://${HOST}:${PORT}"

api_get() {
  curl -sf -m 5 -H "Authorization: Bearer ${API_KEY}" "${BASE_URL}${1}"
}

management_get() {
  curl -sf -m 5 -H "Authorization: Bearer ${MANAGEMENT_API_KEY}" "${BASE_URL}${1}"
}

# ── Step 1: process alive ───────────────────────────────────────────────────
if ! omni_gateway_reachable "$BASE_URL" 5; then
  omni_err "ensure-ready: gateway not responding at ${BASE_URL}/api/health"
  exit 1
fi

# ── Step 2: authenticated call succeeds ─────────────────────────────────────
if [[ -z "$API_KEY" ]]; then
  omni_err "ensure-ready: no client_api_key in config.json — run apply-combos.sh first"
  exit 1
fi
if [[ -z "$MANAGEMENT_API_KEY" ]]; then
  omni_err "ensure-ready: no management_api_key in config.json — run apply-combos.sh first"
  exit 1
fi
if ! api_get "/api/health" >/dev/null 2>&1; then
  omni_err "ensure-ready: authenticated health call failed (REQUIRE_API_KEY may be misconfigured, or the key is stale)"
  exit 1
fi
# Security regression check (G7): an UNauthenticated call to a management route
# must be rejected now that REQUIRE_API_KEY is forced on.
if curl -sf -m 5 "${BASE_URL}/api/keys" >/dev/null 2>&1; then
  omni_err "ensure-ready: SECURITY REGRESSION — /api/keys answered without auth. REQUIRE_API_KEY is not being enforced."
  exit 1
fi

# ── Step 3: resolver-path alias check (amendment 3 — not just the row) ─────
[[ -n "$ALIAS_MAPPING_ID" ]] || { omni_err "ensure-ready: no alias_mapping_id in config.json — run apply-combos.sh first"; exit 1; }
[[ -n "$DESIRED_COMBO_ID" ]] || { omni_err "ensure-ready: no combo id for desired_route=$DESIRED_ROUTE — run apply-combos.sh first"; exit 1; }

# NOTE: bash's [[ == $pattern ]] glob support (used inside omni_resolve_alias,
# lib.sh) is a reasonable approximation of resolveComboForModel's glob matching
# but is NOT guaranteed byte-identical to its implementation (e.g. brace
# expansion, character classes may differ) — flagged as a residual
# verification gap, not silently treated as exact.
resolved_id=""
resolved_combo=""
resolve_result="$(omni_resolve_alias "$BASE_URL" "$MANAGEMENT_API_KEY" "paarth-active")" || true
if [[ -n "$resolve_result" ]]; then
  resolved_id="${resolve_result%% *}"
  resolved_combo="${resolve_result#* }"
fi

if [[ -z "$resolved_id" ]]; then
  omni_err "ensure-ready: no enabled mapping resolves 'paarth-active' at all (alias_unresolved)"
  exit 1
fi
if [[ "$resolved_id" != "$ALIAS_MAPPING_ID" ]]; then
  omni_err "ensure-ready: ALIAS SHADOWED — mapping id=$resolved_id (higher priority) resolves" \
           "'paarth-active' instead of our own mapping id=$ALIAS_MAPPING_ID (alias_shadowed)"
  exit 1
fi
if [[ "$resolved_combo" != "$DESIRED_COMBO_ID" ]]; then
  omni_err "ensure-ready: ALIAS MISROUTED — our mapping resolves to combo=$resolved_combo," \
           "expected desired_route=$DESIRED_ROUTE -> combo=$DESIRED_COMBO_ID (alias_misrouted)"
  exit 1
fi
omni_ok "alias resolves correctly through the resolver path (not just the row): paarth-active -> $resolved_combo"

# ── Step 4: combo body exists + >=1 eligible tool-capable target ────────────
# The v3.8.49 management combo response is the authoritative configured member
# list. /api/providers supplies connection liveness/quota state, and the
# authenticated OpenAI catalog supplies OmniRoute's own resolved
# capabilities.tool_calling result. Combining those public APIs avoids copying
# the private modelCapabilities registry cascade into PAARTH while still
# proving that at least one configured member can serve Claude Code tools.
combo_json="$(management_get "/api/combos/${DESIRED_COMBO_ID}")" || { omni_err "ensure-ready: could not fetch combo ${DESIRED_COMBO_ID}"; exit 1; }
providers_json="$(management_get "/api/providers")" || { omni_err "ensure-ready: could not fetch provider connection state"; exit 1; }
catalog_json="$(api_get "/v1/models")" || { omni_err "ensure-ready: could not fetch authenticated model catalog"; exit 1; }

eligible_json="$(jq -n -c \
  --argjson combo "$combo_json" \
  --argjson providers "$providers_json" \
  --argjson catalog "$catalog_json" '
    def full_model($member):
      if ($member | type) == "string" then $member
      elif (($member.model // "") | contains("/")) then $member.model
      elif (($member.providerId // $member.provider // "") | length) > 0 then
        ($member.providerId // $member.provider) + "/" + ($member.model // "")
      else ($member.model // "") end;
    def provider_id($member; $full):
      $member.providerId // $member.provider // ($full | split("/")[0]);
    def connection_is_usable($connection; $member):
      ((if ($connection | has("isActive")) then $connection.isActive == true else true end))
      and (((($connection.testStatus // "") | ascii_downcase) as $status
        | (["banned", "credits_exhausted", "deactivated", "expired", "invalid", "rate_limited", "unavailable"]
          | index($status)) == null))
      and (($member.connectionId // "") == "" or $connection.id == $member.connectionId);
    [ $combo.models[]? as $member
      | (full_model($member)) as $full
      | (provider_id($member; $full)) as $provider
      | select(($full | length) > 0 and ($provider | length) > 0)
      | select(any($providers.connections[]?;
          .provider == $provider and connection_is_usable(.; $member)))
      | select(any($catalog.data[]?;
          .id == $full and .capabilities.tool_calling == true))
      | {provider: $provider, model: $full}
    ]
  ' 2>/dev/null)" || { omni_err "ensure-ready: malformed combo/provider/catalog response"; exit 1; }

eligible_count="$(echo "$eligible_json" | jq 'length')"
if [[ "$eligible_count" -eq 0 ]]; then
  omni_err "ensure-ready: combo ${DESIRED_COMBO_ID} has zero active, non-blocked, tool-capable targets"
  exit 1
fi
omni_ok "combo ${DESIRED_COMBO_ID} has ${eligible_count} active, non-blocked, tool-capable target(s)"

# ── Step 5: policy checks ───────────────────────────────────────────────────
combo_compression="$(echo "$combo_json" | jq -r '.config.compressionMode // "unset"' || echo unset)"
if [[ "$combo_compression" != "off" ]]; then
  omni_err "ensure-ready: combo compressionMode=$combo_compression, expected 'off' (I17)"
  exit 1
fi
omni_ok "compressionMode is off (I17)"

# semantic cache is a mutable DB setting and defaults true upstream. Verify the
# live value; config.json intent alone is insufficient evidence. Stream
# recovery remains a startup-only process setting and is checked against the
# exact environment the supervisor constructs.
cache_json="$(management_get "/api/settings/cache-config")" || { omni_err "ensure-ready: could not read live semantic-cache policy"; exit 1; }
sem_cache="$(echo "$cache_json" | jq -r '.semanticCacheEnabled')"
if [[ "$sem_cache" != "false" ]]; then
  omni_err "ensure-ready: live semanticCacheEnabled=$sem_cache — G7 requires it off"
  exit 1
fi
stream_enabled="$(jq -r '.combo_policy.STREAM_RECOVERY_ENABLED | if . == null then "" else tostring end' "$OMNI_CONFIG")"
stream_midstream="$(jq -r '.combo_policy.STREAM_RECOVERY_MIDSTREAM_ENABLED | if . == null then "" else tostring end' "$OMNI_CONFIG")"
if [[ "$stream_enabled" != "true" || "$stream_midstream" != "false" ]]; then
  omni_err "ensure-ready: recorded supervisor stream-recovery policy drifted (early=$stream_enabled midstream=$stream_midstream)"
  exit 1
fi
omni_ok "policy checks pass (compression and semantic cache confirmed live; early stream recovery on, midstream replay off)"

omni_ok "ensure-ready: READY (route=$DESIRED_ROUTE, combo=$DESIRED_COMBO_ID)"
exit 0
