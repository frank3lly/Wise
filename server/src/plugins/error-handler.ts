import type { FastifyError, FastifyInstance } from 'fastify';

type ErrorCode =
  | 'bad_request'
  | 'conflict'
  | 'forbidden'
  | 'internal_error'
  | 'not_found'
  | 'rate_limited'
  | 'unauthorized'
  | 'validation_error';

function codeForStatus(statusCode: number): ErrorCode {
  switch (statusCode) {
    case 400:
      return 'validation_error';
    case 401:
      return 'unauthorized';
    case 403:
      return 'forbidden';
    case 404:
      return 'not_found';
    case 409:
      return 'conflict';
    case 429:
      return 'rate_limited';
    default:
      return statusCode >= 500 ? 'internal_error' : 'bad_request';
  }
}

export function registerErrorHandler(app: FastifyInstance): void {
  app.setNotFoundHandler((request, reply) => {
    return reply.status(404).send({
      error: {
        code: 'not_found',
        message: `Route ${request.method} ${request.url} does not exist.`,
      },
    });
  });

  app.setErrorHandler((error: FastifyError, request, reply) => {
    const statusCode =
      error.statusCode !== undefined &&
      error.statusCode >= 400 &&
      error.statusCode <= 599
        ? error.statusCode
        : 500;
    const isServerError = statusCode >= 500;

    if (isServerError) {
      request.log.error({ err: error }, 'request failed');
    }

    return reply.status(statusCode).send({
      error: {
        code: codeForStatus(statusCode),
        message: isServerError
          ? 'An unexpected error occurred.'
          : error.message,
        ...(error.validation === undefined
          ? {}
          : { details: error.validation }),
      },
    });
  });
}
