import { Contact } from "@prisma/client";
import { env } from "../lib/env";
import {
  buildMessageDraftPrompt,
  buildReachOutDraftPrompt,
  draftMentionsPrivateContext,
  mergeWithBeenAMinute,
  templateLifeUpdateDrafts,
  templateReachOutDrafts,
} from "./messageDraftTemplates";
import type {
  LifeUpdateDraftInput,
  MessageDraftOption,
  MessageDraftsResult,
} from "./messageDraftTypes";

export type { LifeUpdateDraftInput, MessageDraftOption, MessageDraftsResult };
export {
  templateLifeUpdateDrafts,
  templateReachOutDrafts,
  buildMessageDraftPrompt,
  buildReachOutDraftPrompt,
};

function parseModelJson(raw: string, maxOptions: number): MessageDraftOption[] | null {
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
        id: `ai_draft_${i + 1}`,
        label: (o.label ?? "Suggestion").trim().slice(0, 40),
        body: (o.body ?? "").trim(),
      }))
      .filter((o) => o.body.length > 0)
      .slice(0, maxOptions);
    return options.length >= 1 ? options : null;
  } catch {
    return null;
  }
}

function openAiModel(): string {
  return env.OPENAI_MODEL.trim() || "gpt-6.1-terra";
}

function anthropicModel(): string {
  return env.ANTHROPIC_MODEL.trim() || "claude-sonnet-5-5";
}

function geminiModel(): string {
  return env.GEMINI_MODEL.trim() || "gemini-3.8-flash";
}

async function draftWithOpenAI(
  prompt: string,
  maxOptions: number,
): Promise<MessageDraftOption[] | null> {
  const key = env.OPENAI_API_KEY.trim();
  if (!key) return null;
  const model = openAiModel();
  const body: Record<string, unknown> = {
    model,
    max_completion_tokens: 2000,
    response_format: { type: "json_object" },
    messages: [
      {
        role: "system",
        content:
          "You write short, warm SMS drafts for Ember. Every draft must sound like a normal text. Reply with JSON only.",
      },
      { role: "user", content: prompt },
    ],
  };
  if (model.startsWith("gpt-6")) body.reasoning_effort = "low";
  else body.temperature = 0.7;

  const res = await fetch("https://api.openai.com/v1/chat/completions", {
    method: "POST",
    headers: {
      Authorization: `Bearer ${key}`,
      "Content-Type": "application/json",
    },
    body: JSON.stringify(body),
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
  return parseModelJson(content, maxOptions);
}

async function draftWithAnthropic(
  prompt: string,
  maxOptions: number,
): Promise<MessageDraftOption[] | null> {
  const key = env.ANTHROPIC_API_KEY.trim();
  if (!key) return null;
  const model = anthropicModel();
  const payload: Record<string, unknown> = {
    model,
    max_tokens: 4096,
    system:
      "You write short, warm SMS drafts for Ember. Every draft must sound like a normal text. Reply with JSON only.",
    messages: [{ role: "user", content: prompt }],
  };
  if (/sonnet-5|opus-5|haiku-5|fable-5/.test(model)) {
    payload.output_config = { effort: "low" };
  } else {
    payload.temperature = 0.7;
  }

  const res = await fetch("https://api.anthropic.com/v1/messages", {
    method: "POST",
    headers: {
      "x-api-key": key,
      "anthropic-version": "2023-06-01",
      "Content-Type": "application/json",
    },
    body: JSON.stringify(payload),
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
    json.content
      ?.filter((p) => p.type === "text" && p.text)
      .map((p) => p.text)
      .join("\n") ?? "";
  return parseModelJson(content, maxOptions);
}

async function draftWithGemini(
  prompt: string,
  maxOptions: number,
): Promise<MessageDraftOption[] | null> {
  const key = env.GEMINI_API_KEY.trim();
  if (!key) return null;
  const model = geminiModel();
  const url =
    `https://generativelanguage.googleapis.com/v1beta/models/${encodeURIComponent(model)}:generateContent` +
    `?key=${encodeURIComponent(key)}`;
  const res = await fetch(url, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({
      contents: [{ role: "user", parts: [{ text: prompt }] }],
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
  return parseModelJson(content, maxOptions);
}

async function draftWithModel(
  prompt: string,
  maxOptions: number,
): Promise<MessageDraftOption[] | null> {
  return (
    (await draftWithOpenAI(prompt, maxOptions)) ??
    (await draftWithAnthropic(prompt, maxOptions)) ??
    (await draftWithGemini(prompt, maxOptions))
  );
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
    const ai = await draftWithModel(buildMessageDraftPrompt(contact, update), 2);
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

/** Home reach-out drafts. AI when configured, otherwise generic templates. */
export async function generateReachOutDrafts(
  contact: Contact,
): Promise<MessageDraftsResult> {
  const fallback = templateReachOutDrafts(contact);
  try {
    const ai = await draftWithModel(buildReachOutDraftPrompt(contact), 3);
    const usable = (ai ?? []).filter(
      (option) =>
        option.body.trim().length > 0 &&
        !option.body.includes("—") &&
        !draftMentionsPrivateContext(option.body, contact),
    );
    if (usable.length >= 2) {
      return { options: usable.slice(0, 3), source: "ai" };
    }
  } catch (err) {
    console.warn("AI reach-out draft error", err);
  }
  return { options: fallback, source: "template" };
}
