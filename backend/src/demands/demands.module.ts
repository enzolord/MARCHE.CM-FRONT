import { BadRequestException, Body, Controller, ForbiddenException, Get, HttpCode, Injectable, Module, NotFoundException, Param, ParseUUIDPipe, Post } from '@nestjs/common';
import { ApiBearerAuth, ApiOperation, ApiProperty, ApiPropertyOptional, ApiTags } from '@nestjs/swagger';
import { InjectRepository } from '@nestjs/typeorm';
import { IsBoolean, IsDateString, IsEnum, IsInt, IsNumber, IsOptional, IsPositive, IsString, IsUUID, Min } from 'class-validator';
import { Repository } from 'typeorm';
import { CurrentUser, Roles } from '../common/auth';
import { publicUser } from '../common/views';
import { CatalogModule, CatalogService } from '../catalog/catalog.module';
import { NotificationsService } from '../core/core.module';
import { Grade, OfferStatus, Role, SELLER_ROLES } from '../domain/enums';
import { Demand, Offer, User } from '../entities';
import { OffersModule, OffersService } from '../offers/offers.module';

class DemandDto {
  @ApiProperty({ example: 'manioc' }) @IsString() productId: string;
  @ApiProperty({ example: 2000 }) @IsNumber() @IsPositive() quantity: number;
  @ApiProperty({ example: 140 }) @IsInt() @Min(1) maxPrice: number;
  @ApiProperty({ example: '2027-01-08' }) @IsDateString() deadline: string;
  @ApiPropertyOptional({ enum: Grade }) @IsOptional() @IsEnum(Grade) grade?: Grade;
  @ApiPropertyOptional() @IsOptional() @IsBoolean() recurring?: boolean;
}

class ProposeDto {
  @ApiProperty({ description: 'Une de vos offres actives pour ce produit' }) @IsUUID() offerId: string;
}

/** Score de mise en relation (pilote : même zone, donc prix, quantité, note). */
export function matchScore(o: Offer, d: Demand): number {
  if (o.product.id !== d.product.id) return 0;
  const price = o.unitPrice <= d.maxPrice ? 1 : Math.max(0, 1 - ((o.unitPrice - d.maxPrice) / d.maxPrice) * 4);
  const quantity = Math.min(1, o.quantity / d.quantity);
  const rating = Math.min(1, o.producer.rating / 5);
  const grade = !d.grade || d.grade >= o.grade ? 1 : 0.5;
  return Math.round(100 * (0.4 * grade + 0.3 * price + 0.2 * quantity + 0.1 * rating));
}

function view(d: Demand, viewer: User, score?: number) {
  return {
    id: d.id,
    product: d.product,
    quantity: d.quantity,
    maxPrice: d.maxPrice,
    deadline: d.deadline,
    grade: d.grade,
    recurring: d.recurring,
    responses: d.responses,
    open: d.open,
    createdAt: d.createdAt,
    mine: d.buyer.id === viewer.id,
    buyer: publicUser(d.buyer),
    score,
  };
}

@Injectable()
export class DemandsService {
  constructor(
    @InjectRepository(Demand) private readonly repo: Repository<Demand>,
    @InjectRepository(Offer) private readonly offerRepo: Repository<Offer>,
    private readonly catalog: CatalogService,
    private readonly offers: OffersService,
    private readonly notifications: NotificationsService,
  ) {}

  async list(viewer: User) {
    if (viewer.role === Role.Transformateur) {
      return (await this.repo.find({ where: { buyer: { id: viewer.id } }, order: { createdAt: 'DESC' } })).map((d) => view(d, viewer));
    }
    const demands = await this.repo.find({ where: { open: true }, order: { createdAt: 'DESC' } });
    const mine = await this.offerRepo.find({ where: { producer: { id: viewer.id }, status: OfferStatus.Active } });
    return demands
      .map((d) => view(d, viewer, Math.max(0, ...mine.map((o) => matchScore(o, d)))))
      .sort((a, b) => (b.score ?? 0) - (a.score ?? 0));
  }

  async create(buyer: User, dto: DemandDto) {
    const product = await this.catalog.product(dto.productId);
    const d = await this.repo.save(this.repo.create({ ...dto, product, buyer, grade: dto.grade ?? null, recurring: dto.recurring ?? false }));
    return view(d, buyer);
  }

  async close(buyer: User, id: string) {
    const d = await this.repo.findOneBy({ id });
    if (!d) throw new NotFoundException('Demande introuvable');
    if (d.buyer.id !== buyer.id) throw new ForbiddenException('Ce n’est pas votre demande');
    d.open = false;
    await this.repo.save(d);
  }

  /** Le producteur propose une de ses offres : MARCHE.CM transmet, sans contact direct. */
  async propose(seller: User, id: string, offerId: string) {
    const d = await this.repo.findOneBy({ id, open: true });
    if (!d) throw new NotFoundException('Demande introuvable');
    const offer = await this.offers.get(offerId);
    if (offer.producer.id !== seller.id) throw new ForbiddenException('Ce n’est pas votre offre');
    if (offer.product.id !== d.product.id) throw new BadRequestException('Le produit ne correspond pas');
    d.responses++;
    await this.repo.save(d);
    await this.notifications.notify(d.buyer, 'Proposition reçue', `${seller.code} propose ${offer.quantity} ${offer.product.unit} à ${offer.unitPrice} FCFA (offre ${offer.id}).`);
    return { sent: true, score: matchScore(offer, d) };
  }
}

@ApiTags('Demandes')
@ApiBearerAuth()
@Controller('demandes')
export class DemandsController {
  constructor(private readonly service: DemandsService) {}

  @Get()
  @Roles(Role.Transformateur, ...SELLER_ROLES)
  @ApiOperation({ summary: 'Transformateur : mes besoins. Producteur : besoins ouverts triés par correspondance.' })
  list(@CurrentUser() user: User) {
    return this.service.list(user);
  }

  @Post()
  @Roles(Role.Transformateur)
  create(@CurrentUser() user: User, @Body() dto: DemandDto) {
    return this.service.create(user, dto);
  }

  @Post(':id/fermer')
  @HttpCode(204)
  @Roles(Role.Transformateur)
  close(@CurrentUser() user: User, @Param('id', ParseUUIDPipe) id: string) {
    return this.service.close(user, id);
  }

  @Post(':id/proposer')
  @Roles(...SELLER_ROLES)
  propose(@CurrentUser() user: User, @Param('id', ParseUUIDPipe) id: string, @Body() dto: ProposeDto) {
    return this.service.propose(user, id, dto.offerId);
  }
}

@Module({
  imports: [CatalogModule, OffersModule],
  controllers: [DemandsController],
  providers: [DemandsService],
})
export class DemandsModule {}
