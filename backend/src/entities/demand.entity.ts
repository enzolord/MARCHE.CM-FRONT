import { Column, CreateDateColumn, Entity, ManyToOne, PrimaryGeneratedColumn } from 'typeorm';
import { Grade } from '../domain/enums';
import { Product } from './product.entity';
import { User } from './user.entity';

@Entity('demandes')
export class Demand {
  @PrimaryGeneratedColumn('uuid')
  id: string;

  @ManyToOne(() => Product, { eager: true })
  product: Product;

  @ManyToOne(() => User, { eager: true })
  buyer: User;

  @Column({ type: 'real' })
  quantity: number;

  @Column({ type: 'int' })
  maxPrice: number;

  @Column({ type: 'date' })
  deadline: string;

  @Column({ type: 'enum', enum: Grade, nullable: true })
  grade: Grade | null;

  @Column({ default: false })
  recurring: boolean;

  @Column({ default: 0 })
  responses: number;

  @Column({ default: true })
  open: boolean;

  @CreateDateColumn({ type: 'timestamptz' })
  createdAt: Date;
}
