import { env } from "../lib/env";
import { logger } from "../lib/logger";
import {
  heuristicExtract,
  normalizeInstagramHandle,
  normalizeLinkedInUrl,
  preferCaptionSummary,
  type ShareExtract,
  type SharePlatform,
} from "./shareInterpretCore";

export {
  extractInstagramHandle,
  extractLinkedInUrl,
  heuristicExtract,
  matchContacts,
  nameMatchScore,
  normalizeInstagramHandle,
  normalizeLinkedInUrl,
  type ShareExtract,
  type ShareMatch,
} from "./shareInterpretCore";

const SYSTEM_PROMPT = [
  "You extract life-update context for a personal CRM called Ember.",
  "The image may be a LinkedIn or Instagram screenshot, a social post, or an ordinary photo of a trip, celebration, new job, family moment, or other news.",
  "Return ONLY JSON with keys: personName (string|null), updateSummary (string|null),",
  "linkedinUrl (string|null), instagramHandle (string|null),",
  "platform (linkedin|instagram|unknown), confidence (high|medium|low).",
  "personName = display name of the person who posted or is featured (not the viewer).",
  "instagramHandle = username without @ when this is Instagram (or null).",
  "linkedinUrl = linkedin.com/in/... when LinkedIn (or null).",
  "updateSummary = a first description of what happened or what the image shows, in one or two plain sentences.",
  "If a contact name is given, write updateSummary about that person.",
  "Describe what you can see. Do not call it a life update, and do not say someone posted a photo.",
  "For a place or trip photo, name the place only when it is visible or written in the note.",
  "If the user wrote a note, keep those facts in the description.",
  "Career news, travel, moves, birthdays, and other life moments are all valid.",
  "Do not invent names, places, or facts that are not visible in the image or written in the caption.",
  "No markdown. No em dashes.",
].join(" ");

type VisionImage = {
  base64: string;
  mediaType: string;
};

function parseShareExtractJson(text: string): ShareExtract | null {
  const jsonMatch = text.match(/\{[\s\S]*\}/);
  if (!jsonMatch) return null;
  try {
    const parsed = JSON.parse(jsonMatch[0]) as Partial<ShareExtract> & {
      platform?: string;
    };
    const confidence =
      parsed.confidence === "high" || parsed.confidence === "medium" || parsed.confidence === "low"
        ? parsed.confidence
        : "medium";
    const platform: SharePlatform =
      parsed.platform === "linkedin" ||
      parsed.platform === "instagram" ||
      parsed.platform === "unknown"
        ? parsed.platform
        : "unknown";
    return {
      personName: typeof parsed.personName === "string" ? parsed.personName.trim() || null : null,
      updateSummary:
        typeof parsed.updateSummary === "string" ? parsed.updateSummary.trim() || null : null,
      linkedinUrl:
        typeof parsed.linkedinUrl === "string"
          ? normalizeLinkedInUrl(parsed.linkedinUrl) || null
          : null,
      instagramHandle:
        typeof parsed.instagramHandle === "string"
          ? normalizeInstagramHandle(parsed.instagramHandle)
          : null,
      platform,
      confidence,
    };
  } catch {
    return null;
  }
}

function userPrompt(text: string | null, contactName: string | null, hasImage: boolean): string {
  const about = contactName
    ? `This update is about ${contactName}. Write updateSummary about them.\n\n`
    : "";
  if (text && hasImage) {
    return `${about}Shared content / caption:\n${text.slice(0, 4000)}\n\nAlso read the attached photo. The caption is what the user said happened. Keep those facts in updateSummary, including any place they named.\n\nExtract personName, updateSummary, linkedinUrl, instagramHandle, platform.`;
  }
  if (text) {
    return `${about}Shared content / caption:\n${text.slice(0, 4000)}\n\nExtract personName, updateSummary, linkedinUrl, instagramHandle, platform.`;
  }
  if (hasImage) {
    return `${about}Read this photo or screenshot and extract personName, updateSummary, linkedinUrl, instagramHandle, platform.`;
  }
  return `${about}Extract personName, updateSummary, linkedinUrl, instagramHandle, platform.`;
}

