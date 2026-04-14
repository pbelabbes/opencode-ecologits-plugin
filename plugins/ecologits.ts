import type { Plugin } from "@opencode-ai/plugin";
import type { AssistantMessage } from "@opencode-ai/sdk";
import * as fs from "fs";
import * as path from "path";
import * as os from "os";

// ─── Constants ────────────────────────────────────────────────────────────────

const ELECTRICITY_MIX_ZONE = "WOR"; // World average
const HISTORY_FILE = path.join(
  os.homedir(),
  ".config",
  "opencode",
  "ecologits-history.json",
);

// ─── Static impact table (impacts for 1 000 output tokens, WOR zone) ─────────
//
// Values: median of the [min, max] interval returned by EcoLogits API
// (POST https://api.ecologits.ai/v1beta/estimations, output_token_count=1000,
//  request_latency=3, electricity_mix_zone=WOR)
//
// Run `~/.config/opencode/scripts/update-eco-models.sh` then restart OpenCode
// to refresh these values.
//
// <<ECO_MODELS_TABLE_START>>
interface ModelImpact {
  energy_kwh: number;
  gwp_kgCO2eq: number;
  adpe_kgSbeq: number;
  pe_MJ: number;
  wcf_L: number;
}

const MODEL_IMPACTS_PER_1K_OUTPUT_TOKENS: Record<string, ModelImpact> = {
  "anthropic/claude-sonnet-4-6": {
    energy_kwh: 1.661842e-3,
    gwp_kgCO2eq: 7.938804e-4,
    adpe_kgSbeq: 4.600134e-10,
    pe_MJ: 4.398215e-3,
    wcf_L: 8.43704e-3,
  },
  "anthropic/claude-sonnet-4-5": {
    energy_kwh: 1.661842e-3,
    gwp_kgCO2eq: 7.938804e-4,
    adpe_kgSbeq: 4.600134e-10,
    pe_MJ: 4.398215e-3,
    wcf_L: 8.43704e-3,
  },
  "anthropic/claude-sonnet-4-0": {
    energy_kwh: 1.661842e-3,
    gwp_kgCO2eq: 7.938804e-4,
    adpe_kgSbeq: 4.600134e-10,
    pe_MJ: 4.398215e-3,
    wcf_L: 8.43704e-3,
  },
  "anthropic/claude-opus-4-0": {
    energy_kwh: 1.946711e-2,
    gwp_kgCO2eq: 9.239386e-3,
    adpe_kgSbeq: 2.012992e-9,
    pe_MJ: 5.075881e-2,
    wcf_L: 1.003707e-1,
  },
  "anthropic/claude-opus-4-5": {
    energy_kwh: 4.258343e-3,
    gwp_kgCO2eq: 2.029864e-3,
    adpe_kgSbeq: 9.326353e-10,
    pe_MJ: 1.121449e-2,
    wcf_L: 2.172871e-2,
  },
  "anthropic/claude-haiku-4-5": {
    energy_kwh: 9.740577e-5,
    gwp_kgCO2eq: 4.680633e-5,
    adpe_kgSbeq: 4.233855e-11,
    pe_MJ: 2.612669e-4,
    wcf_L: 5.033157e-4,
  },
  "anthropic/claude-3-haiku-20240307": {
    energy_kwh: 1.37422e-3,
    gwp_kgCO2eq: 6.578322e-4,
    adpe_kgSbeq: 4.561334e-10,
    pe_MJ: 3.654107e-3,
    wcf_L: 6.942304e-3,
  },
  "openai/gpt-4o": {
    energy_kwh: 1.777744e-3,
    gwp_kgCO2eq: 8.487031e-4,
    adpe_kgSbeq: 4.615769e-10,
    pe_MJ: 4.698064e-3,
    wcf_L: 9.348444e-3,
  },
  "openai/gpt-4o-mini": {
    energy_kwh: 6.327823e-5,
    gwp_kgCO2eq: 3.041952e-5,
    adpe_kgSbeq: 2.820332e-11,
    pe_MJ: 1.698861e-4,
    wcf_L: 3.327549e-4,
  },
  "openai/gpt-4.1": {
    energy_kwh: 1.586421e-3,
    gwp_kgCO2eq: 7.582054e-4,
    adpe_kgSbeq: 4.589959e-10,
    pe_MJ: 4.203093e-3,
    wcf_L: 8.342353e-3,
  },
  "openai/gpt-4.1-mini": {
    energy_kwh: 3.33327e-4,
    gwp_kgCO2eq: 1.591318e-4,
    adpe_kgSbeq: 8.654567e-11,
    pe_MJ: 8.808871e-4,
    wcf_L: 1.752833e-3,
  },
  "openai/gpt-4.1-nano": {
    energy_kwh: 1.051668e-4,
    gwp_kgCO2eq: 5.047737e-5,
    adpe_kgSbeq: 4.244324e-11,
    pe_MJ: 2.813454e-4,
    wcf_L: 5.530301e-4,
  },
  "openai/o3-mini-2025-01-31": {
    energy_kwh: 6.327823e-5,
    gwp_kgCO2eq: 3.041952e-5,
    adpe_kgSbeq: 2.820332e-11,
    pe_MJ: 1.698861e-4,
    wcf_L: 3.327549e-4,
  },
  "openai/o4-mini-2025-04-16": {
    energy_kwh: 6.327823e-5,
    gwp_kgCO2eq: 3.041952e-5,
    adpe_kgSbeq: 2.820332e-11,
    pe_MJ: 1.698861e-4,
    wcf_L: 3.327549e-4,
  },
  "google_genai/gemini-2.0-flash": {
    energy_kwh: 1.614784e-3,
    gwp_kgCO2eq: 7.716215e-4,
    adpe_kgSbeq: 4.593786e-10,
    pe_MJ: 4.276471e-3,
    wcf_L: 8.491697e-3,
  },
  "google_genai/gemini-2.5-flash": {
    energy_kwh: 1.614784e-3,
    gwp_kgCO2eq: 7.716215e-4,
    adpe_kgSbeq: 4.593786e-10,
    pe_MJ: 4.276471e-3,
    wcf_L: 8.491697e-3,
  },
  "google_genai/gemini-2.5-pro": {
    energy_kwh: 1.88525e-2,
    gwp_kgCO2eq: 8.94867e-3,
    adpe_kgSbeq: 2.004701e-9,
    pe_MJ: 4.916875e-2,
    wcf_L: 9.914001e-2,
  },
  "google_genai/gemini-flash-latest": {
    energy_kwh: 1.614784e-3,
    gwp_kgCO2eq: 7.716215e-4,
    adpe_kgSbeq: 4.593786e-10,
    pe_MJ: 4.276471e-3,
    wcf_L: 8.491697e-3,
  },
  "google_genai/gemini-pro-latest": {
    energy_kwh: 1.88525e-2,
    gwp_kgCO2eq: 8.94867e-3,
    adpe_kgSbeq: 2.004701e-9,
    pe_MJ: 4.916875e-2,
    wcf_L: 9.914001e-2,
  },
  "mistralai/mistral-large-latest": {
    energy_kwh: 5.220943e-4,
    gwp_kgCO2eq: 2.489089e-4,
    adpe_kgSbeq: 1.164418e-10,
    pe_MJ: 1.375426e-3,
    wcf_L: 2.413788e-3,
  },
  "mistralai/mistral-small-latest": {
    energy_kwh: 2.18255e-4,
    gwp_kgCO2eq: 1.051899e-4,
    adpe_kgSbeq: 1.12343e-10,
    pe_MJ: 5.893633e-4,
    wcf_L: 1.009054e-3,
  },
};
// <<ECO_MODELS_TABLE_END>>

