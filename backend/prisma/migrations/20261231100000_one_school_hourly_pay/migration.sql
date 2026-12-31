-- Jenjang pindah dari sekolah ke karyawan.
ALTER TABLE "employees" ADD COLUMN "level_id" UUID;
UPDATE "employees" e SET "level_id" = s."level_id" FROM "schools" s WHERE s."id" = e."school_id";
ALTER TABLE "employees" ALTER COLUMN "level_id" SET NOT NULL;
ALTER TABLE "employees" ADD CONSTRAINT "employees_level_id_fkey" FOREIGN KEY ("level_id") REFERENCES "school_levels"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

ALTER TABLE "work_schedules" ADD COLUMN "level_id" UUID;
ALTER TABLE "work_schedules" ADD CONSTRAINT "work_schedules_level_id_fkey" FOREIGN KEY ("level_id") REFERENCES "school_levels"("id") ON DELETE SET NULL ON UPDATE CASCADE;

-- Beberapa sekolah digabung menjadi satu: yang karyawannya terbanyak dipertahankan, sisanya hanya diarsipkan.
DO $$
DECLARE keep UUID; others UUID[]; t TEXT;
BEGIN
  SELECT s."id" INTO keep FROM "schools" s WHERE s."deleted_at" IS NULL
    ORDER BY (SELECT count(*) FROM "employees" e WHERE e."school_id" = s."id" AND e."deleted_at" IS NULL) DESC, s."created_at" LIMIT 1;
  SELECT array_agg(s."id") INTO others FROM "schools" s WHERE s."deleted_at" IS NULL AND s."id" <> keep;
  IF others IS NOT NULL THEN
    -- Jadwal yang dulu untuk satu sekolah kini hanya untuk jenjangnya.
    UPDATE "work_schedules" w SET "level_id" = s."level_id" FROM "schools" s
      WHERE s."id" = w."school_id" AND w."employee_id" IS NULL AND (s."id" = keep OR s."id" = ANY(others));
    DELETE FROM "attendance_methods" WHERE "school_id" = ANY(others);
    FOREACH t IN ARRAY ARRAY['users','employees','employee_assignments','work_schedules','attendance_locations','attendance_records','attendance_corrections','qr_tokens','leave_requests','payroll_records','audit_logs'] LOOP
      EXECUTE format('UPDATE %I SET "school_id" = $1 WHERE "school_id" = ANY($2)', t) USING keep, others;
    END LOOP;
    UPDATE "schools" SET "active" = false, "deleted_at" = now(), "registration_code" = NULL WHERE "id" = ANY(others);
  END IF;
END $$;

ALTER TABLE "schools" DROP CONSTRAINT "schools_level_id_fkey";
ALTER TABLE "schools" DROP COLUMN "level_id";

-- Gaji per jam.
ALTER TABLE "schools" ADD COLUMN "hourly_rate" INTEGER NOT NULL DEFAULT 15000;
ALTER TABLE "payroll_settings" ADD COLUMN "hourly_rate" INTEGER;
