import { randomUUID } from 'node:crypto';
import { INestApplication, Logger, ValidationPipe } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { JwtService } from '@nestjs/jwt';
import { Test } from '@nestjs/testing';
import request from 'supertest';
import { App } from 'supertest/types';
import { AppModule } from '../src/app.module';
import { PrismaService } from '../src/database/prisma.service';

/**
 * Paywall end-to-end: boots the real AppModule over HTTP against an isolated Postgres.
 * Opt-in via BILLING_E2E_DATABASE_URL (never the app DATABASE_URL) — CI always sets it.
 */
const url = process.env.BILLING_E2E_DATABASE_URL;
const suite = url ? describe : describe.skip;

const DAY = 24 * 60 * 60 * 1000;
const ADMIN_EMAIL = 'Coach.Admin@Athly.test';
const WEBHOOK_SECRET = 'Bearer rc-e2e-secret';
/** One read route per guarded controller (ai-planner is POST-only, covered separately). */
const GUARDED_GETS = [
  '/training-plans/me',
  '/weekly-goals/00000000-0000-4000-8000-000000000000',
  '/workouts/today',
  '/workouts/history',
  '/goals/active',
];

suite('Paywall (e2e)', () => {
  let app: INestApplication<App>;
  let config: ConfigService;
  let jwt: JwtService;
  // Prisma client from the app itself, used only to seed fixtures (state is asserted over HTTP).
  let prisma: PrismaService;
  const created: string[] = [];

  beforeAll(async () => {
    process.env.DATABASE_URL = url;
    process.env.DATABASE_SSL = 'false';
    process.env.JWT_SECRET = 'e2e-jwt-secret';
    process.env.PAYWALL_ENABLED = 'true';
    process.env.ADMIN_EMAILS = ` other@athly.test , ${ADMIN_EMAIL.toLowerCase()} `;
    process.env.REVENUECAT_WEBHOOK_AUTH = WEBHOOK_SECRET;
    jest.spyOn(Logger.prototype, 'log').mockImplementation();
    jest.spyOn(Logger.prototype, 'warn').mockImplementation();

    const moduleRef = await Test.createTestingModule({ imports: [AppModule] }).compile();
    app = moduleRef.createNestApplication();
    app.useGlobalPipes(new ValidationPipe({ whitelist: true, transform: true }));
    await app.init();
    config = app.get(ConfigService);
    jwt = app.get(JwtService);
    prisma = app.get(PrismaService);
  });

  afterAll(async () => {
    await prisma?.user.deleteMany({ where: { id: { in: created } } });
    await app?.close();
    jest.restoreAllMocks();
  });

  beforeEach(() => {
    config.set('PAYWALL_ENABLED', 'true');
  });

  interface Fixture {
    email?: string;
    role?: 'STANDARD' | 'PREMIUM' | 'ADMIN';
    ageMs?: number;
    subscriptionStatus?: string | null;
    subscriptionExpiresInMs?: number | null;
  }

  async function createUser(f: Fixture = {}) {
    const u = await prisma.user.create({
      data: {
        name: 'Paywall e2e',
        email: f.email ?? `${randomUUID()}@example.test`,
        goals: [],
        role: f.role ?? 'STANDARD',
        createdAt: new Date(Date.now() - (f.ageMs ?? 30 * DAY)),
        subscriptionStatus: f.subscriptionStatus ?? null,
        subscriptionExpiresAt:
          f.subscriptionExpiresInMs == null
            ? null
            : new Date(Date.now() + f.subscriptionExpiresInMs),
      },
    });
    created.push(u.id);
    const token = jwt.sign({ sub: u.id, email: u.email });
    return { id: u.id, email: u.email, token };
  }

  const get = (path: string, token: string) =>
    request(app.getHttpServer()).get(path).set('Authorization', `Bearer ${token}`);

  const send = (method: 'post' | 'delete', path: string, token: string) =>
    request(app.getHttpServer())[method](path).set('Authorization', `Bearer ${token}`);

  const webhook = (body: unknown, auth: string | undefined = WEBHOOK_SECRET) => {
    const req = request(app.getHttpServer()).post('/billing/revenuecat/webhook');
    return (auth ? req.set('Authorization', auth) : req).send(body as object);
  };

  /** Blocked = 403 with the stable error code the apps key off. */
  async function expectBlocked(token: string, path = '/training-plans/me') {
    const res = await get(path, token);
    expect(res.status).toBe(403);
    expect(res.body).toMatchObject({ statusCode: 403, code: 'BILLING_SUBSCRIPTION_REQUIRED' });
  }

  async function expectAllowed(token: string, path = '/training-plans/me') {
    const res = await get(path, token);
    expect(res.status).toBe(200);
  }

  describe('paid endpoints', () => {
    it('blocks a non-admin user whose trial ended and has no subscription', async () => {
      const u = await createUser({ ageMs: 30 * DAY });
      const res = await get('/training-plans/me', u.token);
      expect(res.status).toBe(403);
      expect(res.body.code).toBe('BILLING_SUBSCRIPTION_REQUIRED');
    });

    it.each(GUARDED_GETS.map((path) => [path]))('guards GET %s', async (path) => {
      const u = await createUser({ ageMs: 30 * DAY });
      await expectBlocked(u.token, path);
    });

    it('guards AI planner writes', async () => {
      const u = await createUser({ ageMs: 30 * DAY });
      const res = await send('post', '/ai-planner/plan-from-health', u.token);
      expect(res.status).toBe(403);
      expect(res.body.code).toBe('BILLING_SUBSCRIPTION_REQUIRED');
    });

    it('requires authentication before the paywall (401, not 403)', async () => {
      const res = await request(app.getHttpServer()).get('/training-plans/me');
      expect(res.status).toBe(401);
    });
  });

  describe('endpoints that stay open for a blocked user', () => {
    it('can read their profile', async () => {
      const u = await createUser({ ageMs: 30 * DAY });
      await expectAllowed(u.token, '/users/me');
    });

    it('can read their entitlement', async () => {
      const u = await createUser({ ageMs: 30 * DAY });
      await expectAllowed(u.token, '/billing/entitlement');
    });

    it('can manage their equipment', async () => {
      const u = await createUser({ ageMs: 30 * DAY });
      await expectAllowed(u.token, '/equipments/my-equipments');
    });

    it('can delete their account (App Store 5.1.1(v))', async () => {
      const u = await createUser({ ageMs: 30 * DAY });
      const res = await send('delete', '/users/me', u.token);
      expect(res.status).toBe(200);
      expect(res.body).toEqual({ deleted: true });
    });
  });

  describe('admin accounts', () => {
    it('lets role ADMIN through without trial or subscription', async () => {
      const u = await createUser({ role: 'ADMIN', ageMs: 365 * DAY });
      await expectAllowed(u.token);
    });

    it('lets an ADMIN_EMAILS address through, matched case-insensitively', async () => {
      const u = await createUser({ email: ADMIN_EMAIL, ageMs: 365 * DAY });
      await expectAllowed(u.token);
    });

    it('blocks an address only similar to an admin email', async () => {
      const u = await createUser({ email: `x${ADMIN_EMAIL.toLowerCase()}`, ageMs: 365 * DAY });
      await expectBlocked(u.token);
    });

    it('blocks an account once its email is removed from ADMIN_EMAILS', async () => {
      const email = `former-${randomUUID()}@athly.test`;
      config.set('ADMIN_EMAILS', `${email}`);
      const u = await createUser({ email, ageMs: 365 * DAY });
      try {
        await expectAllowed(u.token);
        config.set('ADMIN_EMAILS', ADMIN_EMAIL.toLowerCase());
        await expectBlocked(u.token);
      } finally {
        config.set('ADMIN_EMAILS', process.env.ADMIN_EMAILS);
      }
    });

    it('never shows an admin a trial countdown', async () => {
      const u = await createUser({ email: ADMIN_EMAIL.toUpperCase(), ageMs: 1 * DAY });
      const res = await get('/billing/entitlement', u.token);
      expect(res.body).toMatchObject({
        entitled: true,
        isAdmin: true,
        trialEndsAt: null,
        trialDaysRemaining: null,
      });
    });
  });

  describe('14-day trial', () => {
    it('allows a brand-new account', async () => {
      const u = await createUser({ ageMs: 0 });
      await expectAllowed(u.token);
    });

    it('allows an account one hour before the trial ends', async () => {
      const u = await createUser({ ageMs: 14 * DAY - 60 * 60 * 1000 });
      await expectAllowed(u.token);
    });

    it('blocks an account the moment the trial ends', async () => {
      const u = await createUser({ ageMs: 14 * DAY + 1000 });
      await expectBlocked(u.token);
    });

    it('reports days remaining, rounded up', async () => {
      const u = await createUser({ ageMs: 10 * DAY + 60 * 60 * 1000 });
      const res = await get('/billing/entitlement', u.token);
      expect(res.body).toMatchObject({ entitled: true, isAdmin: false, trialDaysRemaining: 4 });
      expect(new Date(res.body.trialEndsAt).getTime()).toBeGreaterThan(Date.now());
    });
  });

  describe('subscriptions', () => {
    it('allows an active subscription', async () => {
      const u = await createUser({
        subscriptionStatus: 'active',
        subscriptionExpiresInMs: 20 * DAY,
      });
      await expectAllowed(u.token);
    });

    it('allows a cancelled subscription until the paid period ends', async () => {
      const u = await createUser({ subscriptionStatus: 'cancelled', subscriptionExpiresInMs: DAY });
      await expectAllowed(u.token);
    });

    it('blocks a cancelled subscription after the paid period ends', async () => {
      const u = await createUser({
        subscriptionStatus: 'cancelled',
        subscriptionExpiresInMs: -DAY,
      });
      await expectBlocked(u.token);
    });

    it('blocks an "active" row whose expiry already passed (missed webhook)', async () => {
      const u = await createUser({ subscriptionStatus: 'active', subscriptionExpiresInMs: -1000 });
      await expectBlocked(u.token);
    });

    it('blocks an expired subscription', async () => {
      const u = await createUser({ subscriptionStatus: 'expired', subscriptionExpiresInMs: -DAY });
      await expectBlocked(u.token);
    });

    it('hides the trial countdown from a subscriber still inside the trial window', async () => {
      const u = await createUser({
        ageMs: 2 * DAY,
        subscriptionStatus: 'active',
        subscriptionExpiresInMs: 30 * DAY,
      });
      const res = await get('/billing/entitlement', u.token);
      expect(res.body).toMatchObject({ entitled: true, trialDaysRemaining: null });
    });
  });

  describe('RevenueCat webhook', () => {
    const event = (type: string, appUserId: string, expiresInMs: number) => ({
      event: {
        type,
        app_user_id: appUserId,
        product_id: 'com.athly.runner.basic.yearly',
        expiration_at_ms: Date.now() + expiresInMs,
      },
    });

    it('unlocks a blocked user on purchase and locks them again on expiration', async () => {
      const u = await createUser({ ageMs: 30 * DAY });
      await expectBlocked(u.token);

      const bought = await webhook(event('INITIAL_PURCHASE', u.id, 365 * DAY));
      expect(bought.status).toBe(200);
      await expectAllowed(u.token);

      const expired = await webhook(event('EXPIRATION', u.id, -1000));
      expect(expired.status).toBe(200);
      await expectBlocked(u.token);
    });

    it('keeps access after a cancellation until the period ends', async () => {
      const u = await createUser({ ageMs: 30 * DAY });
      await webhook(event('INITIAL_PURCHASE', u.id, 30 * DAY));
      await webhook(event('CANCELLATION', u.id, 5 * DAY));
      await expectAllowed(u.token);
    });

    it('restores access on renewal after an expiration', async () => {
      const u = await createUser({ ageMs: 30 * DAY });
      await webhook(event('EXPIRATION', u.id, -1000));
      await expectBlocked(u.token);
      await webhook(event('RENEWAL', u.id, 30 * DAY));
      await expectAllowed(u.token);
    });

    it('rejects a webhook with the wrong secret and does not change access', async () => {
      const u = await createUser({ ageMs: 30 * DAY });
      const res = await webhook(event('INITIAL_PURCHASE', u.id, 365 * DAY), 'Bearer wrong');
      expect(res.status).toBe(401);
      expect(res.body.code).toBe('BILLING_WEBHOOK_UNAUTHORIZED');
      await expectBlocked(u.token);
    });

    it('rejects a webhook with no secret', async () => {
      const u = await createUser({ ageMs: 30 * DAY });
      const res = await webhook(event('INITIAL_PURCHASE', u.id, 365 * DAY), '');
      expect(res.status).toBe(401);
    });

    it('acknowledges an event for an unknown user without failing', async () => {
      const res = await webhook(event('INITIAL_PURCHASE', randomUUID(), DAY));
      expect(res.status).toBe(200);
      expect(res.body).toEqual({ ok: true });
    });
  });

  describe('kill switch (PAYWALL_ENABLED)', () => {
    it('lets everyone through every guarded route and hides the trial countdown when off', async () => {
      const u = await createUser({ ageMs: 365 * DAY });
      config.set('PAYWALL_ENABLED', 'false');
      for (const path of GUARDED_GETS) {
        const res = await get(path, u.token);
        expect(res.status).not.toBe(403);
      }
      const plan = await send('post', '/ai-planner/plan-from-health', u.token);
      expect(plan.body.code).not.toBe('BILLING_SUBSCRIPTION_REQUIRED');
      const res = await get('/billing/entitlement', u.token);
      expect(res.body).toMatchObject({
        paywallEnabled: false,
        entitled: true,
        trialDaysRemaining: null,
      });
    });

    it('tells the app the paywall is on', async () => {
      const u = await createUser({ ageMs: 30 * DAY });
      const res = await get('/billing/entitlement', u.token);
      expect(res.body).toEqual({
        paywallEnabled: true,
        entitled: false,
        isAdmin: false,
        isFounderEligible: false,
        trialEndsAt: null,
        trialDaysRemaining: null,
      });
    });
  });

  describe('founder offer', () => {
    it('flags a waitlisted email as founder-eligible, case-insensitively', async () => {
      const email = `founder-${randomUUID()}@athly.test`;
      await prisma.waitlistEntry.create({ data: { name: 'Founder', email: email.toUpperCase() } });
      const u = await createUser({ email, ageMs: 30 * DAY });
      try {
        const res = await get('/billing/entitlement', u.token);
        expect(res.body.isFounderEligible).toBe(true);
      } finally {
        await prisma.waitlistEntry.deleteMany({ where: { email: email.toUpperCase() } });
      }
    });
  });
});
