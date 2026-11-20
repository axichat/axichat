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
the migration combines their histories and moves the references to one
existing chat. Conflicting conversation identities roll back the transaction.

Settings are copied into the existing account-scoped Hive store before SQL
columns are removed. Writes are awaited and failures abort the SQL transaction.
Retry is idempotent and does not overwrite newer Hive values. The SQL migration,
including Drift's schema-version write and final integrity checks, runs in one
transaction. Ordinary opens do not run migration repair passes.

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
