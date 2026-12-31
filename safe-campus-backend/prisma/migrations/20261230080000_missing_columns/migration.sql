-- Columns that exist in schema.prisma but were never recorded in a migration.
-- IF NOT EXISTS: safe whether or not they were already added by hand.
ALTER TABLE "HAZARD_REPORT"
  ADD COLUMN IF NOT EXISTS "AudioURL" TEXT,
  ADD COLUMN IF NOT EXISTS "AiConfidence" DOUBLE PRECISION,
  ADD COLUMN IF NOT EXISTS "Transcript" TEXT,
  ADD COLUMN IF NOT EXISTS "TriageSource" TEXT DEFAULT 'MANUAL';

ALTER TABLE "MAINTENANCE_TASK" ADD COLUMN IF NOT EXISTS "TechnicianSignature" TEXT;
ALTER TABLE "INSPECTION" ADD COLUMN IF NOT EXISTS "SupervisorSignature" TEXT;
