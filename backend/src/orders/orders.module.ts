import {
  BadRequestException,
  Body,
  Controller,
  ForbiddenException,
  Get,
  Headers,
  HttpCode,
  Injectable,
  Logger,
  Module,
  NotFoundException,
  OnModuleDestroy,
  OnModuleInit,
  Param,
  ParseUUIDPipe,
  Post,
  RawBodyRequest,
  Req,
  UnauthorizedException,
} from '@nestjs/common';
import { Request } from 'express';
import { ApiBearerAuth, ApiOperation, ApiProperty, ApiPropertyOptional, ApiTags } from '@nestjs/swagger';
import { InjectRepository } from '@nestjs/typeorm';
import { IsBoolean, IsDateString, IsEnum, IsIn, IsInt, IsNumber, IsOptional, IsPositive, IsString, IsUUID, Max, Min } from 'class-validator';
import { createHmac, timingSafeEqual } from 'crypto';
import { EntityManager, In, LessThan, Repository } from 'typeorm';
import { config } from '../config';
import { CurrentUser, Public, Roles } from '../common/auth';
import { isOpenCollectionDay, nextCollectionDays } from '../common/schedule';
import { orderView } from '../common/views';
import { Codes, OrderFlow } from '../core/core.module';
import { DISPUTE_REASONS, FINAL_STATUSES, MobileMoney, OfferStatus, OrderStatus, QUARTIERS_DOUALA, Role, SELLER_ROLES } from '../domain/enums';
import { CollectionPoint, FlashSale, Offer, Order, User } from '../entities';
import { OffersModule, OffersService } from '../offers/offers.module';

class OrderDto {
  @ApiProperty() @IsUUID() offerId: string;
  @ApiProperty({ example: 300 }) @IsNumber() @IsPositive() quantity: number;
  @ApiProperty({ example: '2026-12-29', description: 'Jour de collecte (mardi ou vendredi), au plus tard la veille 18 h' }) @IsDateString() collectionDay: string;
  @ApiProperty({ enum: MobileMoney }) @IsEnum(MobileMoney) payment: MobileMoney;
  @ApiPropertyOptional({ default: true, description: 'false = retrait au point de collecte' }) @IsOptional() @IsBoolean() delivery?: boolean;
  @ApiPropertyOptional({ enum: QUARTIERS_DOUALA }) @IsOptional() @IsIn(QUARTIERS_DOUALA) quartier?: string;
}

class DisputeDto {
  @ApiProperty({ enum: DISPUTE_REASONS }) @IsIn(DISPUTE_REASONS) reason: string;
}

class RatingDto {
  @ApiProperty({ minimum: 1, maximum: 5 }) @IsInt() @Min(1) @Max(5) stars: number;
}

class WebhookDto {
  @ApiProperty({ description: 'Référence = identifiant de la commande' }) @IsUUID() reference: string;
  @ApiProperty({ enum: ['SUCCESSFUL', 'FAILED'] }) @IsIn(['SUCCESSFUL', 'FAILED']) status: string;
  @ApiPropertyOptional() @IsOptional() @IsString() operatorTransactionId?: string;
}

/** Tarif du trajet point de collecte → Douala : forfait + distance + poids. */
export function deliveryFee(km: number, quantity: number): number {
  return Math.round((3000 + km * 60 + quantity * 6) / 500) * 500;
}

@Injectable()
export class OrdersService implements OnModuleInit, OnModuleDestroy {
  private readonly log = new Logger('Commandes');
  private timer?: NodeJS.Timeout;

  constructor(
    @InjectRepository(Order) private readonly repo: Repository<Order>,
    private readonly offers: OffersService,
    private readonly flow: OrderFlow,
    private readonly codes: Codes,
  ) {}

  onModuleInit() {
    if (process.env.DISABLE_JOBS === 'true') return;
    this.timer = setInterval(() => this.runJobs().catch((e) => this.log.error(e)), 10 * 60_000);
    this.timer.unref();
  }

  onModuleDestroy() {
    if (this.timer) clearInterval(this.timer);
  }

  async get(id: string, em?: EntityManager) {
    const o = await (em ? em.getRepository(Order) : this.repo).findOne({ where: { id } });
    if (!o) throw new NotFoundException('Commande introuvable');
    return o;
  }

  private canSee(o: Order, u: User) {
    return o.buyer.id === u.id || o.producer.id === u.id || o.transporter?.id === u.id || u.role === Role.Agent || u.role === Role.Operateur;
  }

  async list(user: User) {
    const where = [{ buyer: { id: user.id } }, { producer: { id: user.id } }];
    return (await this.repo.find({ where, order: { createdAt: 'DESC' }, take: 100 })).map((o) => orderView(o, user));
  }

