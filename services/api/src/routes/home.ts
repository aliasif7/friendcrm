import { Router } from "express";
import { prisma } from "../lib/prisma";
import { asyncHandler } from "../middleware/asyncHandler";
import { requireAuth, AuthedRequest } from "../middleware/auth";
import { homeBucket } from "../lib/cadence";
import { serializeContact, serializeGroup } from "../services/serialize";

const router = Router();
router.use(requireAuth);

const groupInclude = {
  members: {
    include: { contact: true },
    orderBy: { contact: { name: "asc" as const } },
  },
  _count: { select: { members: true } },
};

router.get(
  "/",
  asyncHandler(async (req, res) => {
    const userId = (req as AuthedRequest).userId;

    // Every active contact appears on Home (reach-out, upcoming, or warm).
    // Due groups are listed separately so a circle reminder is not buried.
    const [activeCount, contacts, groups] = await Promise.all([
      prisma.contact.count({
        where: { userId, archivedAt: null },
      }),
      prisma.contact.findMany({
        where: { userId, archivedAt: null },
        orderBy: [{ nextDueAt: "asc" }, { name: "asc" }],
      }),
      prisma.contactGroup.findMany({
        where: { userId },
        include: groupInclude,
        orderBy: [{ nextDueAt: "asc" }, { name: "asc" }],
      }),
    ]);

    const now = new Date();
    const overdue = [];
    const due = [];
    const upcoming = [];
    const warm = [];
    let okCount = 0;

    for (const c of contacts) {
      const bucket = homeBucket({
        cadenceDays: c.cadenceDays,
        lastContactedAt: c.lastContactedAt,
        nextDueAt: c.nextDueAt,
        archivedAt: c.archivedAt,
        now,
      });
      const dto = serializeContact(c, now);
      if (bucket === "overdue") overdue.push(dto);
      else if (bucket === "due") due.push(dto);
      else if (bucket === "upcoming") upcoming.push(dto);
      else {
        // ok, or no cadence — shown under Warm connections (no silent omissions).
        warm.push(dto);
        if (bucket === "ok") okCount += 1;
      }
    }

    warm.sort((a, b) => a.name.localeCompare(b.name, undefined, { sensitivity: "base" }));

    const dueGroups = [];
    const upcomingGroups = [];
    for (const g of groups) {
      const dto = serializeGroup(g, now);
      if (dto.homeBucket === "overdue" || dto.homeBucket === "due") {
        dueGroups.push(dto);
      } else if (dto.homeBucket === "upcoming") {
        upcomingGroups.push(dto);
      }
    }

    return res.json({
      overdue,
      due,
      upcoming,
      warm,
      activeCount,
      okCount,
      dueGroups,
      upcomingGroups,
    });
  }),
);

export default router;
