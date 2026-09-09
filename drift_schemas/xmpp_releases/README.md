# Released XMPP database schemas

This directory contains immutable Drift schema exports for every distinct
database schema shipped in a public Axichat release:

| Schema | Public release tags |
| --- | --- |
| 1 | v0.1.6, v0.3.1 (two layouts; see tests) |
| 15 | v0.4.0 |
| 30 | v0.6.0–v0.6.1 |
| 37 | v0.7.0–v0.7.1 |
| 39 | v0.7.2 |
| 59 | v0.8.0 |
| 74 | v0.8.1–v0.8.2 |
| 75 | v0.8.3 |
| 76 | v0.8.4–v0.8.9 |

These snapshots are verification fixtures. Do not edit an existing release
snapshot after it has shipped. When a release introduces a new schema, export
that schema here and regenerate
`test/storage/database/migrations/xmpp_releases/generated/`.

The active generated migration chain remains in `drift_schemas/xmpp/`. It
contains the current step-by-step migration range and is separate from this
historical release matrix.

The current release target is v77. No development-only schemas above v76
were deployed. They are not migration inputs.

The v1 export represents v0.3.1; the release test also constructs the older
v0.1.6 layout from the differences in that tag's table declarations.
The unused v0.4.0 `day_events` SQL calendar mirror is retained unchanged,
not converted into meeting invitations or deleted. Calendar's persisted
Hive model is separate from these Drift tables.
