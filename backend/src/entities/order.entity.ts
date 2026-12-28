import { Column, CreateDateColumn, Entity, Index, ManyToOne, OneToMany, PrimaryGeneratedColumn } from 'typeorm';
import { Grade, MobileMoney, OrderStatus } from '../domain/enums';
import { CollectionPoint } from './collection-point.entity';
import { Offer } from './offer.entity';
import { Product } from './product.entity';
import { User } from './user.entity';
import { OrderEvent } from './order-event.entity';

@Entity('commandes')
export class Order {
  @PrimaryGeneratedColumn('uuid')
  id: string;

  /** Numéro lisible (#C1045). */
  @Index({ unique: true })
  @Column()
  number: string;

  @ManyToOne(() => Offer, { eager: true, nullable: true })
  offer: Offer | null;

  @ManyToOne(() => Product, { eager: true })
  product: Product;

  @ManyToOne(() => User, { eager: true })
  buyer: User;

  @ManyToOne(() => User, { eager: true })
  producer: User;

  @ManyToOne(() => User, { eager: true, nullable: true })
  transporter: User | null;

  @ManyToOne(() => CollectionPoint, { eager: true })
  collectionPoint: CollectionPoint;

  @Column({ type: 'real' })
  quantity: number;

  @Column({ type: 'int' })
  unitPrice: number;

  @Column({ type: 'real' })
  commissionRate: number;

  @Column({ type: 'int', default: 0 })
  deliveryFee: number;

  @Column({ default: false })
  isFlash: boolean;

  @Column({ type: 'enum', enum: MobileMoney })
  payment: MobileMoney;

  @Column({ type: 'enum', enum: OrderStatus, default: OrderStatus.EnAttentePaiement })
  status: OrderStatus;

  /** Jour de collecte à Missolé (dépôt le matin, livraison l'après-midi). */
  @Column({ type: 'date' })
  collectionDay: string;

  /** Adresse de livraison, visible seulement par le transporteur et l'acheteur. */
  @Column({ type: 'varchar', nullable: true })
  deliveryAddress: string | null;

  /** Étiquette attribuée à la réception au point de collecte. */
  @Column({ type: 'varchar', nullable: true })
  lotNumber: string | null;

  /** Code de réception à 6 chiffres (visible par le transformateur seulement). */
  @Column({ length: 6 })
  deliveryCode: string;

  @Column({ default: 0 })
  codeAttempts: number;

  @Column({ type: 'real', nullable: true })
  weighedKg: number | null;

  @Column({ type: 'enum', enum: Grade, nullable: true })
  grade: Grade | null;

  @Column({ type: 'varchar', nullable: true })
  qrCode: string | null;

  @Column({ type: 'varchar', nullable: true })
  disputeReason: string | null;

  @Column({ type: 'int', nullable: true })
  buyerRating: number | null;

  @Column({ type: 'int', nullable: true })
  producerRating: number | null;

  @Column({ type: 'timestamptz', nullable: true })
  deliveredAt: Date | null;

  @OneToMany(() => OrderEvent, (e) => e.order, { eager: true, cascade: true })
  history: OrderEvent[];

  @CreateDateColumn({ type: 'timestamptz' })
  createdAt: Date;

  get goodsAmount(): number {
    return Math.round(this.quantity * this.unitPrice);
  }

  get commission(): number {
    return Math.round(this.goodsAmount * this.commissionRate);
  }

  get totalPaid(): number {
    return this.goodsAmount + this.commission + this.deliveryFee;
  }
}
