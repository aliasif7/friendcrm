-- Life updates (LinkedIn Phase 1): timeline entries that are not hellos or snoozes.
ALTER TYPE "ReachOutKind" ADD VALUE 'life_update';

ALTER TABLE "reach_out_events"
  ADD COLUMN "update_type" TEXT,
  ADD COLUMN "source_url" TEXT;
