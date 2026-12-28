import { BadRequestException, Body, Controller, ForbiddenException, Get, Injectable, Module, NotFoundException, Param, ParseUUIDPipe, Post } from '@nestjs/common';
import { ApiBearerAuth, ApiOperation, ApiProperty, ApiPropertyOptional, ApiTags } from '@nestjs/swagger';
import { InjectRepository } from '@nestjs/typeorm';
import { IsBoolean, IsDateString, IsEnum, IsIn, IsInt, IsNumber, IsOptional, IsPositive, IsString, Min } from 'class-validator';
import { Repository } from 'typeorm';
import { CurrentUser, Roles } from '../common/auth';
import { isOpenCollectionDay } from '../common/schedule';
import { requestView } from '../common/views';
import { NotificationsService } from '../core/core.module';
import { OfferStatus, QUESTIONS, RequestKind, RequestStatus, Role, SELLER_ROLES } from '../domain/enums';
import { TradeRequest, User } from '../entities';
import { OffersModule, OffersService } from '../offers/offers.module';

class RequestDto {
  @ApiProperty({ enum: RequestKind })
  @IsEnum(RequestKind)
  kind: RequestKind;

  @ApiPropertyOptional({ description: 'kind = prix' })
  @IsOptional()
  @IsInt()
  @Min(1)
  price?: number;

  @ApiPropertyOptional({ description: 'kind = quantite' })
  @IsOptional()
  @IsNumber()
  @IsPositive()
  quantity?: number;

  @ApiPropertyOptional({ description: 'kind = date : un jour de collecte' })
  @IsOptional()
  @IsDateString()
  date?: string;

  @ApiPropertyOptional({ enum: Object.keys(QUESTIONS), description: 'kind = question : une question prédéfinie' })
  @IsOptional()
  @IsIn(Object.keys(QUESTIONS))
  question?: string;
}

class AnswerDto {
  @ApiProperty()
  @IsBoolean()
  accept: boolean;

  @ApiPropertyOptional({ description: 'Contre-proposition de prix (kind = prix)' })
  @IsOptional()
  @IsInt()
  @Min(1)
  counterPrice?: number;

  @ApiPropertyOptional({ description: 'Réponse prédéfinie (kind = question)' })
  @IsOptional()
  @IsString()
  answer?: string;
}

class CounterAnswerDto {
  @ApiProperty()
  @IsBoolean()
  accept: boolean;
}

@Injectable()
export class ExchangesService {
  constructor(
    @InjectRepository(TradeRequest) private readonly repo: Repository<TradeRequest>,
    private readonly offers: OffersService,
    private readonly notifications: NotificationsService,
  ) {}

  private async get(id: string) {
    const r = await this.repo.findOneBy({ id });
    if (!r) throw new NotFoundException('Échange introuvable');
    return r;
  }

  async mine(user: User) {
    const qb = this.repo
      .createQueryBuilder('r')
      .leftJoinAndSelect('r.offer', 'offer')
      .leftJoinAndSelect('offer.product', 'product')
      .leftJoinAndSelect('offer.producer', 'producer')
      .leftJoinAndSelect('offer.collectionPoint', 'point')
      .leftJoinAndSelect('r.buyer', 'buyer')
      .where('buyer.id = :id OR producer.id = :id', { id: user.id })
      .orderBy('COALESCE(r.answeredAt, r.createdAt)', 'DESC');
    return (await qb.getMany()).map((r) => requestView(r, user));
  }

  async create(buyer: User, offerId: string, dto: RequestDto) {
    const offer = await this.offers.get(offerId);
    if (offer.status !== OfferStatus.Active) throw new BadRequestException('Offre indisponible');
    const r = this.repo.create({ kind: dto.kind, offer, buyer });
    switch (dto.kind) {
      case RequestKind.Prix:
        if (!dto.price) throw new BadRequestException('Indiquez un prix');
        r.price = dto.price;
        break;
      case RequestKind.Quantite:
        if (!dto.quantity) throw new BadRequestException('Indiquez une quantité');
        r.quantity = dto.quantity;
        break;
      case RequestKind.Date:
        if (!dto.date || !isOpenCollectionDay(offer.collectionPoint, dto.date)) throw new BadRequestException('Choisissez un jour de collecte ouvert');
        r.date = dto.date;
        break;
      case RequestKind.Question:
        if (!dto.question) throw new BadRequestException('Choisissez une question');
        r.question = dto.question;
        break;
      case RequestKind.Photos:
        break;
    }
    const saved = await this.repo.save(r);
    await this.notifications.notify(offer.producer, 'Nouvelle demande', `${buyer.code} : ${dto.kind} sur votre offre ${offer.product.name}.`);
    return requestView(saved, buyer);
  }

