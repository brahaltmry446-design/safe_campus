-- Additive migration: all existing rows and inspection history are preserved.
ALTER TABLE "MAINTENANCE_TASK" ADD COLUMN "AssignmentNotes" TEXT;
ALTER TABLE "INSPECTION"
  ADD COLUMN "InspectionNotes" TEXT,
  ADD COLUMN "InspectedEmployeeID" TEXT,
  ADD COLUMN "ReassignedEmployeeID" TEXT,
  ADD COLUMN "EvidenceMime" TEXT;

CREATE TABLE "INSPECTION_EVIDENCE" (
  "InspectionID" INTEGER NOT NULL,
  "PhotoBase64" TEXT NOT NULL,
  CONSTRAINT "INSPECTION_EVIDENCE_pkey" PRIMARY KEY ("InspectionID"),
  CONSTRAINT "INSPECTION_EVIDENCE_InspectionID_fkey" FOREIGN KEY ("InspectionID")
    REFERENCES "INSPECTION"("InspectionID") ON DELETE CASCADE ON UPDATE CASCADE
);
