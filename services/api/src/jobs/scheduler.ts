import { env } from "../lib/env";
import { logger } from "../lib/logger";
import { runDueNotificationsJob } from "./dueNotifications";
import { runGroupDueNotificationsJob } from "./groupDueNotifications";
import { runDailyRemindersJob } from "./dailyReminders";

let timer: NodeJS.Timeout | null = null;
let running = false;

export function startDueNotificationWorker() {
  if (!env.WORKER_ENABLED) {
    logger.info("Due-notification worker disabled (WORKER_ENABLED=false)");
    return;
  }
  if (timer) return;

  const tick = async () => {
    if (running) {
      logger.warn("Due-notification job still running; skipping tick");
      return;
    }
    running = true;
    try {
      await runDueNotificationsJob();
      await runGroupDueNotificationsJob();
      await runDailyRemindersJob();
    } catch (err) {
      logger.error({ err }, "Due-notification job crashed");
    } finally {
      running = false;
    }
  };

  logger.info(
    { intervalMs: env.WORKER_INTERVAL_MS },
    "Starting due-notification worker",
  );
  // Run once shortly after boot, then on interval
  setTimeout(() => {
    void tick();
  }, 5_000);
  timer = setInterval(() => {
    void tick();
  }, env.WORKER_INTERVAL_MS);
  timer.unref?.();
}

export function stopDueNotificationWorker() {
  if (timer) {
    clearInterval(timer);
    timer = null;
  }
}
