#!/usr/bin/env bash
# install.sh — Install the opencode-ecologits-plugin globally
#
# Copies plugin files to ~/.config/opencode/ and adds shell aliases.

set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
OPENCODE_DIR="$HOME/.config/opencode"

GREEN='\033[0;32m'; YELLOW='\033[1;33m'; RED='\033[0;31m'; NC='\033[0m'
ok()   { echo -e "${GREEN}✓${NC} $*"; }
warn() { echo -e "${YELLOW}⚠${NC}  $*"; }
info() { echo -e "  $*"; }

echo ""
echo "🌱 opencode-ecologits-plugin — Installation"
echo "──────────────────────────────────────────"

# ─── Create directories ───────────────────────────────────────────────────────
mkdir -p "$OPENCODE_DIR/plugins" "$OPENCODE_DIR/commands" "$OPENCODE_DIR/scripts"

# ─── Copy files ───────────────────────────────────────────────────────────────
cp "$REPO_DIR/plugins/ecologits.ts"    "$OPENCODE_DIR/plugins/ecologits.ts"
cp "$REPO_DIR/commands/eco-impact.md"  "$OPENCODE_DIR/commands/eco-impact.md"
cp "$REPO_DIR/commands/eco-update.md"  "$OPENCODE_DIR/commands/eco-update.md"
cp "$REPO_DIR/scripts/eco-report.sh"   "$OPENCODE_DIR/scripts/eco-report.sh"
cp "$REPO_DIR/scripts/update-eco-models.sh" "$OPENCODE_DIR/scripts/update-eco-models.sh"

chmod +x "$OPENCODE_DIR/scripts/eco-report.sh"
chmod +x "$OPENCODE_DIR/scripts/update-eco-models.sh"

ok "Fichiers copiés dans $OPENCODE_DIR"

# ─── Shell aliases (idempotent) ───────────────────────────────────────────────
ALIAS_ECO_IMPACT="alias eco-impact='$OPENCODE_DIR/scripts/eco-report.sh'"
ALIAS_ECO_UPDATE="alias eco-update='$OPENCODE_DIR/scripts/update-eco-models.sh'"

add_aliases_to() {
  local RC_FILE="$1"
  local MARKER="# opencode-ecologits-plugin"
  if grep -q "$MARKER" "$RC_FILE" 2>/dev/null; then
    ok "Alias déjà présents dans $RC_FILE (ignoré)"
  else
    {
      echo ""
      echo "$MARKER"
      echo "$ALIAS_ECO_IMPACT"
      echo "$ALIAS_ECO_UPDATE"
    } >> "$RC_FILE"
    ok "Alias ajoutés dans $RC_FILE"
  fi
}

if [[ "$SHELL" == */zsh ]]; then
  add_aliases_to "$HOME/.zshrc"
  RC_FILE="$HOME/.zshrc"
elif [[ "$SHELL" == */bash ]]; then
  add_aliases_to "$HOME/.bashrc"
  RC_FILE="$HOME/.bashrc"
else
  warn "Shell non reconnu ($SHELL). Ajoutez manuellement ces lignes dans votre RC :"
  info "$ALIAS_ECO_IMPACT"
  info "$ALIAS_ECO_UPDATE"
  RC_FILE=""
fi

# ─── Dependency checks ────────────────────────────────────────────────────────
echo ""
echo "Vérification des dépendances :"
command -v jq  &>/dev/null && ok "jq  — présent" || warn "jq manquant  → brew install jq"
command -v glow &>/dev/null && ok "glow — présent (rendu Markdown)" || warn "glow manquant (optionnel) → brew install glow"

# ─── Done ─────────────────────────────────────────────────────────────────────
echo ""
echo "✅ Installation terminée !"
if [[ -n "${RC_FILE:-}" ]]; then
  echo ""
  echo "   Pour activer les alias dans ce terminal :"
  echo -e "   ${GREEN}source $RC_FILE${NC}"
fi
echo ""
echo "   Commandes disponibles :"
echo "   • eco-impact  — rapport d'impact dans le terminal"
echo "   • eco-update  — mise à jour de la table de modèles"
echo "   • /eco-impact — commande OpenCode (dans une session)"
echo ""
