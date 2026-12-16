import { Contact } from "@prisma/client";
import { env } from "../lib/env";
import {
  mergeWithBeenAMinute,
  personalNoteForPrompt,
  templateLifeUpdateDrafts,
} from "./messageDraftTemplates";
import type {
  LifeUpdateDraftInput,
  MessageDraftOption,
  MessageDraftsResult,
} from "./messageDraftTypes";

export type { LifeUpdateDraftInput, MessageDraftOption, MessageDraftsResult };
export { templateLifeUpdateDrafts };

function buildPrompt(contact: Contact, update: LifeUpdateDraftInput): string {
  const note = personalNoteForPrompt(contact);
  return `Write exactly 2 short SMS texts about a life update the user just logged for a friend.
We already add a separate generic "it's been a minute" hello. Do NOT write that.

Friend name: ${contact.name}
Update type: ${update.updateType}
Update summary: ${update.summary}
${update.role ? `Role: ${update.role}` : ""}
${update.company ? `Company: ${update.company}` : ""}
${update.years != null ? `Years: ${update.years}` : ""}
How they know them / notes: ${note || "(none)"}

Rules:
- Sound like texting a friend: warm, specific, casual
- 1 to 3 sentences each
- EVERY message MUST clearly reference this update (role, company, years, birthday, or the summary) so it is obvious why this draft exists
- Label should hint at the update (e.g. "About Stripe", "Birthday", "5 years")
- Optionally weave in one personal detail from notes when present
- No corporate tone, no "I hope this message finds you well", no em dashes
- No generic "been a minute" / "how have you been" only messages
- End with a light optional hook (question or catch-up), never pressure

Return ONLY valid JSON of the form:
{"options":[{"label":"...","body":"..."},{"label":"...","body":"..."}]}`;
}

function parseModelJson(raw: string): MessageDraftOption[] | null {
  const trimmed = raw.trim();
  const start = trimmed.indexOf("{");
  const end = trimmed.lastIndexOf("}");
  if (start < 0 || end <= start) return null;
  try {
    const parsed = JSON.parse(trimmed.slice(start, end + 1)) as {
      options?: Array<{ label?: string; body?: string }>;
    };
    const options = (parsed.options ?? [])
      .map((o, i) => ({
        id: `ai_update_${i + 1}`,
        label: (o.label ?? `About the update`).trim().slice(0, 40),
        body: (o.body ?? "").trim(),
      }))
      .filter((o) => o.body.length > 0)
      .slice(0, 2);
    return options.length >= 1 ? options : null;
  } catch {
    return null;
  }
}

async function draftWithOpenAI(
  contact: Contact,
  update: LifeUpdateDraftInput,
): Promise<MessageDraftOption[] | null> {
  const key = env.OPENAI_API_KEY.trim();
  if (!key) return null;
  const model = env.OPENAI_MODEL.trim() || "gpt-4o-mini";
  const res = await fetch("https://api.openai.com/v1/chat/completions", {
    method: "POST",
    headers: {
      Authorization: `Bearer ${key}`,
      "Content-Type": "application/json",
    },
    body: JSON.stringify({
      model,
      temperature: 0.7,
      response_format: { type: "json_object" },
      messages: [
        {
          role: "system",
          content: "You write short, warm SMS drafts for Ember. Reply with JSON only.",
        },
        { role: "user", content: buildPrompt(contact, update) },
      ],
    }),
  });
  if (!res.ok) {
    const text = await res.text().catch(() => "");
    console.warn("OpenAI draft failed", res.status, text.slice(0, 200));
    return null;
  }
  const json = (await res.json()) as {
    choices?: Array<{ message?: { content?: string } }>;
  };
  const content = json.choices?.[0]?.message?.content ?? "";
  return parseModelJson(content);
}

async function draftWithAnthropic(
  contact: Contact,
  update: LifeUpdateDraftInput,
): Promise<MessageDraftOption[] | null> {
  const key = env.ANTHROPIC_API_KEY.trim();
  if (!key) return null;
  const model = env.ANTHROPIC_MODEL.trim() || "claude-haiku-4-5";
  const res = await fetch("https://api.anthropic.com/v1/messages", {
    method: "POST",
    headers: {
      "x-api-key": key,
      "anthropic-version": "2023-06-01",
      "Content-Type": "application/json",
    },
    body: JSON.stringify({
      model,
      max_tokens: 1024,
      temperature: 0.7,
      system: "You write short, warm SMS drafts for Ember. Reply with JSON only.",
      messages: [{ role: "user", content: buildPrompt(contact, update) }],
    }),
  });
  if (!res.ok) {
    const text = await res.text().catch(() => "");
    console.warn("Anthropic draft failed", res.status, text.slice(0, 200));
    return null;
  }
  const json = (await res.json()) as {
    content?: Array<{ type?: string; text?: string }>;
  };
  const content =
    json.content?.find((p) => p.type === "text")?.text ??
    json.content?.[0]?.text ??
    "";
  return parseModelJson(content);
}

async function draftWithGemini(
  contact: Contact,
  update: LifeUpdateDraftInput,
): Promise<MessageDraftOption[] | null> {
  const key = env.GEMINI_API_KEY.trim();
  if (!key) return null;
  const model = env.GEMINI_MODEL.trim() || "gemini-2.0-flash";
  const url =
    `https://generativelanguage.googleapis.com/v1beta/models/${encodeURIComponent(model)}:generateContent` +
    `?key=${encodeURIComponent(key)}`;
  const res = await fetch(url, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({
      contents: [{ role: "user", parts: [{ text: buildPrompt(contact, update) }] }],
      generationConfig: {
        temperature: 0.7,
        responseMimeType: "application/json",
      },
    }),
  });
  if (!res.ok) {
    const text = await res.text().catch(() => "");
    console.warn("Gemini draft failed", res.status, text.slice(0, 200));
    return null;
  }
  const json = (await res.json()) as {
    candidates?: Array<{ content?: { parts?: Array<{ text?: string }> } }>;
  };
  const content = json.candidates?.[0]?.content?.parts?.[0]?.text ?? "";
  return parseModelJson(content);
}

/**
 * Prefer OpenAI, then Anthropic (Claude), then Gemini.
 * Falls back to templates when unset or on error.
 */
export async function generateLifeUpdateDrafts(
  contact: Contact,
  update: LifeUpdateDraftInput,
): Promise<MessageDraftsResult> {
  try {
    const ai =
      (await draftWithOpenAI(contact, update)) ??
      (await draftWithAnthropic(contact, update)) ??
      (await draftWithGemini(contact, update));
    if (ai) {
      return {
        options: mergeWithBeenAMinute(contact, update, ai),
        source: "ai",
      };
    }
  } catch (err) {
    console.warn("AI draft generation error", err);
  }
  return {
    options: templateLifeUpdateDrafts(contact, update),
    source: "template",
  };
}
