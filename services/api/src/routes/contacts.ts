import { Router } from "express";
import { Prisma } from "@prisma/client";
import { z } from "zod";
import { addDays } from "date-fns";
import { prisma } from "../lib/prisma";
import { AppError } from "../lib/errors";
import { asyncHandler } from "../middleware/asyncHandler";
import { requireAuth, AuthedRequest } from "../middleware/auth";
import { computeNextDueAt } from "../lib/cadence";
import { serializeContact, serializeReachOut } from "../services/serialize";
import {
  generateLifeUpdateDrafts,
  generateReachOutDrafts,
} from "../services/messageDrafts";
import { findDuplicateLifeUpdate } from "../services/shareConfirm";
import { normalizeInstagramHandle } from "../services/shareInterpretCore";

const router = Router();
router.use(requireAuth);

function paramId(req: { params: { id?: string } }): string {
  const id = req.params.id;
  if (!id || typeof id !== "string") {
    throw new AppError(400, "bad_request", "Missing contact id");
  }
  return id;
}

const channelEnum = z.enum(["text", "email", "call", "other"]);

/** ~180KB base64 ≈ a small compressed avatar. */
const photoDataSchema = z
  .string()
  .max(250_000)
  .nullable()
  .optional()
  .refine(
    (v) => v == null || v === "" || /^[A-Za-z0-9+/=\s]+$/.test(v),
    { message: "photoData must be base64" },
  );

/** Compressed update screenshot/photo (~900KB binary). */
const lifeUpdateImageSchema = z
  .string()
  .max(1_200_000)
  .nullable()
  .optional()
  .refine(
    (v) => v == null || v === "" || /^[A-Za-z0-9+/=\s]+$/.test(v),
    { message: "imageData must be base64" },
  );

const contactBodySchema = z.object({
  name: z.string().min(1).max(120),
  howYouKnowThem: z.string().max(500).nullable().optional(),
  notes: z.string().max(10_000).nullable().optional(),
  email: z.string().email().max(320).nullable().optional().or(z.literal("")),
  phone: z.string().max(40).nullable().optional(),
  linkedinUrl: z
    .string()
    .url()
    .max(2000)
    .nullable()
    .optional()
    .or(z.literal("")),
  instagramHandle: z
    .string()
    .max(100)
    .nullable()
    .optional()
    .or(z.literal("")),
  preferredChannel: channelEnum.nullable().optional(),
  cadenceDays: z.number().int().min(1).max(365).nullable().optional(),
  lastContactedAt: z.string().datetime().nullable().optional(),
  photoData: photoDataSchema,
});

const patchSchema = contactBodySchema.partial();

async function getUserTimezone(userId: string): Promise<string> {
  const user = await prisma.user.findUniqueOrThrow({
    where: { id: userId },
    select: { timezone: true },
  });
  return user.timezone;
}

function normalizeEmail(email: string | null | undefined): string | null | undefined {
  if (email === undefined) return undefined;
  if (email === null || email === "") return null;
  return email.trim().toLowerCase();
}

router.get(
  "/",
  asyncHandler(async (req, res) => {
    const userId = (req as AuthedRequest).userId;
    const query = z
      .object({
        status: z.enum(["active", "archived"]).default("active"),
        q: z.string().max(120).optional(),
        sort: z.enum(["due_soonest", "name_asc", "coldest"]).default("due_soonest"),
      })
      .parse(req.query);

    const where: Prisma.ContactWhereInput = {
      userId,
      archivedAt: query.status === "archived" ? { not: null } : null,
      ...(query.q
        ? { name: { contains: query.q, mode: "insensitive" as const } }
        : {}),
    };

    let orderBy: Prisma.ContactOrderByWithRelationInput[] = [];
    if (query.sort === "name_asc") {
      orderBy = [{ name: "asc" }];
    } else if (query.sort === "coldest") {
      orderBy = [{ lastContactedAt: "asc" }, { name: "asc" }];
    } else {
      orderBy = [{ nextDueAt: "asc" }, { name: "asc" }];
    }

    const contacts = await prisma.contact.findMany({ where, orderBy });
    return res.json({ contacts: contacts.map((c) => serializeContact(c)) });
  }),
);

