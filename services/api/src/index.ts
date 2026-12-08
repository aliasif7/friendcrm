import { createApp } from "./app";
import { env } from "./lib/env";
import { logger } from "./lib/logger";
import { startDueNotificationWorker } from "./jobs/scheduler";

const app = createApp();

// Bind all interfaces so Docker / Railway / Fly can reach the process.
app.listen(env.PORT, "0.0.0.0", () => {
  logger.info({ port: env.PORT }, "Friend CRM API listening");
  if (env.EMBED_WORKER) {
    startDueNotificationWorker();
  }
});