  async detail(user: User, id: string) {
    const o = await this.get(id);
    if (!this.canSee(o, user)) throw new ForbiddenException('Commande d’un autre utilisateur');
    return orderView(o, user);
  }

  /** Création : quantité réservée, paiement Mobile Money à effectuer sous 30 min. */
  async create(buyer: User, dto: OrderDto) {
    return this.flow.transaction(async (em) => {
      const offer = await em.getRepository(Offer).findOne({ where: { id: dto.offerId }, lock: { mode: 'pessimistic_write', tables: ['offres'] } });
      if (!offer || offer.status !== OfferStatus.Active) throw new BadRequestException('Offre indisponible');
      if (dto.quantity < offer.minOrder) throw new BadRequestException(`Minimum ${offer.minOrder} ${offer.product.unit}`);
      if (dto.quantity > offer.quantity) throw new BadRequestException(`Maximum ${offer.quantity} ${offer.product.unit}`);
      const point = offer.collectionPoint;
      if (!isOpenCollectionDay(point, dto.collectionDay)) {
        throw new BadRequestException(`Jour de collecte fermé. Prochains jours : ${nextCollectionDays(point).join(', ')}`);
      }
      if (dto.collectionDay < offer.availableFrom) throw new BadRequestException(`Lot disponible à partir du ${offer.availableFrom}`);
      const delivery = dto.delivery ?? true;
      const quartier = dto.quartier ?? buyer.quartier;
      if (delivery && !quartier) throw new BadRequestException('Indiquez le quartier de livraison');
      const agreed = await this.offers.agreedPrice(offer, buyer);
      offer.quantity -= dto.quantity;
      if (offer.quantity <= 0) offer.status = OfferStatus.Vendue;
      await em.getRepository(Offer).save(offer);
      const order = em.getRepository(Order).create({
        number: await this.codes.orderNumber(em),
        offer,
        product: offer.product,
        buyer,
        producer: offer.producer,
        collectionPoint: point,
        quantity: dto.quantity,
        unitPrice: agreed ?? offer.unitPrice,
        commissionRate: buyer.pro ? config.commissionRatePro : config.commissionRate,
        deliveryFee: delivery ? deliveryFee(point.distanceToDoualaKm, dto.quantity) : 0,
        payment: dto.payment,
        collectionDay: dto.collectionDay,
        deliveryAddress: delivery ? `${buyer.company ?? buyer.name} — ${quartier}, Douala` : null,
        deliveryCode: this.codes.deliveryCode(),
        history: [],
      });
      await em.getRepository(Order).save(order);
      await this.flow.start(em, order, 'Commande créée — paiement Mobile Money en attente');
      return order;
    }).then(async (order) => {
      const fresh = await this.get(order.id);
      return {
        order: orderView(fresh, buyer),
        payment: {
          reference: fresh.id,
          operator: fresh.payment,
          amount: fresh.totalPaid,
          expiresInMinutes: 30,
          instructions: `Validez le paiement de ${fresh.totalPaid} FCFA sur votre téléphone (${fresh.payment === MobileMoney.Mtn ? 'MTN Mobile Money' : 'Orange Money'}).`,
        },
      };
    });
  }

  /** Notification de l'agrégateur Mobile Money (signée HMAC-SHA256). */
  async webhook(dto: WebhookDto, signature: string | undefined, raw: string) {
    const expected = createHmac('sha256', config.paymentWebhookSecret).update(raw).digest('hex');
    if (!signature || signature.length !== expected.length || !timingSafeEqual(Buffer.from(signature), Buffer.from(expected))) {
      throw new UnauthorizedException('Signature invalide');
    }
    return this.settle(dto.reference, dto.status === 'SUCCESSFUL');
  }

  /** Démo : le transformateur simule la validation sur son téléphone. */
  async demoPay(buyer: User, id: string) {
    if (!config.otpDevEcho) throw new ForbiddenException('Paiement de démonstration désactivé');
    const o = await this.get(id);
    if (o.buyer.id !== buyer.id) throw new ForbiddenException('Commande d’un autre utilisateur');
    await this.settle(id, true);
    return orderView(await this.get(id), buyer);
  }

  private async settle(id: string, ok: boolean) {
    return this.flow.transaction(async (em) => {
      const o = await this.get(id, em);
      if (o.status !== OrderStatus.EnAttentePaiement) return { ignored: true, status: o.status };
      if (ok) await this.flow.markPaid(em, o);
      else await this.cancelUnpaid(em, o, 'Paiement refusé par l’opérateur');
      return { status: o.status };
    });
  }

