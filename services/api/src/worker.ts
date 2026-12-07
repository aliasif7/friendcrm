import { logger } from "./lib/logger";
import { startDueNotificationWorker } from "./jobs/scheduler";

logger.info("Starting Friend CRM due-notification worker process");
startDueNotificationWorker();

// Keep process alive
setInterval(() => {
  // heartbeat noop
}, 60_000).unref();
