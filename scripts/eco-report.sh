#!/usr/bin/env bash
# eco-report.sh
#
# Reads ~/.config/opencode/ecologits-history.json and prints a Markdown report
# of the global environmental impact of LLM usage via OpenCode.
# Injected into /eco-impact command template via !`...` syntax.

set -euo pipefail

HISTORY_FILE="$HOME/.config/opencode/ecologits-history.json"
ZONE="WOR"

# ─── No data yet ─────────────────────────────────────────────────────────────
if [[ ! -f "$HISTORY_FILE" ]]; then
  echo "🌱 **EcoLogits** — Aucune donnée disponible pour l'instant."
  echo ""
  echo "Le plugin collecte les impacts dès la prochaine réponse du LLM."
  exit 0
fi

REQUEST_COUNT=$(jq '.global_totals.requestCount' "$HISTORY_FILE")

if [[ "$REQUEST_COUNT" == "0" || "$REQUEST_COUNT" == "null" ]]; then
  echo "🌱 **EcoLogits** — Aucune donnée disponible pour l'instant."
  echo ""
  echo "Le plugin collecte les impacts dès la prochaine réponse du LLM."
  exit 0
fi

# ─── Read global totals ───────────────────────────────────────────────────────
read_min() { jq -r "$1.min" "$HISTORY_FILE"; }
read_max() { jq -r "$1.max" "$HISTORY_FILE"; }

E_MIN=$(read_min ".global_totals.energy_kwh")
E_MAX=$(read_max ".global_totals.energy_kwh")
G_MIN=$(read_min ".global_totals.gwp_kg_co2eq")
G_MAX=$(read_max ".global_totals.gwp_kg_co2eq")
A_MIN=$(read_min ".global_totals.adpe_kg_sbeq")
A_MAX=$(read_max ".global_totals.adpe_kg_sbeq")
P_MIN=$(read_min ".global_totals.pe_mj")
P_MAX=$(read_max ".global_totals.pe_mj")
W_MIN=$(read_min ".global_totals.wcf_liters")
W_MAX=$(read_max ".global_totals.wcf_liters")

INPUT_TOKENS=$(jq -r '.global_totals.inputTokens' "$HISTORY_FILE")
OUTPUT_TOKENS=$(jq -r '.global_totals.outputTokens' "$HISTORY_FILE")
SESSION_COUNT=$(jq -r '.sessions | length' "$HISTORY_FILE")

# ─── Formatting helpers ───────────────────────────────────────────────────────

# Fixed decimal notation with N decimals
fmt_fixed() {
  # Args: $1 = number, $2 = decimals (default 3)
  local n="$1" d="${2:-3}"
  awk -v n="$n" -v d="$d" 'BEGIN { printf "%." d "f\n", n }'
}

# Scientific notation (for ADPe which stays very small even in ng)
sci() {
  local n="$1" d="${2:-2}"
  awk -v n="$n" -v d="$d" 'BEGIN { printf "%." d "e\n", n }'
}

# Format a min–max range; if min == max (at displayed precision) show single value
fmt_range_fixed() {
  local mn="$1" mx="$2" d="${3:-3}"
  local mins maxs
  mins=$(fmt_fixed "$mn" "$d")
  maxs=$(fmt_fixed "$mx" "$d")
  if [[ "$mins" == "$maxs" ]]; then
    echo "$mins"
  else
    echo "${mins}–${maxs}"
  fi
}

fmt_range_sci() {
  local mn="$1" mx="$2" d="${3:-2}"
  local mins maxs
  mins=$(sci "$mn" "$d")
  maxs=$(sci "$mx" "$d")
  if [[ "$mins" == "$maxs" ]]; then
    echo "$mins"
  else
    echo "${mins}–${maxs}"
  fi
}

# Format token count (K / M suffix)
fmt_tokens() {
  local n="$1"
  awk -v n="$n" 'BEGIN {
    if (n >= 1000000) printf "%.1fM\n", n/1000000
    else if (n >= 1000) printf "%.1fK\n", n/1000
    else printf "%d\n", n
  }'
}

# Midpoint of min/max
mid() {
  awk -v a="$1" -v b="$2" 'BEGIN { printf "%.15g\n", (a+b)/2 }'
}

# ─── Unit conversions ────────────────────────────────────────────────────────
# kWh  → Wh   (× 1 000)
# kgCO₂eq → gCO₂eq  (× 1 000)
# kgSbeq  → ngSbeq  (× 1 000 000 000)
# MJ   → kJ   (× 1 000)
# L    → mL   (× 1 000)

scale() {
  awk -v n="$1" -v f="$2" 'BEGIN { printf "%.15g\n", n * f }'
}

E_MIN_WH=$(scale "$E_MIN" 1000)
E_MAX_WH=$(scale "$E_MAX" 1000)
G_MIN_G=$(scale "$G_MIN" 1000)
G_MAX_G=$(scale "$G_MAX" 1000)
A_MIN_NG=$(scale "$A_MIN" 1000000000)
A_MAX_NG=$(scale "$A_MAX" 1000000000)
P_MIN_KJ=$(scale "$P_MIN" 1000)
P_MAX_KJ=$(scale "$P_MAX" 1000)
W_MIN_ML=$(scale "$W_MIN" 1000)
W_MAX_ML=$(scale "$W_MAX" 1000)

