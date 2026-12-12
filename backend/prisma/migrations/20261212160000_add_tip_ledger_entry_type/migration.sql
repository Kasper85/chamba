-- Agregar tipo TIP a LedgerEntryType para propinas atómicas en el ledger (sin tocar índices PostGIS)
ALTER TYPE "LedgerEntryType" ADD VALUE IF NOT EXISTS 'TIP';
