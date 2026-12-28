import { DataSource } from 'typeorm';
import { nextCollectionDays } from '../common/schedule';
import { Grade, Role } from '../domain/enums';
import { CollectionPoint, Offer, Product, User } from '../entities';

/** Données de départ du pilote Missolé → Douala (personnes fictives). */
export const PRODUCTS: Partial<Product>[] = [
  { id: 'huile', name: 'Huile de palme brute', category: 'Palmier à huile', unit: 'litre', emoji: '🫙', perishable: false },
  { id: 'palme', name: 'Régimes de noix de palme', category: 'Palmier à huile', unit: 'régime', emoji: '🌴', perishable: true },
  { id: 'manioc', name: 'Manioc frais', category: 'Tubercules', unit: 'kg', emoji: '🥔', perishable: true },
  { id: 'macabo', name: 'Macabo', category: 'Tubercules', unit: 'kg', emoji: '🍠', perishable: true },
  { id: 'plantain', name: 'Plantain', category: 'Fruits', unit: 'régime', emoji: '🍌', perishable: true },
  { id: 'ananas', name: 'Ananas', category: 'Fruits', unit: 'pièce', emoji: '🍍', perishable: true },
  { id: 'piment', name: 'Piment', category: 'Légumes', unit: 'kg', emoji: '🌶️', perishable: true },
  { id: 'gombo', name: 'Gombo', category: 'Légumes', unit: 'kg', emoji: '🫛', perishable: true },
  { id: 'mais', name: 'Maïs frais', category: 'Céréales', unit: 'kg', emoji: '🌽', perishable: true },
  { id: 'cacao', name: 'Fèves de cacao', category: 'Cultures de rente', unit: 'kg', emoji: '🍫', perishable: false },
];

export const MISSOLE: Partial<CollectionPoint> = {
  id: 'missole',
  name: 'Point de collecte MARCHE.CM — Missolé I (carrefour RN3)',
  village: 'Missolé I',
  weekdays: [2, 5],
  depositHours: '7 h – 11 h',
  deliveryHours: '13 h – 18 h',
  cutoffHour: 18,
  distanceToDoualaKm: 28,
  active: true,
};

/** Comptes de démonstration : la connexion se fait par SMS sur ces numéros. */
export const PEOPLE: Partial<User>[] = [
  { phone: '677123456', role: Role.Producteur, code: 'P-0412', name: 'Emmanuel Ngando', city: 'Missolé I', verified: true, rating: 4.7, reviews: 23, trustScore: 0.92 },
  { phone: '655443322', role: Role.Producteur, code: 'P-0437', name: 'Marie-Claire Ebongue', city: 'Missolé II', verified: true, rating: 4.5, reviews: 12, trustScore: 0.88 },
  { phone: '699001122', role: Role.Cooperative, code: 'G-021', name: 'GIC Les Palmeraies de la Dibamba', company: 'GIC Les Palmeraies de la Dibamba', city: 'Dibamba', verified: true, rating: 4.8, reviews: 41, trustScore: 0.95, members: 36 },
  { phone: '694556677', role: Role.Transformateur, code: 'T-118', name: 'Paul Ekwalla', company: 'Saveurs du Littoral SARL', city: 'Douala', quartier: 'Bassa', verified: true, rating: 4.6, reviews: 18 },
  { phone: '698112233', role: Role.Transformateur, code: 'T-131', name: 'Hervé Nkoulou', company: 'Gari Express', city: 'Douala', quartier: 'PK 14', verified: true, rating: 4.1, reviews: 7 },
  { phone: '670102030', role: Role.Transporteur, code: 'L-07', name: 'Samuel Ndzana', company: 'Ndzana Transport (pick-up)', city: 'Douala', verified: true, rating: 4.8, reviews: 40 },
  { phone: '691929394', role: Role.Transporteur, code: 'L-09', name: 'Ibrahim Moussa', company: 'Moussa Tricycles', city: 'Douala', verified: true, rating: 4.5, reviews: 15 },
  { phone: '656565656', role: Role.Agent, code: 'A-01', name: 'Lucie Ngo Bassong', city: 'Missolé I', verified: true },
  { phone: '650000000', role: Role.Operateur, code: 'OP-01', name: 'Équipe MARCHE.CM', company: 'MARCHE.CM — supervision', city: 'Douala', verified: true },
];

export async function seed(ds: DataSource, { withOffers = true } = {}) {
  await ds.getRepository(Product).upsert(PRODUCTS, ['id']);
  await ds.getRepository(CollectionPoint).upsert(MISSOLE, ['id']);
  const users = ds.getRepository(User);
  for (const p of PEOPLE) {
    const existing = await users.findOneBy({ phone: p.phone! });
    if (!existing) await users.save(users.create(p));
  }
  if (!withOffers) return;
  const offers = ds.getRepository(Offer);
  if ((await offers.count()) > 0) return;
  const point = await ds.getRepository(CollectionPoint).findOneByOrFail({ id: 'missole' });
  const day = nextCollectionDays(point)[0];
  const by = async (phone: string) => users.findOneByOrFail({ phone });
  const product = async (id: string) => ds.getRepository(Product).findOneByOrFail({ id });
  const rows: [string, string, number, number, number, Grade, string][] = [
    ['677123456', 'manioc', 1500, 130, 100, Grade.A, 'Manioc doux, arraché la veille du dépôt. En sacs de 50 kg.'],
    ['699001122', 'huile', 2400, 1050, 100, Grade.A, 'Vente groupée de 36 membres. Huile rouge filtrée, bidons de 20 litres.'],
    ['655443322', 'plantain', 250, 3200, 20, Grade.A, 'Régimes « big ebanga », 30 à 40 doigts, verts.'],
    ['677123456', 'macabo', 600, 280, 50, Grade.A, 'Macabo blanc, calibre moyen.'],
    ['655443322', 'piment', 150, 900, 25, Grade.B, 'Piment rouge, en sacs de 25 kg.'],
  ];
  for (const [phone, pid, quantity, unitPrice, minOrder, grade, description] of rows) {
    const producer = await by(phone);
    await offers.save(
      offers.create({ product: await product(pid), producer, collectionPoint: point, quantity, unitPrice, minOrder, grade, description, availableFrom: day, photos: 3, groupSale: producer.role === Role.Cooperative }),
    );
  }
}
