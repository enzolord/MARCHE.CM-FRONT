import { BadRequestException, Body, Controller, ForbiddenException, Get, Injectable, Module, NotFoundException, Param, ParseUUIDPipe, Post, Query } from '@nestjs/common';
import { ApiBearerAuth, ApiProperty, ApiPropertyOptional, ApiTags } from '@nestjs/swagger';
import { InjectRepository } from '@nestjs/typeorm';
import { Type } from 'class-transformer';
import { IsBoolean, IsDateString, IsEnum, IsInt, IsNumber, IsOptional, IsPositive, IsString, Max, MaxLength, Min } from 'class-validator';
import { In, Repository } from 'typeorm';
import { CurrentUser, Roles } from '../common/auth';
import { maskContacts } from '../common/sanitize';
import { offerView } from '../common/views';
import { CatalogModule, CatalogService } from '../catalog/catalog.module';
import { Grade, OfferStatus, RequestKind, RequestStatus, Role, SELLER_ROLES } from '../domain/enums';
import { Offer, TradeRequest, User } from '../entities';

export class OfferDto {
  @ApiProperty({ example: 'manioc' })
  @IsString()
  productId: string;

  @ApiProperty({ example: 1500 })
  @IsNumber()
  @IsPositive()
  quantity: number;

  @ApiProperty({ example: 130 })
  @IsInt()
  @Min(1)
  unitPrice: number;

  @ApiPropertyOptional({ example: 100 })
  @IsOptional()
  @IsNumber()
  @IsPositive()
  minOrder?: number;

  @ApiProperty({ example: '2026-12-29' })
  @IsDateString()
  availableFrom: string;

  @ApiProperty({ enum: Grade })
  @IsEnum(Grade)
  grade: Grade;

  @ApiPropertyOptional({ description: 'Numéros, liens et mentions de contact sont retirés automatiquement' })
  @IsOptional()
  @IsString()
  @MaxLength(500)
  description?: string;

  @ApiPropertyOptional()
  @IsOptional()
  @IsInt()
  @Min(0)
  @Max(6)
  photos?: number;
}

class OfferQuery {
  @IsOptional() @IsString() product?: string;
  @IsOptional() @IsString() category?: string;
  @IsOptional() @IsEnum(Grade) grade?: Grade;
  @IsOptional() @Type(() => Boolean) @IsBoolean() mine?: boolean;
}

@Injectable()
export class OffersService {
  constructor(
    @InjectRepository(Offer) private readonly offers: Repository<Offer>,
    @InjectRepository(TradeRequest) private readonly requests: Repository<TradeRequest>,
    private readonly catalog: CatalogService,
  ) {}

  async get(id: string) {
    const o = await this.offers.findOneBy({ id });
    if (!o) throw new NotFoundException('Offre introuvable');
    return o;
  }

  /** Prix négocié par ce transformateur sur cette offre, s'il y en a un. */
  async agreedPrice(offer: Offer, buyer: User): Promise<number | null> {
    const list = await this.requests.find({ where: { offer: { id: offer.id }, buyer: { id: buyer.id }, kind: RequestKind.Prix, status: RequestStatus.Acceptee }, order: { answeredAt: 'DESC' } });
    return list[0]?.agreedPrice ?? null;
  }

  async list(viewer: User, q: OfferQuery) {
    const where = q.mine
      ? { producer: { id: viewer.id } }
      : { status: In([OfferStatus.Active]), ...(q.product ? { product: { id: q.product } } : {}), ...(q.category ? { product: { category: q.category } } : {}), ...(q.grade ? { grade: q.grade } : {}) };
    const list = await this.offers.find({ where, order: { createdAt: 'DESC' }, take: 200 });
    const out = [];
    for (const o of list) out.push(offerView(o, viewer, { agreedPrice: viewer.role === Role.Transformateur ? await this.agreedPrice(o, viewer) : null }));
    return out;
  }

  async detail(viewer: User, id: string) {
    const o = await this.get(id);
    if (o.producer.id !== viewer.id) await this.offers.increment({ id }, 'views', 1);
    return offerView(o, viewer, { agreedPrice: viewer.role === Role.Transformateur ? await this.agreedPrice(o, viewer) : null });
  }

  async create(user: User, dto: OfferDto) {
    const product = await this.catalog.product(dto.productId);
    const point = await this.catalog.point();
    const { text, masked } = maskContacts(dto.description ?? '');
    const offer = await this.offers.save(
      this.offers.create({
        product,
        producer: user,
        collectionPoint: point,
        quantity: dto.quantity,
        unitPrice: dto.unitPrice,
        minOrder: Math.min(dto.minOrder ?? 1, dto.quantity),
        availableFrom: dto.availableFrom,
        grade: dto.grade,
        description: text,
        photos: dto.photos ?? 0,
        groupSale: user.role === Role.Cooperative,
      }),
    );
    return { ...offerView(offer, user), contactsRemoved: masked };
  }

  async withdraw(user: User, id: string) {
    const o = await this.get(id);
    if (o.producer.id !== user.id) throw new ForbiddenException('Ce n’est pas votre offre');
    if (o.status === OfferStatus.Vendue) throw new BadRequestException('Offre déjà vendue');
    o.status = OfferStatus.Retiree;
    return offerView(await this.offers.save(o), user);
  }
}

@ApiTags('Offres')
@ApiBearerAuth()
@Controller('offres')
export class OffersController {
  constructor(private readonly service: OffersService) {}

  @Get()
  list(@CurrentUser() user: User, @Query() q: OfferQuery) {
    return this.service.list(user, q);
  }

  @Get(':id')
  detail(@CurrentUser() user: User, @Param('id', ParseUUIDPipe) id: string) {
    return this.service.detail(user, id);
  }

  @Post()
  @Roles(...SELLER_ROLES)
  create(@CurrentUser() user: User, @Body() dto: OfferDto) {
    return this.service.create(user, dto);
  }

  @Post(':id/retirer')
  @Roles(...SELLER_ROLES)
  withdraw(@CurrentUser() user: User, @Param('id', ParseUUIDPipe) id: string) {
    return this.service.withdraw(user, id);
  }
}

@Module({
  imports: [CatalogModule],
  controllers: [OffersController],
  providers: [OffersService],
  exports: [OffersService],
})
export class OffersModule {}
