# opencode-ecologits-plugin

> 🇬🇧 An English version of this documentation is available in [README.md](./README.md).

Un plugin [OpenCode](https://opencode.ai) qui mesure l'**impact environnemental** de l'utilisation des LLMs — consommation d'énergie, émissions de CO₂, consommation d'eau, etc. — en s'appuyant sur la méthodologie [EcoLogits](https://ecologits.ai).

![Licence: MIT](https://img.shields.io/badge/Licence-MIT-green.svg)
![OpenCode Plugin](https://img.shields.io/badge/OpenCode-plugin-blue.svg)

---

## Fonctionnalités

- 🌱 **Notification toast** après chaque réponse LLM : énergie (Wh) et CO₂ (gCO₂eq) pour le message, la session en cours, et le total cumulé depuis le début
- 📊 **Commande `/eco-impact`** : rapport Markdown complet avec tableau des métriques, équivalences CO₂ et historique par session
- 💾 **Historique persistant** : toutes les données accumulées dans `~/.config/opencode/ecologits-history.json`
- 🔌 **Aucun appel API au runtime** : les impacts sont calculés localement depuis une table de référence statique (médianes issues de l'API EcoLogits, pré-calculées pour 1 000 tokens output dans la zone électrique WOR)
- 🔄 **Commande `/eco-update`** : instructions pour rafraîchir la table statique depuis l'API EcoLogits via un script shell

---

## Modèles supportés

| Fournisseur | Modèles |
|---|---|
| **Anthropic** | claude-sonnet-4-6, claude-sonnet-4-5, claude-sonnet-4-0, claude-opus-4-0, claude-opus-4-5, claude-haiku-4-5, claude-3-haiku-20240307 |
| **OpenAI** | gpt-4o, gpt-4o-mini, gpt-4.1, gpt-4.1-mini, gpt-4.1-nano, o3-mini-2025-01-31, o4-mini-2025-04-16 |
| **Google** | gemini-2.0-flash, gemini-2.5-flash, gemini-2.5-pro |
| **Mistral** | mistral-large-latest, mistral-small-latest |

Les noms de modèles GitHub Copilot sont automatiquement convertis vers leurs équivalents EcoLogits (ex. `github-copilot/claude-sonnet-4.6` → `anthropic/claude-sonnet-4-6`). Les modèles inconnus utilisent `openai/gpt-4o` comme fallback.

---

## Prérequis

- [OpenCode](https://opencode.ai) (Bun est inclus — pas d'installation séparée nécessaire)
- [`jq`](https://jqlang.github.io/jq/) — pour les scripts shell (`brew install jq` sur macOS)
- `curl`, `awk` — disponibles par défaut sur macOS et Linux

---

## Installation

```bash
git clone https://github.com/pbelabbes/opencode-ecologits-plugin.git
cd opencode-ecologits-plugin
./install.sh
source ~/.zshrc   # ou ~/.bashrc
```

Le script copie tous les fichiers dans `~/.config/opencode/`, définit les permissions d'exécution et ajoute les alias shell automatiquement. Puis **redémarrez OpenCode**.

---

## Utilisation

### Notifications toast

Après chaque réponse LLM, un toast apparaît :

```
🌱 msg: 1.33 Wh · 0.64 gCO₂  |  session: 5.11 Wh · 2.44 gCO₂  |  total (19 req): 6.76 Wh
```

Si la session comporte plus d'une réponse, un toast récapitulatif apparaît également quand la session passe en état idle.

### `/eco-impact`

Tapez `/eco-impact` dans le prompt OpenCode pour afficher le rapport complet :

```
## 🌱 Impact environnemental global — OpenCode

| Métrique             | Estimations (min–max) | Unité    |
|---|---|---|
| ⚡ Énergie           | 5.106–8.415           | Wh       |
| 🌡️ GWP (CO₂eq)      | 2.691–4.257           | gCO₂eq   |
| 🪨 ADPe              | 1.55e+01–1.56e+01     | ngSbeq   |
| 🔋 Énergie primaire  | 16.704–25.267         | kJ       |
| 💧 Eau (WCF)         | 22.508–45.818         | mL       |

**Tokens** — entrée : 92.2K · sortie : 3.4K
**Requêtes** — 19 au total

**Équivalences** (valeur médiane) — ≈ 1 email envoyé · ≈ 17 m en voiture thermique

> Zone électrique : WOR (moyenne mondiale) · Incertitude : ±20% · Source : EcoLogits
```

Suivi d'un tableau des 20 dernières sessions.

### `/eco-update`

Affiche les instructions pour lancer `update-eco-models.sh`, qui interroge l'API EcoLogits pour chaque modèle et met à jour la table statique directement dans `ecologits.ts`. Redémarrez OpenCode après exécution.

### Utilisation en terminal

Le script `install.sh` ajoute deux alias shell pour utiliser l'outil directement dans n'importe quel terminal :

```bash
eco-impact    # Affiche le rapport d'impact complet en Markdown (rendu avec glow si disponible)
eco-update    # Met à jour la table de modèles depuis l'API EcoLogits
```

---

## Fonctionnement

### Calcul des impacts

Pour chaque message assistant complété, le plugin :

1. Convertit l'identifiant du modèle en clé EcoLogits via `resolveEcoKey()`
2. Récupère la valeur de référence (médiane en Wh / gCO₂eq / … pour 1 000 tokens output) depuis la table statique
3. Scale linéairement : `impact = table[modèle] × (outputTokens / 1 000)`
4. Applique ±20% d'incertitude pour produire un intervalle `{ min, max }`

### Fichier d'historique

Toutes les données sont stockées dans `~/.config/opencode/ecologits-history.json` :

```json
{
  "version": 1,
  "sessions": [ { "id", "startDate", "messages": [...], "totals": {...} } ],
  "global_totals": {
    "energy_kwh": { "min": 0.005, "max": 0.008 },
    "gwp_kg_co2eq": { "min": 0.002, "max": 0.004 },
    "inputTokens": 92248,
    "outputTokens": 3398,
    "requestCount": 19
  }
}
```

### Données de référence

La table statique (`MODEL_IMPACTS_PER_1K_OUTPUT_TOKENS` dans `ecologits.ts`) contient les valeurs **médianes** obtenues depuis l'API EcoLogits avec :
- `output_token_count = 1 000`
- `request_latency = 3 s`
- `electricity_mix_zone = WOR` (moyenne mondiale)

Elle est délimitée par `// <<ECO_MODELS_TABLE_START>>` et `// <<ECO_MODELS_TABLE_END>>` afin que `update-eco-models.sh` puisse la mettre à jour automatiquement.

---

## Limites

- **Table statique** : les impacts sont pré-calculés pour un nombre fixe de tokens et une latence fixe. Ils ne prennent pas en compte la longueur du contexte, le batching, ou les évolutions d'infrastructure au fil du temps.
- **±20% d'incertitude** : l'API EcoLogits retourne elle-même un intervalle min/max ; le plugin ajoute ±20% supplémentaires autour de la médiane pour modéliser la variabilité inhérente.
- **Tokens output uniquement** : la table de référence est indexée sur les tokens output. Le traitement des tokens input a un impact énergétique plus faible et n'est pas modélisé séparément.
- **Zone WOR** : utilise le mix électrique mondial moyen. Votre empreinte réelle peut différer selon la localisation des datacentres du fournisseur.

---

## Licence

MIT © [pbelabbes](https://github.com/pbelabbes)
