# Database release migration

The deployed baseline is v0.8.9 / schema 76. The next release has one schema
version, 77, covering the final models in this worktree. Development-only
versions are not upgrade inputs. Migration ownership is defined in root
`AGENTS.md`; feature work does not add migration versions.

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
transaction. Ordinary opens do not run migration repair passes.

### OMEMO replay and draft attachment handoff for v77

The release migration needs three nullable TEXT columns. Leave existing rows
NULL because v76 stored neither ciphertext digests nor separate draft URLs.

| Table | Column | Meaning |
| --- | --- | --- |
| `messages` | `omemo_envelope_digest` | Digest of the received OMEMO envelope. |
| `message_deletions` | `omemo_envelope_digest` | Digest retained when deleting a successfully decrypted message. |
| `file_metadata` | `draft_source_urls` | Separately serialized URLs for the draft attachment. |

Create `idx_messages_omemo_envelope` on
`messages(chat_jid, sender_jid, omemo_envelope_digest)` with
`WHERE omemo_envelope_digest IS NOT NULL`. On a seeded v76 upgrade, verify
the columns and index exist, read the original message and attachment, and
confirm their body, chat encryption metadata, and attachment references survive.

### Message timeline index handoff for v77

Include the declared `idx_messages_chat_instant` expression index in the final
v77 schema. On a populated v76 upgrade, verify that the index exists and that
SQLite uses it for a single chat's chronological lookup. Compare the preview
and paged timeline across a UTC offset change. Existing timestamps stay intact.

After final model changes, the assigned migration owner runs:

```sh
dart run build_runner build --delete-conflicting-outputs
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
