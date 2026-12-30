-- AlterTable
ALTER TABLE "schools" ADD COLUMN     "registration_code" TEXT;

-- AlterTable
ALTER TABLE "employees" ADD COLUMN     "approval" "RequestStatus" NOT NULL DEFAULT 'APPROVED';

-- CreateIndex
CREATE UNIQUE INDEX "schools_registration_code_key" ON "schools"("registration_code");
