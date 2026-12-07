# Wise domain model

This document is the shared agreement between the Wise client and the
Wise server. It explains what the data means, how identifiers and
timestamps work, and how changes move between devices. The HTTP surface is
defined in `openapi.yaml`; this document defines the rules behind it.

This is a design document first and an implementation guide second. Server
stages update the OpenAPI contract when behavior changes, but they do not
silently diverge from the rules written here.

## Purpose and ownership

Wise is a personal reading hub with one owner in the first version. The
owner reads books on an Android phone and a Windows computer. The client keeps
the library and the reading data on the device. The server stores the metadata,
progress and annotations so the devices can converge, and it never stores book
files or covers.

Even though the product is single-user, every owned row carries a `user_id`.
The identifier is assigned by the server when the owner is seeded and is not
part of client requests. Carrying it from the start means multi-user support can
be added later without rewriting the tables or the primary keys.

The server is authoritative for storage and ordering, but the client is
authoritative for the content it creates. The client can create a book, open
it, annotate it and finish it while offline. The server accepts the identifiers
and timestamps the client supplies instead of generating new ones.

## Identifiers

All syncable entities use UUID version 4 strings. Clients generate identifiers
for offline creation, and the server accepts them. Examples are authors, books,
collections, reading progress, bookmarks, highlights and reading sessions.

Identifiers are globally unique and are never reused. A deleted entity keeps its
identifier for the tombstone. Restoring deleted data creates a new entity with a
new identifier; the old tombstone is not undone.

Devices and users are server-managed and use the same UUID representation. A
device identifier is stable for the lifetime of the device record, even when its
token is revoked.

## Timestamps

All timestamps are ISO 8601 strings in UTC with an explicit `Z` suffix, for
example `2026-12-07T18:30:00Z`. Local times and numeric epochs are not part of
the API.

Each syncable row has:

- `created_at`: when the client created the row.
- `updated_at`: when the client last changed the row. The client supplies this
  value.
- `deleted_at`: when the row was deleted, or `null` while it exists.

The server also stores a private `received_at` for diagnostics. It is not
returned in API responses and is not used for conflict resolution.

A timestamp more than twenty-four hours in the future is rejected with a
validation error. A change whose `updated_at` is older than the stored value is
rejected as stale; a change with the same timestamp is resolved with the device
identifier.

## Tombstones

Deletes are soft deletes. Deleting a row sets `deleted_at` and keeps the row so
the deletion can travel to other devices through the change feed. The row is no
longer returned by normal library queries, but it is still returned by the sync
pull as a tombstone.

A deleted entity is not revived by an older edit. If a client edits a row that
was deleted elsewhere, the stale edit is rejected and the client applies the
tombstone. Re-creating deleted content is an explicit new entity with a new
identifier.

Lists accept `include_deleted=true` for diagnostics; the default is to hide
tombstones.

## Book identity

A book is identified by the SHA-256 hash of its file bytes, the format and the
owner. The hash is stored as lowercase hexadecimal in `file_hash`. The format is
`pdf` or `epub` and takes part in the identity because the same bytes with a
different parser are not the same reading experience.

The server never stores book files or covers. A second device must import its
own copy of the file. When it computes the same hash, the existing book record
and its annotations are reused instead of creating a duplicate. File size is
stored in bytes in `file_size`.

Book metadata (title, authors, page count, word count, status, rating, dates and
description) can be edited after import. Editing metadata does not change the
book identity. A file whose hash matches an existing book is merged into that
book, not added as a second row.

## Sync model

The server records each accepted change in a change feed with a monotonic
sequence per user. Sequence numbers are opaque to clients: they are wrapped in a
cursor string so the server can change the storage strategy without changing the
client.

- The cursor is an opaque string. Clients store it and send it back unchanged.
- Push accepts at most five hundred changes per request.
- Pull returns at most five hundred changes per request.
- Push returns the accepted changes, the rejected changes with reasons, the next
  cursor and the server time.
- Pull returns changes after the supplied cursor, the next cursor, a `has_more`
  flag and the server time.