// ─── Provider mapping: GitHub Copilot models → EcoLogits keys ────────────────

function resolveEcoKey(providerID: string, modelID: string): string {
  const norm = `${providerID}/${modelID}`.toLowerCase().replace(/\./g, "-");

  // ── Anthropic / Claude ────────────────────────────────────────────────────
  if (norm.includes("claude-sonnet-4-6")) return "anthropic/claude-sonnet-4-6";
  if (norm.includes("claude-sonnet-4-5")) return "anthropic/claude-sonnet-4-5";
  if (norm.includes("claude-sonnet-4-0") || norm.includes("claude-sonnet-4"))
    return "anthropic/claude-sonnet-4-0";
  if (norm.includes("claude-opus-4-5")) return "anthropic/claude-opus-4-5";
  if (norm.includes("claude-opus-4-0") || norm.includes("claude-opus-4"))
    return "anthropic/claude-opus-4-0";
  if (norm.includes("claude-haiku-4-5") || norm.includes("claude-haiku-4"))
    return "anthropic/claude-haiku-4-5";
  // Legacy claude-3
  if (norm.includes("claude-3-5-sonnet")) return "anthropic/claude-sonnet-4-5";
  if (norm.includes("claude-3-opus")) return "anthropic/claude-opus-4-0";
  if (norm.includes("claude-3-haiku"))
    return "anthropic/claude-3-haiku-20240307";
  if (norm.includes("claude")) return "anthropic/claude-sonnet-4-5";

  // ── OpenAI / GPT ──────────────────────────────────────────────────────────
  if (norm.includes("o4-mini")) return "openai/o4-mini-2025-04-16";
  if (norm.includes("o3-mini")) return "openai/o3-mini-2025-01-31";
  if (norm.includes("gpt-4-1-mini") || norm.includes("gpt-4-1mini"))
    return "openai/gpt-4.1-mini";
  if (norm.includes("gpt-4-1-nano") || norm.includes("gpt-4-1nano"))
    return "openai/gpt-4.1-nano";
  if (norm.includes("gpt-4-1") || norm.includes("gpt4-1"))
    return "openai/gpt-4.1";
  if (norm.includes("gpt-4o-mini")) return "openai/gpt-4o-mini";
  if (norm.includes("gpt-4o")) return "openai/gpt-4o";
  if (norm.includes("gpt-4")) return "openai/gpt-4o";

  // ── Google Gemini ─────────────────────────────────────────────────────────
  if (norm.includes("gemini-2-5-pro") || norm.includes("gemini-2.5-pro"))
    return "google_genai/gemini-2.5-pro";
  if (norm.includes("gemini-2-5-flash") || norm.includes("gemini-2.5-flash"))
    return "google_genai/gemini-2.5-flash";
  if (norm.includes("gemini-2-0-flash") || norm.includes("gemini-2.0-flash"))
    return "google_genai/gemini-2.0-flash";
  if (norm.includes("gemini-pro")) return "google_genai/gemini-pro-latest";
  if (norm.includes("gemini-flash")) return "google_genai/gemini-flash-latest";
  if (norm.includes("gemini")) return "google_genai/gemini-2.0-flash";

  // ── Mistral ───────────────────────────────────────────────────────────────
  if (norm.includes("mistral-large")) return "mistralai/mistral-large-latest";
  if (norm.includes("mistral-small")) return "mistralai/mistral-small-latest";
  if (norm.includes("mistral")) return "mistralai/mistral-large-latest";

  // Fallback
  return "openai/gpt-4o";
}

