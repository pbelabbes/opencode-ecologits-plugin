#!/usr/bin/env bash
# eco-report.sh
#
# Reads ~/.config/opencode/ecologits-history.json and prints a Markdown report
# of the global environmental impact of LLM usage via OpenCode.
#
# Used in two ways:
#   1. Injected into the /eco-impact OpenCode command via !`...` syntax
#   2. Run directly in the terminal (via the `eco-impact` alias from install.sh)
#      In this case, if `glow` is available, the Markdown is rendered nicely.

set -euo pipefail

HISTORY_FILE="$HOME/.config/opencode/ecologits-history.json"
ZONE="WOR"

# ─── No data yet ─────────────────────────────────────────────────────────────
if [[ ! -f "$HISTORY_FILE" ]]; then
  printf '🌱 **EcoLogits** — Aucune donnée disponible pour l'\''instant.\n\nLe plugin collecte les impacts dès la prochaine réponse du LLM.\n'
  exit 0
fi

REQUEST_COUNT=$(jq '.global_totals.requestCount' "$HISTORY_FILE")

if [[ "$REQUEST_COUNT" == "0" || "$REQUEST_COUNT" == "null" ]]; then
  printf '🌱 **EcoLogits** — Aucune donnée disponible pour l'\''instant.\n\nLe plugin collecte les impacts dès la prochaine réponse du LLM.\n'
  exit 0
fi

# ─── Read global totals ───────────────────────────────────────────────────────
read_min() { jq -r "$1.min" "$HISTORY_FILE"; }
read_max() { jq -r "$1.max" "$HISTORY_FILE"; }

E_MIN=$(read_min ".global_totals.energy_kwh");    E_MAX=$(read_max ".global_totals.energy_kwh")
G_MIN=$(read_min ".global_totals.gwp_kg_co2eq");  G_MAX=$(read_max ".global_totals.gwp_kg_co2eq")
A_MIN=$(read_min ".global_totals.adpe_kg_sbeq");  A_MAX=$(read_max ".global_totals.adpe_kg_sbeq")
P_MIN=$(read_min ".global_totals.pe_mj");         P_MAX=$(read_max ".global_totals.pe_mj")
W_MIN=$(read_min ".global_totals.wcf_liters");    W_MAX=$(read_max ".global_totals.wcf_liters")

INPUT_TOKENS=$(jq -r '.global_totals.inputTokens' "$HISTORY_FILE")
OUTPUT_TOKENS=$(jq -r '.global_totals.outputTokens' "$HISTORY_FILE")
SESSION_COUNT=$(jq -r '.sessions | length' "$HISTORY_FILE")

# ─── Formatting helpers ───────────────────────────────────────────────────────

fmt_fixed() {
  local n="$1" d="${2:-3}"
  awk -v n="$n" -v d="$d" 'BEGIN { printf "%." d "f\n", n }'
}

sci() {
  local n="$1" d="${2:-2}"
  awk -v n="$n" -v d="$d" 'BEGIN { printf "%." d "e\n", n }'
}

fmt_range_fixed() {
  local mn="$1" mx="$2" d="${3:-3}"
  local mins maxs
  mins=$(fmt_fixed "$mn" "$d"); maxs=$(fmt_fixed "$mx" "$d")
  if [[ "$mins" == "$maxs" ]]; then echo "$mins"; else echo "${mins}–${maxs}"; fi
}

fmt_range_sci() {
  local mn="$1" mx="$2" d="${3:-2}"
  local mins maxs
  mins=$(sci "$mn" "$d"); maxs=$(sci "$mx" "$d")
  if [[ "$mins" == "$maxs" ]]; then echo "$mins"; else echo "${mins}–${maxs}"; fi
}

fmt_tokens() {
  awk -v n="$1" 'BEGIN {
    if (n >= 1000000) printf "%.1fM\n", n/1000000
    else if (n >= 1000) printf "%.1fK\n", n/1000
    else printf "%d\n", n
  }'
}

mid()   { awk -v a="$1" -v b="$2" 'BEGIN { printf "%.15g\n", (a+b)/2 }'; }
scale() { awk -v n="$1" -v f="$2" 'BEGIN { printf "%.15g\n", n*f }'; }

