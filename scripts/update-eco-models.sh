#!/usr/bin/env bash
# update-eco-models.sh
#
# Fetches fresh impact values from the EcoLogits API for each model in the
# static table, then patches the ECO_MODELS_TABLE section in ecologits.ts.
#
# Usage:
#   ~/.config/opencode/scripts/update-eco-models.sh
#
# After running, restart OpenCode to apply the updated values.

set -euo pipefail

PLUGIN="$HOME/.config/opencode/plugins/ecologits.ts"
API="https://api.ecologits.ai/v1beta/estimations"
ZONE="WOR"
LATENCY=3        # seconds
OUTPUT_TOKENS=1000

# ─── Models to fetch (provider/model_name as expected by EcoLogits API) ───────
declare -a MODELS=(
  "anthropic|claude-sonnet-4-6"
  "anthropic|claude-sonnet-4-5"
  "anthropic|claude-sonnet-4-0"
  "anthropic|claude-opus-4-0"
  "anthropic|claude-opus-4-5"
  "anthropic|claude-haiku-4-5"
  "anthropic|claude-3-haiku-20240307"
  "openai|gpt-4o"
  "openai|gpt-4o-mini"
  "openai|gpt-4.1"
  "openai|gpt-4.1-mini"
  "openai|gpt-4.1-nano"
  "openai|o3-mini-2025-01-31"
  "openai|o4-mini-2025-04-16"
  "google_genai|gemini-2.0-flash"
  "google_genai|gemini-2.5-flash"
  "google_genai|gemini-2.5-pro"
  "google_genai|gemini-flash-latest"
  "google_genai|gemini-pro-latest"
  "mistralai|mistral-large-latest"
  "mistralai|mistral-small-latest"
)

# ─── Check dependencies ───────────────────────────────────────────────────────
for cmd in curl jq awk; do
  if ! command -v "$cmd" &>/dev/null; then
    echo "❌ Required command not found: $cmd" >&2
    exit 1
  fi
done

if [[ ! -f "$PLUGIN" ]]; then
  echo "❌ Plugin file not found: $PLUGIN" >&2
  exit 1
fi

# ─── Build new table content ──────────────────────────────────────────────────
echo "🌐 Fetching EcoLogits data for $OUTPUT_TOKENS output tokens (zone=$ZONE, latency=${LATENCY}s)…"
echo ""

# Temporary file for the new table lines
TMPFILE=$(mktemp)
trap 'rm -f "$TMPFILE"' EXIT

cat >> "$TMPFILE" << 'HEADER'
interface ModelImpact {
  energy_kwh: number;
  gwp_kgCO2eq: number;
  adpe_kgSbeq: number;
  pe_MJ: number;
  wcf_L: number;
}

const MODEL_IMPACTS_PER_1K_OUTPUT_TOKENS: Record<string, ModelImpact> = {
HEADER

ERRORS=0
for entry in "${MODELS[@]}"; do
  provider="${entry%%|*}"
  model="${entry##*|}"
  eco_key="${provider}/${model}"

  payload=$(jq -n \
    --arg p "$provider" \
    --arg m "$model" \
    --argjson ot "$OUTPUT_TOKENS" \
    --argjson rl "$LATENCY" \
    --arg z "$ZONE" \
    '{provider: $p, model_name: $m, output_token_count: $ot, request_latency: $rl, electricity_mix_zone: $z}')

  response=$(curl -sf -X POST "$API" \
    -H "Content-Type: application/json" \
    -d "$payload" 2>/dev/null || true)

  if [[ -z "$response" ]]; then
    echo "  ⚠️  $eco_key — API error or no response, skipping"
    ERRORS=$((ERRORS + 1))
    continue
  fi

  # Extract min/max values; some fields may be a single number rather than {min,max}
  extract_median() {
    local field="$1"
    local val
    val=$(echo "$response" | jq -r ".impacts.${field}.value" 2>/dev/null || echo "null")
    if [[ "$val" == "null" ]]; then
      echo "0"
      return
    fi
    local type
    type=$(echo "$response" | jq -r ".impacts.${field}.value | type" 2>/dev/null || echo "null")
    if [[ "$type" == "object" ]]; then
      echo "$response" | jq -r "(.impacts.${field}.value.min + .impacts.${field}.value.max) / 2"
    else
      echo "$response" | jq -r ".impacts.${field}.value"
    fi
  }

  energy=$(extract_median "energy")
  gwp=$(extract_median "gwp")
  adpe=$(extract_median "adpe")
  pe=$(extract_median "pe")
  wcf=$(extract_median "wcf")

  # Format as scientific notation with 6 significant digits
  fmt() { printf "%.6e" "$1"; }

  printf "  %-50s { energy_kwh: %s, gwp_kgCO2eq: %s, adpe_kgSbeq: %s, pe_MJ: %s, wcf_L: %s },\n" \
    "\"${eco_key}\":" \
    "$(fmt "$energy")" \
    "$(fmt "$gwp")" \
    "$(fmt "$adpe")" \
    "$(fmt "$pe")" \
    "$(fmt "$wcf")" >> "$TMPFILE"

  echo "  ✅  $eco_key — energy=$(fmt "$energy") kWh  gwp=$(fmt "$gwp") kgCO₂eq"
done

echo "};" >> "$TMPFILE"

if [[ $ERRORS -gt 0 ]]; then
  echo ""
  echo "⚠️  $ERRORS model(s) could not be updated. The table may be partial."
fi

# ─── Patch the plugin file ────────────────────────────────────────────────────
echo ""
echo "✏️  Patching $PLUGIN …"

# Use awk to replace everything between the markers (inclusive)
awk -v tmpfile="$TMPFILE" '
  /\/\/ <<ECO_MODELS_TABLE_START>>/ {
    print
    while ((getline line < tmpfile) > 0) print line
    skip = 1
    next
  }
  /\/\/ <<ECO_MODELS_TABLE_END>>/ {
    skip = 0
    print
    next
  }
  skip { next }
  { print }
' "$PLUGIN" > "${PLUGIN}.tmp" && mv "${PLUGIN}.tmp" "$PLUGIN"

echo "✅  Done. Restart OpenCode to apply the updated model impact values."