  private async cancelUnpaid(em: EntityManager, o: Order, note: string) {
    await this.flow.move(em, o, OrderStatus.Annulee, note);
    if (o.offer) {
      const offer = await em.getRepository(Offer).findOneByOrFail({ id: o.offer.id });
      offer.quantity += o.quantity;
      if (offer.status === OfferStatus.Vendue) offer.status = OfferStatus.Active;
      await em.getRepository(Offer).save(offer);
    }
  }

  async confirm(seller: User, id: string) {
    return this.flow.transaction(async (em) => {
      const o = await this.get(id, em);
      if (o.producer.id !== seller.id) throw new ForbiddenException('Ce n’est pas votre vente');
      await this.flow.move(em, o, OrderStatus.EnPreparation, `Confirmée — dépôt à ${o.collectionPoint.village} le ${o.collectionDay}, ${o.collectionPoint.depositHours}`);
      return orderView(o, seller);
    });
  }

  async decline(seller: User, id: string) {
    return this.flow.transaction(async (em) => {
      const o = await this.get(id, em);
      if (o.producer.id !== seller.id) throw new ForbiddenException('Ce n’est pas votre vente');
      if (o.status !== OrderStatus.PayeeSequestre) throw new BadRequestException('Commande déjà confirmée');
      await this.flow.refund(em, o, 'Refusée par le producteur — transformateur remboursé');
      seller.trustScore = Math.max(0, seller.trustScore - 0.02);
      await em.getRepository(User).save(seller);
      return orderView(o, seller);
    });
  }

  /** Le transformateur confirme la réception : le paiement est libéré. */
  async receive(buyer: User, id: string) {
    return this.flow.transaction(async (em) => {
      const o = await this.get(id, em);
      if (o.buyer.id !== buyer.id) throw new ForbiddenException('Commande d’un autre utilisateur');
      if (o.status !== OrderStatus.Livree) throw new BadRequestException('La commande n’est pas encore livrée');
      await this.flow.close(em, o, 'Réception confirmée — paiement libéré');
      return orderView(o, buyer);
    });
  }

  async dispute(buyer: User, id: string, reason: string) {
    return this.flow.transaction(async (em) => {
      const o = await this.get(id, em);
      if (o.buyer.id !== buyer.id) throw new ForbiddenException('Commande d’un autre utilisateur');
      o.disputeReason = reason;
      await this.flow.move(em, o, OrderStatus.EnLitige, `Litige : ${reason}`);
      return orderView(o, buyer);
    });
  }

  async rate(user: User, id: string, stars: number) {
    return this.flow.transaction(async (em) => {
      const o = await this.get(id, em);
      if (o.status !== OrderStatus.Cloturee) throw new BadRequestException('Notation possible après clôture');
      let target: User;
      if (o.buyer.id === user.id && o.buyerRating == null) {
        o.buyerRating = stars;
        target = o.producer;
      } else if (o.producer.id === user.id && o.producerRating == null) {
        o.producerRating = stars;
        target = o.buyer;
      } else {
        throw new BadRequestException('Déjà noté');
      }
      target.rating = (target.rating * target.reviews + stars) / (target.reviews + 1);
      target.reviews++;
      await em.getRepository(User).save(target);
      await em.getRepository(Order).save(o);
      return orderView(o, user);
    });
  }

  /** Achat d'un lot Flash au prix courant (commission 5 %). */
  async buyFlash(buyer: User, flashId: string, payment: MobileMoney, quartier?: string) {
    return this.flow.transaction(async (em) => {
      const lot = await em.getRepository(FlashSale).findOne({ where: { id: flashId }, lock: { mode: 'pessimistic_write', tables: ['ventes_flash'] } });
      const now = new Date();
      if (!lot || lot.sold || lot.end < now) throw new BadRequestException('Lot Flash indisponible');
      const point = await em.getRepository(CollectionPoint).findOneByOrFail({ id: 'missole' });
      const q = quartier ?? buyer.quartier ?? 'Bassa';
      lot.sold = true;
      await em.getRepository(FlashSale).save(lot);
      const order = em.getRepository(Order).create({
        number: await this.codes.orderNumber(em),
        offer: null,
        product: lot.product,
        buyer,
        producer: lot.producer,
        collectionPoint: point,
        quantity: lot.quantity,
        unitPrice: lot.priceAt(now),
        commissionRate: config.commissionRateFlash,
        deliveryFee: deliveryFee(point.distanceToDoualaKm, lot.quantity),
        isFlash: true,
        payment,
        collectionDay: nextCollectionDays(point, now, 1)[0],
        deliveryAddress: `${buyer.company ?? buyer.name} — ${q}, Douala`,
        deliveryCode: this.codes.deliveryCode(),
        history: [],
      });
      await em.getRepository(Order).save(order);
      return order.id;
    }).then(async (id) => {
      const o = await this.get(id);
      return { order: orderView(o, buyer), payment: { reference: o.id, operator: o.payment, amount: o.totalPaid, expiresInMinutes: 30 } };
    });
  }

