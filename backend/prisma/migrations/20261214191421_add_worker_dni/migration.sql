-- DropIndex
DROP INDEX "worker_profiles_location_idx";

-- AlterTable
ALTER TABLE "worker_profiles" ADD COLUMN     "dni" TEXT;
