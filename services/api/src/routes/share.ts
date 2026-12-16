import { Router } from "express";
import { z } from "zod";
import { prisma } from "../lib/prisma";
import { asyncHandler } from "../middleware/asyncHandler";
import { requireAuth, AuthedRequest } from "../middleware/auth";
import { interpretShare } from "../services/shareInterpret";
import { matchContacts } from "../services/shareInterpretCore";

const router = Router();
router.use(requireAuth);

const interpretSchema = z
  .object({
    text: z.string().max(8_000).nullable().optional(),
    imageBase64: z.string().max(5_500_000).nullable().optional(),
    imageMediaType: z
      .enum(["image/jpeg", "image/png", "image/webp", "image/gif"])
      .nullable()
      .optional(),
  })
  .refine((v) => Boolean(v.text?.trim()) || Boolean(v.imageBase64?.trim()), {
    message: "Provide text and/or imageBase64",
  });

/** POST /v1/share/interpret — parse a LinkedIn share / screenshot and match friends. */
router.post(
  "/interpret",
  asyncHandler(async (req, res) => {
    const userId = (req as AuthedRequest).userId;
    const body = interpretSchema.parse(req.body);

    const extract = await interpretShare({
      text: body.text,
      imageBase64: body.imageBase64,
      imageMediaType: body.imageMediaType,
    });

    const contacts = await prisma.contact.findMany({
      where: { userId },
    });
    const matches = matchContacts(contacts, extract);

    return res.json({ extract, matches });
  }),
);

export default router;
