import { describe, it, expect, beforeEach } from 'vitest';
import { Test, TestingModule } from '@nestjs/testing';
import { ConfigService } from '@nestjs/config';
import { StorageService } from './storage.service.js';

describe('StorageService', () => {
  let service: StorageService;

  beforeEach(async () => {
    const module: TestingModule = await Test.createTestingModule({
      providers: [
        StorageService,
        {
          provide: ConfigService,
          useValue: {
            get: (key: string, defaultValue?: any) => {
              const mockConfig: Record<string, any> = {
                R2_ACCOUNT_ID: 'test-account-123',
                R2_ACCESS_KEY_ID: 'test-key-id',
                R2_SECRET_ACCESS_KEY: 'test-secret-key',
                R2_BUCKET_NAME: 'chamba-test-bucket',
                R2_PUBLIC_URL: 'https://pub-chamba.test.dev',
              };
              return mockConfig[key] ?? defaultValue;
            },
          },
        },
      ],
    }).compile();

    service = module.get<StorageService>(StorageService);
  });

  it('debe estar definido', () => {
    expect(service).toBeDefined();
  });

  it('debe generar una Presigned URL válida y segura para Cloudflare R2', async () => {
    const res = await service.createPresignedUploadUrl({
      filename: 'foto_fuga.jpg',
      contentType: 'image/jpeg',
      folder: 'diagnostics',
    });

    expect(res).toBeDefined();
    expect(res.uploadUrl).toContain('https://');
    expect(res.uploadUrl).toContain('X-Amz-Signature=');
    expect(res.uploadUrl).toContain('X-Amz-Expires=900');
    expect(res.fileKey).toMatch(/^diagnostics\/[0-9a-f-]+-foto_fuga\.jpg$/);
    expect(res.publicUrl).toBe(`https://pub-chamba.test.dev/${res.fileKey}`);
    expect(res.contentType).toBe('image/jpeg');
    expect(res.expiresIn).toBe(900);
  });

  it('no firma un checksum de archivo vacío en la URL de subida', async () => {
    const res = await service.createPresignedUploadUrl({
      filename: 'foto.jpg',
      contentType: 'image/jpeg',
      folder: 'diagnostics',
    });

    expect(res.uploadUrl).not.toContain('x-amz-checksum');
    expect(res.uploadUrl).not.toContain('x-amz-sdk-checksum-algorithm');
  });

  it('debe sanitizar nombres de archivo sospechosos o con caracteres especiales', async () => {
    const res = await service.createPresignedUploadUrl({
      filename: '../../malicious script & <tag>.png',
      contentType: 'image/png',
      folder: 'evidence',
    });

    expect(res.fileKey).toMatch(/^evidence\/[0-9a-f-]+-malicious_script_tag\.png$/);
    expect(res.fileKey).not.toContain('../');
    expect(res.fileKey).not.toContain('<tag>');
  });

  it('L9: lanza ServiceUnavailableException cuando faltan las variables R2_* en lugar de firmar URL falsa', async () => {
    const { ServiceUnavailableException } = await import('@nestjs/common');
    const unconfiguredModule: TestingModule = await Test.createTestingModule({
      providers: [
        StorageService,
        {
          provide: ConfigService,
          useValue: {
            get: () => undefined,
          },
        },
      ],
    }).compile();

    const unconfiguredService = unconfiguredModule.get<StorageService>(StorageService);
    await expect(
      unconfiguredService.createPresignedUploadUrl({
        filename: 'foto.jpg',
        contentType: 'image/jpeg',
        folder: 'diagnostics',
      }),
    ).rejects.toThrow(ServiceUnavailableException);
  });

  describe('createPresignedReadUrl (URLs de lectura firmadas)', () => {
    it('firma una clave relativa con GetObjectCommand y caducidad de 1 hora (3600s)', async () => {
      const signed = await service.createPresignedReadUrl('evidence/abc-foto.jpg');

      expect(signed).toBeTruthy();
      expect(signed).toContain('https://');
      expect(signed).toContain('evidence/abc-foto.jpg');
      expect(signed).toContain('X-Amz-Signature=');
      expect(signed).toContain('X-Amz-Expires=3600');
    });

    it('quita el prefijo R2_PUBLIC_URL de filas antiguas y firma la clave', async () => {
      const signed = await service.createPresignedReadUrl(
        'https://pub-chamba.test.dev/diagnostics/old-photo.jpg',
      );

      expect(signed).toBeTruthy();
      expect(signed).not.toContain('pub-chamba.test.dev');
      expect(signed).toContain('diagnostics/old-photo.jpg');
      expect(signed).toContain('X-Amz-Signature=');
      expect(signed).toContain('X-Amz-Expires=3600');
    });

    it('funciona sin R2_PUBLIC_URL y quita /<bucket>/ de URLs privadas guardadas', async () => {
      const noPublicUrlModule: TestingModule = await Test.createTestingModule({
        providers: [
          StorageService,
          {
            provide: ConfigService,
            useValue: {
              get: (key: string, defaultValue?: any) => {
                const mockConfig: Record<string, any> = {
                  R2_ACCOUNT_ID: 'test-account-123',
                  R2_ACCESS_KEY_ID: 'test-key-id',
                  R2_SECRET_ACCESS_KEY: 'test-secret-key',
                  R2_BUCKET_NAME: 'chamba-test-bucket',
                };
                return mockConfig[key] ?? defaultValue;
              },
            },
          },
        ],
      }).compile();

      const noPublicService = noPublicUrlModule.get<StorageService>(StorageService);
      const signed = await noPublicService.createPresignedReadUrl(
        'https://test-account-123.r2.cloudflarestorage.com/chamba-test-bucket/evidence/before-1.jpg',
      );

      expect(signed).toBeTruthy();
      expect(signed).toContain('evidence/before-1.jpg');
      expect(signed).toContain('X-Amz-Signature=');
      expect(signed).toContain('X-Amz-Expires=3600');
    });

    it('devuelve null para valores vacíos o nulos', async () => {
      expect(await service.createPresignedReadUrl(null)).toBeNull();
      expect(await service.createPresignedReadUrl(undefined)).toBeNull();
      expect(await service.createPresignedReadUrl('   ')).toBeNull();
    });
  });
});