  /** Réponse du producteur : uniquement des choix structurés. */
  async answer(seller: User, id: string, dto: AnswerDto) {
    const r = await this.get(id);
    if (r.offer.producer.id !== seller.id) throw new ForbiddenException('Cet échange ne vous est pas adressé');
    if (r.status !== RequestStatus.EnAttente) throw new BadRequestException('Échange déjà traité');
    r.answeredAt = new Date();
    if (r.kind === RequestKind.Question) {
      const allowed = QUESTIONS[r.question ?? ''] ?? [];
      if (!dto.answer || !allowed.includes(dto.answer)) throw new BadRequestException('Choisissez une des réponses proposées');
      r.answer = dto.answer;
      r.status = RequestStatus.Repondue;
    } else if (r.kind === RequestKind.Photos) {
      if (!dto.accept) {
        r.status = RequestStatus.Refusee;
      } else {
        r.answer = 'Photos du lot ajoutées par le vendeur';
        r.status = RequestStatus.Repondue;
        r.offer.photos = Math.max(r.offer.photos, 3);
        await this.repo.manager.save(r.offer);
      }
    } else if (r.kind === RequestKind.Prix && dto.counterPrice) {
      r.counterPrice = dto.counterPrice;
      r.status = RequestStatus.ContreProposee;
    } else {
      if (dto.answer) throw new BadRequestException('Aucun texte libre n’est accepté');
      r.status = dto.accept ? RequestStatus.Acceptee : RequestStatus.Refusee;
    }
    const saved = await this.repo.save(r);
    await this.notifications.notify(r.buyer, 'Réponse du producteur', `${r.offer.producer.code} : ${saved.status} (${r.offer.product.name}).`);
    return requestView(saved, seller);
  }

  /** Le transformateur accepte ou refuse une contre-proposition. */
  async answerCounter(buyer: User, id: string, accept: boolean) {
    const r = await this.get(id);
    if (r.buyer.id !== buyer.id) throw new ForbiddenException('Cet échange ne vous concerne pas');
    if (r.status !== RequestStatus.ContreProposee) throw new BadRequestException('Aucune contre-proposition en attente');
    r.status = accept ? RequestStatus.Acceptee : RequestStatus.Refusee;
    r.answeredAt = new Date();
    const saved = await this.repo.save(r);
    await this.notifications.notify(r.offer.producer, accept ? 'Contre-proposition acceptée' : 'Contre-proposition refusée', `${buyer.code} — ${r.offer.product.name}.`);
    return requestView(saved, buyer);
  }
}

@ApiTags('Échanges structurés')
@ApiBearerAuth()
@Controller()
export class ExchangesController {
  constructor(private readonly service: ExchangesService) {}

  @Get('echanges')
  @Roles(Role.Transformateur, ...SELLER_ROLES)
  mine(@CurrentUser() user: User) {
    return this.service.mine(user);
  }

  @Post('offres/:id/echanges')
  @Roles(Role.Transformateur)
  @ApiOperation({ summary: 'Contre-offre, quantité, photos, jour ou question prédéfinie — pas de texte libre' })
  create(@CurrentUser() user: User, @Param('id', ParseUUIDPipe) id: string, @Body() dto: RequestDto) {
    return this.service.create(user, id, dto);
  }

  @Post('echanges/:id/reponse')
  @Roles(...SELLER_ROLES)
  answer(@CurrentUser() user: User, @Param('id', ParseUUIDPipe) id: string, @Body() dto: AnswerDto) {
    return this.service.answer(user, id, dto);
  }

  @Post('echanges/:id/contre-reponse')
  @Roles(Role.Transformateur)
  counter(@CurrentUser() user: User, @Param('id', ParseUUIDPipe) id: string, @Body() dto: CounterAnswerDto) {
    return this.service.answerCounter(user, id, dto.accept);
  }
}

@Module({
  imports: [OffersModule],
  controllers: [ExchangesController],
  providers: [ExchangesService],
})
export class ExchangesModule {}
