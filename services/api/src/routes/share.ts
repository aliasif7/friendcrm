import { Router } from "express";
import { z } from "zod";
import { prisma } from "../lib/prisma";
import { AppError } from "../lib/errors";
import { asyncHandler } from "../middleware/asyncHandler";
import { requireAuth, AuthedRequest } from "../middleware/auth";
import { interpretShare } from "../services/shareInterpret";
import {
  instagramProfileUrl,
  matchContacts,
  normalizeInstagramHandle,
  shouldAutoSave,
  type ShareIdentityHint,
} from "../services/shareInterpretCore";
import { findDuplicateLifeUpdate, learnShareIdentity } from "../services/shareConfirm";
import { serializeContact, serializeReachOut } from "../services/serialize";

const router = Router();
router.use(requireAuth);

const lifeUpdateTypeEnum = z.enum([
  "new_job",
  "promotion",
  "anniversary",
  "birthday",
  "travel",
  "other",
]);

const interpretSchema = z
  .object({
    text: z.string().max(8_000).nullable().optional(),
    imageBase64: z.string().max(5_500_000).nullable().optional(),
    imageMediaType: z
      .enum(["image/jpeg", "image/png", "image/webp", "image/gif"])
      .nullable()
      .optional(),
    contactName: z.string().trim().max(200).nullable().optional(),
  })
  .refine((v) => Boolean(v.text?.trim()) || Boolean(v.imageBase64?.trim()), {
    message: "Provide text and/or imageBase64",
  });

async function loadIdentityHints(userId: string): Promise<ShareIdentityHint[]> {
  const rows = await prisma.shareIdentityMap.findMany({
    where: { userId },
    select: { contactId: true, kind: true, key: true },
  });
  return rows
    .filter(
      (r) =>
        r.kind === "linkedin_url" ||
        r.kind === "instagram_handle" ||
        r.kind === "name_alias",
    )
    .map((r) => ({
      contactId: r.contactId,
      kind: r.kind as "linkedin_url" | "instagram_handle" | "name_alias",
      key: r.key,
    }));
}

/** POST /v1/share/interpret — parse a LinkedIn/Instagram share and match friends. */
router.post(
  "/interpret",
  asyncHandler(async (req, res) => {
    const userId = (req as AuthedRequest).userId;
    const body = interpretSchema.parse(req.body);

    const extract = await interpretShare({
      text: body.text,
      imageBase64: body.imageBase64,
      imageMediaType: body.imageMediaType,
      contactName: body.contactName,
    });

    const [contacts, hints] = await Promise.all([
      prisma.contact.findMany({ where: { userId } }),
      loadIdentityHints(userId),
    ]);
    const matches = matchContacts(contacts, extract, hints);
    const canAutoSave = shouldAutoSave({ extract, matches });

    return res.json({ extract, matches, canAutoSave });
  }),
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

const confirmSchema = z.object({
  contactId: z.string().uuid(),
  summary: z.string().trim().min(1).max(500),
  updateType: lifeUpdateTypeEnum.default("other"),
  personName: z.string().trim().max(200).nullable().optional(),
  linkedinUrl: z.string().trim().max(2000).nullable().optional().or(z.literal("")),
  instagramHandle: z.string().trim().max(100).nullable().optional().or(z.literal("")),
  sourceUrl: z.string().trim().max(2000).nullable().optional().or(z.literal("")),
  imageData: lifeUpdateImageSchema,
});

/**
 * POST /v1/share/confirm — save life update, learn identity maps, skip duplicates.
 */
router.post(
  "/confirm",
  asyncHandler(async (req, res) => {
    const userId = (req as AuthedRequest).userId;
    const body = confirmSchema.parse(req.body);

    const contact = await prisma.contact.findFirst({
      where: { id: body.contactId, userId },
    });
    if (!contact) throw new AppError(404, "not_found", "Contact not found");

    const linkedinUrl =
      body.linkedinUrl && body.linkedinUrl.length > 0 ? body.linkedinUrl : null;
    const instagramHandle = normalizeInstagramHandle(
      body.instagramHandle && body.instagramHandle.length > 0
        ? body.instagramHandle
        : null,
    );
    const sourceUrl =
      (body.sourceUrl && body.sourceUrl.length > 0 ? body.sourceUrl : null) ??
      linkedinUrl ??
      (instagramHandle ? instagramProfileUrl(instagramHandle) : null);

    await learnShareIdentity({
      userId,
      contactId: contact.id,
      personName: body.personName,
      linkedinUrl,
      instagramHandle,
    });

    const patch: { linkedinUrl?: string | null; instagramHandle?: string | null } = {};
    if (linkedinUrl && linkedinUrl !== contact.linkedinUrl) {
      patch.linkedinUrl = linkedinUrl;
    }
    if (instagramHandle && instagramHandle !== contact.instagramHandle) {
      patch.instagramHandle = instagramHandle;
    }

    const updatedContact =
      Object.keys(patch).length > 0
        ? await prisma.contact.update({
            where: { id: contact.id },
            data: patch,
          })
        : contact;

    const duplicate = await findDuplicateLifeUpdate({
      userId,
      contactId: contact.id,
      summary: body.summary,
      sourceUrl,
    });
    if (duplicate) {
      return res.json({
        duplicate: true,
        reachOut: serializeReachOut(duplicate),
        contact: serializeContact(updatedContact),
      });
    }

    const imageData =
      body.imageData === undefined || body.imageData === null || body.imageData === ""
        ? null
        : body.imageData.replace(/\s/g, "");

    const event = await prisma.reachOutEvent.create({
      data: {
        contactId: contact.id,
        userId,
        kind: "life_update",
        contactedAt: new Date(),
        note: body.summary,
        updateType: body.updateType,
        sourceUrl,
        imageData,
      },
    });

    return res.status(201).json({
      duplicate: false,
      reachOut: serializeReachOut(event),
      contact: serializeContact(updatedContact),
    });
  }),
);

/**
 * DELETE /v1/share/life-updates/:eventId — undo a just-saved share life update.
 */
router.delete(
  "/life-updates/:eventId",
  asyncHandler(async (req, res) => {
    const userId = (req as AuthedRequest).userId;
    const eventId = String(req.params.eventId ?? "");
    if (!eventId) throw new AppError(400, "bad_request", "Missing event id");

    const event = await prisma.reachOutEvent.findFirst({
      where: { id: eventId, userId, kind: "life_update" },
    });
    if (!event) throw new AppError(404, "not_found", "Life update not found");

    await prisma.reachOutEvent.delete({ where: { id: event.id } });
    return res.status(204).send();
  }),
);

export default router;
