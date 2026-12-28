import { BadRequestException, Body, Controller, ForbiddenException, Get, HttpException, HttpStatus, Injectable, Module, NotFoundException, Param, ParseUUIDPipe, Post } from '@nestjs/common';
import { ApiBearerAuth, ApiOperation, ApiProperty, ApiTags } from '@nestjs/swagger';
import { InjectRepository } from '@nestjs/typeorm';
import { Matches } from 'class-validator';
import { IsNull, Repository } from 'typeorm';
import { CurrentUser, Roles } from '../common/auth';
import { missionView } from '../common/views';
import { NotificationsService, OrderFlow } from '../core/core.module';
import { MissionStatus, OrderStatus, Role } from '../domain/enums';
import { Mission, Order, User } from '../entities';

class DeliverDto {
  @ApiProperty({ example: '482913', description: 'Code donné par le transformateur après vérification du lot' })
  @Matches(/^\d{6}$/)
  code: string;
}

@Injectable()
export class MissionsService {
  constructor(
    @InjectRepository(Mission) private readonly repo: Repository<Mission>,
    private readonly flow: OrderFlow,
    private readonly notifications: NotificationsService,
  ) {}

  async get(id: string) {
    const m = await this.repo.findOneBy({ id });
    if (!m) throw new NotFoundException('Mission introuvable');
    return m;
  }

  /** Missions du transporteur et missions encore libres. */
  async list(user: User) {
    const mine = await this.repo.find({ where: { order: { transporter: { id: user.id } } }, order: { when: 'DESC' } });
    const free = await this.repo.find({ where: { order: { transporter: IsNull() }, status: MissionStatus.Proposee }, order: { when: 'ASC' } });
    return [...free, ...mine].map((m) => missionView(m, user));
  }

  async accept(user: User, id: string) {
    return this.flow.transaction(async (em) => {
      const m = await em.getRepository(Mission).findOneOrFail({ where: { id } });
      if (m.order.transporter && m.order.transporter.id !== user.id) throw new BadRequestException('Mission déjà prise');
      m.order.transporter = user;
      m.status = MissionStatus.Acceptee;
      await em.getRepository(Order).save(m.order);
      await em.getRepository(Mission).save(m);
      return missionView(m, user);
    });
  }

  /** Livraison prouvée par le code du transformateur (5 essais maximum). */
  async deliver(user: User, id: string, code: string) {
    const check = await this.get(id);
    const order = check.order;
    if (order.transporter?.id !== user.id) throw new ForbiddenException('Mission d’un autre transporteur');
    if (order.status !== OrderStatus.EnLivraison) throw new BadRequestException('Le lot n’a pas été remis au départ de Missolé');
    if (order.codeAttempts >= 5) throw new HttpException('Code bloqué : contactez l’équipe MARCHE.CM', HttpStatus.LOCKED);
    if (code !== order.deliveryCode) {
      // Hors transaction : l'essai raté doit rester compté.
      await this.repo.manager.getRepository(Order).increment({ id: order.id }, 'codeAttempts', 1);
      throw new BadRequestException(`Code incorrect (${4 - order.codeAttempts} essai(s) restant(s))`);
    }
    return this.flow.transaction(async (em) => {
      const m = await em.getRepository(Mission).findOneOrFail({ where: { id } });
      m.status = MissionStatus.Terminee;
      await em.getRepository(Mission).save(m);
      await this.flow.move(em, m.order, OrderStatus.Livree, 'Code de réception vérifié');
      await this.notifications.notify(m.order.buyer, 'Livrée', `Commande ${m.order.number} livrée. Confirmez la réception ou signalez un problème sous 24 h.`, em);
      return missionView(m, user);
    });
  }
}

@ApiTags('Missions (transporteur)')
@ApiBearerAuth()
@Roles(Role.Transporteur)
@Controller('missions')
export class MissionsController {
  constructor(private readonly service: MissionsService) {}

  @Get()
  list(@CurrentUser() user: User) {
    return this.service.list(user);
  }

  @Post(':id/accepter')
  accept(@CurrentUser() user: User, @Param('id', ParseUUIDPipe) id: string) {
    return this.service.accept(user, id);
  }

  @Post(':id/livrer')
  @ApiOperation({ summary: 'Saisir le code de réception du transformateur' })
  deliver(@CurrentUser() user: User, @Param('id', ParseUUIDPipe) id: string, @Body() dto: DeliverDto) {
    return this.service.deliver(user, id, dto.code);
  }
}

@Module({
  controllers: [MissionsController],
  providers: [MissionsService],
  exports: [MissionsService],
})
export class MissionsModule {}
