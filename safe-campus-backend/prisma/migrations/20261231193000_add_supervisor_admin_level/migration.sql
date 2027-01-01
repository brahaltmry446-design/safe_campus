ALTER TABLE "SUPERVISOR"
ADD COLUMN "AdminLevel" TEXT NOT NULL DEFAULT 'supervisor';

UPDATE "SUPERVISOR"
SET "AdminLevel" = 'super_admin'
WHERE "SupervisorID" = '1015';