router.post(
  "/",
  asyncHandler(async (req, res) => {
    const userId = (req as AuthedRequest).userId;
    const body = contactBodySchema.parse(req.body);
    const timezone = await getUserTimezone(userId);
    const now = new Date();
    const lastContactedAt = body.lastContactedAt ? new Date(body.lastContactedAt) : null;
    const cadenceDays = body.cadenceDays ?? null;

    const nextDueAt = computeNextDueAt({
      cadenceDays,
      lastContactedAt,
      timezone,
      now,
    });

    const photoData =
      body.photoData === undefined
        ? null
        : body.photoData === "" || body.photoData === null
          ? null
          : body.photoData.replace(/\s/g, "");

    const contact = await prisma.contact.create({
      data: {
        userId,
        name: body.name.trim(),
        howYouKnowThem: body.howYouKnowThem ?? null,
        notes: body.notes ?? null,
        email: normalizeEmail(body.email) ?? null,
        phone: body.phone ?? null,
        linkedinUrl:
          body.linkedinUrl === undefined || body.linkedinUrl === ""
            ? null
            : body.linkedinUrl,
        instagramHandle:
          body.instagramHandle === undefined || body.instagramHandle === ""
            ? null
            : normalizeInstagramHandle(body.instagramHandle),
        preferredChannel: body.preferredChannel ?? null,
        cadenceDays,
        lastContactedAt,
        nextDueAt,
        photoData,
      },
    });

    return res.status(201).json({ contact: serializeContact(contact) });
  }),
);

router.get(
  "/:id",
  asyncHandler(async (req, res) => {
    const userId = (req as AuthedRequest).userId;
    const contact = await prisma.contact.findFirst({
      where: { id: paramId(req), userId },
    });
    if (!contact) throw new AppError(404, "not_found", "Contact not found");
    return res.json({ contact: serializeContact(contact) });
  }),
);

router.patch(
  "/:id",
  asyncHandler(async (req, res) => {
    const userId = (req as AuthedRequest).userId;
    const body = patchSchema.parse(req.body);
    const existing = await prisma.contact.findFirst({
      where: { id: paramId(req), userId },
    });
    if (!existing) throw new AppError(404, "not_found", "Contact not found");

    const timezone = await getUserTimezone(userId);
    const cadenceDays =
      body.cadenceDays !== undefined ? body.cadenceDays : existing.cadenceDays;
    const lastContactedAt =
      body.lastContactedAt !== undefined
        ? body.lastContactedAt
          ? new Date(body.lastContactedAt)
          : null
        : existing.lastContactedAt;

    const nextDueAt = computeNextDueAt({
      cadenceDays,
      lastContactedAt,
      timezone,
    });

    const photoData =
      body.photoData === undefined
        ? undefined
        : body.photoData === "" || body.photoData === null
          ? null
          : body.photoData.replace(/\s/g, "");

    const contact = await prisma.contact.update({
      where: { id: existing.id },
      data: {
        ...(body.name !== undefined ? { name: body.name.trim() } : {}),
        ...(body.howYouKnowThem !== undefined
          ? { howYouKnowThem: body.howYouKnowThem }
          : {}),
        ...(body.notes !== undefined ? { notes: body.notes } : {}),
        ...(body.email !== undefined ? { email: normalizeEmail(body.email) ?? null } : {}),
        ...(body.phone !== undefined ? { phone: body.phone } : {}),
        ...(body.linkedinUrl !== undefined
          ? {
              linkedinUrl:
                body.linkedinUrl === "" || body.linkedinUrl === null
                  ? null
                  : body.linkedinUrl,
            }
          : {}),
        ...(body.instagramHandle !== undefined
          ? {
              instagramHandle:
                body.instagramHandle === "" || body.instagramHandle === null
                  ? null
                  : normalizeInstagramHandle(body.instagramHandle),
            }
          : {}),
        ...(body.preferredChannel !== undefined
          ? { preferredChannel: body.preferredChannel }
          : {}),
        ...(body.cadenceDays !== undefined ? { cadenceDays: body.cadenceDays } : {}),
        ...(body.lastContactedAt !== undefined ? { lastContactedAt } : {}),
        ...(photoData !== undefined ? { photoData } : {}),
        nextDueAt,
      },
    });

    return res.json({ contact: serializeContact(contact) });
  }),
);

router.post(
  "/:id/archive",
  asyncHandler(async (req, res) => {
    const userId = (req as AuthedRequest).userId;
    const existing = await prisma.contact.findFirst({
      where: { id: paramId(req), userId },
    });
    if (!existing) throw new AppError(404, "not_found", "Contact not found");

    const contact = await prisma.contact.update({
      where: { id: existing.id },
      data: { archivedAt: new Date() },
    });
    return res.json({ contact: serializeContact(contact) });
  }),
);

