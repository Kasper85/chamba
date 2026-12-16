import { Test, TestingModule } from '@nestjs/testing';
import { INestApplication, ValidationPipe } from '@nestjs/common';
import request from 'supertest';
import { AppModule } from '../src/app.module.js';
import { PrismaService } from '../src/prisma/prisma.service.js';
import { JwtAuthGuard } from '../src/auth/guards/jwt-auth.guard.js';

describe('Disputes & Support C4 Flow (e2e)', () => {
  let app: INestApplication;

  const clientUser = { id: 'c4-client-1', email: 'cliente.c4@chamba.pe', fullName: 'Ana Cliente', role: 'CLIENT' };
  const workerUser = { id: 'c4-worker-1', email: 'tecnico.c4@chamba.pe', fullName: 'Luis Técnico', role: 'WORKER' };
  const supportUser = { id: 'c4-support-1', email: 'soporte.c4@chamba.pe', fullName: 'Soporte C4', role: 'CLIENT' };
  const workerProfile = { id: 'c4-wp-1', userId: workerUser.id, user: workerUser };

  const clientWalletId = 'c4-wallet-client';
  const workerWalletId = 'c4-wallet-worker';
  const platformWalletId = 'c4-wallet-platform';

  let ledgerEntries: Array<{
    id: string;
    walletId: string;
    amount: number;
    type: string;
    jobRequestId?: string | null;
    description?: string | null;
    createdAt: Date;
  }> = [];

  let jobsMap: Record<string, any> = {};
  let disputesList: any[] = [];
  let ticketsList: any[] = [];
  let notificationsList: any[] = [];

  const balanceOf = (walletId: string) =>
    Number(
      ledgerEntries
        .filter((e) => e.walletId === walletId)
        .reduce((sum, e) => sum + e.amount, 0)
        .toFixed(2),
    );

  const mockPrisma = {
    $connect: vi.fn(),
    $disconnect: vi.fn(),
    $queryRaw: vi.fn().mockResolvedValue([{ id: 'locked' }]),
    $transaction: vi.fn().mockImplementation(async (cb: any) => cb(mockPrisma)),
    user: {
      findUnique: vi.fn().mockImplementation(async ({ where }) => {
        if (where?.id === clientUser.id) return clientUser;
        if (where?.id === workerUser.id) return workerUser;
        if (where?.id === supportUser.id) return supportUser;
        return null;
      }),
      findFirst: vi.fn().mockResolvedValue({ id: 'PLATFORM_TREASURY', email: 'treasury@chamba.pe' }),
      findMany: vi.fn().mockResolvedValue([{ id: supportUser.id }]),
    },
    wallet: {
      findUnique: vi.fn().mockImplementation(async ({ where }) => {
        if (where?.userId === clientUser.id) return { id: clientWalletId, userId: clientUser.id, currency: 'PEN' };
        if (where?.userId === workerUser.id) return { id: workerWalletId, userId: workerUser.id, currency: 'PEN' };
        if (where?.userId === 'PLATFORM_TREASURY') return { id: platformWalletId, userId: 'PLATFORM_TREASURY', currency: 'PEN' };
        return null;
      }),
      upsert: vi.fn().mockImplementation(async ({ where }) => {
        if (where?.userId === clientUser.id) return { id: clientWalletId, userId: clientUser.id, currency: 'PEN' };
        if (where?.userId === workerUser.id) return { id: workerWalletId, userId: workerUser.id, currency: 'PEN' };
        if (where?.userId === 'PLATFORM_TREASURY') return { id: platformWalletId, userId: 'PLATFORM_TREASURY', currency: 'PEN' };
        return { id: `w-${where?.userId}`, userId: where?.userId, currency: 'PEN' };
      }),
      create: vi.fn().mockImplementation(async ({ data }) => ({
        id: `w-${data.userId}`,
        userId: data.userId,
        currency: 'PEN',
      })),
    },
    ledgerEntry: {
      findFirst: vi.fn().mockImplementation(async ({ where }) => {
        return (
          ledgerEntries.find((e) => {
            if (where?.walletId && e.walletId !== where.walletId) return false;
            if (where?.jobRequestId && e.jobRequestId !== where.jobRequestId) return false;
            if (where?.type) {
              if (typeof where.type === 'string' && e.type !== where.type) return false;
              if (where.type?.in && !where.type.in.includes(e.type)) return false;
            }
            return true;
          }) ?? null
        );
      }),
      findMany: vi.fn().mockImplementation(async ({ where }) => {
        return ledgerEntries.filter((e) => {
          if (where?.walletId && e.walletId !== where.walletId) return false;
          if (where?.jobRequestId && e.jobRequestId !== where.jobRequestId) return false;
          return true;
        });
      }),
      create: vi.fn().mockImplementation(async ({ data }) => {
        const entry = {
          id: `le-${ledgerEntries.length + 1}`,
          walletId: data.walletId,
          amount: Number(data.amount),
          type: data.type,
          jobRequestId: data.jobRequestId ?? null,
          description: data.description ?? null,
          createdAt: new Date(),
        };
        ledgerEntries.push(entry);
        return entry;
      }),
    },
    jobRequest: {
      findUnique: vi.fn().mockImplementation(async ({ where }) => {
        const job = jobsMap[where?.id];
        return job ? { ...job, client: clientUser, worker: workerProfile } : null;
      }),
      update: vi.fn().mockImplementation(async ({ where, data }) => {
        if (jobsMap[where.id]) {
          jobsMap[where.id] = { ...jobsMap[where.id], ...data };
        }
        return jobsMap[where.id];
      }),
    },
    workerProfile: {
      update: vi.fn().mockResolvedValue(workerProfile),
    },
    dispute: {
      findFirst: vi.fn().mockImplementation(async ({ where }) => {
        const found = disputesList.find((d) => {
          if (where?.jobRequestId && d.jobRequestId !== where.jobRequestId) return false;
          if (where?.status?.in && !where.status.in.includes(d.status)) return false;
          return true;
        });
        if (!found) return null;
        const job = jobsMap[found.jobRequestId];
        return {
          ...found,
          openedBy: clientUser,
          jobRequest: job ? { ...job, client: clientUser, worker: workerProfile } : null,
        };
      }),
      findUnique: vi.fn().mockImplementation(async ({ where }) => {
        const found = disputesList.find((d) => d.id === where?.id);
        if (!found) return null;
        const job = jobsMap[found.jobRequestId];
        return {
          ...found,
          openedBy: clientUser,
          jobRequest: job ? { ...job, client: clientUser, worker: workerProfile } : null,
        };
      }),
      findMany: vi.fn().mockImplementation(async () =>
        disputesList.map((d) => {
          const job = jobsMap[d.jobRequestId];
          return {
            ...d,
            openedBy: clientUser,
            jobRequest: job ? { ...job, client: clientUser, worker: workerProfile } : null,
          };
        }),
      ),
      create: vi.fn().mockImplementation(async ({ data }) => {
        const created = {
          id: `disp-e2e-${disputesList.length + 1}`,
          ...data,
          appealsCount: 0,
          createdAt: new Date(),
          updatedAt: new Date(),
        };
        disputesList.push(created);
        return created;
      }),
      update: vi.fn().mockImplementation(async ({ where, data }) => {
        const idx = disputesList.findIndex((d) => d.id === where.id);
        if (idx >= 0) {
          disputesList[idx] = { ...disputesList[idx], ...data, updatedAt: new Date() };
          return disputesList[idx];
        }
        return null;
      }),
    },
    supportTicket: {
      create: vi.fn().mockImplementation(async ({ data }) => {
        const t = { id: `t-${ticketsList.length + 1}`, ...data, createdAt: new Date() };
        ticketsList.push(t);
        return t;
      }),
      updateMany: vi.fn().mockResolvedValue({ count: 1 }),
    },
    notification: {
      findFirst: vi.fn().mockResolvedValue(null),
      create: vi.fn().mockImplementation(async ({ data }) => {
        const n = { id: `n-${notificationsList.length + 1}`, ...data, createdAt: new Date() };
        notificationsList.push(n);
        return n;
      }),
    },
    deviceToken: {
      findMany: vi.fn().mockResolvedValue([]),
    },
  };

  const resetCase = (jobId: string, budget = 100) => {
    ledgerEntries = [
      { id: 'le-topup', walletId: clientWalletId, amount: 200, type: 'TOP_UP', createdAt: new Date() },
      { id: 'le-hold', walletId: clientWalletId, amount: -(budget + 2), type: 'HOLD_ESCROW', jobRequestId: jobId, createdAt: new Date() },
    ];
    jobsMap = {
      [jobId]: {
        id: jobId,
        clientId: clientUser.id,
        workerId: workerProfile.id,
        title: `Chamba ${jobId}`,
        budget,
        status: 'EN_EJECUCION',
        district: 'Chiclayo',
        isPinVerified: true,
        beforePhotoUrl: 'evidence/before.jpg',
        afterPhotoUrl: 'evidence/after.jpg',
      },
    };
    disputesList = [];
    ticketsList = [];
    notificationsList = [];
  };

  beforeAll(async () => {
    process.env.SUPPORT_EMAILS = supportUser.email;

    const moduleFixture: TestingModule = await Test.createTestingModule({
      imports: [AppModule],
    })
      .overrideProvider(PrismaService)
      .useValue(mockPrisma)
      .overrideGuard(JwtAuthGuard)
      .useValue({
        canActivate: (context: any) => {
          const req = context.switchToHttp().getRequest();
          const actor = req.headers['x-test-user'] || 'client';
          if (actor === 'worker') req.user = workerUser;
          else if (actor === 'support') req.user = supportUser;
          else req.user = clientUser;
          return true;
        },
      })
      .compile();

    app = moduleFixture.createNestApplication();
    app.setGlobalPrefix('api/v1');
    app.useGlobalPipes(new ValidationPipe({ whitelist: true, transform: true }));
    await app.init();
  });

  afterAll(async () => {
    if (app) await app.close();
  });

  it('recorrido completo: abrir disputa, soporte consulta por correo, resuelve los 3 veredictos y saldos cuadran', async () => {
    // 1. RELEASE_WORKER (S/ 100 -> técnico +92.00, cliente +0, plataforma +10.00)
    resetCase('job-c4-rel', 100);
    const openRes = await request(app.getHttpServer())
      .post('/api/v1/disputes/jobs/job-c4-rel/open')
      .set('x-test-user', 'client')
      .send({ reason: 'Demora', statement: 'Llegó tarde' })
      .expect(201);

    const dispId1 = openRes.body.dispute.id;
    expect(openRes.body.dispute.aiRecommendation).toBeTruthy();

    const summaryRes = await request(app.getHttpServer())
      .get('/api/v1/support/disputes/summary')
      .set('x-test-user', 'support')
      .expect(200);
    expect(summaryRes.body.pendingCount).toBe(1);

    await request(app.getHttpServer())
      .post(`/api/v1/disputes/${dispId1}/resolve`)
      .set('x-test-user', 'support')
      .send({ verdict: 'RELEASE_WORKER', notes: 'Evidencia completa' })
      .expect(201);

    expect(balanceOf(clientWalletId)).toBe(98);
    expect(balanceOf(workerWalletId)).toBe(92);
    expect(balanceOf(platformWalletId)).toBe(10);

    // 2. REFUND_CLIENT (S/ 100 -> cliente recupera 102.00 -> saldo 200, técnico 0)
    resetCase('job-c4-ref', 100);
    const openRes2 = await request(app.getHttpServer())
      .post('/api/v1/disputes/jobs/job-c4-ref/open')
      .set('x-test-user', 'client')
      .send({ reason: 'No vino', statement: 'No se presentó' })
      .expect(201);

    await request(app.getHttpServer())
      .post(`/api/v1/disputes/${openRes2.body.dispute.id}/resolve`)
      .set('x-test-user', 'support')
      .send({ verdict: 'REFUND_CLIENT', notes: 'Reembolso total' })
      .expect(201);

    expect(balanceOf(clientWalletId)).toBe(200);
    expect(balanceOf(workerWalletId)).toBe(0);

    // 3. SPLIT 60% técnico (S/ 100 -> técnico 55.20, cliente +40.00 -> 138.00, plataforma 6.80)
    resetCase('job-c4-split', 100);
    const openRes3 = await request(app.getHttpServer())
      .post('/api/v1/disputes/jobs/job-c4-split/open')
      .set('x-test-user', 'client')
      .send({ reason: 'Parcial', statement: 'Avanzó 60%' })
      .expect(201);

    await request(app.getHttpServer())
      .post(`/api/v1/disputes/${openRes3.body.dispute.id}/resolve`)
      .set('x-test-user', 'support')
      .send({ verdict: 'SPLIT', workerSplitPercent: 60, notes: 'Avance parcial 60%' })
      .expect(201);

    expect(balanceOf(clientWalletId)).toBe(138);
    expect(balanceOf(workerWalletId)).toBe(55.2);
    expect(balanceOf(platformWalletId)).toBe(6.8);
  });
});
