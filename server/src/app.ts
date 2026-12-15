import Fastify, {
  type FastifyInstance,
  type FastifyServerOptions,
} from 'fastify';
import { registerErrorHandler } from './plugins/error-handler.js';
import { healthRoutes } from './routes/health.js';

export type BuildAppOptions = {
  logger?: FastifyServerOptions['logger'];
};

/**
 * Create a Fastify instance with the shared error handling and the cheap
 * health routes. Tests call this function with `app.inject`; the server entry
 * point calls it once before listening.
 */
export function buildApp(options: BuildAppOptions = {}): FastifyInstance {
  const app = Fastify({
    logger: options.logger ?? false,
  });

  registerErrorHandler(app);
  void app.register(healthRoutes);

  return app;
}
