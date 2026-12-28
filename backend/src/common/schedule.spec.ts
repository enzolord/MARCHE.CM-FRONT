import { CollectionPoint } from '../entities';
import { nextCollectionDays } from './schedule';

const point = { weekdays: [2, 5], cutoffHour: 18 } as CollectionPoint;

describe('jours de collecte', () => {
  it('propose le mardi tant que la veille 18 h (heure de Douala) n’est pas passée', () => {
    // Lundi 28 décembre 2026, 16 h 59 UTC = 17 h 59 à Douala.
    expect(nextCollectionDays(point, new Date('2026-12-28T16:59:00Z'), 2)).toEqual(['2026-12-29', '2027-01-01']);
  });

  it('passe au vendredi après 18 h la veille', () => {
    expect(nextCollectionDays(point, new Date('2026-12-28T17:01:00Z'), 1)).toEqual(['2027-01-01']);
  });
});