// ─── Impact calculation ───────────────────────────────────────────────────────

interface ImpactRange {
  min: number;
  max: number;
}

interface ImpactsResult {
  energy_kwh: ImpactRange;
  gwp_kg_co2eq: ImpactRange;
  adpe_kg_sbeq: ImpactRange;
  pe_mj: ImpactRange;
  wcf_liters: ImpactRange;
}

/**
 * Compute estimated impacts for a given number of output tokens.
 * The table stores median values per 1 000 output tokens.
 * We return a range of ±20% around the median to reflect model uncertainty.
 */
function computeImpacts(
  ecoKey: string,
  outputTokens: number,
): ImpactsResult | null {
  const ref = MODEL_IMPACTS_PER_1K_OUTPUT_TOKENS[ecoKey];
  if (!ref) return null;

  const scale = outputTokens / 1000;
  const uncertainty = 0.2; // ±20%

  const makeRange = (median: number): ImpactRange => ({
    min: median * scale * (1 - uncertainty),
    max: median * scale * (1 + uncertainty),
  });

  return {
    energy_kwh: makeRange(ref.energy_kwh),
    gwp_kg_co2eq: makeRange(ref.gwp_kgCO2eq),
    adpe_kg_sbeq: makeRange(ref.adpe_kgSbeq),
    pe_mj: makeRange(ref.pe_MJ),
    wcf_liters: makeRange(ref.wcf_L),
  };
}

