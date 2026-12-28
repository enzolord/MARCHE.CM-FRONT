import { Column, CreateDateColumn, Entity, JoinColumn, OneToOne, PrimaryGeneratedColumn } from 'typeorm';
import { MissionStatus } from '../domain/enums';
import { Order } from './order.entity';

/** Mission de livraison : toujours du point de collecte vers le transformateur. */
@Entity('missions')
export class Mission {
  @PrimaryGeneratedColumn('uuid')
  id: string;

  @OneToOne(() => Order, { eager: true })
  @JoinColumn()
  order: Order;

  @Column()
  pickup: string;

  @Column()
  dropoff: string;

  @Column({ type: 'real' })
  distanceKm: number;

  @Column({ type: 'int' })
  fee: number;

  @Column({ type: 'timestamptz' })
  when: Date;

  @Column({ type: 'enum', enum: MissionStatus, default: MissionStatus.Proposee })
  status: MissionStatus;

  @CreateDateColumn({ type: 'timestamptz' })
  createdAt: Date;
}
