import { Column, Entity, PrimaryColumn } from 'typeorm';

/** Point de collecte (pilote : Missolé I). */
@Entity('points_collecte')
export class CollectionPoint {
  @PrimaryColumn()
  id: string;

  @Column()
  name: string;

  @Column()
  village: string;

  /** Jours de dépôt (1 = lundi … 7 = dimanche). */
  @Column('int', { array: true })
  weekdays: number[];

  @Column({ default: '7 h – 11 h' })
  depositHours: string;

  @Column({ default: '13 h – 18 h' })
  deliveryHours: string;

  /** Heure limite de commande la veille du jour de collecte. */
  @Column({ default: 18 })
  cutoffHour: number;

  @Column({ type: 'real', default: 28 })
  distanceToDoualaKm: number;

  @Column({ default: true })
  active: boolean;
}
