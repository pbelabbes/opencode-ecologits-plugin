---
description: Met à jour les données d'impact EcoLogits depuis l'API officielle et redémarre OpenCode
---
Lance la mise à jour des données d'impact EcoLogits en exécutant le script suivant dans un terminal :

```
~/.config/opencode/scripts/update-eco-models.sh
```

Le script va :
1. Interroger l'API EcoLogits pour chaque modèle de la table (21 modèles)
2. Calculer la valeur médiane de chaque indicateur (énergie, CO₂, eau, etc.)
3. Patcher directement la section `ECO_MODELS_TABLE` dans `~/.config/opencode/plugins/ecologits.ts`

⚠️ **Redémarre OpenCode après l'exécution** pour que les nouvelles valeurs soient prises en compte.

> Dépendances requises : `curl`, `jq`, `awk` (présents par défaut sur macOS/Linux)
