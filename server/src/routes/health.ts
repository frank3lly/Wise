import type { FastifyPluginAsync } from 'fastify';

export const SERVICE_NAME = 'wise-server';
export const SERVICE_VERSION = '0.1.0';

export const healthRoutes: FastifyPluginAsync = async (app) => {
  app.get('/health', async () => {
    return {
      status: 'ok',
      service: SERVICE_NAME,
      version: SERVICE_VERSION,
      time: new Date().toISOString(),
    };
  });

  app.get('/api/v1/ping', async (_request, reply) => {
    return reply.status(204).send();
  });
};