# ─── Equivalences (based on GWP median, kept in kg for the calculation) ──────
GWP_MID_KG=$(mid "$G_MIN" "$G_MAX")

EMAILS=$(awk -v g="$GWP_MID_KG" 'BEGIN { v = int(g / 0.003 + 0.5); print (v < 0 ? 0 : v) }')
CAR_METERS=$(awk -v g="$GWP_MID_KG" 'BEGIN { v = int((g / 0.21) * 1000 + 0.5); print (v < 0 ? 0 : v) }')

# ─── Build report ────────────────────────────────────────────────────────────
echo "## 🌱 Impact environnemental global — OpenCode"
echo ""
echo "| Métrique | Estimations (min–max) | Unité |"
echo "|---|---|---|"
echo "| ⚡ Énergie | $(fmt_range_fixed "$E_MIN_WH" "$E_MAX_WH" 3) | Wh |"
echo "| 🌡️ GWP (CO₂eq) | $(fmt_range_fixed "$G_MIN_G" "$G_MAX_G" 3) | gCO₂eq |"
echo "| 🪨 ADPe | $(fmt_range_sci "$A_MIN_NG" "$A_MAX_NG" 2) | ngSbeq |"
echo "| 🔋 Énergie primaire | $(fmt_range_fixed "$P_MIN_KJ" "$P_MAX_KJ" 3) | kJ |"
echo "| 💧 Eau (WCF) | $(fmt_range_fixed "$W_MIN_ML" "$W_MAX_ML" 3) | mL |"
echo ""
echo "**Tokens** — entrée : $(fmt_tokens "$INPUT_TOKENS") · sortie : $(fmt_tokens "$OUTPUT_TOKENS")"
echo "**Requêtes** — ${REQUEST_COUNT} au total"

# Equivalences
EQUIV=""
if (( EMAILS >= 1 )); then
  EQUIV="≈ ${EMAILS} email(s) envoyé(s)"
fi
if (( CAR_METERS >= 10000 )); then
  KM=$(awk -v m="$CAR_METERS" 'BEGIN { printf "%.1f", m/1000 }')
  [[ -n "$EQUIV" ]] && EQUIV="${EQUIV} · "
  EQUIV="${EQUIV}≈ ${KM} km en voiture thermique"
elif (( CAR_METERS >= 1 )); then
  [[ -n "$EQUIV" ]] && EQUIV="${EQUIV} · "
  EQUIV="${EQUIV}≈ ${CAR_METERS} m en voiture thermique"
fi

if [[ -n "$EQUIV" ]]; then
  echo ""
  echo "**Équivalences** (valeur médiane) — ${EQUIV}"
fi

echo ""
echo "> Zone électrique : ${ZONE} (moyenne mondiale) · Incertitude : ±20% · Source : [EcoLogits](https://ecologits.ai)"
echo ""
echo "---"
echo ""
echo "## 📋 Historique des ${SESSION_COUNT} dernière(s) session(s)"
echo ""
echo "| Date | Modèle | Tokens ↑/↓ | Énergie méd. (Wh) | GWP méd. (gCO₂eq) |"
echo "|---|---|---|---|---|"

# Last 20 sessions, most recent first
jq -r '
  .sessions
  | reverse
  | .[:20]
  | .[]
  | {
      startDate,
      lastModel: (.messages[-1].modelID // "—"),
      inputTokens: .totals.inputTokens,
      outputTokens: .totals.outputTokens,
      energyMid: ((.totals.energy_kwh.min + .totals.energy_kwh.max) / 2 * 1000),
      gwpMid: ((.totals.gwp_kg_co2eq.min + .totals.gwp_kg_co2eq.max) / 2 * 1000)
    }
  | [.startDate, .lastModel, .inputTokens, .outputTokens, .energyMid, .gwpMid]
  | @tsv
' "$HISTORY_FILE" | while IFS=$'\t' read -r startDate lastModel inputTok outputTok energyMid gwpMid; do
  # Format date: DD/MM/YY HH:MM (using awk for portability on macOS)
  DATE=$(awk -v d="$startDate" 'BEGIN {
    split(d, a, /[-T:.]/)
    printf "%02d/%02d/%02d %02d:%02d\n", a[3], a[2], substr(a[1],3), a[4], a[5]
  }')

  # Truncate model name to last 25 chars
  SHORT_MODEL=$(echo "$lastModel" | awk '{ if (length($0) > 25) print substr($0, length($0)-24); else print $0 }')

  IN_FMT=$(fmt_tokens "$inputTok")
  OUT_FMT=$(fmt_tokens "$outputTok")
  ENERGY_FMT=$(fmt_fixed "$energyMid" 3)
  GWP_FMT=$(fmt_fixed "$gwpMid" 3)

  echo "| ${DATE} | ${SHORT_MODEL} | ${IN_FMT} / ${OUT_FMT} | ${ENERGY_FMT} | ${GWP_FMT} |"
done
