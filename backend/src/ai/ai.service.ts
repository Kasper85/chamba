import { Injectable, Logger, ServiceUnavailableException } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { GoogleGenAI, Type } from '@google/genai';
import { DiagnoseResponseDto } from './dto/diagnose-response.dto.js';

@Injectable()
export class AiService {
  private readonly logger = new Logger(AiService.name);
  private readonly geminiClient: GoogleGenAI | null = null;
  private readonly modelName: string;

  constructor(private readonly configService: ConfigService) {
    const apiKey = this.configService.get<string>('GEMINI_API_KEY');
    this.modelName = this.configService.get<string>('GEMINI_MODEL', 'gemini-3.5-flash-lite');

    const lowerKey = (apiKey || '').toLowerCase();
    const isPlaceholder =
      !apiKey ||
      lowerKey.includes('tu_clave') ||
      lowerKey.includes('dummy') ||
      lowerKey.includes('mock') ||
      lowerKey.includes('test') ||
      apiKey.length < 20;

    if (!isPlaceholder && apiKey) {
      this.geminiClient = new GoogleGenAI({ apiKey });
      this.logger.log(`AiService conectado a Gemini API (${this.modelName})`);
    } else {
      this.logger.warn(
        'GEMINI_API_KEY no configurada o es de prueba. El diagnóstico por IA devolverá 503 sin inventar datos.',
      );
    }
  }

  /**
   * Diagnostica una avería usando Gemini (Structured Output).
   * Si Gemini no está configurado o falla, devuelve 503 sin inventar precios ni materiales.
   */
  async diagnose(imageUrl: string, prompt?: string): Promise<DiagnoseResponseDto> {
    if (this.geminiClient) {
      try {
        const result = await this.callGemini(imageUrl, prompt);
        if (result) {
          return result;
        }
      } catch (error) {
        const err = error as Error;
        this.logger.warn(
          `Fallo al invocar la API de Gemini (${err.message}).`,
        );
      }
    }

    throw new ServiceUnavailableException(
      'La IA no está disponible, completa los datos a mano',
    );
  }

