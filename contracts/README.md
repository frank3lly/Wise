# Contracts

This folder holds the agreement shared by the client and the server:

- `domain.md`: what the data means, how identifiers and timestamps work, and
  the sync and conflict rules.
- `openapi.yaml`: the version 1 HTTP API contract.

The contract is the source of truth for both projects. The client and the
server are built in separate stages, so field names, timestamps and conflict
rules are decided here once instead of being invented twice. The OpenAPI
document describes the HTTP surface and the domain document explains the rules
behind it.

## Validation

Validate the OpenAPI document from the repository root:

```sh
npx --yes @redocly/cli@latest lint contracts/openapi.yaml
```

The command must exit successfully. Warnings are reviewed; the public liveness
and keepalive routes intentionally have no `4XX` responses because they accept
no client input.

## Versioning

The path prefix is `/api/v1`. Breaking changes require a new version. Adding
optional fields and new endpoints does not break the contract. Renaming,
removing or changing the meaning of a field does.

## Implementation status

The contract is a design document first and an implementation guide second. It
may describe endpoints before the server implements them. Each server stage
updates it when behavior changes, but the implementation does not silently
diverge from it.
