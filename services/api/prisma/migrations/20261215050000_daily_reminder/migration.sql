-- Optional daily reminder preference. Default off so existing users keep current behavior.
ALTER TABLE "users" ADD COLUMN "daily_reminder_enabled" BOOLEAN NOT NULL DEFAULT false;
ALTER TABLE "users" ADD COLUMN "daily_reminder_time" TEXT NOT NULL DEFAULT '09:00';
ALTER TABLE "users" ADD COLUMN "last_daily_reminder_date" TEXT;
