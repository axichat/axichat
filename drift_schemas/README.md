# Database release migration

The deployed baseline is v0.8.9 / schema 76. The next release has one schema
version, 77, covering the final models in this worktree. The v76 upgrade assigns
existing invitations to the principal account that owns the database.
Migration ownership is defined in root `AGENTS.md`.

`xmpp/` contains the active 76 → 77 exports. `xmpp_releases/` contains the
immutable earlier public-release exports and their provenance. Historical
structural reconstruction uses the generated frozen v76 schema; the final
step uses Drift's generated v77 schema. Semantic conversions preserve drafts,
settings, message references, archives, and email associations. When released
XMPP chats for the same principal differ only in ASCII domain capitalization,
the migration combines their histories and points detached archives to the
surviving chat. It preserves a saved room nickname and honors a mute on either
spelling. Conflicting mailboxes or invalid domain aliases abort the merge.

The migration reads the released settings before removing their SQL columns.
It resolves the merged notification preference for both the chat row and the
Hive import, and awaits the account-scoped Hive write before SQL commits.
Retry is idempotent and does not overwrite newer Hive values. The SQL migration,
including Drift's schema-version write and final integrity checks, runs in one
transaction.

### Reopening early v77 databases

All builds check for two known layouts in the same transaction on reopen.
If the invitation table lacks `account_jid`, the app first verifies the original
two-column layout and primary key. It then applies the v76 invitation conversion.
When addresses collide, the canonical spelling supplies the title if present.
An unrecognized unscoped layout aborts the transaction.

For each roster table missing `is_room`, the app adds the column and classifies
rooms using the owning account’s chat history and conference service addresses.
Existing flags and account-scoped invitations stay unchanged.

### Contact names, message history and attachments in v77

The roster keeps each server-supplied JID and indexes its normalized address.
The upgrade merges older rows with the same address and preserves saved chat
aliases. The first successful roster fetch after upgrade reads the server's
names in full, including explicit names that matched a v76 generated label.
Private contact retries continue to use the existing account state store.

Older messages and attachment records start with null OMEMO envelope digests
and draft source URLs. The draft-part submission marker starts as false on
released messages. The migration creates indexes for OMEMO replay checks,
chronological chat history and message-share participant lookups. Existing
timestamps and attachment references carry over. Rebuilding the chats table
drops the v76 `last_message` column, including old copies of deleted or
retracted text. Home prepares email subtitles from the surviving messages on
demand. The new `email_chat_previews` table starts empty. The upgrade creates
it after migrating the message keys and before merging chat histories.
The `invalidate_email_chat_preview` trigger discards a preview when its source
changes. Deleting the source message also deletes its preview.

After final model changes, the assigned migration owner runs:

```sh
dart run build_runner build
dart run drift_dev make-migrations
flutter test test/storage/database/migrations
dart analyze lib test/storage/database/migrations
```

To regenerate historical helpers after adding a **released** baseline:

```sh
dart run drift_dev schema steps drift_schemas/xmpp_releases lib/src/storage/database.releases.dart
dart run drift_dev schema generate drift_schemas/xmpp_releases test/storage/database/migrations/xmpp_releases/generated
```

The encrypted-file suite requires a SQLCipher dynamic library compatible with
the platform running Flutter tests:

```sh
AXICHAT_TEST_SQLCIPHER_LIBRARY=/absolute/path/to/libsqlcipher.dylib flutter test test/storage/database/migrations
```

Without this environment variable, the encrypted tests are explicitly skipped;
the remaining schema, data-preservation, rollback, archive, search, and real
Hive tests still run. Encryption tests create temporary test databases, verify
they are encrypted, migrate every released schema, and reopen with the same key.
They do not read installed users' databases or replace physical-device upgrade
testing. Drift verification checks declared schema definitions; a separate
inventory assertion accounts for FTS and the retained v0.4.0 calendar mirror
while rejecting unexpected tables, columns, indexes, and triggers.
