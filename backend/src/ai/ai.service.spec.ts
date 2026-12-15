import { describe, it, expect, beforeEach, vi } from 'vitest';
import { Test, TestingModule } from '@nestjs/testing';
import { ServiceUnavailableException } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { AiService } from './ai.service.js';

describe('AiService (V9 - IA sin inventos)', () => {
  let service: AiService;

  beforeEach(async () => {
    const module: TestingModule = await Test.createTestingModule({
      providers: [
        AiService,
        {
          provide: ConfigService,
          useValue: {
            get: (key: string, defaultValue?: any) => {
              const mockConfig: Record<string, any> = {
                GEMINI_API_KEY: '',
                GEMINI_MODEL: 'gemini-2.5-flash',
              };
              return mockConfig[key] ?? defaultValue;
            },
          },
        },
      ],
    }).compile();

    service = module.get<AiService>(AiService);
  });

  it('debe estar definido', () => {
    expect(service).toBeDefined();
  });

  it('lanza ServiceUnavailableException (503) cuando no hay GEMINI_API_KEY sin inventar precios ni materiales', async () => {
    await expect(
      service.diagnose(
        'https://pub-chamba.r2.dev/diagnostics/tuberia_fuga.jpg',
        'Tubería goteando bajo lavadero de cocina',
      ),
    ).rejects.toThrow(ServiceUnavailableException);
  });

  it('lanza ServiceUnavailableException (503) cuando Gemini falla sin devolver datos ficticios', async () => {
    const moduleWithKey: TestingModule = await Test.createTestingModule({
      providers: [
        AiService,
        {
          provide: ConfigService,
          useValue: {
            get: (key: string, defaultValue?: any) => {
              if (key === 'GEMINI_API_KEY') return 'AIzaSy_VALID_KEY_ABCDEF1234567890';
              return defaultValue;
            },
          },
        },
      ],
    }).compile();

    const aiWithKey = moduleWithKey.get<AiService>(AiService);
    expect(aiWithKey.isAllowedImageUrl('https://127.0.0.1/secret')).toBe(false);
    expect(aiWithKey.isAllowedImageUrl('https://169.254.169.254/latest/meta-data')).toBe(false);
    expect(aiWithKey.isAllowedImageUrl('https://pub-chamba.r2.dev/diagnostics/ok.jpg')).toBe(true);
    vi.spyOn(aiWithKey as any, 'callGemini').mockRejectedValueOnce(
      new Error('Network timeout'),
    );

    await expect(
      aiWithKey.diagnose(
        'https://pub-chamba.r2.dev/diagnostics/humedad.jpg',
        'Pared con grieta',
      ),
    ).rejects.toThrow('La IA no está disponible, completa los datos a mano');
  });

  it('retorna el resultado real de callGemini cuando Gemini responde correctamente', async () => {
    const moduleWithKey: TestingModule = await Test.createTestingModule({
      providers: [
        AiService,
        {
          provide: ConfigService,
          useValue: {
            get: (key: string, defaultValue?: any) => {
              if (key === 'GEMINI_API_KEY') return 'AIzaSy_VALID_KEY_ABCDEF1234567890';
              return defaultValue;
            },
          },
        },
      ],
    }).compile();

    const aiWithKey = moduleWithKey.get<AiService>(AiService);
    const expected = {
      category: 'Gasfitería',
      technicalDescription: 'Diagnóstico real Gemini',
      estimatedPriceRange: { min: 40, max: 60, currency: 'PEN', formatted: 'S/. 40 - S/. 60' },
      materialsNeeded: ['Cinta teflón'],
      source: 'gemini-3.5-flash-lite',
      confidence: 0.96,
    };
    vi.spyOn(aiWithKey as any, 'callGemini').mockResolvedValueOnce(expected);

    const result = await aiWithKey.diagnose('https://example.com/img.jpg', 'Fuga');
    expect(result).toEqual(expected);
  });
});
