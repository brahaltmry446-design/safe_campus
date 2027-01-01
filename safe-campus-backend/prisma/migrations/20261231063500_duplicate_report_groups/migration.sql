-- Preserve every student submission; only the root is a maintenance incident.
ALTER TABLE "HAZARD_REPORT"
  ADD COLUMN "DuplicateOfReportID" TEXT,
  ADD COLUMN "DuplicateMatchMethod" TEXT,
  ADD COLUMN "DuplicateLocationKey" TEXT;

ALTER TABLE "HAZARD_REPORT" ADD CONSTRAINT "HAZARD_REPORT_DuplicateOfReportID_fkey"
  FOREIGN KEY ("DuplicateOfReportID") REFERENCES "HAZARD_REPORT"("ReportID")
  ON DELETE RESTRICT ON UPDATE CASCADE;
ALTER TABLE "HAZARD_REPORT" ADD CONSTRAINT "HAZARD_REPORT_duplicate_not_self"
  CHECK ("DuplicateOfReportID" IS NULL OR "DuplicateOfReportID" <> "ReportID");

CREATE INDEX "HAZARD_REPORT_DuplicateOfReportID_idx" ON "HAZARD_REPORT"("DuplicateOfReportID");
CREATE INDEX "HAZARD_REPORT_incident_lookup_idx"
  ON "HAZARD_REPORT"("LocationID", "CategoryID", "CurrentStatus", "SubmissionDate");

CREATE INDEX "HAZARD_REPORT_duplicate_lookup_idx"
  ON "HAZARD_REPORT"("DuplicateLocationKey", "CurrentStatus", "SubmissionDate");

-- Serialize simultaneous reports of the same room, category and risk.
CREATE TABLE "REPORT_DUPLICATE_LOCK" (
  "LockKey" TEXT NOT NULL,
  "TouchedAt" TIMESTAMP(3) NOT NULL,
  CONSTRAINT "REPORT_DUPLICATE_LOCK_pkey" PRIMARY KEY ("LockKey")
);
