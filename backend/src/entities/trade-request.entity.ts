import { Column, CreateDateColumn, Entity, ManyToOne, PrimaryGeneratedColumn } from 'typeorm';
import { RequestKind, RequestStatus } from '../domain/enums';
import { Offer } from './offer.entity';
import { User } from './user.entity';

/** Échange structuré relayé par MARCHE.CM (pas de messagerie libre). */
@Entity('echanges')
export class TradeRequest {
  @PrimaryGeneratedColumn('uuid')
  id: string;

  @Column({ type: 'enum', enum: RequestKind })
  kind: RequestKind;

  @ManyToOne(() => Offer, { eager: true })
  offer: Offer;

  @ManyToOne(() => User, { eager: true })
  buyer: User;

  @Column({ type: 'int', nullable: true })
  price: number | null;

  @Column({ type: 'real', nullable: true })
  quantity: number | null;

  @Column({ type: 'date', nullable: true })
  date: string | null;

  /** Une des questions prédéfinies. */
  @Column({ type: 'varchar', nullable: true })
  question: string | null;

  @Column({ type: 'enum', enum: RequestStatus, default: RequestStatus.EnAttente })
  status: RequestStatus;

  @Column({ type: 'int', nullable: true })
  counterPrice: number | null;

  /** Une des réponses prédéfinies. */
  @Column({ type: 'varchar', nullable: true })
  answer: string | null;

  @CreateDateColumn({ type: 'timestamptz' })
  createdAt: Date;

  @Column({ type: 'timestamptz', nullable: true })
  answeredAt: Date | null;

  get agreedPrice(): number | null {
    if (this.kind !== RequestKind.Prix || this.status !== RequestStatus.Acceptee) return null;
    return this.counterPrice ?? this.price;
  }
}
