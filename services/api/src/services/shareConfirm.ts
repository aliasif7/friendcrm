import { prisma } from "../lib/prisma";
import {
  normalizeAliasKey,
  normalizeInstagramHandle,
  normalizeLinkedInUrl,
  normalizeSourceUrl,
  normalizeSummaryKey,
} from "./shareInterpretCore";

const DUPLICATE_WINDOW_MS = 14 * 24 * 60 * 60 * 1000;

export async function learnShareIdentity(input: {
  userId: string;
  contactId: string;
  personName?: string | null;
  linkedinUrl?: string | null;
  instagramHandle?: string | null;
}): Promise<void> {
  const ops: Array<Promise<unknown>> = [];

  const urlRaw = input.linkedinUrl?.trim();
  if (urlRaw) {
    const key = normalizeLinkedInUrl(urlRaw);
    ops.push(
      prisma.shareIdentityMap.upsert({
        where: {
          userId_kind_key: {
            userId: input.userId,
            kind: "linkedin_url",
            key,
          },
        },
        create: {
          userId: input.userId,
          contactId: input.contactId,
          kind: "linkedin_url",
          key,
        },
        update: {
          contactId: input.contactId,
        },
      }),
    );
  }

  const ig = normalizeInstagramHandle(input.instagramHandle);
  if (ig) {
    ops.push(
      prisma.shareIdentityMap.upsert({
        where: {
          userId_kind_key: {
            userId: input.userId,
            kind: "instagram_handle",
            key: ig,
          },
        },
        create: {
          userId: input.userId,
          contactId: input.contactId,
          kind: "instagram_handle",
          key: ig,
        },
        update: {
          contactId: input.contactId,
        },
      }),
    );
  }

  const name = input.personName?.trim();
  if (name) {
    const key = normalizeAliasKey(name);
    if (key.length >= 2) {
      ops.push(
        prisma.shareIdentityMap.upsert({
          where: {
            userId_kind_key: {
              userId: input.userId,
              kind: "name_alias",
              key,
            },
          },
          create: {
            userId: input.userId,
            contactId: input.contactId,
            kind: "name_alias",
            key,
          },
          update: {
            contactId: input.contactId,
          },
        }),
      );
    }
  }

  if (ops.length) await Promise.all(ops);
}

export async function findDuplicateLifeUpdate(input: {
  userId: string;
  contactId: string;
  summary: string;
  sourceUrl?: string | null;
  now?: Date;
}) {
  const now = input.now ?? new Date();
  const since = new Date(now.getTime() - DUPLICATE_WINDOW_MS);
  const summaryKey = normalizeSummaryKey(input.summary);
  const sourceUrl = input.sourceUrl?.trim()
    ? normalizeSourceUrl(input.sourceUrl.trim())
    : null;

  const recent = await prisma.reachOutEvent.findMany({
    where: {
      userId: input.userId,
      contactId: input.contactId,
      kind: "life_update",
      contactedAt: { gte: since },
    },
    orderBy: { contactedAt: "desc" },
    take: 40,
  });

  for (const event of recent) {
    if (sourceUrl && event.sourceUrl) {
      try {
        if (normalizeSourceUrl(event.sourceUrl) === sourceUrl) {
          return event;
        }
      } catch {
        // ignore bad stored URLs
      }
    }
    if (event.note && normalizeSummaryKey(event.note) === summaryKey) {
      return event;
    }
  }
  return null;
}
