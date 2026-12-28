import { Controller, Get, Injectable, Module, NotFoundException, Query } from '@nestjs/common';
import { ApiOperation, ApiTags } from '@nestjs/swagger';
import { InjectRepository } from '@nestjs/typeorm';
import { Repository } from 'typeorm';
import { Public } from '../common/auth';
import { nextCollectionDays } from '../common/schedule';
import { DISPUTE_REASONS, QUARTIERS_DOUALA, QUESTIONS } from '../domain/enums';
import { CollectionPoint, Product } from '../entities';

export const PILOT_POINT = 'missole';

@Injectable()
export class CatalogService {
  constructor(
    @InjectRepository(Product) private readonly products: Repository<Product>,
    @InjectRepository(CollectionPoint) private readonly points: Repository<CollectionPoint>,
  ) {}

  listProducts() {
    return this.products.find({ order: { category: 'ASC', name: 'ASC' } });
  }

  async product(id: string) {
    const p = await this.products.findOneBy({ id });
    if (!p) throw new NotFoundException('Produit inconnu');
    return p;
  }

  listPoints() {
    return this.points.find({ where: { active: true } });
  }

  async point(id = PILOT_POINT) {
    const p = await this.points.findOneBy({ id });
    if (!p) throw new NotFoundException('Point de collecte inconnu');
    return p;
  }
}

@ApiTags('Référentiel')
@Public()
@Controller()
export class CatalogController {
  constructor(private readonly service: CatalogService) {}

  @Get('produits')
  products() {
    return this.service.listProducts();
  }

  @Get('points-collecte')
  points() {
    return this.service.listPoints();
  }

  @Get('collecte/jours')
  @ApiOperation({ summary: 'Prochains jours de collecte encore ouverts à la commande' })
  async days(@Query('point') pointId?: string) {
    const point = await this.service.point(pointId);
    return { point: point.id, days: nextCollectionDays(point), depositHours: point.depositHours, deliveryHours: point.deliveryHours, cutoffHour: point.cutoffHour };
  }

  @Get('referentiel')
  @ApiOperation({ summary: 'Questions et réponses prédéfinies, motifs de litige, quartiers de livraison' })
  referentiel() {
    return { questions: QUESTIONS, disputeReasons: DISPUTE_REASONS, quartiers: QUARTIERS_DOUALA };
  }
}

@Module({
  controllers: [CatalogController],
  providers: [CatalogService],
  exports: [CatalogService],
})
export class CatalogModule {}
