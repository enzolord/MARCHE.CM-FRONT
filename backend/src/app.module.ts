import { Module } from '@nestjs/common';
import { APP_GUARD } from '@nestjs/core';
import { JwtModule } from '@nestjs/jwt';
import { TypeOrmModule } from '@nestjs/typeorm';
import { AccountModule } from './account/account.module';
import { AdminModule } from './admin/admin.module';
import { CatalogModule } from './catalog/catalog.module';
import { CollectionModule } from './collection/collection.module';
import { AuthGuard } from './common/auth';
import { config } from './config';
import { CoreModule } from './core/core.module';
import { DemandsModule } from './demands/demands.module';
import { ENTITIES } from './entities';
import { ExchangesModule } from './exchanges/exchanges.module';
import { FlashModule } from './flash/flash.module';
import { MissionsModule } from './missions/missions.module';
import { OffersModule } from './offers/offers.module';
import { OrdersModule } from './orders/orders.module';

@Module({
  imports: [
    TypeOrmModule.forRoot({
      type: 'postgres',
      url: config.databaseUrl,
      entities: ENTITIES,
      synchronize: config.dbSync,
      ssl: process.env.DB_SSL === 'true' ? { rejectUnauthorized: false } : false,
    }),
    JwtModule.register({ global: true, secret: config.jwtSecret, signOptions: { expiresIn: config.jwtTtl as never } }),
    CoreModule,
    AccountModule,
    CatalogModule,
    OffersModule,
    ExchangesModule,
    DemandsModule,
    OrdersModule,
    CollectionModule,
    MissionsModule,
    AdminModule,
    FlashModule,
  ],
  providers: [{ provide: APP_GUARD, useClass: AuthGuard }],
})
export class AppModule {}
