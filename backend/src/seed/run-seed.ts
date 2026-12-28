import 'reflect-metadata';
import { DataSource } from 'typeorm';
import { config } from '../config';
import { ENTITIES } from '../entities';
import { seed } from './seed';

async function main() {
  const ds = await new DataSource({ type: 'postgres', url: config.databaseUrl, entities: ENTITIES, synchronize: config.dbSync }).initialize();
  await ds.query('CREATE SEQUENCE IF NOT EXISTS commande_seq START 1045');
  await seed(ds);
  console.log('Données du pilote Missolé chargées.');
  await ds.destroy();
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