router.post(
  "/:id/restore",
  asyncHandler(async (req, res) => {
    const userId = (req as AuthedRequest).userId;
    const existing = await prisma.contact.findFirst({
      where: { id: paramId(req), userId },
    });
    if (!existing) throw new AppError(404, "not_found", "Contact not found");

    const timezone = await getUserTimezone(userId);
    const nextDueAt = computeNextDueAt({
      cadenceDays: existing.cadenceDays,
      lastContactedAt: existing.lastContactedAt,
      timezone,
    });

    const contact = await prisma.contact.update({
      where: { id: existing.id },
      data: { archivedAt: null, nextDueAt },
    });
    return res.json({ contact: serializeContact(contact) });
  }),
);

router.delete(
  "/:id",
  asyncHandler(async (req, res) => {
    const userId = (req as AuthedRequest).userId;
    const existing = await prisma.contact.findFirst({
      where: { id: paramId(req), userId },
    });
    if (!existing) throw new AppError(404, "not_found", "Contact not found");
    await prisma.contact.delete({ where: { id: existing.id } });
    return res.status(204).send();
  }),
);

router.post(
  "/:id/reach-outs",
  asyncHandler(async (req, res) => {
    const userId = (req as AuthedRequest).userId;
    const body = z
      .object({
        note: z.string().max(500).optional(),
        contactedAt: z.string().datetime().optional(),
      })
      .parse(req.body ?? {});

    const existing = await prisma.contact.findFirst({
      where: { id: paramId(req), userId },
    });
    if (!existing) throw new AppError(404, "not_found", "Contact not found");

    const timezone = await getUserTimezone(userId);
    const contactedAt = body.contactedAt ? new Date(body.contactedAt) : new Date();
    const nextDueAt = computeNextDueAt({
      cadenceDays: existing.cadenceDays,
      lastContactedAt: contactedAt,
      timezone,
      now: contactedAt,
    });

    const result = await prisma.$transaction(async (tx) => {
      const event = await tx.reachOutEvent.create({
        data: {
          contactId: existing.id,
          userId,
          kind: "reach_out",
          contactedAt,
          note: body.note ?? null,
        },
      });
      const contact = await tx.contact.update({
        where: { id: existing.id },
        data: {
          lastContactedAt: contactedAt,
          nextDueAt,
        },
      });
      return { event, contact };
    });

    return res.status(201).json({
      reachOut: serializeReachOut(result.event),
      contact: serializeContact(result.contact),
    });
  }),
);

router.get(
  "/:id/reach-outs",
  asyncHandler(async (req, res) => {
    const userId = (req as AuthedRequest).userId;
    const existing = await prisma.contact.findFirst({
      where: { id: paramId(req), userId },
      select: { id: true },
    });
    if (!existing) throw new AppError(404, "not_found", "Contact not found");

    const events = await prisma.reachOutEvent.findMany({
      where: { contactId: existing.id, userId },
      orderBy: { contactedAt: "desc" },
      take: 50,
    });
    return res.json({ reachOuts: events.map(serializeReachOut) });
  }),
);

const lifeUpdateTypeEnum = z.enum([
  "new_job",
  "promotion",
  "anniversary",
  "birthday",
  "travel",
  "other",
]);

/**
 * Suggest short SMS drafts (AI when configured, else templates).
 * kind=reach_out writes a normal hello. kind=life_update ties drafts to an update.
 */
router.post(
  "/:id/message-drafts",
  asyncHandler(async (req, res) => {
    const userId = (req as AuthedRequest).userId;
    const kind = (req.body as { kind?: string } | undefined)?.kind ?? "life_update";

    const existing = await prisma.contact.findFirst({
      where: { id: paramId(req), userId },
    });
    if (!existing) throw new AppError(404, "not_found", "Contact not found");

    if (kind === "reach_out") {
      const drafts = await generateReachOutDrafts(existing);
      return res.json({
        source: drafts.source,
        options: drafts.options,
      });
    }

    const body = z
      .object({
        kind: z.literal("life_update").default("life_update"),
        summary: z.string().trim().min(1).max(500),
        updateType: lifeUpdateTypeEnum.default("other"),
        company: z.string().trim().max(200).optional().nullable(),
        role: z.string().trim().max(200).optional().nullable(),
        years: z.number().int().positive().max(80).optional().nullable(),
      })
      .parse(req.body ?? {});

    const drafts = await generateLifeUpdateDrafts(existing, {
      updateType: body.updateType,
      summary: body.summary,
      company: body.company,
      role: body.role,
      years: body.years,
    });

    return res.json({
      source: drafts.source,
      options: drafts.options,
    });
  }),
);