A push is processed in order. Each accepted change is written to the change feed
and becomes visible to later pulls. A rejected change is not written. The client
is responsible for resolving the rejection and retrying with a newer timestamp
or by applying the server state.

The syncable entity types are `author`, `book`, `collection`,
`reading_progress`, `bookmark`, `highlight` and `reading_session`. Devices and
users are not synced.

Sync is not a database replication protocol. The payload of a change is the API
representation of the entity, and the server validates it like a normal create
or update.

## Conflict resolution

Conflicts are resolved with last write wins by `updated_at`. If two changes have
the same timestamp, the lexicographically greater `device_id` wins. This makes
the outcome deterministic when two devices edit the same row at the same moment.

A stale change is rejected with the reason `stale`. Other rejection reasons are
`invalid` for malformed payloads, `not_found` for updates to rows that never
existed, and `deleted` for edits to a tombstone. A rejected change never
partially applies.

Reading sessions are immutable and deduplicated by identifier. Uploading a
session that already exists is not a conflict: the server reports it as a
duplicate and keeps the stored row. Sessions cannot be updated or deleted in
version 1.

## Reading progress

There is one reading progress row per book and owner. The row stores:

- `locator`: a format-specific position. It is the exact position the reader
  needs to restore the page or the text location.
- `percent`: a normalized progress value from `0` to `1`, used for shelves and
  statistics. It is derived by the client from the locator.
- `updated_at` and `device_id`: the normal sync fields.

The locator is a discriminated union on `kind`:

- `pdf`: a page number, normalized page offsets, a zoom value and optional
  normalized rectangles for a highlight range. Page numbers are one-based.
  Normalized values use `0` to `1` relative to the page dimensions.
- `epub`: an EPUB CFI position, an optional CFI range for a highlight, a chapter
  index and a scroll offset in CSS pixels.

A locator is never converted from one format to the other. The server stores it
as JSON and does not interpret the position.

## Reading sessions

Reading sessions are append-only records with a start, an end and a duration.
They are the source for every statistic. There are no materialized totals in
version 1; statistics are computed from stored sessions when requested.

- `started_at` and `ended_at` are UTC timestamps.
- `duration_seconds` is the measured reading time, excluding idle periods.
- A session belongs to one book and one device.
- Sessions are uploaded in batches and deduplicated by identifier.

A session that is already stored is reported as a duplicate rather than an
error. Sessions are immutable; correcting a session means uploading a new
session, not editing the old one.

## Authentication

The first version has one owner. A bootstrap secret registers a device. The
server returns a device token exactly once, at registration. The token is stored
hashed on the server and in secure storage on the client.

- The bootstrap secret is configured on the server and is never sent after
  registration.
- Tokens are sent as a bearer token: `Authorization: Bearer <token>`.
- Tokens can be revoked. A revoked token cannot authenticate, but the device
  record and its data remain.
- Health, ping and device registration are public. Every other operation
  requires a bearer token.
- All traffic uses HTTPS in production. Local development may use HTTP.

## Error shape

Every error response has this shape:

```json
{
  "error": {
    "code": "not_found",
    "message": "The requested book does not exist.",
    "details": {}
  }
}
```

`error.code` is a stable machine-readable string. `error.message` is a short
human-readable explanation. `error.details` is optional and may carry field
errors or context. The same shape is used for validation errors, authentication
failures, not-found responses and internal errors.

## Pagination

Lists that can grow use cursor-based pagination. The client sends `cursor` and
`limit`; the response carries an array and `next_cursor`. The limit defaults to
fifty and is capped at one hundred. A cursor is opaque and must be sent back
unchanged.

Health, ping and statistics responses are not paginated.

## API versioning

The current path prefix is `/api/v1`. Breaking changes require a new version.
Adding optional fields and new endpoints does not break the contract. Renaming,
removing or changing the meaning of a field does.

The OpenAPI document in `openapi.yaml` is the source of truth for the HTTP
surface. It may describe endpoints before the server implements them; each
server stage updates it when behavior changes.
