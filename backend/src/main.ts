import { NestFactory } from '@nestjs/core';
import { ValidationPipe } from '@nestjs/common';
import { DocumentBuilder, SwaggerModule } from '@nestjs/swagger';
import helmet from 'helmet';
import { AppModule } from './app.module.js';
import { RedisIoAdapter } from './events/adapters/redis-io.adapter.js';

async function bootstrap() {
  const app = await NestFactory.create(AppModule);

  // Headers de seguridad HTTP (XSS, clickjacking, nosniff, HSTS)
  app.use(helmet());

  // Prefijo global de API versionada
  app.setGlobalPrefix('api/v1');

  // Habilitar CORS (restringido por ALLOWED_ORIGINS si se configura; sin credentials con wildcard)
  const allowedOrigins = process.env.ALLOWED_ORIGINS
    ? process.env.ALLOWED_ORIGINS.split(',').map((o) => o.trim()).filter(Boolean)
    : null;
  app.enableCors({
    origin: allowedOrigins && allowedOrigins.length > 0 ? allowedOrigins : '*',
    methods: 'GET,HEAD,PUT,PATCH,POST,DELETE,OPTIONS',
    credentials: Boolean(allowedOrigins && allowedOrigins.length > 0),
  });

  // Validaciones globales de DTO con transformación automática
  app.useGlobalPipes(
    new ValidationPipe({
      whitelist: true,
      forbidNonWhitelisted: true,
      transform: true,
    }),
  );

  // Configuración del adaptador Socket.IO con Redis para escalamiento horizontal
  const redisIoAdapter = new RedisIoAdapter(app);
  await redisIoAdapter.connectToRedis();
  app.useWebSocketAdapter(redisIoAdapter);

  // Documentación interactiva Swagger / OpenAPI (solo fuera de producción)
  if (process.env.NODE_ENV !== 'production') {
    const config = new DocumentBuilder()
      .setTitle('CHAMBA API')
      .setDescription('API REST oficial para la plataforma CHAMBA Perú')
      .setVersion('1.0')
      .addBearerAuth()
      .build();
    const document = SwaggerModule.createDocument(app, config);
    SwaggerModule.setup('api/docs', app, document);
  }

  const port = process.env.PORT ?? 3000;
  await app.listen(port, '0.0.0.0');
  console.log(`🚀 CHAMBA Backend ejecutándose en: http://0.0.0.0:${port}/api/v1`);
}
void bootstrap();
