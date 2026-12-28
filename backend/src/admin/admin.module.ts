import { BadRequestException, Body, Controller, Get, Injectable, Module, NotFoundException, Param, ParseUUIDPipe, Post } from '@nestjs/common';
import { ApiBearerAuth, ApiOperation, ApiProperty, ApiTags } from '@nestjs/swagger';
import { InjectRepository } from '@nestjs/typeorm';
import { IsIn, IsUUID } from 'class-validator';
import { In, Repository } from 'typeorm';
import { CurrentUser, Roles } from '../common/auth';
import { nextCollectionDays } from '../common/schedule';
import { missionView, orderView, requestView } from '../common/views';
import { LedgerService, NotificationsService, OrderFlow } from '../core/core.module';
import { FINAL_STATUSES, MissionStatus, OrderStatus, RequestStatus, Role } from '../domain/enums';
import { CollectionPoint, Mission, Order, TradeRequest, User } from '../entities';
import { OrdersModule, OrdersService } from '../orders/orders.module';

class AssignDto {
  @ApiProperty() @IsUUID() transporterId: string;
}

class DecisionDto {
  @ApiProperty({ enum: [0, 0.5, 0.9, 1], description: 'Part de la marchandise versée au producteur (0 = remboursement intégral)' })
  @IsIn([0, 0.5, 0.9, 1])
  producerShare: number;
}

/** Espace de l'équipe MARCHE.CM. */
@Injectable()
export class AdminService {
  constructor(
    @InjectRepository(Order) private readonly orders: Repository<Order>,
    @InjectRepository(Mission) private readonly missions: Repository<Mission>,
    @InjectRepository(User) private readonly users: Repository<User>,
    @InjectRepository(TradeRequest) private readonly requests: Repository<TradeRequest>,
    @InjectRepository(CollectionPoint) private readonly points: Repository<CollectionPoint>,
    private readonly ordersService: OrdersService,
    private readonly flow: OrderFlow,
    private readonly ledger: LedgerService,
    private readonly notifications: NotificationsService,
  ) {}

  async dashboard() {
    const point = await this.points.findOneByOrFail({ id: 'missole' });
    const next = nextCollectionDays(point, new Date(), 1)[0];
    const active = await this.orders.find({ where: { status: In(Object.values(OrderStatus).filter((s) => !FINAL_STATUSES.includes(s))) } });
    const byStatus: Record<string, number> = {};
    for (const o of active) byStatus[o.status] = (byStatus[o.status] ?? 0) + 1;
    return {
      nextCollectionDay: next,
      ordersNextDay: active.filter((o) => o.collectionDay === next).length,
      byStatus,
      escrow: await this.ledger.accountBalance('sequestre'),
      commissions: await this.ledger.accountBalance('commissions'),
      unassignedMissions: await this.missions.count({ where: { status: MissionStatus.Proposee } }),
      openDisputes: byStatus[OrderStatus.EnLitige] ?? 0,
      openExchanges: await this.requests.count({ where: { status: In([RequestStatus.EnAttente, RequestStatus.ContreProposee]) } }),
      transporters: (await this.users.find({ where: { role: Role.Transporteur } })).map((t) => ({ id: t.id, code: t.code, name: t.company ?? t.name, rating: t.rating, verified: t.verified })),
    };
  }

  async listMissions(viewer: User) {
    return (await this.missions.find({ order: { when: 'DESC' }, take: 100 })).map((m) => missionView(m, viewer));
  }

  async assign(viewer: User, id: string, transporterId: string) {
    return this.flow.transaction(async (em) => {
      const m = await em.getRepository(Mission).findOne({ where: { id } });
      if (!m) throw new NotFoundException('Mission introuvable');
      const t = await em.getRepository(User).findOneBy({ id: transporterId, role: Role.Transporteur });
      if (!t) throw new BadRequestException('Transporteur inconnu');
      if (!t.verified) throw new BadRequestException('Transporteur non vérifié (CNI, permis, carte grise, caution)');
      m.order.transporter = t;
      m.status = MissionStatus.Acceptee;
      await em.getRepository(Order).save(m.order);
      await em.getRepository(Mission).save(m);
      await this.notifications.notify(t, 'Mission attribuée', `${m.order.lotNumber ?? m.order.number} : de ${m.pickup} vers ${m.dropoff}, ${m.fee} FCFA.`, em);
      return missionView(m, viewer);
    });
  }

  async disputes(viewer: User) {
    return (await this.orders.find({ where: { status: OrderStatus.EnLitige } })).map((o) => orderView(o, viewer));
  }

  async decide(viewer: User, id: string, share: number) {
    return this.flow.transaction(async (em) => {
      const o = await this.ordersService.get(id, em);
      if (o.status !== OrderStatus.EnLitige) throw new BadRequestException('Aucun litige ouvert sur cette commande');
      if (share === 0) await this.flow.refund(em, o, 'Décision MARCHE.CM : transformateur remboursé intégralement');
      else await this.flow.close(em, o, share === 1 ? 'Décision MARCHE.CM : paiement versé au producteur' : `Décision MARCHE.CM : ${share * 100} % au producteur`, share);
      return orderView(o, viewer);
    });
  }

  async exchanges(viewer: User) {
    return (await this.requests.find({ order: { createdAt: 'DESC' }, take: 100 })).map((r) => ({ ...requestView(r, viewer), buyer: r.buyer.code, producer: r.offer.producer.code }));
  }

  async verify(id: string) {
    const u = await this.users.findOneBy({ id });
    if (!u) throw new NotFoundException('Utilisateur introuvable');
    u.verified = true;
    await this.users.save(u);
    return { id: u.id, code: u.code, verified: true };
  }
}

@ApiTags('Équipe MARCHE.CM')
@ApiBearerAuth()
@Roles(Role.Operateur)
@Controller('admin')
export class AdminController {
  constructor(
    private readonly service: AdminService,
    private readonly orders: OrdersService,
  ) {}

  @Get('tableau-de-bord')
  dashboard() {
    return this.service.dashboard();
  }

  @Get('missions')
  missions(@CurrentUser() user: User) {
    return this.service.listMissions(user);
  }

  @Post('missions/:id/attribuer')
  assign(@CurrentUser() user: User, @Param('id', ParseUUIDPipe) id: string, @Body() dto: AssignDto) {
    return this.service.assign(user, id, dto.transporterId);
  }

  @Get('litiges')
  disputes(@CurrentUser() user: User) {
    return this.service.disputes(user);
  }

  @Post('litiges/:id/decision')
  @ApiOperation({ summary: 'Trancher un litige sur la base de la pesée et des photos de Missolé' })
  decide(@CurrentUser() user: User, @Param('id', ParseUUIDPipe) id: string, @Body() dto: DecisionDto) {
    return this.service.decide(user, id, dto.producerShare);
  }

  @Get('echanges')
  @ApiOperation({ summary: 'Échanges relayés (modération)' })
  exchanges(@CurrentUser() user: User) {
    return this.service.exchanges(user);
  }

  @Post('utilisateurs/:id/verifier')
  verify(@Param('id', ParseUUIDPipe) id: string) {
    return this.service.verify(id);
  }

  @Post('taches')
  @ApiOperation({ summary: 'Lancer les tâches périodiques (impayés, validation automatique)' })
  jobs() {
    return this.orders.runJobs();
  }
}

@Module({
  imports: [OrdersModule],
  controllers: [AdminController],
  providers: [AdminService],
})
export class AdminModule {}
