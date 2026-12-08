import { Router } from "express";
import { prisma } from "../lib/prisma";
import { asyncHandler } from "../middleware/asyncHandler";
import { requireAuth, AuthedRequest } from "../middleware/auth";
import { homeBucket } from "../lib/cadence";
import { serializeContact } from "../services/serialize";

const router = Router();
router.use(requireAuth);

router.get(
  "/",
  asyncHandler(async (req, res) => {
    const userId = (req as AuthedRequest).userId;

    // Active contacts (any cadence) — used by the client so "first contact" empty
    // state is not shown when Home buckets are empty but Contacts already has people
    // (e.g. no cadence, or homeBucket === "ok").
    const [activeCount, contacts] = await Promise.all([
      prisma.contact.count({
        where: { userId, archivedAt: null },
      }),
      prisma.contact.findMany({
        where: { userId, archivedAt: null, cadenceDays: { not: null } },
        orderBy: [{ nextDueAt: "asc" }, { name: "asc" }],
      }),
    ]);

    const now = new Date();
    const overdue = [];
    const due = [];
    const upcoming = [];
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
      else if (bucket === "ok") okCount += 1;
    }

    return res.json({ overdue, due, upcoming, activeCount, okCount });
  }),
);

export default router;
