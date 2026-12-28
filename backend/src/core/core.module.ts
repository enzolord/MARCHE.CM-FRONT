import { BadRequestException, Global, Injectable, Module, OnModuleInit } from '@nestjs/common';
import { InjectDataSource, InjectRepository, TypeOrmModule } from '@nestjs/typeorm';
import { randomInt } from 'crypto';
import { DataSource, EntityManager, IsNull, Repository } from 'typeorm';
import { LedgerKind, OrderStatus, Role } from '../domain/enums';
import { ENTITIES } from '../entities';
import { LedgerEntry, Notification, Order, OrderEvent, User } from '../entities';

/** Transitions autorisées (diagramme d'états-transitions). */
const TRANSITIONS: Record<OrderStatus, OrderStatus[]> = {
  [OrderStatus.EnAttentePaiement]: [OrderStatus.PayeeSequestre, OrderStatus.Annulee],
  [OrderStatus.PayeeSequestre]: [OrderStatus.EnPreparation, OrderStatus.Remboursee],
  [OrderStatus.EnPreparation]: [OrderStatus.AuPointCollecte, OrderStatus.Remboursee],
  [OrderStatus.AuPointCollecte]: [OrderStatus.ControleeConforme, OrderStatus.Remboursee],
  [OrderStatus.ControleeConforme]: [OrderStatus.EnLivraison, OrderStatus.Livree],
  [OrderStatus.EnLivraison]: [OrderStatus.Livree],
  [OrderStatus.Livree]: [OrderStatus.Cloturee, OrderStatus.EnLitige],
  [OrderStatus.EnLitige]: [OrderStatus.Cloturee, OrderStatus.Remboursee],
  [OrderStatus.Cloturee]: [],
  [OrderStatus.Remboursee]: [],
  [OrderStatus.Annulee]: [],
};

@Injectable()
export class NotificationsService {
  constructor(@InjectRepository(Notification) private readonly repo: Repository<Notification>) {}

  async notify(user: User, title: string, body: string, em?: EntityManager) {
    const r = em ? em.getRepository(Notification) : this.repo;
    await r.save(r.create({ user, title, body }));
  }

  list(user: User) {
    return this.repo.find({ where: { user: { id: user.id } }, order: { at: 'DESC' }, take: 50 });
  }

  async markAllRead(user: User) {
    await this.repo.update({ user: { id: user.id }, read: false }, { read: true });
  }
}

@Injectable()
export class LedgerService {
  constructor(@InjectRepository(LedgerEntry) private readonly repo: Repository<LedgerEntry>) {}

  async post(em: EntityManager, e: { user?: User | null; account?: string; order?: Order | null; kind: LedgerKind; label: string; amount: number }) {
    if (e.amount === 0) return;
    const r = em.getRepository(LedgerEntry);
    await r.save(r.create({ user: e.user ?? null, account: e.account ?? 'utilisateur', order: e.order ?? null, kind: e.kind, label: e.label, amount: Math.round(e.amount) }));
  }

  async balance(user: User): Promise<number> {
    const row = await this.repo
      .createQueryBuilder('m')
      .select('COALESCE(SUM(m.amount), 0)', 'total')
      .where('m.userId = :id', { id: user.id })
      .getRawOne<{ total: string }>();
    return Number(row?.total ?? 0);
  }

  async accountBalance(account: 'sequestre' | 'commissions'): Promise<number> {
    const row = await this.repo
      .createQueryBuilder('m')
      .select('COALESCE(SUM(m.amount), 0)', 'total')
      .where('m.account = :account', { account })
      .getRawOne<{ total: string }>();
    return Number(row?.total ?? 0);
  }

  history(user: User) {
    return this.repo.find({ where: { user: { id: user.id } }, order: { at: 'DESC' }, take: 100 });
  }

  platform() {
    return this.repo.find({ where: { user: IsNull() }, order: { at: 'DESC' }, take: 100 });
  }
}

@Injectable()
export class OrderFlow {
  constructor(
    @InjectDataSource() private readonly ds: DataSource,
    private readonly ledger: LedgerService,
    private readonly notifications: NotificationsService,
  ) {}

  /** Change l'état d'une commande en respectant le diagramme d'états. */
  async move(em: EntityManager, order: Order, to: OrderStatus, note: string | null = null) {
    if (!TRANSITIONS[order.status].includes(to)) {
      throw new BadRequestException(`Transition impossible : de ${order.status} vers ${to}`);
    }
    order.status = to;
    if (to === OrderStatus.Livree) order.deliveredAt = new Date();
    await em.getRepository(Order).save(order);
    const ev = em.getRepository(OrderEvent).create({ order: { id: order.id } as Order, status: to, note });
    await em.getRepository(OrderEvent).save(ev);
    order.history = [...(order.history ?? []), ev];
  }

  /** Premier événement de l'historique (création de la commande). */
  async start(em: EntityManager, order: Order, note: string) {
    const ev = em.getRepository(OrderEvent).create({ order: { id: order.id } as Order, status: order.status, note });
    await em.getRepository(OrderEvent).save(ev);
    order.history = [ev];
  }

