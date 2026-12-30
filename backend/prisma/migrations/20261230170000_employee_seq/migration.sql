-- AlterTable
ALTER TABLE "employees" ADD COLUMN     "seq" SERIAL NOT NULL;

-- CreateIndex
CREATE UNIQUE INDEX "employees_seq_key" ON "employees"("seq");
