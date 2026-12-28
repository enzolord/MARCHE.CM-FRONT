import { INestApplication, ValidationPipe } from '@nestjs/common';
import { DocumentBuilder, SwaggerModule } from '@nestjs/swagger';

/** Réglages communs à l'application et aux tests. */
export function setup(app: INestApplication) {
  app.enableCors();
  app.useGlobalPipes(new ValidationPipe({ whitelist: true, forbidNonWhitelisted: true, transform: true }));
  const doc = new DocumentBuilder()
    .setTitle('API MARCHE.CM')
    .setDescription(
      'Mise en relation intermédiée entre producteurs et transformateurs (pilote Missolé → Douala). ' +
        'Producteur et transformateur ne voient jamais l’identité l’un de l’autre ; les échanges sont structurés ; ' +
        'la logistique part du point de collecte ; la livraison est prouvée par un code de réception.',
    )
    .setVersion('0.2.0')
    .addBearerAuth()
    .build();
  SwaggerModule.setup('docs', app, SwaggerModule.createDocument(app, doc));
  return app;
}
