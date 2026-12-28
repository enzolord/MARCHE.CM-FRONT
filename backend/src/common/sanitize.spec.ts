import { maskContacts } from './sanitize';

describe('anti-contournement', () => {
  it.each(['Appelez le 677 12 34 56', '+237 6.99.00.11.22', 'whatsapp moi', 'mail : a.b@c.cm', 'www.exemple.cm'])('masque « %s »', (t) => {
    expect(maskContacts(t).masked).toBe(true);
  });

  it('laisse passer une description normale', () => {
    const r = maskContacts('Sacs de 50 kg, récolte du 12, 1500 kg disponibles');
    expect(r.masked).toBe(false);
  });
});
