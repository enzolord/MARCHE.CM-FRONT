import { CollectionPoint } from '../entities';

/** Le Cameroun est en UTC+1 toute l'année. */
const DOUALA_OFFSET_MS = 60 * 60 * 1000;

/** Date locale de Douala au format AAAA-MM-JJ. */
export function doualaDate(d: Date): string {
  return new Date(d.getTime() + DOUALA_OFFSET_MS).toISOString().slice(0, 10);
}

function isoWeekday(day: string): number {
  const w = new Date(day + 'T00:00:00Z').getUTCDay();
  return w === 0 ? 7 : w;
}

function addDays(day: string, n: number): string {
  const d = new Date(day + 'T00:00:00Z');
  d.setUTCDate(d.getUTCDate() + n);
  return d.toISOString().slice(0, 10);
}

/** Heure limite de commande : la veille du jour de collecte à cutoffHour (heure de Douala). */
export function cutoffOf(point: CollectionPoint, day: string): Date {
  const local = new Date(addDays(day, -1) + 'T00:00:00Z');
  local.setUTCHours(point.cutoffHour);
  return new Date(local.getTime() - DOUALA_OFFSET_MS);
}

/** Prochains jours de collecte encore ouverts à la commande. */
export function nextCollectionDays(point: CollectionPoint, now = new Date(), count = 4): string[] {
  const days: string[] = [];
  let day = doualaDate(now);
  for (let i = 0; i < 60 && days.length < count; i++, day = addDays(day, 1)) {
    if (point.weekdays.includes(isoWeekday(day)) && now < cutoffOf(point, day)) days.push(day);
  }
  return days;
}

export function isOpenCollectionDay(point: CollectionPoint, day: string, now = new Date()): boolean {
  return point.weekdays.includes(isoWeekday(day)) && now < cutoffOf(point, day);
}
