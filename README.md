# opencode-ecologits-plugin

> 🇫🇷 Une version française de cette documentation est disponible dans [README.fr.md](./README.fr.md).

An [OpenCode](https://opencode.ai) plugin that tracks the **environmental impact** of your LLM usage — energy consumption, CO₂ emissions, water usage, and more — using the [EcoLogits](https://ecologits.ai) methodology.

![License: MIT](https://img.shields.io/badge/License-MIT-green.svg)
![OpenCode Plugin](https://img.shields.io/badge/OpenCode-plugin-blue.svg)

---

## Features

- 🌱 **Toast notification** after every LLM response: energy (kWh) and CO₂ (kgCO₂eq) for the message, the current session, and all-time totals
- 📊 **`/eco-impact` command**: full Markdown report with metrics table, CO₂ equivalences, and per-session history
- 💾 **Persistent history**: all data accumulated in `~/.config/opencode/ecologits-history.json`
- 🔌 **No API calls at runtime**: impacts are computed locally from a static reference table (medians from the EcoLogits API, pre-fetched for 1 000 output tokens in the WOR electricity zone)
- 🔄 **`/eco-update` command**: instructions to refresh the static table from the EcoLogits API via a shell script

---

## Supported models

| Provider | Models |
|---|---|
| **Anthropic** | claude-sonnet-4-6, claude-sonnet-4-5, claude-sonnet-4-0, claude-opus-4-0, claude-opus-4-5, claude-haiku-4-5, claude-3-haiku-20240307 |
| **OpenAI** | gpt-4o, gpt-4o-mini, gpt-4.1, gpt-4.1-mini, gpt-4.1-nano, o3-mini-2025-01-31, o4-mini-2025-04-16 |
| **Google** | gemini-2.0-flash, gemini-2.5-flash, gemini-2.5-pro |
| **Mistral** | mistral-large-latest, mistral-small-latest |

GitHub Copilot model names are automatically mapped to their EcoLogits equivalents (e.g. `github-copilot/claude-sonnet-4.6` → `anthropic/claude-sonnet-4-6`). Unknown models fall back to `openai/gpt-4o`.

---

## Requirements

- [OpenCode](https://opencode.ai) (Bun is bundled — no separate installation needed)
- [`jq`](https://jqlang.github.io/jq/) — for the shell scripts (`brew install jq` on macOS)
- `curl`, `awk` — standard on macOS and Linux

---

## Installation

Copy the four files to your global OpenCode config directory:

```bash
# 1. Create directories
mkdir -p ~/.config/opencode/plugins \
         ~/.config/opencode/commands \
         ~/.config/opencode/scripts

# 2. Copy the plugin
cp plugins/ecologits.ts     ~/.config/opencode/plugins/

# 3. Copy the commands
cp commands/eco-impact.md   ~/.config/opencode/commands/
cp commands/eco-update.md   ~/.config/opencode/commands/

# 4. Copy the scripts and make them executable
cp scripts/eco-report.sh        ~/.config/opencode/scripts/
cp scripts/update-eco-models.sh ~/.config/opencode/scripts/
chmod +x ~/.config/opencode/scripts/eco-report.sh
chmod +x ~/.config/opencode/scripts/update-eco-models.sh
```

Then **restart OpenCode**. The plugin loads automatically from the global plugin directory.

---

## Usage

### Toast notifications

After every LLM response you will see a toast like:

```
🌱 msg: 1.33e-03 kWh · 6.35e-04 kgCO₂  |  session: 5.11e-03 kWh · 2.44e-03 kgCO₂  |  total (19 req): 6.76e-03 kWh
```

If the session has more than one response, a summary toast also appears when the session goes idle.

### `/eco-impact`

Type `/eco-impact` in the OpenCode prompt to display the full report:

```
## 🌱 Global environmental impact — OpenCode

| Metric               | Estimate (min–max)        | Unit     |
|---|---|---|
| ⚡ Energy            | 5.106e-03–8.415e-03       | kWh      |
| 🌡️ GWP (CO₂eq)      | 2.691e-03–4.257e-03       | kgCO₂eq  |
| 🪨 ADPe              | 1.55e-08–1.56e-08         | kgSbeq   |
| 🔋 Primary energy    | 1.670e-02–2.527e-02       | MJ       |
| 💧 Water (WCF)       | 2.251e-02–4.582e-02       | L        |

**Tokens** — input: 92.2K · output: 3.4K
**Requests** — 19 total

**Equivalences** (median) — ≈ 1 email sent · ≈ 17 m by car

> Electricity zone: WOR (world average) · Uncertainty: ±20% · Source: EcoLogits
```

Followed by a table of the last 20 sessions.

### `/eco-update`

Displays instructions for running `update-eco-models.sh`, which calls the EcoLogits API once per model and patches the static table directly inside `ecologits.ts`. Restart OpenCode afterwards.

---

## How it works

### Impact computation

For each completed assistant message, the plugin:

1. Maps the model ID to an EcoLogits key via `resolveEcoKey()`
2. Looks up the reference value (median kWh / kgCO₂eq / … per 1 000 output tokens) in the static table
3. Scales linearly: `impact = table[model] × (outputTokens / 1 000)`
4. Applies ±20% uncertainty to produce a `{ min, max }` range

### History file

All data is stored in `~/.config/opencode/ecologits-history.json`:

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

### Reference data

The static table (`MODEL_IMPACTS_PER_1K_OUTPUT_TOKENS` in `ecologits.ts`) contains **median** values obtained from the EcoLogits API with:
- `output_token_count = 1 000`
- `request_latency = 3 s`
- `electricity_mix_zone = WOR` (world average)

Delimited by `// <<ECO_MODELS_TABLE_START>>` and `// <<ECO_MODELS_TABLE_END>>` so that `update-eco-models.sh` can patch them automatically.

---

## Limitations

- **Static table**: impacts are pre-computed for a fixed token count and latency. They do not account for context length, batching, or infrastructure changes over time.
- **±20% uncertainty**: the EcoLogits API itself returns a min/max range; the plugin adds a further ±20% around the median to model the inherent variability.
- **Output tokens only**: the reference table is indexed on output tokens. Input token processing has a lower energy footprint and is not separately modelled.
- **WOR zone**: uses the world-average electricity mix. Your actual footprint may differ depending on the data-centre location of the provider.

---

## License

MIT © [pbelabbes](https://github.com/pbelabbes)
