import { BadRequestException, Body, Controller, Get, Injectable, Module, Param, ParseUUIDPipe, Post, Query } from '@nestjs/common';
import { ApiBearerAuth, ApiOperation, ApiProperty, ApiPropertyOptional, ApiTags } from '@nestjs/swagger';
import { InjectRepository } from '@nestjs/typeorm';
import { IsBoolean, IsDateString, IsEnum, IsNumber, IsOptional, IsPositive, IsString, MaxLength } from 'class-validator';
import { In, Repository } from 'typeorm';
import { CurrentUser, Roles } from '../common/auth';
import { doualaDate, nextCollectionDays } from '../common/schedule';
import { orderView } from '../common/views';
import { Codes, NotificationsService, OrderFlow } from '../core/core.module';
import { Grade, MissionStatus, OrderStatus, Role } from '../domain/enums';
import { CollectionPoint, Mission, Order, User } from '../entities';
import { OrdersModule, OrdersService } from '../orders/orders.module';

class ControlDto {
  @ApiProperty({ example: 796 }) @IsNumber() @IsPositive() weightKg: number;
  @ApiProperty({ enum: Grade }) @IsEnum(Grade) grade: Grade;
  @ApiProperty() @IsBoolean() conforme: boolean;
  @ApiPropertyOptional({ description: 'Observation interne (non transmise aux parties)' }) @IsOptional() @IsString() @MaxLength(200) note?: string;
}

/** Point de collecte : dépôts du jour, réception, contrôle, remise au transporteur. */
@Injectable()
export class CollectionService {
  constructor(
    @InjectRepository(Order) private readonly orders: Repository<Order>,
    @InjectRepository(Mission) private readonly missions: Repository<Mission>,
    private readonly ordersService: OrdersService,
    private readonly flow: OrderFlow,
    private readonly codes: Codes,
    private readonly notifications: NotificationsService,
  ) {}

  async deposits(agent: User, day?: string) {
    const point = await this.orders.manager.getRepository(CollectionPoint).findOneByOrFail({ id: 'missole' });
    const d = day ?? nextCollectionDays(point, new Date(), 1)[0] ?? doualaDate(new Date());
    const expected = await this.orders.find({ where: { collectionDay: d, status: In([OrderStatus.PayeeSequestre, OrderStatus.EnPreparation]) } });
    const present = await this.orders.find({ where: { status: OrderStatus.AuPointCollecte } });
    const toHandOver = await this.orders.find({ where: { status: OrderStatus.ControleeConforme } });
    return {
      day: d,
      expected: expected.map((o) => orderView(o, agent)),
      present: present.map((o) => orderView(o, agent)),
      toHandOver: toHandOver.map((o) => orderView(o, agent)),
    };
  }

  /** Réception : le producteur dépose, l'agent attribue une étiquette numérotée. */
  async receive(agent: User, id: string) {
    return this.flow.transaction(async (em) => {
      const o = await this.ordersService.get(id, em);
      if (o.status === OrderStatus.PayeeSequestre) await this.flow.move(em, o, OrderStatus.EnPreparation, 'Confirmée au dépôt');
      o.lotNumber = await this.codes.lotNumber(em, o.collectionDay);
      await this.flow.move(em, o, OrderStatus.AuPointCollecte, `Déposé à ${o.collectionPoint.village} — étiquette ${o.lotNumber}`);
      return orderView(o, agent);
    });
  }

  /** Contrôle : pesée, grade, conformité. Un lot conforme crée la mission de livraison. */
  async control(agent: User, id: string, dto: ControlDto) {
    return this.flow.transaction(async (em) => {
      const o = await this.ordersService.get(id, em);
      if (o.status !== OrderStatus.AuPointCollecte) throw new BadRequestException('Le lot n’est pas au point de collecte');
      o.weighedKg = dto.weightKg;
      o.grade = dto.grade;
      o.qrCode = `MCM-${o.number.replace('#', '')}-${o.product.id}`.toUpperCase();
      if (!dto.conforme) {
        await this.flow.refund(em, o, `Lot non conforme au contrôle (pesé ${dto.weightKg} kg, grade ${dto.grade}) — transformateur remboursé`);
        await this.notifications.notify(o.producer, 'Lot refusé au contrôle', `Commande ${o.number} : récupérez votre lot au point de collecte.`, em);
        return orderView(o, agent);
      }
      await this.flow.move(em, o, OrderStatus.ControleeConforme, `Pesé ${dto.weightKg} kg — grade ${dto.grade}`);
      if (o.deliveryFee > 0) {
        const when = new Date(o.collectionDay + 'T12:00:00Z');
        await em.getRepository(Mission).save(
          em.getRepository(Mission).create({ order: o, pickup: o.collectionPoint.name, dropoff: o.deliveryAddress ?? 'Douala', distanceKm: o.collectionPoint.distanceToDoualaKm, fee: o.deliveryFee, when }),
        );
      } else {
        // Retrait sur place : le transformateur vient chercher le lot avec son code.
        await this.notifications.notify(o.buyer, 'Lot prêt au retrait', `Commande ${o.number} contrôlée : présentez votre code au point de collecte.`, em);
      }
      return orderView(o, agent);
    });
  }

  /** Remise au transporteur (scan de l'étiquette). */
  async handOver(agent: User, id: string) {
    return this.flow.transaction(async (em) => {
      const o = await this.ordersService.get(id, em);
      const m = await em.getRepository(Mission).findOne({ where: { order: { id } } });
      if (!m || !o.transporter) throw new BadRequestException('Aucun transporteur attribué');
      m.status = MissionStatus.EnCours;
      await em.getRepository(Mission).save(m);
      await this.flow.move(em, o, OrderStatus.EnLivraison, `Lot ${o.lotNumber} remis à ${o.transporter.company ?? o.transporter.name}`);
      await this.notifications.notify(o.buyer, 'En route', `Commande ${o.number} en livraison. Gardez votre code de réception.`, em);
      return orderView(o, agent);
    });
  }
}

@ApiTags('Point de collecte')
@ApiBearerAuth()
@Roles(Role.Agent, Role.Operateur)
@Controller('collecte')
export class CollectionController {
  constructor(private readonly service: CollectionService) {}

  @Get('depots')
  @ApiOperation({ summary: 'Dépôts attendus, lots présents et lots à remettre' })
  deposits(@CurrentUser() user: User, @Query('jour') day?: string) {
    if (day && !/^\d{4}-\d{2}-\d{2}$/.test(day)) throw new BadRequestException('jour attendu : AAAA-MM-JJ');
    return this.service.deposits(user, day);
  }

  @Post('commandes/:id/reception')
  receive(@CurrentUser() user: User, @Param('id', ParseUUIDPipe) id: string) {
    return this.service.receive(user, id);
  }

  @Post('commandes/:id/controle')
  control(@CurrentUser() user: User, @Param('id', ParseUUIDPipe) id: string, @Body() dto: ControlDto) {
    return this.service.control(user, id, dto);
  }

  @Post('commandes/:id/remise')
  handOver(@CurrentUser() user: User, @Param('id', ParseUUIDPipe) id: string) {
    return this.service.handOver(user, id);
  }
}

@Module({
  imports: [OrdersModule],
  controllers: [CollectionController],
  providers: [CollectionService],
})
export class CollectionModule {}
