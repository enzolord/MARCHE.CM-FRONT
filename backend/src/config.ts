/** Configuration lue dans les variables d'environnement (voir .env.example). */
export const config = {
  port: Number(process.env.PORT ?? 3000),
  databaseUrl: process.env.DATABASE_URL ?? 'postgres://postgres:postgres@localhost:5432/marche',
  /** Crée / met à jour le schéma automatiquement (démo et tests). */
  dbSync: (process.env.DB_SYNC ?? 'true') === 'true',
  jwtSecret: process.env.JWT_SECRET ?? 'change-me-en-production',
  jwtTtl: process.env.JWT_TTL ?? '30d',
  /** En démo, le code OTP est renvoyé dans la réponse au lieu d'être envoyé par SMS. */
  otpDevEcho: (process.env.OTP_DEV_ECHO ?? 'true') === 'true',
  /** Secret partagé avec l'agrégateur Mobile Money pour signer les notifications de paiement. */
  paymentWebhookSecret: process.env.PAYMENT_WEBHOOK_SECRET ?? 'demo-webhook-secret',
  /** Délai après livraison au-delà duquel la réception est validée automatiquement. */
  autoCloseHours: Number(process.env.AUTO_CLOSE_HOURS ?? 24),
  commissionRate: 0.03,
  commissionRatePro: 0.02,
  commissionRateFlash: 0.05,
};