// ─── Types ────────────────────────────────────────────────────────────────────

interface MessageRecord {
  messageId: string;
  timestamp: string;
  providerID: string;
  modelID: string;
  ecoKey: string;
  inputTokens: number;
  outputTokens: number;
  latencyMs: number;
  impacts: ImpactsResult;
}

interface SessionRecord {
  id: string;
  startDate: string;
  messages: MessageRecord[];
  totals: ImpactsResult & { inputTokens: number; outputTokens: number };
}

interface HistoryFile {
  version: number;
  sessions: SessionRecord[];
  global_totals: ImpactsResult & {
    inputTokens: number;
    outputTokens: number;
    requestCount: number;
  };
}

// ─── History persistence ──────────────────────────────────────────────────────

function loadHistory(): HistoryFile {
  try {
    if (fs.existsSync(HISTORY_FILE)) {
      const raw = fs.readFileSync(HISTORY_FILE, "utf-8");
      return JSON.parse(raw) as HistoryFile;
    }
  } catch {
    // ignore parse errors — start fresh
  }
  return {
    version: 1,
    sessions: [],
    global_totals: {
      energy_kwh: { min: 0, max: 0 },
      gwp_kg_co2eq: { min: 0, max: 0 },
      adpe_kg_sbeq: { min: 0, max: 0 },
      pe_mj: { min: 0, max: 0 },
      wcf_liters: { min: 0, max: 0 },
      inputTokens: 0,
      outputTokens: 0,
      requestCount: 0,
    },
  };
}

function saveHistory(history: HistoryFile): void {
  const dir = path.dirname(HISTORY_FILE);
  if (!fs.existsSync(dir)) {
    fs.mkdirSync(dir, { recursive: true });
  }
  fs.writeFileSync(HISTORY_FILE, JSON.stringify(history, null, 2), "utf-8");
}

function addRange(a: ImpactRange, b: ImpactRange): ImpactRange {
  return { min: a.min + b.min, max: a.max + b.max };
}

function addImpacts(a: ImpactsResult, b: ImpactsResult): ImpactsResult {
  return {
    energy_kwh: addRange(a.energy_kwh, b.energy_kwh),
    gwp_kg_co2eq: addRange(a.gwp_kg_co2eq, b.gwp_kg_co2eq),
    adpe_kg_sbeq: addRange(a.adpe_kg_sbeq, b.adpe_kg_sbeq),
    pe_mj: addRange(a.pe_mj, b.pe_mj),
    wcf_liters: addRange(a.wcf_liters, b.wcf_liters),
  };
}

function upsertMessageToHistory(
  history: HistoryFile,
  sessionId: string,
  record: MessageRecord,
): void {
  let session = history.sessions.find((s) => s.id === sessionId);
  if (!session) {
    session = {
      id: sessionId,
      startDate: record.timestamp,
      messages: [],
      totals: {
        energy_kwh: { min: 0, max: 0 },
        gwp_kg_co2eq: { min: 0, max: 0 },
        adpe_kg_sbeq: { min: 0, max: 0 },
        pe_mj: { min: 0, max: 0 },
        wcf_liters: { min: 0, max: 0 },
        inputTokens: 0,
        outputTokens: 0,
      },
    };
    history.sessions.push(session);
  }

  // Deduplicate: same messageId can arrive via multiple streaming events
  if (session.messages.some((m) => m.messageId === record.messageId)) return;

  session.messages.push(record);

  const updatedSessionImpacts = addImpacts(session.totals, record.impacts);
  session.totals = {
    ...updatedSessionImpacts,
    inputTokens: session.totals.inputTokens + record.inputTokens,
    outputTokens: session.totals.outputTokens + record.outputTokens,
  };

  const updatedGlobalImpacts = addImpacts(
    history.global_totals,
    record.impacts,
  );
  history.global_totals = {
    ...updatedGlobalImpacts,
    inputTokens: history.global_totals.inputTokens + record.inputTokens,
    outputTokens: history.global_totals.outputTokens + record.outputTokens,
    requestCount: history.global_totals.requestCount + 1,
  };
}

// ─── Formatting helpers ───────────────────────────────────────────────────────

function midpoint(r: ImpactRange): number {
  return (r.min + r.max) / 2;
}