  /** Tâches périodiques : annulation des impayés, validation automatique après 24 h. */
  async runJobs(now = new Date()) {
    const unpaid = await this.repo.find({ where: { status: OrderStatus.EnAttentePaiement, createdAt: LessThan(new Date(now.getTime() - 30 * 60_000)) } });
    for (const o of unpaid) await this.flow.transaction((em) => this.cancelUnpaid(em, o, 'Paiement non reçu sous 30 min'));
    const delivered = await this.repo.find({ where: { status: OrderStatus.Livree, deliveredAt: LessThan(new Date(now.getTime() - config.autoCloseHours * 3600_000)) } });
    for (const o of delivered) await this.flow.transaction((em) => this.flow.close(em, o, `Réception validée automatiquement après ${config.autoCloseHours} h`));
    return { cancelled: unpaid.length, closed: delivered.length };
  }

  active() {
    return this.repo.find({ where: { status: In(Object.values(OrderStatus).filter((s) => !FINAL_STATUSES.includes(s))) } });
  }
}

@ApiTags('Commandes et paiements')
@Controller()
export class OrdersController {
  constructor(private readonly service: OrdersService) {}

  @ApiBearerAuth()
  @Get('commandes')
  list(@CurrentUser() user: User) {
    return this.service.list(user);
  }

  @ApiBearerAuth()
  @Get('commandes/:id')
  detail(@CurrentUser() user: User, @Param('id', ParseUUIDPipe) id: string) {
    return this.service.detail(user, id);
  }

  @ApiBearerAuth()
  @Post('commandes')
  @Roles(Role.Transformateur)
  @ApiOperation({ summary: 'Commander (prix négocié appliqué), puis payer par Mobile Money' })
  create(@CurrentUser() user: User, @Body() dto: OrderDto) {
    return this.service.create(user, dto);
  }

  @ApiBearerAuth()
  @Post('commandes/:id/paiement-demo')
  @Roles(Role.Transformateur)
  @ApiOperation({ summary: 'Démo : simule la validation du paiement Mobile Money' })
  demoPay(@CurrentUser() user: User, @Param('id', ParseUUIDPipe) id: string) {
    return this.service.demoPay(user, id);
  }

  @Public()
  @Post('paiements/webhook')
  @HttpCode(200)
  @ApiOperation({ summary: 'Notification signée de l’agrégateur Mobile Money (en-tête X-Signature)' })
  webhook(@Req() req: RawBodyRequest<Request>, @Body() dto: WebhookDto, @Headers('x-signature') signature?: string) {
    return this.service.webhook(dto, signature, req.rawBody?.toString('utf8') ?? '');
  }

  @ApiBearerAuth()
  @Post('commandes/:id/confirmer')
  @Roles(...SELLER_ROLES)
  confirm(@CurrentUser() user: User, @Param('id', ParseUUIDPipe) id: string) {
    return this.service.confirm(user, id);
  }

  @ApiBearerAuth()
  @Post('commandes/:id/refuser')
  @Roles(...SELLER_ROLES)
  decline(@CurrentUser() user: User, @Param('id', ParseUUIDPipe) id: string) {
    return this.service.decline(user, id);
  }

  @ApiBearerAuth()
  @Post('commandes/:id/reception')
  @Roles(Role.Transformateur)
  receive(@CurrentUser() user: User, @Param('id', ParseUUIDPipe) id: string) {
    return this.service.receive(user, id);
  }

  @ApiBearerAuth()
  @Post('commandes/:id/litige')
  @Roles(Role.Transformateur)
  dispute(@CurrentUser() user: User, @Param('id', ParseUUIDPipe) id: string, @Body() dto: DisputeDto) {
    return this.service.dispute(user, id, dto.reason);
  }

  @ApiBearerAuth()
  @Post('commandes/:id/note')
  rate(@CurrentUser() user: User, @Param('id', ParseUUIDPipe) id: string, @Body() dto: RatingDto) {
    return this.service.rate(user, id, dto.stars);
  }
}

@Module({
  imports: [OffersModule],
  controllers: [OrdersController],
  providers: [OrdersService],
  exports: [OrdersService],
})
export class OrdersModule {}
