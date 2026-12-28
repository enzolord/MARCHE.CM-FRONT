import 'reflect-metadata';
import { NestFactory } from '@nestjs/core';
import { AppModule } from './app.module';
import { config } from './config';
import { setup } from './setup';

async function bootstrap() {
  const app = await NestFactory.create(AppModule, { rawBody: true });
  setup(app);
  await app.listen(config.port, '0.0.0.0');
  console.log(`API MARCHE.CM sur http://localhost:${config.port} — documentation : /docs`);
}

void bootstrap();