function fmtTokens(n: number): string {
  if (n >= 1_000_000) return `${(n / 1_000_000).toFixed(1)}M`;
  if (n >= 1_000) return `${(n / 1_000).toFixed(1)}K`;
  return n.toString();
}

// ─── In-memory deduplication set ─────────────────────────────────────────────

const processedMessages = new Set<string>();

// ─── Plugin definition ────────────────────────────────────────────────────────

export const EcoLogitsPlugin: Plugin = async ({ client }) => {
  return {
    // ── Event handler: message.updated + session.idle ─────────────────────
    event: async ({ event }) => {
      // 1. After each completed assistant message: compute & persist impacts
      if (event.type === "message.updated") {
        const msg = event.properties.info;
        if (msg.role !== "assistant") return;

        const assistantMsg = msg as AssistantMessage;

        // Only process when message is completed (has a completion timestamp)
        if (!assistantMsg.time?.completed) return;

        // Skip messages with no output tokens (tool calls, etc.)
        if (!assistantMsg.tokens?.output || assistantMsg.tokens.output === 0)
          return;

        // Deduplicate: the event fires multiple times during streaming
        if (processedMessages.has(assistantMsg.id)) return;
        processedMessages.add(assistantMsg.id);

        const { providerID, modelID } = assistantMsg;
        const inputTokens = assistantMsg.tokens.input ?? 0;
        const outputTokens = assistantMsg.tokens.output;
        const latencyMs =
          assistantMsg.time.completed - assistantMsg.time.created;

        const ecoKey = resolveEcoKey(providerID, modelID);
        const impacts = computeImpacts(ecoKey, outputTokens);
        if (!impacts) return;

        // Persist to history
        const history = loadHistory();
        const record: MessageRecord = {
          messageId: assistantMsg.id,
          timestamp: new Date(assistantMsg.time.created).toISOString(),
          providerID,
          modelID,
          ecoKey,
          inputTokens,
          outputTokens,
          latencyMs,
          impacts,
        };
        upsertMessageToHistory(history, assistantMsg.sessionID, record);
        saveHistory(history);

        // Build toast message
        const session = history.sessions.find(
          (s) => s.id === assistantMsg.sessionID,
        );
        const sessionEnergy = session?.totals.energy_kwh ?? impacts.energy_kwh;
        const sessionGwp = session?.totals.gwp_kg_co2eq ?? impacts.gwp_kg_co2eq;
        const globalEnergy = history.global_totals.energy_kwh;
        const globalCount = history.global_totals.requestCount;

        const msgEnergyMid = midpoint(impacts.energy_kwh);
        const msgGwpMid = midpoint(impacts.gwp_kg_co2eq);
        const sessEnergyMid = midpoint(sessionEnergy);
        const sessGwpMid = midpoint(sessionGwp);

        const toastMsg = [
          `🌱 msg: ${(msgEnergyMid * 1000).toFixed(2)} Wh · ${(msgGwpMid * 1000).toFixed(2)} gCO₂`,
          `session: ${(sessEnergyMid * 1000).toFixed(2)} Wh · ${(sessGwpMid * 1000).toFixed(2)} gCO₂`,
          `total (${globalCount} req): ${(midpoint(globalEnergy) * 1000).toFixed(2)} Wh`,
        ].join("  |  ");

        await client.tui.showToast({
          body: { message: toastMsg, variant: "info" },
        });
      }

      // 2. Session idle: show a short summary toast
      if (event.type === "session.idle") {
        const { sessionID } = event.properties;
        const history = loadHistory();
        const session = history.sessions.find((s) => s.id === sessionID);
        if (!session || session.messages.length === 0) return;

        const totals = session.totals;
        const energyMid = midpoint(totals.energy_kwh);
        const gwpMid = midpoint(totals.gwp_kg_co2eq);
        const msgs = session.messages.length;

        // Only show if session has more than 1 message (avoid redundancy with message toast)
        if (msgs <= 1) return;

        await client.tui.showToast({
          body: {
            message: `🌱 Session (${msgs} réponses) — ${(energyMid * 1000).toFixed(2)} Wh · ${(gwpMid * 1000).toFixed(2)} gCO₂eq  |  /eco-impact pour le rapport complet`,
            variant: "info",
          },
        });
      }
    },
  };
};
