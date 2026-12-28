import { Column, Entity, PrimaryColumn } from 'typeorm';

@Entity('produits')
export class Product {
  @PrimaryColumn()
  id: string;

  @Column()
  name: string;

  @Column()
  category: string;

  @Column()
  unit: string;

  @Column()
  emoji: string;

  @Column({ default: false })
  perishable: boolean;
}
