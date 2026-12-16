import { Test, TestingModule } from '@nestjs/testing';
import { INestApplication, ValidationPipe } from '@nestjs/common';
import request from 'supertest';
import { AppModule } from '../src/app.module.js';
import { PrismaService } from '../src/prisma/prisma.service.js';
import { JwtAuthGuard } from '../src/auth/guards/jwt-auth.guard.js';

describe('Signed Photos API Flow (e2e - C3)', () => {
  let app: INestApplication;

  const clientUser = { id: 'client-e2e-1', email: 'cliente@chamba.pe', fullName: 'Ana Cliente', role: 'CLIENT' };
  const workerUser = { id: 'worker-e2e-1', email: 'tecnico@chamba.pe', fullName: 'Luis Técnico', role: 'WORKER' };
  const outsiderUser = { id: 'outsider-e2e-1', email: 'ajeno@chamba.pe', fullName: 'Tercero Ajeno', role: 'WORKER' };
  const workerProfile = { id: 'wp-e2e-1', userId: workerUser.id, user: workerUser };

  const storedBeforeUrl = 'http://10.0.2.2:4568/chamba-uploads/evidence/before-e2e.jpg';

  let jobState: any = {
    id: 'job-e2e-c3',
    clientId: clientUser.id,
    workerId: workerProfile.id,
    title: 'Reparación de tubería',
    description: 'Fuga bajo lavadero',
    category: 'Gasfitería',
    budget: 80,
    agreedPrice: 80,
    status: 'EN_SITIO',
    district: 'Miraflores',
    address: 'Av. Larco 123',
    reference: 'Edificio B',
    securityPin: '1234',
    isPinVerified: true,
    pinAttempts: 0,
    pinLockedUntil: null,
    beforePhotoUrl: null,
    afterPhotoUrl: null,
    createdAt: new Date(),
    updatedAt: new Date(),
    client: clientUser,
    worker: workerProfile,
    bids: [],
  };

  const mockPrisma = {
    $connect: vi.fn(),
    $disconnect: vi.fn(),
    jobRequest: {
      findUnique: vi.fn().mockImplementation(async ({ where }) => {
        if (where?.id === jobState.id) return { ...jobState };
        return null;
      }),
      findMany: vi.fn().mockImplementation(async () => [{ ...jobState }]),
      update: vi.fn().mockImplementation(async ({ data }) => {
        jobState = { ...jobState, ...data, updatedAt: new Date() };
        return { ...jobState };
      }),
    },
    workerProfile: {
      findUnique: vi.fn().mockImplementation(async ({ where }) => {
        if (where?.userId === workerUser.id) return { ...workerProfile };
        return null;
      }),
    },
    ledgerEntry: {
      findFirst: vi.fn().mockImplementation(async ({ where }) => {
        if (where?.type === 'HOLD_ESCROW') {
          return { id: 'hold-e2e-1', type: 'HOLD_ESCROW', amount: -82 };
        }
        return null;
      }),
    },
    notification: {
      findFirst: vi.fn().mockResolvedValue(null),
      create: vi.fn().mockImplementation(async ({ data }) => ({
        id: 'notif-e2e-1',
        isRead: false,
        readAt: null,
        createdAt: new Date(),
        ...data,
      })),
    },
  };

  beforeAll(async () => {
    const moduleFixture: TestingModule = await Test.createTestingModule({
      imports: [AppModule],
    })
      .overrideProvider(PrismaService)
      .useValue(mockPrisma)
      .overrideGuard(JwtAuthGuard)
      .useValue({
        canActivate: (ctx: any) => {
          const req = ctx.switchToHttp().getRequest();
          const uid = req.headers['x-test-user-id'] || clientUser.id;
          const role = req.headers['x-test-role'] || 'CLIENT';
          req.user = { id: uid, role };
          return true;
        },
      })
      .compile();

    app = moduleFixture.createNestApplication();
    app.useGlobalPipes(new ValidationPipe({ transform: true, whitelist: true }));
    await app.init();
  });

  afterAll(async () => {
    if (app) {
      await app.close();
    }
  });

  it('técnico sube foto "antes", cliente pide la chamba y recibe URL firmada; tercero no la recibe', async () => {
    const phaseRes = await request(app.getHttpServer())
      .put(`/jobs/${jobState.id}/phase`)
      .set('x-test-user-id', workerUser.id)
      .set('x-test-role', 'WORKER')
      .send({
        phase: 'EN_EJECUCION',
        photoBefore: storedBeforeUrl,
      })
      .expect(200);

    // En BD se guarda la URL sin firma
    expect(jobState.beforePhotoUrl).toBe(storedBeforeUrl);
    // La respuesta ya viene firmada
    expect(phaseRes.body.beforePhotoUrl).not.toBe(storedBeforeUrl);
    expect(phaseRes.body.beforePhotoUrl).toContain('X-Amz-Signature=');
    expect(phaseRes.body.beforePhotoUrl).toContain('X-Amz-Expires=3600');

    // Cliente pide la chamba por ID y recibe la URL firmada
    const clientOneRes = await request(app.getHttpServer())
      .get(`/jobs/${jobState.id}`)
      .set('x-test-user-id', clientUser.id)
      .set('x-test-role', 'CLIENT')
      .expect(200);

    expect(clientOneRes.body.beforePhotoUrl).not.toBe(storedBeforeUrl);
    expect(clientOneRes.body.beforePhotoUrl).toContain('X-Amz-Signature=');
    expect(clientOneRes.body.beforePhotoUrl).toContain('evidence/before-e2e.jpg');

    // Cliente lista sus chambas y también recibe la URL firmada
    const clientListRes = await request(app.getHttpServer())
      .get('/jobs?role=client')
      .set('x-test-user-id', clientUser.id)
      .set('x-test-role', 'CLIENT')
      .expect(200);

    expect(clientListRes.body[0].beforePhotoUrl).toContain('X-Amz-Signature=');

    // Un tercero en estado público BUSCANDO no recibe la foto privada
    jobState.status = 'BUSCANDO';
    const outsiderRes = await request(app.getHttpServer())
      .get(`/jobs/${jobState.id}`)
      .set('x-test-user-id', outsiderUser.id)
      .set('x-test-role', 'WORKER')
      .expect(200);

    expect(outsiderRes.body.beforePhotoUrl).toBeNull();
  });
});
