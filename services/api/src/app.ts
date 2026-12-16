import express from "express";
import cors from "cors";
import helmet from "helmet";
import pinoHttp from "pino-http";
import { env } from "./lib/env";
import { logger } from "./lib/logger";
import { sendError } from "./lib/errors";
import authRoutes from "./routes/auth";
import meRoutes from "./routes/me";
import contactsRoutes from "./routes/contacts";
import groupsRoutes from "./routes/groups";
import homeRoutes from "./routes/home";
import shareRoutes from "./routes/share";
import appRoutes from "./routes/app";
import testReminderRoutes from "./temporary/testReminder";
import { asyncHandler } from "./middleware/asyncHandler";
import { runDueNotificationsJob } from "./jobs/dueNotifications";
import { runGroupDueNotificationsJob } from "./jobs/groupDueNotifications";
import { runDailyRemindersJob } from "./jobs/dailyReminders";
import { requireAuth } from "./middleware/auth";
import { getPushMode } from "./services/push";

export function createApp() {
  const app = express();

  app.use(helmet());
  app.use(
    cors({
      origin: env.CORS_ORIGIN === "*" ? true : env.CORS_ORIGIN.split(","),
    }),
  );
  // Share-to-Ember screenshots arrive as compressed JPEG base64 (~few MB).
  app.use(express.json({ limit: "6mb" }));
  app.use(
    pinoHttp({
      logger,
      autoLogging: {
        ignore: (req) => req.url === "/healthz",
      },
    }),
  );

  app.get("/healthz", (_req, res) => {
    res.json({
      ok: true,
      service: "friendcrm-api",
      push: { mode: getPushMode() },
      minIosBuildNumber: env.MIN_IOS_BUILD_NUMBER,
      minAndroidBuildNumber: env.MIN_ANDROID_BUILD_NUMBER,
    });
  });

  app.use("/v1/app", appRoutes);
  app.use("/v1/auth", authRoutes);
  app.use("/v1/me", meRoutes);
  // TEMPORARY: POST /v1/me/test-reminder. Remove with src/temporary/testReminder.ts.
  app.use("/v1/me", testReminderRoutes);
  app.use("/v1/contacts", contactsRoutes);
  app.use("/v1/groups", groupsRoutes);
  app.use("/v1/home", homeRoutes);
  app.use("/v1/share", shareRoutes);

  // Manual trigger for local/dev ops (auth required)
  app.post(
    "/v1/admin/run-due-notifications",
    requireAuth,
    asyncHandler(async (_req, res) => {
      if (env.NODE_ENV === "production") {
        return res.status(404).json({ error: { code: "not_found", message: "Not found" } });
      }
      const summary = await runDueNotificationsJob();
      const groups = await runGroupDueNotificationsJob();
      const daily = await runDailyRemindersJob();
      return res.json({ summary, groups, daily });
    }),
  );

  app.use((_req, res) => {
    res.status(404).json({ error: { code: "not_found", message: "Not found" } });
  });

  app.use(
    (
      err: unknown,
      _req: express.Request,
      res: express.Response,
      _next: express.NextFunction,
    ) => {
      sendError(res, err);
    },
  );

  return app;
}
