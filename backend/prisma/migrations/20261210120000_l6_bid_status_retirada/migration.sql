-- L6: Agregar estado RETIRADA a BidStatus (sin índice único, sin tocar índices PostGIS)
ALTER TYPE "BidStatus" ADD VALUE IF NOT EXISTS 'RETIRADA';
