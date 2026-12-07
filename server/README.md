# Wise server

The Wise server is a Node.js and Fastify application written in
TypeScript. It stores library metadata, reading progress, annotations and
reading time, and synchronizes them between devices. Book files stay on the
client.

This project currently contains only the foundation: configuration, logging,
error handling, the health route and the keepalive ping. Database access and
real features arrive in later stages.

## Requirements

- Node.js 22 or newer.
- npm. The lockfile is committed and `npm ci` is the reproducible install.

## Install and run

```sh
cd server
npm ci
npm run dev
```

`npm run dev` starts the server with reload on change. The default address is
`http://localhost:3000`.

```sh
curl -i http://localhost:3000/health
curl -i http://localhost:3000/api/v1/ping
curl -i http://localhost:3000/missing
```

`GET /health` returns the service identity and time. `GET /api/v1/ping`
returns `204` with no body. Unknown routes return `404` with the shared error
shape.

## Configuration

Copy `.env.example` to `.env` and adjust the values before starting the server.
The file is loaded by the process environment; the server does not read `.env`
on its own, so export the values or use your process manager.

| Variable    | Default       | Meaning                                |
| ----------- | ------------- | -------------------------------------- |
| `NODE_ENV`  | `development` | `development`, `test` or `production`. |
| `HOST`      | `0.0.0.0`     | Interface to listen on.                |
| `PORT`      | `3000`        | Port to listen on.                     |
| `LOG_LEVEL` | `info`        | Pino log level.                        |

Logs are JSON. Pretty output in development is optional and is not required in
production. Database and authentication settings are added in later stages and
are deliberately not required now.

## Scripts

| Command              | Purpose                                 |
| -------------------- | --------------------------------------- |
| `npm run dev`        | Start with reload on change.            |
| `npm run build`      | Compile to `dist/`.                     |
| `npm start`          | Run the compiled server.                |
| `npm run typecheck`  | Type-check without emitting.            |
| `npm run lint`       | Run Biome checks.                       |
| `npm run format`     | Format and apply safe fixes with Biome. |
| `npm test`           | Run the Vitest suite once.              |
| `npm run test:watch` | Run Vitest in watch mode.               |

The compiled entry point is `dist/server.js`. Test files are excluded from the
production build.

## Layout

```text
server/
  src/
    app.ts                  Fastify instance factory
    config.ts               Environment loading and validation
    server.ts               Process entry point and graceful shutdown
    plugins/error-handler.ts Shared error and not-found responses
    routes/health.ts        /health and /api/v1/ping
  test/                     Vitest tests
```

The API contract is in `../contracts/openapi.yaml`. The server does not register
CORS because the client is native, not a browser.
