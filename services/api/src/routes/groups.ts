import { Router } from "express";
import { z } from "zod";
import { addDays } from "date-fns";
import { prisma } from "../lib/prisma";
import { AppError } from "../lib/errors";
import { asyncHandler } from "../middleware/asyncHandler";
import { requireAuth, AuthedRequest } from "../middleware/auth";
import { computeNextDueAt } from "../lib/cadence";
import { serializeGroup } from "../services/serialize";

const router = Router();
router.use(requireAuth);

const groupInclude = {
  members: {
    include: {
      contact: true,
    },
    orderBy: { contact: { name: "asc" as const } },
  },
  _count: { select: { members: true } },
};

function paramId(req: { params: { id?: string } }): string {
  const id = req.params.id;
  if (!id || typeof id !== "string") {
    throw new AppError(400, "bad_request", "Missing group id");
  }
  return id;
}

async function getUserTimezone(userId: string): Promise<string> {
  const user = await prisma.user.findUniqueOrThrow({
    where: { id: userId },
    select: { timezone: true },
  });
  return user.timezone;
}

const groupBodySchema = z.object({
  name: z.string().min(1).max(120),
  notes: z.string().max(2000).nullable().optional(),
  cadenceDays: z.number().int().min(1).max(365).nullable().optional(),
  lastMessagedAt: z.string().datetime().nullable().optional(),
  contactIds: z.array(z.string().uuid()).max(200).optional(),
});

const patchSchema = groupBodySchema.partial();

async function assertOwnedContacts(userId: string, contactIds: string[]): Promise<void> {
  if (contactIds.length === 0) return;
  const unique = [...new Set(contactIds)];
  const count = await prisma.contact.count({
    where: {
      userId,
      id: { in: unique },
      archivedAt: null,
    },
  });
  if (count !== unique.length) {
    throw new AppError(
      422,
      "invalid_members",
      "Every member must be an active contact you own",
    );
  }
}

router.get(
  "/",
  asyncHandler(async (req, res) => {
    const userId = (req as AuthedRequest).userId;
    const groups = await prisma.contactGroup.findMany({
      where: { userId },
      include: groupInclude,
      orderBy: [{ nextDueAt: "asc" }, { name: "asc" }],
    });
    return res.json({ groups: groups.map((g) => serializeGroup(g)) });
  }),
);

router.post(
  "/",
  asyncHandler(async (req, res) => {
    const userId = (req as AuthedRequest).userId;
    const body = groupBodySchema.parse(req.body);
    const contactIds = [...new Set(body.contactIds ?? [])];
    await assertOwnedContacts(userId, contactIds);

    const timezone = await getUserTimezone(userId);
    const now = new Date();
    const lastMessagedAt = body.lastMessagedAt ? new Date(body.lastMessagedAt) : null;
    const cadenceDays = body.cadenceDays ?? null;
    const nextDueAt = computeNextDueAt({
      cadenceDays,
      lastContactedAt: lastMessagedAt,
      timezone,
      now,
    });

    const group = await prisma.contactGroup.create({
      data: {
        userId,
        name: body.name.trim(),
        notes: body.notes ?? null,
        cadenceDays,
        lastMessagedAt,
        nextDueAt,
        members: {
          create: contactIds.map((contactId) => ({ contactId })),
        },
      },
      include: groupInclude,
    });

    return res.status(201).json({ group: serializeGroup(group) });
  }),
);

router.get(
  "/:id",
  asyncHandler(async (req, res) => {
    const userId = (req as AuthedRequest).userId;
    const group = await prisma.contactGroup.findFirst({
      where: { id: paramId(req), userId },
      include: groupInclude,
    });
    if (!group) throw new AppError(404, "not_found", "Group not found");
    return res.json({ group: serializeGroup(group) });
  }),
);

