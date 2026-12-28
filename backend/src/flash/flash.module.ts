import { BadRequestException, Body, Controller, Get, Injectable, Module, Param, ParseUUIDPipe, Post } from '@nestjs/common';
import { ApiBearerAuth, ApiProperty, ApiPropertyOptional, ApiTags } from '@nestjs/swagger';
import { InjectRepository } from '@nestjs/typeorm';
import { IsEnum, IsIn, IsInt, IsNumber, IsOptional, IsPositive, IsString, Max, MaxLength, Min } from 'class-validator';
import { MoreThan, Repository } from 'typeorm';
import { CurrentUser, Roles } from '../common/auth';
import { maskContacts } from '../common/sanitize';
import { publicUser } from '../common/views';
import { CatalogModule, CatalogService } from '../catalog/catalog.module';
import { MobileMoney, QUARTIERS_DOUALA, Role, SELLER_ROLES } from '../domain/enums';
import { FlashSale, User } from '../entities';
import { OrdersModule, OrdersService } from '../orders/orders.module';

class FlashDto {
  @ApiProperty({ example: 'plantain' }) @IsString() productId: string;
  @ApiProperty({ example: 40 }) @IsNumber() @IsPositive() quantity: number;
  @ApiProperty({ example: 2800 }) @IsInt() @Min(1) initialPrice: number;
  @ApiProperty({ example: 1500 }) @IsInt() @Min(1) floorPrice: number;
  @ApiProperty({ example: 48 }) @IsInt() @Min(6) @Max(96) hours: number;
  @ApiPropertyOptional() @IsOptional() @IsString() @MaxLength(300) condition?: string;
}

class BuyFlashDto {
  @ApiProperty({ enum: MobileMoney }) @IsEnum(MobileMoney) payment: MobileMoney;
  @ApiPropertyOptional({ enum: QUARTIERS_DOUALA }) @IsOptional() @IsIn(QUARTIERS_DOUALA) quartier?: string;
}

function view(f: FlashSale, now = new Date()) {
  return {
    id: f.id,
    product: f.product,
    quantity: f.quantity,
    initialPrice: f.initialPrice,
    floorPrice: f.floorPrice,
    currentPrice: f.priceAt(now),
    start: f.start,
    end: f.end,
    condition: f.condition,
    sold: f.sold,
    producer: publicUser(f.producer),
  };
}

@Injectable()
export class FlashService {
  constructor(
    @InjectRepository(FlashSale) private readonly repo: Repository<FlashSale>,
    private readonly catalog: CatalogService,
  ) {}

  async open() {
    return (await this.repo.find({ where: { sold: false, end: MoreThan(new Date()) }, order: { end: 'ASC' } })).map((f) => view(f));
  }

  async create(user: User, dto: FlashDto) {
    if (dto.floorPrice > dto.initialPrice) throw new BadRequestException('Le prix plancher dépasse le prix de départ');
    const product = await this.catalog.product(dto.productId);
    if (!product.perishable) throw new BadRequestException('Vente Flash réservée aux produits périssables');
    const start = new Date();
    const f = await this.repo.save(
      this.repo.create({ product, producer: user, quantity: dto.quantity, initialPrice: dto.initialPrice, floorPrice: dto.floorPrice, start, end: new Date(start.getTime() + dto.hours * 3600_000), condition: maskContacts(dto.condition ?? '').text }),
    );
    return view(f);
  }
}

@ApiTags('Ventes Flash')
@ApiBearerAuth()
@Controller('flash')
export class FlashController {
  constructor(
    private readonly service: FlashService,
    private readonly orders: OrdersService,
  ) {}

  @Get()
  open() {
    return this.service.open();
  }

  @Post()
  @Roles(...SELLER_ROLES)
  create(@CurrentUser() user: User, @Body() dto: FlashDto) {
    return this.service.create(user, dto);
  }

  @Post(':id/acheter')
  @Roles(Role.Transformateur)
  buy(@CurrentUser() user: User, @Param('id', ParseUUIDPipe) id: string, @Body() dto: BuyFlashDto) {
    return this.orders.buyFlash(user, id, dto.payment, dto.quartier);
  }
}

@Module({
  imports: [CatalogModule, OrdersModule],
  controllers: [FlashController],
  providers: [FlashService],
})
export class FlashModule {}