  /**
   * Invoca la API de Gemini 2.5 Flash con Structured Output garantizado por Schema.
   */
  private async callGemini(imageUrl: string, prompt?: string): Promise<DiagnoseResponseDto | null> {
    if (!this.geminiClient) return null;

    const parts: any[] = [];

    // Descarga opcional de la imagen solo desde orígenes permitidos (anti-SSRF)
    if (imageUrl && this.isAllowedImageUrl(imageUrl)) {
      try {
        const res = await fetch(imageUrl, {
          signal: AbortSignal.timeout(6000),
        });
        if (res.ok) {
          const arrayBuffer = await res.arrayBuffer();
          const mimeType = res.headers.get('content-type') || 'image/jpeg';
          parts.push({
            inlineData: {
              mimeType,
              data: Buffer.from(arrayBuffer).toString('base64'),
            },
          });
        }
      } catch (fetchErr) {
        this.logger.debug(
          `No se pudo descargar la imagen directa (${imageUrl}): ${(fetchErr as Error).message}`,
        );
      }
    }

    const promptText = `
Analiza la siguiente evidencia de avería para la plataforma de servicios para el hogar "Chamba" en Chiclayo, Perú.
Descripción proporcionada por el usuario: "${prompt || 'Evaluación de avería visible en la imagen'}"
Ruta o referencia de imagen: "${imageUrl}"

Reglas de análisis:
- Describe únicamente lo que se observa en la foto o lo que el cliente explicó; no inventes daños ni sugieras revisiones preventivas genéricas si el elemento luce en buen estado. Si no se distingue una falla clara, indícalo explícitamente en technicalDescription y sugiere confirmar el síntoma antes de comprar repuestos.
- Para materialsNeeded, incluye solo materiales, repuestos o consumibles reales de reparación (ej. toma doble, cinta aislante, tubo PVC, silicona); nunca pongas herramientas básicas del técnico como "multímetro digital" o "destornillador aislado" salvo que sea indispensable explicarlo aparte.
- El rango de mano de obra en Chiclayo parte desde S/ 20 como mínimo para visitas o arreglos simples.

Genera un diagnóstico técnico riguroso en formato JSON con:
1. category: Categoría profesional más apropiada (Gasfitería, Electricidad, Cerrajería, Pintura, Limpieza, Carpintería, Albañilería, Línea Blanca, Aire y Frío, Vidriería, Jardinería, Fumigación, Soldadura o Flete y Mudanza).
2. technicalDescription: Descripción técnica concisa de la falla visible o descrita y la solución recomendada.
3. estimatedPriceRange: Rango de precio estimado de mano de obra en Soles peruanos (PEN) acorde al mercado de Chiclayo (min >= 20, max, currency: 'PEN', formatted: 'S/. XX - S/. YY').
4. materialsNeeded: Lista de repuestos o consumibles específicos necesarios (o lista vacía si no se requieren repuestos).
`.trim();

    parts.push({ text: promptText });

    const response = await this.geminiClient.models.generateContent({
      model: this.modelName,
      contents: parts,
      config: {
        responseMimeType: 'application/json',
        responseSchema: {
          type: Type.OBJECT,
          properties: {
            category: { type: Type.STRING },
            technicalDescription: { type: Type.STRING },
            estimatedPriceRange: {
              type: Type.OBJECT,
              properties: {
                min: { type: Type.NUMBER },
                max: { type: Type.NUMBER },
                currency: { type: Type.STRING },
                formatted: { type: Type.STRING },
              },
              required: ['min', 'max', 'currency', 'formatted'],
            },
            materialsNeeded: {
              type: Type.ARRAY,
              items: { type: Type.STRING },
            },
          },
          required: ['category', 'technicalDescription', 'estimatedPriceRange', 'materialsNeeded'],
        },
        systemInstruction:
          'Eres un perito técnico evaluador experto de servicios domésticos y averías para la app Chamba en Perú. Responde siempre con JSON estrictamente estructurado según el esquema.',
      },
    });

    if (response.text) {
      const parsed = JSON.parse(response.text) as Record<string, any>;
      return {
        category: String(parsed.category || 'Mantenimiento General'),
        technicalDescription: String(parsed.technicalDescription || ''),
        estimatedPriceRange: parsed.estimatedPriceRange,
        materialsNeeded: Array.isArray(parsed.materialsNeeded) ? parsed.materialsNeeded : [],
        source: this.modelName,
        confidence: 0.96,
      };
    }

    return null;
  }

  /**
   * Valida que la URL de imagen sea segura (anti-SSRF):
   * - Solo HTTPS (o HTTP en dev), sin IPs privadas/loopback/metadata.
   * - Si R2_PUBLIC_URL está configurado, exige que coincida su origen.
   */
  isAllowedImageUrl(rawUrl: string): boolean {
    try {
      const parsed = new URL(rawUrl);
      const isProd = process.env.NODE_ENV === 'production';
      if (parsed.protocol !== 'https:' && (isProd || parsed.protocol !== 'http:')) {
        return false;
      }
      const host = parsed.hostname.toLowerCase();
      if (
        host === 'localhost' ||
        host === '0.0.0.0' ||
        host === '::1' ||
        host.endsWith('.local') ||
        host.startsWith('127.') ||
        host.startsWith('10.') ||
        host.startsWith('192.168.') ||
        host.startsWith('169.254.') ||
        /^172\.(1[6-9]|2\d|3[0-1])\./.test(host)
      ) {
        return false;
      }

      const r2Public = process.env.R2_PUBLIC_URL?.trim();
      if (r2Public) {
        const allowedOrigin = new URL(r2Public).origin;
        return parsed.origin === allowedOrigin;
      }
      return true;
    } catch {
      return false;
    }
  }
}