  /** Paiement reçu : les fonds vont sur le compte séquestre. */
  async markPaid(em: EntityManager, order: Order) {
    await this.move(em, order, OrderStatus.PayeeSequestre, `Paiement ${order.payment === 'mtn' ? 'MTN Mobile Money' : 'Orange Money'} reçu — fonds bloqués`);
    await this.ledger.post(em, { user: order.buyer, order, kind: LedgerKind.Paiement, label: `Commande ${order.number} — ${order.product.name}`, amount: -order.totalPaid });
    await this.ledger.post(em, { account: 'sequestre', order, kind: LedgerKind.Sequestre, label: `Séquestre ${order.number}`, amount: order.totalPaid });
    await this.notifications.notify(order.producer, 'Nouvelle commande payée', `${order.quantity} ${order.product.unit} de ${order.product.name.toLowerCase()} pour ${order.buyer.code}. Dépôt à ${order.collectionPoint.village} le ${order.collectionDay}.`, em);
    await this.notifications.notify(order.buyer, 'Paiement reçu', `Commande ${order.number} : ${order.totalPaid} FCFA bloqués jusqu'à la livraison.`, em);
  }

  /** Clôture : versement au producteur et au transporteur, commission à la plateforme. */
  async close(em: EntityManager, order: Order, note: string, producerShare = 1) {
    const toProducer = Math.round(order.goodsAmount * producerShare);
    const refund = order.goodsAmount - toProducer;
    const fee = order.transporter ? order.deliveryFee : 0;
    await this.move(em, order, OrderStatus.Cloturee, note);
    await this.ledger.post(em, { account: 'sequestre', order, kind: LedgerKind.Sequestre, label: `Libération ${order.number}`, amount: -order.totalPaid });
    await this.ledger.post(em, { user: order.producer, order, kind: LedgerKind.Versement, label: `Commande ${order.number} — ${order.product.name}`, amount: toProducer });
    if (fee > 0) await this.ledger.post(em, { user: order.transporter, order, kind: LedgerKind.Versement, label: `Mission ${order.number}`, amount: fee });
    if (refund > 0) await this.ledger.post(em, { user: order.buyer, order, kind: LedgerKind.Remboursement, label: `Remboursement partiel ${order.number}`, amount: refund });
    // Commission et frais de livraison non reversés (retrait sur place) restent à la plateforme.
    await this.ledger.post(em, { account: 'commissions', order, kind: LedgerKind.Commission, label: `Commission ${order.number}`, amount: order.commission + (order.deliveryFee - fee) });
    await this.notifications.notify(order.producer, 'Versement effectué', `${toProducer} FCFA versés pour la commande ${order.number}.`, em);
  }

  /** Remboursement intégral du transformateur. */
  async refund(em: EntityManager, order: Order, note: string) {
    await this.move(em, order, OrderStatus.Remboursee, note);
    await this.ledger.post(em, { account: 'sequestre', order, kind: LedgerKind.Sequestre, label: `Remboursement ${order.number}`, amount: -order.totalPaid });
    await this.ledger.post(em, { user: order.buyer, order, kind: LedgerKind.Remboursement, label: `Remboursement ${order.number}`, amount: order.totalPaid });
    await this.notifications.notify(order.buyer, 'Remboursement', `Commande ${order.number} : ${order.totalPaid} FCFA remboursés.`, em);
  }

  transaction<T>(fn: (em: EntityManager) => Promise<T>) {
    return this.ds.transaction(fn);
  }
}

/** Identifiants lisibles : codes publics, numéros de commande et d'étiquette. */
@Injectable()
export class Codes implements OnModuleInit {
  constructor(@InjectDataSource() private readonly ds: DataSource) {}

  async onModuleInit() {
    await this.ds.query('CREATE SEQUENCE IF NOT EXISTS commande_seq START 1045');
  }

  async publicCode(role: Role): Promise<string> {
    const [prefix, digits] = (
      {
        [Role.Producteur]: ['P', 4],
        [Role.Cooperative]: ['G', 3],
        [Role.Transformateur]: ['T', 3],
        [Role.Transporteur]: ['L', 2],
        [Role.Agent]: ['A', 2],
        [Role.Operateur]: ['OP', 2],
      } as Record<Role, [string, number]>
    )[role];
    for (let i = 0; i < 50; i++) {
      const n = randomInt(1, 10 ** (digits + (i > 20 ? 1 : 0)));
      const code = `${prefix}-${String(n).padStart(digits, '0')}`;
      if (!(await this.ds.getRepository(User).existsBy({ code }))) return code;
    }
    throw new Error('Impossible de générer un code public');
  }

  async orderNumber(em: EntityManager): Promise<string> {
    const [{ n }] = await em.query(`SELECT nextval('commande_seq') AS n`);
    return `#C${n}`;
  }

  async lotNumber(em: EntityManager, day: string): Promise<string> {
    const [{ n }] = await em.query(`SELECT COUNT(*)::int + 1 AS n FROM commandes WHERE "collectionDay" = $1 AND "lotNumber" IS NOT NULL`, [day]);
    const [, mm, dd] = day.split('-');
    return `MIS-${dd}${mm}-${String(n).padStart(3, '0')}`;
  }

  deliveryCode(): string {
    return String(randomInt(0, 1_000_000)).padStart(6, '0');
  }
}

@Global()
@Module({
  imports: [TypeOrmModule.forFeature(ENTITIES)],
  providers: [NotificationsService, LedgerService, OrderFlow, Codes],
  exports: [TypeOrmModule, NotificationsService, LedgerService, OrderFlow, Codes],
})
export class CoreModule {}

