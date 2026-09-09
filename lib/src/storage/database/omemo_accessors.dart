// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'package:axichat/src/storage/database.dart';

@DriftAccessor(tables: [OmemoDevices])
class OmemoDevicesAccessor extends BaseAccessor<OmemoDevice, $OmemoDevicesTable>
    with _$OmemoDevicesAccessorMixin {
  OmemoDevicesAccessor(super.attachedDatabase);

  @override
  $OmemoDevicesTable get table => omemoDevices;

  @override
  Future<OmemoDevice?> selectOne(String value) => (select(
    table,
  )..where((table) => table.jid.equals(value))).getSingleOrNull();

  Future<OmemoDevice?> selectByID(int value) => (select(
    table,
  )..where((table) => table.id.equals(value))).getSingleOrNull();

  Future<List<OmemoDevice>> selectByJid(String jid) =>
      (select(table)..where((table) => table.jid.equals(jid))).get();

  @override
  Future<void> deleteOne(String value) =>
      (delete(table)..where((table) => table.jid.equals(value))).go();
}

@DriftAccessor(tables: [OmemoTrusts])
class OmemoTrustsAccessor extends BaseAccessor<OmemoTrust, $OmemoTrustsTable>
    with _$OmemoTrustsAccessorMixin {
  OmemoTrustsAccessor(super.attachedDatabase);

  @override
  $OmemoTrustsTable get table => omemoTrusts;

  @override
  Future<OmemoTrust?> selectOne(OmemoTrust value) =>
      (select(table)..whereSamePrimaryKey(value)).getSingleOrNull();

  Future<List<OmemoTrust>> selectByJid(String jid) =>
      (select(table)..where((table) => table.jid.equals(jid))).get();

  @override
  Future<void> deleteOne(String value) =>
      (delete(table)..where((table) => table.jid.equals(value))).go();
}

@DriftAccessor(tables: [OmemoDeviceLists])
class OmemoDeviceListsAccessor
    extends BaseAccessor<OmemoDeviceList, $OmemoDeviceListsTable>
    with _$OmemoDeviceListsAccessorMixin {
  OmemoDeviceListsAccessor(super.attachedDatabase);

  @override
  $OmemoDeviceListsTable get table => omemoDeviceLists;

  @override
  Future<OmemoDeviceList?> selectOne(String value) => (select(
    table,
  )..where((table) => table.jid.equals(value))).getSingleOrNull();

  @override
  Future<void> deleteOne(String value) =>
      (delete(table)..where((table) => table.jid.equals(value))).go();
}

@DriftAccessor(tables: [OmemoRatchets])
class OmemoRatchetsAccessor
    extends BaseAccessor<OmemoRatchet, $OmemoRatchetsTable>
    with _$OmemoRatchetsAccessorMixin {
  OmemoRatchetsAccessor(super.attachedDatabase);

  @override
  $OmemoRatchetsTable get table => omemoRatchets;

  @override
  Future<OmemoRatchet?> selectOne((String, int) key) =>
      (select(table)..where(
            (table) => table.jid.equals(key.$1) & table.device.equals(key.$2),
          ))
          .getSingleOrNull();

  Future<List<OmemoRatchet>> selectByJid(String jid) =>
      (select(table)..where((table) => table.jid.equals(jid))).get();

  @override
  Future<void> deleteOne((String, int) key) =>
      (delete(table)..where(
            (table) => table.jid.equals(key.$1) & table.device.equals(key.$2),
          ))
          .go();
}

@DriftAccessor(tables: [OmemoBundleCaches])
class OmemoBundleCachesAccessor
    extends BaseAccessor<OmemoBundleCache, $OmemoBundleCachesTable>
    with _$OmemoBundleCachesAccessorMixin {
  OmemoBundleCachesAccessor(super.attachedDatabase);

  @override
  $OmemoBundleCachesTable get table => omemoBundleCaches;

  Future<OmemoBundleCache?> selectByKey(String jid, int device) =>
      selectOne((jid, device));

  @override
  Future<OmemoBundleCache?> selectOne((String, int) key) =>
      (select(
            table,
          )..where((tbl) => tbl.jid.equals(key.$1) & tbl.device.equals(key.$2)))
          .getSingleOrNull();

  @override
  Future<void> deleteOne((String, int) key) => (delete(
    table,
  )..where((tbl) => tbl.jid.equals(key.$1) & tbl.device.equals(key.$2))).go();

  Future<void> clear() => delete(table).go();
}
