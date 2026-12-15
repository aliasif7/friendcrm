-- CreateEnum
CREATE TYPE "ReachOutKind" AS ENUM ('reach_out', 'snooze');

-- AlterTable
ALTER TABLE "reach_out_events" ADD COLUMN "kind" "ReachOutKind" NOT NULL DEFAULT 'reach_out';
ALTER TABLE "reach_out_events" ADD COLUMN "snooze_days" INTEGER;
