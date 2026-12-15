import { ConflictException, NotFoundException } from '@nestjs/common';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import { UsersService } from './users.service.js';

describe('UsersService', () => {
  let service: UsersService;
  const mockPrisma = {
    user: {
      findUnique: vi.fn(),
      delete: vi.fn(),
    },
    jobRequest: {
      findFirst: vi.fn(),
    },
  };

  beforeEach(() => {
    vi.clearAllMocks();
    service = new UsersService(mockPrisma as never);
  });

  it('lanza NotFoundException si el usuario no existe al eliminar cuenta', async () => {
    mockPrisma.user.findUnique.mockResolvedValue(null);

    await expect(service.deleteMe('user-404')).rejects.toThrow(NotFoundException);
  });

  it('rechaza eliminar cuenta si hay una chamba activa o en disputa', async () => {
    mockPrisma.user.findUnique.mockResolvedValue({
      id: 'user-1',
      workerProfile: { id: 'wp-1' },
    });
    mockPrisma.jobRequest.findFirst.mockResolvedValue({
      id: 'job-1',
      status: 'EN_EJECUCION',
    });

    await expect(service.deleteMe('user-1')).rejects.toThrow(ConflictException);
    expect(mockPrisma.user.delete).not.toHaveBeenCalled();
  });

  it('elimina al usuario si no tiene chambas activas ni disputas', async () => {
    mockPrisma.user.findUnique.mockResolvedValue({
      id: 'user-1',
      workerProfile: null,
    });
    mockPrisma.jobRequest.findFirst.mockResolvedValue(null);
    mockPrisma.user.delete.mockResolvedValue({ id: 'user-1' });

    const res = await service.deleteMe('user-1');

    expect(res.success).toBe(true);
    expect(mockPrisma.user.delete).toHaveBeenCalledWith({ where: { id: 'user-1' } });
  });
});