# ─── Unit conversions ─────────────────────────────────────────────────────────
E_MIN_WH=$(scale "$E_MIN" 1000);  E_MAX_WH=$(scale "$E_MAX" 1000)
G_MIN_G=$(scale "$G_MIN" 1000);   G_MAX_G=$(scale "$G_MAX" 1000)
A_MIN_NG=$(scale "$A_MIN" 1e9);   A_MAX_NG=$(scale "$A_MAX" 1e9)
P_MIN_KJ=$(scale "$P_MIN" 1000);  P_MAX_KJ=$(scale "$P_MAX" 1000)
W_MIN_ML=$(scale "$W_MIN" 1000);  W_MAX_ML=$(scale "$W_MAX" 1000)

# ─── Equivalences (GWP median kept in kg for the math) ───────────────────────
GWP_MID_KG=$(mid "$G_MIN" "$G_MAX")
EMAILS=$(awk     -v g="$GWP_MID_KG" 'BEGIN { v=int(g/0.003+0.5);       print (v<0?0:v) }')
CAR_METERS=$(awk -v g="$GWP_MID_KG" 'BEGIN { v=int((g/0.21)*1000+0.5); print (v<0?0:v) }')

# ─── Build the Markdown report into a variable ────────────────────────────────
NL=$'\n'
R=""

R+="## 🌱 Impact environnemental global — OpenCode${NL}"
R+="${NL}"
R+="| Métrique | Estimations (min–max) | Unité |${NL}"
R+="|---|---|---|${NL}"
R+="| ⚡ Énergie | $(fmt_range_fixed "$E_MIN_WH" "$E_MAX_WH" 3) | Wh |${NL}"
R+="| 🌡️ GWP (CO₂eq) | $(fmt_range_fixed "$G_MIN_G" "$G_MAX_G" 3) | gCO₂eq |${NL}"
R+="| 🪨 ADPe | $(fmt_range_sci "$A_MIN_NG" "$A_MAX_NG" 2) | ngSbeq |${NL}"
R+="| 🔋 Énergie primaire | $(fmt_range_fixed "$P_MIN_KJ" "$P_MAX_KJ" 3) | kJ |${NL}"
R+="| 💧 Eau (WCF) | $(fmt_range_fixed "$W_MIN_ML" "$W_MAX_ML" 3) | mL |${NL}"
R+="${NL}"
R+="**Tokens** — entrée : $(fmt_tokens "$INPUT_TOKENS") · sortie : $(fmt_tokens "$OUTPUT_TOKENS")${NL}"
R+="**Requêtes** — ${REQUEST_COUNT} au total${NL}"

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
  R+="${NL}"
  R+="**Équivalences** (valeur médiane) — ${EQUIV}${NL}"
fi

R+="${NL}"
R+="> Zone électrique : ${ZONE} (moyenne mondiale) · Incertitude : ±20% · Source : [EcoLogits](https://ecologits.ai)${NL}"
R+="${NL}"
R+="---${NL}"
R+="${NL}"
R+="## 📋 Historique des ${SESSION_COUNT} dernière(s) session(s)${NL}"
R+="${NL}"
R+="| Date | Modèle | Tokens ↑/↓ | Énergie méd. (Wh) | GWP méd. (gCO₂eq) |${NL}"
R+="|---|---|---|---|---|${NL}"

while IFS=$'\t' read -r startDate lastModel inputTok outputTok energyMid gwpMid; do
  DATE=$(awk -v d="$startDate" 'BEGIN {
    split(d, a, /[-T:.]/)
    printf "%02d/%02d/%02d %02d:%02d\n", a[3], a[2], substr(a[1],3), a[4], a[5]
  }')
  SHORT_MODEL=$(echo "$lastModel" | awk '{ if (length($0)>25) print substr($0,length($0)-24); else print $0 }')
  R+="| ${DATE} | ${SHORT_MODEL} | $(fmt_tokens "$inputTok") / $(fmt_tokens "$outputTok") | $(fmt_fixed "$energyMid" 3) | $(fmt_fixed "$gwpMid" 3) |${NL}"
done < <(jq -r '
  .sessions | reverse | .[:20] | .[]
  | [ .startDate,
      (.messages[-1].modelID // "—"),
      .totals.inputTokens,
      .totals.outputTokens,
      ((.totals.energy_kwh.min   + .totals.energy_kwh.max)   / 2 * 1000),
      ((.totals.gwp_kg_co2eq.min + .totals.gwp_kg_co2eq.max) / 2 * 1000) ]
  | @tsv
' "$HISTORY_FILE")

# ─── Output: render with glow if available, otherwise print raw Markdown ──────
if command -v glow &>/dev/null; then
  echo "$R" | glow -
else
  echo "$R"
fi
