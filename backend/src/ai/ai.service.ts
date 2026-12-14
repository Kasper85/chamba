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

    // Descarga opcional de la imagen si es una URL HTTP/HTTPS accesible
    if (imageUrl && (imageUrl.startsWith('http://') || imageUrl.startsWith('https://'))) {
      try {
        const res = await fetch(imageUrl, {
          signal: AbortSignal.timeout(2000),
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
Analiza la siguiente evidencia de avería para la plataforma de servicios para el hogar "Chamba" en Perú.
Descripción proporcionada por el usuario: "${prompt || 'Evaluación de avería visible en la imagen'}"
Ruta o referencia de imagen: "${imageUrl}"

Genera un diagnóstico técnico riguroso en formato JSON con:
1. category: Categoría profesional más apropiada (Gasfitería, Electricidad, Carpintería, Cerrajería, Pintura y Acabados, o Mantenimiento General).
2. technicalDescription: Descripción técnica detallada de la causa raíz de la avería y solución recomendada.
3. estimatedPriceRange: Rango de precio estimado de mano de obra en Soles peruanos (PEN) acorde al mercado actual en Lima/Perú (min, max, currency: 'PEN', formatted: 'S/. XX - S/. YY').
4. materialsNeeded: Lista de materiales, repuestos o consumibles específicos necesarios para realizar la reparación con éxito.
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
}
