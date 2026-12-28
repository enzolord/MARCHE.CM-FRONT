import { Column, CreateDateColumn, Entity, Index, PrimaryGeneratedColumn } from 'typeorm';
import { Role } from '../domain/enums';

@Entity('utilisateurs')
export class User {
  @PrimaryGeneratedColumn('uuid')
  id: string;

  /** Numéro au format 9 chiffres (6XXXXXXXX). Jamais exposé aux autres parties. */
  @Index({ unique: true })
  @Column({ length: 9 })
  phone: string;

  /** Rôle choisi à la création du profil (null tant que le profil n'est pas complété). */
  @Column({ type: 'enum', enum: Role, nullable: true })
  role: Role | null;

  /** Identifiant public (P-0412, G-021, T-118, L-07…) : seule identité visible par l'autre partie. */
  @Index({ unique: true })
  @Column({ type: 'varchar', length: 12, nullable: true })
  code: string | null;

  @Column({ default: '' })
  name: string;

  @Column({ type: 'varchar', nullable: true })
  company: string | null;

  /** Village (producteurs) ou ville. */
  @Column({ default: '' })
  city: string;

  /** Quartier de livraison à Douala (transformateurs). */
  @Column({ type: 'varchar', nullable: true })
  quartier: string | null;

  @Column({ default: 'Littoral' })
  region: string;

  @Column({ type: 'varchar', nullable: true })
  rccm: string | null;

  @Column({ default: false })
  verified: boolean;

  @Column({ type: 'real', default: 0 })
  rating: number;

  @Column({ default: 0 })
  reviews: number;

  @Column({ type: 'real', default: 0.8 })
  trustScore: number;

  @Column({ default: 0 })
  members: number;

  @Column({ default: false })
  pro: boolean;

  @CreateDateColumn()
  createdAt: Date;
}