router.patch(
  "/:id",
  asyncHandler(async (req, res) => {
    const userId = (req as AuthedRequest).userId;
    const body = patchSchema.parse(req.body);
    const existing = await prisma.contactGroup.findFirst({
      where: { id: paramId(req), userId },
    });
    if (!existing) throw new AppError(404, "not_found", "Group not found");

    if (body.contactIds !== undefined) {
      await assertOwnedContacts(userId, body.contactIds);
    }

    const timezone = await getUserTimezone(userId);
    const cadenceDays =
      body.cadenceDays !== undefined ? body.cadenceDays : existing.cadenceDays;
    const lastMessagedAt =
      body.lastMessagedAt !== undefined
        ? body.lastMessagedAt
          ? new Date(body.lastMessagedAt)
          : null
        : existing.lastMessagedAt;

    const nextDueAt = computeNextDueAt({
      cadenceDays,
      lastContactedAt: lastMessagedAt,
      timezone,
    });

    const group = await prisma.$transaction(async (tx) => {
      if (body.contactIds !== undefined) {
        const unique = [...new Set(body.contactIds)];
        await tx.contactGroupMember.deleteMany({ where: { groupId: existing.id } });
        if (unique.length > 0) {
          await tx.contactGroupMember.createMany({
            data: unique.map((contactId) => ({
              groupId: existing.id,
              contactId,
            })),
          });
        }
      }

      return tx.contactGroup.update({
        where: { id: existing.id },
        data: {
          ...(body.name !== undefined ? { name: body.name.trim() } : {}),
          ...(body.notes !== undefined ? { notes: body.notes } : {}),
          ...(body.cadenceDays !== undefined ? { cadenceDays: body.cadenceDays } : {}),
          ...(body.lastMessagedAt !== undefined ? { lastMessagedAt } : {}),
          nextDueAt,
        },
        include: groupInclude,
      });
    });

    return res.json({ group: serializeGroup(group) });
  }),
);

router.delete(
  "/:id",
  asyncHandler(async (req, res) => {
    const userId = (req as AuthedRequest).userId;
    const existing = await prisma.contactGroup.findFirst({
      where: { id: paramId(req), userId },
      select: { id: true },
    });
    if (!existing) throw new AppError(404, "not_found", "Group not found");
    await prisma.contactGroup.delete({ where: { id: existing.id } });
    return res.status(204).send();
  }),
);

/** Log that you messaged the group — advances nextDueAt from cadence. */
router.post(
  "/:id/message",
  asyncHandler(async (req, res) => {
    const userId = (req as AuthedRequest).userId;
    const body = z
      .object({
        messagedAt: z.string().datetime().optional(),
      })
      .parse(req.body ?? {});

    const existing = await prisma.contactGroup.findFirst({
      where: { id: paramId(req), userId },
    });
    if (!existing) throw new AppError(404, "not_found", "Group not found");

    const timezone = await getUserTimezone(userId);
    const messagedAt = body.messagedAt ? new Date(body.messagedAt) : new Date();
    const nextDueAt = computeNextDueAt({
      cadenceDays: existing.cadenceDays,
      lastContactedAt: messagedAt,
      timezone,
      now: messagedAt,
    });

    const group = await prisma.contactGroup.update({
      where: { id: existing.id },
      data: {
        lastMessagedAt: messagedAt,
        nextDueAt,
      },
      include: groupInclude,
    });

    return res.json({ group: serializeGroup(group) });
  }),
);

router.post(
  "/:id/snooze",
  asyncHandler(async (req, res) => {
    const userId = (req as AuthedRequest).userId;
    const body = z
      .object({ days: z.union([z.literal(1), z.literal(3), z.literal(7)]) })
      .parse(req.body);

    const existing = await prisma.contactGroup.findFirst({
      where: { id: paramId(req), userId },
    });
    if (!existing) throw new AppError(404, "not_found", "Group not found");
    if (existing.cadenceDays == null) {
      throw new AppError(422, "no_cadence", "Group has no cadence");
    }

    const nextDueAt = addDays(new Date(), body.days);
    const group = await prisma.contactGroup.update({
      where: { id: existing.id },
      data: { nextDueAt },
      include: groupInclude,
    });
    return res.json({ group: serializeGroup(group) });
  }),
);

export default router;
