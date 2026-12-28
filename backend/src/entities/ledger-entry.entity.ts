import { Column, CreateDateColumn, Entity, Index, ManyToOne, PrimaryGeneratedColumn } from 'typeorm';
import { LedgerKind } from '../domain/enums';
import { Order } from './order.entity';
import { User } from './user.entity';

/**
 * Écriture du grand livre. user = null : compte de la plateforme
 * (séquestre, commissions). Le solde d'un compte est la somme de ses écritures.
 */
@Entity('mouvements')
export class LedgerEntry {
  @PrimaryGeneratedColumn('uuid')
  id: string;

  @Index()
  @ManyToOne(() => User, { nullable: true, eager: false })
  user: User | null;

  /** Compte : 'utilisateur', 'sequestre' ou 'commissions'. */
  @Column({ default: 'utilisateur' })
  account: string;

  @ManyToOne(() => Order, { nullable: true, eager: false, onDelete: 'SET NULL' })
  order: Order | null;

  @Column({ type: 'enum', enum: LedgerKind })
  kind: LedgerKind;

  @Column()
  label: string;

  /** Montant signé en FCFA. */
  @Column({ type: 'int' })
  amount: number;

  @CreateDateColumn({ type: 'timestamptz' })
  at: Date;
}
