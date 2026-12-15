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

    // Every active contact appears on Home (reach-out, upcoming, or warm).
    const [activeCount, contacts] = await Promise.all([
      prisma.contact.count({
        where: { userId, archivedAt: null },
      }),
      prisma.contact.findMany({
        where: { userId, archivedAt: null },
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

    return res.json({ overdue, due, upcoming, warm, activeCount, okCount });
  }),
);

export default router;
