import { createApp } from "./app";
import { env } from "./lib/env";
import { logger } from "./lib/logger";
import { startDueNotificationWorker } from "./jobs/scheduler";

const app = createApp();

app.listen(env.PORT, () => {
  logger.info({ port: env.PORT }, "Friend CRM API listening");
  if (env.EMBED_WORKER) {
    startDueNotificationWorker();
  }
});
