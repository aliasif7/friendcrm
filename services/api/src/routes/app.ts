import { Router } from "express";
import { env } from "../lib/env";
import { appVersionPayload } from "../lib/appVersion";

/**
 * Public app metadata for clients (no auth).
 * Used by Ember to force-update older TestFlight / Play builds.
 */
const router = Router();

router.get("/version", (_req, res) => {
  res.json(appVersionPayload(env));
});

export default router;
