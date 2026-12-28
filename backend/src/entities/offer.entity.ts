import { Column, CreateDateColumn, Entity, ManyToOne, PrimaryGeneratedColumn } from 'typeorm';
import { Grade, OfferStatus } from '../domain/enums';
import { CollectionPoint } from './collection-point.entity';
import { Product } from './product.entity';
import { User } from './user.entity';

@Entity('offres')
export class Offer {
  @PrimaryGeneratedColumn('uuid')
  id: string;

  @ManyToOne(() => Product, { eager: true })
  product: Product;

  @ManyToOne(() => User, { eager: true })
  producer: User;

  @ManyToOne(() => CollectionPoint, { eager: true })
  collectionPoint: CollectionPoint;

  @Column({ type: 'real' })
  quantity: number;

  @Column({ type: 'int' })
  unitPrice: number;

  @Column({ type: 'real', default: 1 })
  minOrder: number;

  @Column({ type: 'date' })
  availableFrom: string;

  @Column({ type: 'enum', enum: Grade })
  grade: Grade;

  /** Description nettoyée : numéros, liens et mentions de contact retirés. */
  @Column({ default: '' })
  description: string;

  @Column({ default: 0 })
  photos: number;

  @Column({ default: false })
  groupSale: boolean;

  @Column({ type: 'enum', enum: OfferStatus, default: OfferStatus.Active })
  status: OfferStatus;

  @Column({ default: 0 })
  views: number;

  @CreateDateColumn({ type: 'timestamptz' })
  createdAt: Date;
}
