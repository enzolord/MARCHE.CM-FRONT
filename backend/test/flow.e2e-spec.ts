import { INestApplication } from '@nestjs/common';
import { Test } from '@nestjs/testing';
import { createHmac } from 'crypto';
import request from 'supertest';
import { DataSource } from 'typeorm';
import { AppModule } from '../src/app.module';
import { config } from '../src/config';
import { seed } from '../src/seed/seed';
import { setup } from '../src/setup';

/**
 * Parcours complet du modèle intermédié :
 * négociation structurée → commande → séquestre → dépôt à Missolé → contrôle
 * → mission → code de réception → clôture et versements.
 */
describe('Parcours Missolé → Douala', () => {
  let app: INestApplication;
  let http: ReturnType<typeof request>;
  const tokens: Record<string, string> = {};

  const PRODUCER = '677123456';
  const BUYER = '694556677';
  const TRANSPORTER = '670102030';
  const AGENT = '656565656';
  const OPERATOR = '650000000';

  async function login(phone: string) {
    const otp = await http.post('/auth/otp').send({ phone }).expect(200);
    const res = await http.post('/auth/verifier').send({ phone, code: otp.body.devCode }).expect(200);
    tokens[phone] = res.body.token;
    return res.body;
  }
  const as = (phone: string) => ({ Authorization: `Bearer ${tokens[phone]}` });

  beforeAll(async () => {
    process.env.DISABLE_JOBS = 'true';
    const mod = await Test.createTestingModule({ imports: [AppModule] }).compile();
    app = setup(mod.createNestApplication({ rawBody: true }));
    await app.init();
    const ds = app.get(DataSource);
    await ds.synchronize(true);
    await ds.query('DROP SEQUENCE IF EXISTS commande_seq');
    await ds.query('CREATE SEQUENCE commande_seq START 1045');
    await seed(ds);
    http = request(app.getHttpServer());
    for (const p of [PRODUCER, BUYER, TRANSPORTER, AGENT, OPERATOR]) await login(p);
  });

  afterAll(async () => {
    await app.close();
  });

  let offerId: string;
  let unitPrice: number;
  let day: string;
  let orderId: string;
  let missionId: string;

  it('le transformateur ne voit que le code du producteur', async () => {
    const res = await http.get('/offres').set(as(BUYER)).expect(200);
    const manioc = res.body.find((o: { product: { id: string } }) => o.product.id === 'manioc');
    expect(manioc.producer.label).toBe('Producteur P-0412');
    const text = JSON.stringify(res.body);
    expect(text).not.toContain('Ngando');
    expect(text).not.toContain(PRODUCER);
    offerId = manioc.id;
    unitPrice = manioc.unitPrice;
    day = (await http.get('/collecte/jours').expect(200)).body.days[0];
  });

  it('refuse le texte libre dans les échanges', async () => {
    await http.post(`/offres/${offerId}/echanges`).set(as(BUYER)).send({ kind: 'question', question: 'Appelez-moi au 677 00 00 00 ?' }).expect(400);
    await http.post(`/offres/${offerId}/echanges`).set(as(BUYER)).send({ kind: 'prix', price: 100, message: 'mon numéro' }).expect(400);
    const q = await http.post(`/offres/${offerId}/echanges`).set(as(BUYER)).send({ kind: 'question', question: 'Quelle est la variété ?' }).expect(201);
    await http.post(`/echanges/${q.body.id}/reponse`).set(as(PRODUCER)).send({ accept: true, answer: 'Appelez le 699112233' }).expect(400);
    const a = await http.post(`/echanges/${q.body.id}/reponse`).set(as(PRODUCER)).send({ accept: true, answer: 'Variété locale' }).expect(201);
    expect(a.body.status).toBe('repondue');
  });

  it('négocie le prix par contre-proposition', async () => {
    const r = await http.post(`/offres/${offerId}/echanges`).set(as(BUYER)).send({ kind: 'prix', price: unitPrice - 20 }).expect(201);
    const mine = await http.get('/echanges').set(as(PRODUCER)).expect(200);
    expect(mine.body.find((x: { id: string }) => x.id === r.body.id).counterpart.label).toBe('Transformateur T-118');
    await http.post(`/echanges/${r.body.id}/reponse`).set(as(PRODUCER)).send({ accept: false, counterPrice: unitPrice - 10 }).expect(201);
    const ok = await http.post(`/echanges/${r.body.id}/contre-reponse`).set(as(BUYER)).send({ accept: true }).expect(201);
    expect(ok.body.agreedPrice).toBe(unitPrice - 10);
    const detail = await http.get(`/offres/${offerId}`).set(as(BUYER)).expect(200);
    expect(detail.body.agreedPrice).toBe(unitPrice - 10);
  });

  it('commande au prix négocié pour un jour de collecte ouvert', async () => {
    await http.post('/commandes').set(as(PRODUCER)).send({ offerId, quantity: 200, collectionDay: day, payment: 'mtn' }).expect(403);
    await http.post('/commandes').set(as(BUYER)).send({ offerId, quantity: 200, collectionDay: '2020-01-07', payment: 'mtn' }).expect(400);
    const res = await http.post('/commandes').set(as(BUYER)).send({ offerId, quantity: 200, collectionDay: day, payment: 'mtn', quartier: 'Bassa' }).expect(201);
    orderId = res.body.order.id;
    expect(res.body.order.unitPrice).toBe(unitPrice - 10);
    expect(res.body.order.status).toBe('en_attente_paiement');
    expect(res.body.order.deliveryCode).toMatch(/^\d{6}$/);
    const paid = await http.post(`/commandes/${orderId}/paiement-demo`).set(as(BUYER)).expect(201);
    expect(paid.body.status).toBe('payee_sequestre');
  });

  it('le producteur ne voit ni l’identité, ni l’adresse, ni le code de l’acheteur', async () => {
    const res = await http.get(`/commandes/${orderId}`).set(as(PRODUCER)).expect(200);
    expect(res.body.buyer.label).toBe('Transformateur T-118');
    expect(res.body.deliveryAddress).toBeUndefined();
    expect(res.body.deliveryCode).toBeUndefined();
    const text = JSON.stringify(res.body);
    expect(text).not.toContain('Saveurs du Littoral');
    expect(text).not.toContain(BUYER);
    await http.post(`/commandes/${orderId}/confirmer`).set(as(PRODUCER)).expect(201);
  });

  it('l’agent réceptionne et contrôle le lot à Missolé', async () => {
    const deposits = await http.get(`/collecte/depots?jour=${day}`).set(as(AGENT)).expect(200);
    expect(deposits.body.expected.map((o: { id: string }) => o.id)).toContain(orderId);
    const rec = await http.post(`/collecte/commandes/${orderId}/reception`).set(as(AGENT)).expect(201);
    expect(rec.body.lotNumber).toMatch(/^MIS-\d{4}-\d{3}$/);
    const ctl = await http.post(`/collecte/commandes/${orderId}/controle`).set(as(AGENT)).send({ weightKg: 198, grade: 'A', conforme: true }).expect(201);
    expect(ctl.body.status).toBe('controlee_conforme');
  });

  it('le transporteur part du point de collecte sans connaître le producteur', async () => {
    const res = await http.get('/missions').set(as(TRANSPORTER)).expect(200);
    const m = res.body.find((x: { order: { id: string } }) => x.order.id === orderId);
    expect(m.pickup).toContain('Missolé');
    expect(m.producer).toBe('non communiqué');
    expect(JSON.stringify(m)).not.toContain('Ngando');
    missionId = m.id;
    const acc = await http.post(`/missions/${missionId}/accepter`).set(as(TRANSPORTER)).expect(201);
    expect(acc.body.recipient.name).toBe('Saveurs du Littoral SARL');
    await http.post(`/missions/${missionId}/livrer`).set(as(TRANSPORTER)).send({ code: '000000' }).expect(400);
    await http.post(`/collecte/commandes/${orderId}/remise`).set(as(AGENT)).expect(201);
  });

  it('la livraison exige le code du transformateur', async () => {
    const wrong = await http.post(`/missions/${missionId}/livrer`).set(as(TRANSPORTER)).send({ code: '000001' });
    expect(wrong.status).toBe(400);
    const code = (await http.get(`/commandes/${orderId}`).set(as(BUYER)).expect(200)).body.deliveryCode;
    const ok = await http.post(`/missions/${missionId}/livrer`).set(as(TRANSPORTER)).send({ code }).expect(201);
    expect(ok.body.status).toBe('terminee');
  });

  it('la confirmation de réception libère les fonds', async () => {
    const res = await http.post(`/commandes/${orderId}/reception`).set(as(BUYER)).expect(201);
    expect(res.body.status).toBe('cloturee');
    const goods = 200 * (unitPrice - 10);
    expect((await http.get('/portefeuille').set(as(PRODUCER)).expect(200)).body.balance).toBe(goods);
    expect((await http.get('/portefeuille').set(as(TRANSPORTER)).expect(200)).body.balance).toBe(res.body.deliveryFee);
    expect((await http.get('/portefeuille').set(as(BUYER)).expect(200)).body.balance).toBe(-res.body.totalPaid);
    const dash = await http.get('/admin/tableau-de-bord').set(as(OPERATOR)).expect(200);
    expect(dash.body.escrow).toBe(0);
    expect(dash.body.commissions).toBe(res.body.commission);
    await http.post('/portefeuille/retrait').set(as(PRODUCER)).send({ amount: goods + 1, operator: 'mtn' }).expect(400);
    await http.post('/portefeuille/retrait').set(as(PRODUCER)).send({ amount: goods, operator: 'mtn' }).expect(201);
  });

  it('un litige est tranché par l’équipe MARCHE.CM', async () => {
    const o = (await http.post('/commandes').set(as(BUYER)).send({ offerId, quantity: 100, collectionDay: day, payment: 'orange' }).expect(201)).body.order;
    await http.post(`/commandes/${o.id}/paiement-demo`).set(as(BUYER)).expect(201);
    await http.post(`/collecte/commandes/${o.id}/reception`).set(as(AGENT)).expect(201);
    await http.post(`/collecte/commandes/${o.id}/controle`).set(as(AGENT)).send({ weightKg: 100, grade: 'B', conforme: true }).expect(201);
    const missions = (await http.get('/admin/missions').set(as(OPERATOR)).expect(200)).body;
    const m = missions.find((x: { order: { id: string } }) => x.order.id === o.id);
    const transporters = (await http.get('/admin/tableau-de-bord').set(as(OPERATOR)).expect(200)).body.transporters;
    const ndzana = transporters.find((t: { code: string }) => t.code === 'L-07');
    await http.post(`/admin/missions/${m.id}/attribuer`).set(as(OPERATOR)).send({ transporterId: ndzana.id }).expect(201);
    await http.post(`/collecte/commandes/${o.id}/remise`).set(as(AGENT)).expect(201);
    await http.post(`/missions/${m.id}/livrer`).set(as(TRANSPORTER)).send({ code: o.deliveryCode }).expect(201);
    await http.post(`/commandes/${o.id}/litige`).set(as(BUYER)).send({ reason: 'texte libre' }).expect(400);
    await http.post(`/commandes/${o.id}/litige`).set(as(BUYER)).send({ reason: 'Produit abîmé à la livraison' }).expect(201);
    const before = (await http.get('/portefeuille').set(as(BUYER)).expect(200)).body.balance;
    const d = await http.post(`/admin/litiges/${o.id}/decision`).set(as(OPERATOR)).send({ producerShare: 0 }).expect(201);
    expect(d.body.status).toBe('remboursee');
    const after = (await http.get('/portefeuille').set(as(BUYER)).expect(200)).body.balance;
    expect(after - before).toBe(o.totalPaid);
  });

  it('le paiement par l’agrégateur est vérifié par signature', async () => {
    const o = (await http.post('/commandes').set(as(BUYER)).send({ offerId, quantity: 100, collectionDay: day, payment: 'mtn' }).expect(201)).body.order;
    const body = JSON.stringify({ reference: o.id, status: 'SUCCESSFUL' });
    await http.post('/paiements/webhook').set('Content-Type', 'application/json').set('X-Signature', 'faux'.padEnd(64, '0')).send(body).expect(401);
    const sig = createHmac('sha256', config.paymentWebhookSecret).update(body).digest('hex');
    const ok = await http.post('/paiements/webhook').set('Content-Type', 'application/json').set('X-Signature', sig).send(body).expect(200);
    expect(ok.body.status).toBe('payee_sequestre');
  });

  it('retire les coordonnées des descriptions d’offres', async () => {
    const res = await http
      .post('/offres')
      .set(as(PRODUCER))
      .send({ productId: 'gombo', quantity: 100, unitPrice: 600, availableFrom: day, grade: 'B', description: 'Très frais. WhatsApp 6 77 12 34 56 ou ngando@mail.cm' })
      .expect(201);
    expect(res.body.contactsRemoved).toBe(true);
    expect(res.body.description).not.toMatch(/77 12|@|whatsapp/i);
  });

  it('vend un lot Flash à prix dégressif (commission 5 %)', async () => {
    await http.post('/flash').set(as(PRODUCER)).send({ productId: 'cacao', quantity: 10, initialPrice: 2000, floorPrice: 1500, hours: 24 }).expect(400);
    const lot = (await http.post('/flash').set(as(PRODUCER)).send({ productId: 'plantain', quantity: 40, initialPrice: 2800, floorPrice: 1500, hours: 48 }).expect(201)).body;
    expect(lot.currentPrice).toBe(2800);
    expect(lot.producer.label).toBe('Producteur P-0412');
    const res = await http.post(`/flash/${lot.id}/acheter`).set(as(BUYER)).send({ payment: 'mtn' }).expect(201);
    expect(res.body.order.isFlash).toBe(true);
    expect(res.body.order.commissionRate).toBe(0.05);
    await http.post(`/flash/${lot.id}/acheter`).set(as(BUYER)).send({ payment: 'mtn' }).expect(400);
  });

  it('un nouvel inscrit choisit un rôle public, jamais agent ni équipe', async () => {
    const me = await login('690000001');
    expect(me.user.profileComplete).toBe(false);
    await http.put('/moi').set(as('690000001')).send({ role: 'operateur', name: 'Test', city: 'Douala' }).expect(400);
    const ok = await http.put('/moi').set(as('690000001')).send({ role: 'transformateur', name: 'Test SARL', city: 'Douala', quartier: 'Akwa' }).expect(200);
    expect(ok.body.code).toMatch(/^T-\d{3,4}$/);
    await http.get('/admin/tableau-de-bord').set(as('690000001')).expect(403);
  });
});