async function callClaudeJson(
  prompt: string,
  image: VisionImage | null,
): Promise<ShareExtract | null> {
  const key = env.ANTHROPIC_API_KEY?.trim();
  if (!key) return null;

  const content: Array<
    | { type: "text"; text: string }
    | { type: "image"; source: { type: "base64"; media_type: string; data: string } }
  > = [];
  if (image) {
    content.push({
      type: "image",
      source: { type: "base64", media_type: image.mediaType, data: image.base64 },
    });
  }
  content.push({ type: "text", text: prompt });

  try {
    const res = await fetch("https://api.anthropic.com/v1/messages", {
      method: "POST",
      headers: {
        "content-type": "application/json",
        "x-api-key": key,
        "anthropic-version": "2023-06-01",
      },
      body: JSON.stringify({
        model: env.ANTHROPIC_MODEL.trim() || "claude-sonnet-5-5",
        max_tokens: 1200,
        system: SYSTEM_PROMPT,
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
    const text = data.content
      ?.filter((c) => c.type === "text" && c.text)
      .map((c) => c.text)
      .join("\n")
      .trim();
    if (!text) return null;
    return parseShareExtractJson(text);
  } catch (err) {
    logger.warn({ err }, "shareInterpret Claude failed");
    return null;
  }
}

async function callOpenAIJson(
  prompt: string,
  image: VisionImage | null,
): Promise<ShareExtract | null> {
  const key = env.OPENAI_API_KEY.trim();
  if (!key) return null;

  const userContent: Array<
    | { type: "text"; text: string }
    | { type: "image_url"; image_url: { url: string } }
  > = [];
  if (image) {
    userContent.push({
      type: "image_url",
      image_url: { url: `data:${image.mediaType};base64,${image.base64}` },
    });
  }
  userContent.push({ type: "text", text: prompt });

  try {
    const res = await fetch("https://api.openai.com/v1/chat/completions", {
      method: "POST",
      headers: {
        Authorization: `Bearer ${key}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        model: env.OPENAI_MODEL.trim() || "gpt-6.1-terra",
        response_format: { type: "json_object" },
        messages: [
          { role: "system", content: SYSTEM_PROMPT },
          { role: "user", content: userContent },
        ],
      }),
    });
    if (!res.ok) {
      const body = await res.text().catch(() => "");
      logger.warn({ status: res.status, body: body.slice(0, 200) }, "shareInterpret OpenAI HTTP error");
      return null;
    }
    const data = (await res.json()) as {
      choices?: Array<{ message?: { content?: string } }>;
    };
    const text = data.choices?.[0]?.message?.content?.trim();
    if (!text) return null;
    return parseShareExtractJson(text);
  } catch (err) {
    logger.warn({ err }, "shareInterpret OpenAI failed");
    return null;
  }
}

async function callGeminiJson(
  prompt: string,
  image: VisionImage | null,
): Promise<ShareExtract | null> {
  const key = env.GEMINI_API_KEY.trim();
  if (!key) return null;

  const model = env.GEMINI_MODEL.trim() || "gemini-3.8-flash";
  const parts: Array<
    | { text: string }
    | { inline_data: { mime_type: string; data: string } }
  > = [];
  if (image) {
    parts.push({ inline_data: { mime_type: image.mediaType, data: image.base64 } });
  }
  parts.push({ text: `${SYSTEM_PROMPT}\n\n${prompt}` });

  try {
    const url =
      `https://generativelanguage.googleapis.com/v1beta/models/${encodeURIComponent(model)}:generateContent` +
      `?key=${encodeURIComponent(key)}`;
    const res = await fetch(url, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        contents: [{ role: "user", parts }],
        generationConfig: {
          temperature: 0.1,
          responseMimeType: "application/json",
        },
      }),
    });
    if (!res.ok) {
      const body = await res.text().catch(() => "");
      logger.warn({ status: res.status, body: body.slice(0, 200) }, "shareInterpret Gemini HTTP error");
      return null;
    }
    const data = (await res.json()) as {
      candidates?: Array<{ content?: { parts?: Array<{ text?: string }> } }>;
    };
    const text = data.candidates?.[0]?.content?.parts?.[0]?.text?.trim();
    if (!text) return null;
    return parseShareExtractJson(text);
  } catch (err) {
    logger.warn({ err }, "shareInterpret Gemini failed");
    return null;
  }
}

/** Prefer Anthropic (current share path), then OpenAI, then Gemini. */
async function callVisionJson(
  prompt: string,
  image: VisionImage | null,
): Promise<ShareExtract | null> {
  return (
    (await callClaudeJson(prompt, image)) ??
    (await callOpenAIJson(prompt, image)) ??
    (await callGeminiJson(prompt, image))
  );
}

export async function interpretShare(input: {
  text?: string | null;
  imageBase64?: string | null;
  imageMediaType?: string | null;
  contactName?: string | null;
}): Promise<ShareExtract> {
  const text = input.text?.trim() || null;
  const contactName = input.contactName?.trim() || null;
  const imageBase64 = input.imageBase64?.replace(/^data:[^;]+;base64,/, "").trim() || null;
  const mediaType = input.imageMediaType?.trim() || (imageBase64 ? "image/jpeg" : null);
  const image =
    imageBase64 && mediaType ? { base64: imageBase64, mediaType } : null;

  const heuristic = heuristicExtract(text);
  const ai = await callVisionJson(userPrompt(text, contactName, Boolean(image)), image);
  if (!ai) return heuristic;

  const platform =
    ai.platform !== "unknown"
      ? ai.platform
      : heuristic.platform !== "unknown"
        ? heuristic.platform
        : ai.linkedinUrl
          ? "linkedin"
          : ai.instagramHandle || heuristic.instagramHandle
            ? "instagram"
            : "unknown";

  return {
    personName: ai.personName ?? heuristic.personName,
    updateSummary: preferCaptionSummary(
      text,
      ai.updateSummary ?? heuristic.updateSummary,
    ),
    linkedinUrl: ai.linkedinUrl ?? heuristic.linkedinUrl,
    instagramHandle: ai.instagramHandle ?? heuristic.instagramHandle,
    platform,
    confidence:
      ai.personName || ai.updateSummary || ai.instagramHandle
        ? ai.confidence
        : heuristic.confidence,
  };
}
