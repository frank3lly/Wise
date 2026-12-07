import type { FastifyInstance } from 'fastify';
import { afterEach, describe, expect, it } from 'vitest';
import { buildApp } from '../src/app.js';
import { SERVICE_NAME, SERVICE_VERSION } from '../src/routes/health.js';

let app: FastifyInstance | undefined;

afterEach(async () => {
  await app?.close();
  app = undefined;
});

describe('health routes', () => {
  it('returns the service identity and time', async () => {
    app = buildApp();
    const response = await app.inject({ method: 'GET', url: '/health' });

    expect(response.statusCode).toBe(200);
    const body = response.json<{
      status: string;
      service: string;
      version: string;
      time: string;
    }>();
    expect(body.status).toBe('ok');
    expect(body.service).toBe(SERVICE_NAME);
    expect(body.version).toBe(SERVICE_VERSION);
    expect(Number.isNaN(Date.parse(body.time))).toBe(false);
  });

  it('answers the ping with no body', async () => {
    app = buildApp();
    const response = await app.inject({ method: 'GET', url: '/api/v1/ping' });

    expect(response.statusCode).toBe(204);
    expect(response.body).toBe('');
  });

  it('returns the shared error shape for an unknown route', async () => {
    app = buildApp();
    const response = await app.inject({ method: 'GET', url: '/missing' });

    expect(response.statusCode).toBe(404);
    const body = response.json<{
      error: { code: string; message: string };
    }>();
    expect(body.error.code).toBe('not_found');
    expect(body.error.message).toContain('/missing');
  });
});
