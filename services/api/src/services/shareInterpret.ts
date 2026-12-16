import { env } from "../lib/env";
import { logger } from "../lib/logger";
import {
  heuristicExtract,
  normalizeLinkedInUrl,
  type ShareExtract,
} from "./shareInterpretCore";

export {
  extractLinkedInUrl,
  heuristicExtract,
  matchContacts,
  nameMatchScore,
  normalizeLinkedInUrl,
  type ShareExtract,
  type ShareMatch,
} from "./shareInterpretCore";

type AnthropicContent =
  | { type: "text"; text: string }
  | {
      type: "image";
      source: { type: "base64"; media_type: string; data: string };
    };

async function callClaudeJson(content: AnthropicContent[]): Promise<ShareExtract | null> {
  const key = env.ANTHROPIC_API_KEY?.trim();
  if (!key) return null;

  const system = [
    "You extract LinkedIn share context for a personal CRM called Ember.",
    "Return ONLY JSON with keys: personName (string|null), updateSummary (string|null),",
    "linkedinUrl (string|null), confidence (high|medium|low).",
    "personName = the person who posted or is featured (not the viewer).",
    "updateSummary = one short plain sentence of what happened (job, move, launch, etc).",
    "Prefer a profile URL (linkedin.com/in/...) when visible; else null.",
    "No markdown. No em dashes.",
  ].join(" ");

  try {
    const res = await fetch("https://api.anthropic.com/v1/messages", {
      method: "POST",
      headers: {
        "content-type": "application/json",
        "x-api-key": key,
        "anthropic-version": "2023-06-01",
      },
      body: JSON.stringify({
        model: env.ANTHROPIC_MODEL.trim() || "claude-haiku-4-5",
        max_tokens: 400,
        temperature: 0.1,
        system,
        messages: [{ role: "user", content }],
      }),
    });
    if (!res.ok) {
      const body = await res.text().catch(() => "");
      logger.warn({ status: res.status, body: body.slice(0, 200) }, "shareInterpret Claude HTTP error");
      return null;
    }
    const data = (await res.json()) as {
      content?: Array<{ type?: string; text?: string }>;
    };
    const text = data.content?.find((c) => c.type === "text")?.text?.trim();
    if (!text) return null;
    const jsonMatch = text.match(/\{[\s\S]*\}/);
    if (!jsonMatch) return null;
    const parsed = JSON.parse(jsonMatch[0]) as Partial<ShareExtract>;
    const confidence =
      parsed.confidence === "high" || parsed.confidence === "medium" || parsed.confidence === "low"
        ? parsed.confidence
        : "medium";
    return {
      personName: typeof parsed.personName === "string" ? parsed.personName.trim() || null : null,
      updateSummary:
        typeof parsed.updateSummary === "string" ? parsed.updateSummary.trim() || null : null,
      linkedinUrl:
        typeof parsed.linkedinUrl === "string"
          ? normalizeLinkedInUrl(parsed.linkedinUrl) || null
          : null,
      confidence,
    };
  } catch (err) {
    logger.warn({ err }, "shareInterpret Claude failed");
    return null;
  }
}

export async function interpretShare(input: {
  text?: string | null;
  imageBase64?: string | null;
  imageMediaType?: string | null;
}): Promise<ShareExtract> {
  const text = input.text?.trim() || null;
  const imageBase64 = input.imageBase64?.replace(/^data:[^;]+;base64,/, "").trim() || null;
  const mediaType = input.imageMediaType?.trim() || (imageBase64 ? "image/jpeg" : null);

  const heuristic = heuristicExtract(text);
  const content: AnthropicContent[] = [];

  if (imageBase64 && mediaType) {
    content.push({
      type: "image",
      source: {
        type: "base64",
        media_type: mediaType,
        data: imageBase64,
      },
    });
  }

  content.push({
    type: "text",
    text: text
      ? `Shared content / caption:\n${text.slice(0, 4000)}\n\nExtract personName, updateSummary, linkedinUrl.`
      : "This is a LinkedIn screenshot or share. Extract personName, updateSummary, linkedinUrl.",
  });

  const ai = await callClaudeJson(content);
  if (!ai) return heuristic;

  return {
    personName: ai.personName ?? heuristic.personName,
    updateSummary: ai.updateSummary ?? heuristic.updateSummary,
    linkedinUrl: ai.linkedinUrl ?? heuristic.linkedinUrl,
    confidence: ai.personName || ai.updateSummary ? ai.confidence : heuristic.confidence,
  };
}
