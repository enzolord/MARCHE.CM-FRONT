import { Column, CreateDateColumn, Entity, ManyToOne, PrimaryGeneratedColumn } from 'typeorm';
import { Product } from './product.entity';
import { User } from './user.entity';

/** Vente Flash : lot périssable à prix dégressif (paliers de 6 h). */
@Entity('ventes_flash')
export class FlashSale {
  @PrimaryGeneratedColumn('uuid')
  id: string;

  @ManyToOne(() => Product, { eager: true })
  product: Product;

  @ManyToOne(() => User, { eager: true })
  producer: User;

  @Column({ type: 'real' })
  quantity: number;

  @Column({ type: 'int' })
  initialPrice: number;

  @Column({ type: 'int' })
  floorPrice: number;

  @Column({ type: 'timestamptz' })
  start: Date;

  @Column({ type: 'timestamptz' })
  end: Date;

  @Column({ default: '' })
  condition: string;

  @Column({ default: false })
  sold: boolean;

  @CreateDateColumn({ type: 'timestamptz' })
  createdAt: Date;

  priceAt(now: Date): number {
    const total = (this.end.getTime() - this.start.getTime()) / 60000;
    if (total <= 0) return this.floorPrice;
    const elapsed = Math.min(Math.max((now.getTime() - this.start.getTime()) / 60000, 0), total);
    const steps = Math.ceil(total / 360);
    const step = Math.min(Math.floor(elapsed / 360), steps);
    const drop = ((this.initialPrice - this.floorPrice) * step) / steps;
    return Math.min(Math.max(Math.round(this.initialPrice - drop), this.floorPrice), this.initialPrice);
  }
}