/**
 * Manual life update (LinkedIn Phase 1).
 * Logs kind=life_update on the timeline. Does not count as a hello or change cadence.
 */
router.post(
  "/:id/life-updates",
  asyncHandler(async (req, res) => {
    const userId = (req as AuthedRequest).userId;
    const body = z
      .object({
        summary: z.string().trim().min(1).max(500),
        updateType: lifeUpdateTypeEnum.default("other"),
        sourceUrl: z.string().trim().max(2000).optional().nullable(),
        imageData: lifeUpdateImageSchema,
        occurredAt: z.string().datetime().optional(),
      })
      .parse(req.body ?? {});

    const existing = await prisma.contact.findFirst({
      where: { id: paramId(req), userId },
    });
    if (!existing) throw new AppError(404, "not_found", "Contact not found");

    const imageData =
      body.imageData === undefined || body.imageData === null || body.imageData === ""
        ? null
        : body.imageData.replace(/\s/g, "");

    const contactedAt = body.occurredAt ? new Date(body.occurredAt) : new Date();
    const duplicate = await findDuplicateLifeUpdate({
      userId,
      contactId: existing.id,
      summary: body.summary,
      sourceUrl: body.sourceUrl,
      now: contactedAt,
    });
    if (duplicate) {
      return res.json({
        duplicate: true,
        reachOut: serializeReachOut(duplicate),
        contact: serializeContact(existing),
      });
    }

    const event = await prisma.reachOutEvent.create({
      data: {
        contactId: existing.id,
        userId,
        kind: "life_update",
        contactedAt,
        note: body.summary,
        updateType: body.updateType,
        sourceUrl: body.sourceUrl ?? null,
        imageData,
      },
    });

    return res.status(201).json({
      duplicate: false,
      reachOut: serializeReachOut(event),
      contact: serializeContact(existing),
    });
  }),
);

/**
 * Delete one life update from a contact's timeline.
 * Does not change cadence, lastContactedAt, or other timeline events.
 */
router.delete(
  "/:id/life-updates/:eventId",
  asyncHandler(async (req, res) => {
    const userId = (req as AuthedRequest).userId;
    const contactId = paramId(req);
    const eventId = String(req.params.eventId ?? "");
    if (!eventId) throw new AppError(400, "bad_request", "Missing event id");

    const existing = await prisma.contact.findFirst({
      where: { id: contactId, userId },
      select: { id: true },
    });
    if (!existing) throw new AppError(404, "not_found", "Contact not found");

    const event = await prisma.reachOutEvent.findFirst({
      where: {
        id: eventId,
        userId,
        contactId: existing.id,
        kind: "life_update",
      },
    });
    if (!event) throw new AppError(404, "not_found", "Update not found");

    await prisma.reachOutEvent.delete({ where: { id: event.id } });
    return res.status(204).send();
  }),
);

/**
 * Defer the next nudge (PRD §8.4).
 * Advances nextDueAt only — never lastContactedAt.
 * Records a kind=snooze timeline event so the chart can show defer ≠ hello.
 */
router.post(
  "/:id/snooze",
  asyncHandler(async (req, res) => {
    const userId = (req as AuthedRequest).userId;
    const body = z.object({ days: z.number().int().min(1).max(365) }).parse(req.body);

    const existing = await prisma.contact.findFirst({
      where: { id: paramId(req), userId },
    });
    if (!existing) throw new AppError(404, "not_found", "Contact not found");
    if (existing.archivedAt) {
      throw new AppError(422, "archived", "Cannot snooze an archived contact");
    }
    if (existing.cadenceDays == null) {
      throw new AppError(422, "no_cadence", "Contact has no cadence");
    }

    const now = new Date();
    const nextDueAt = addDays(now, body.days);
    const result = await prisma.$transaction(async (tx) => {
      const event = await tx.reachOutEvent.create({
        data: {
          contactId: existing.id,
          userId,
          kind: "snooze",
          contactedAt: now,
          snoozeDays: body.days,
          note: null,
        },
      });
      const contact = await tx.contact.update({
        where: { id: existing.id },
        // Only nextDueAt — never lastContactedAt (that would mean "we talked").
        data: { nextDueAt },
      });
      return { event, contact };
    });
    return res.json({
      contact: serializeContact(result.contact),
      reachOut: serializeReachOut(result.event),
    });
  }),
);

export default router;
