// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:bloc/bloc.dart';
import 'package:axichat/src/common/address_tools.dart';
import 'package:axichat/src/common/compose_recipient.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:equatable/equatable.dart';
import 'package:material_ui/material_ui.dart';

part 'compose_window_state.dart';

class ComposeWindowCubit extends Cubit<ComposeWindowState> {
  ComposeWindowCubit() : super(const ComposeWindowState());

  int _nextId = 0;

  int openDraft({required ComposeDraftSeed seed}) {
    if (seed.id case final draftId?) {
      final existing = showOpenDraft(draftId);
      if (existing != null) return existing;
    }
    final tab = ComposeWindowEntry(id: _nextId++, seed: seed, draftId: seed.id);
    emit(
      ComposeWindowState(windows: [...state.windows, tab], activeId: tab.id),
    );
    return tab.id;
  }

  int? showOpenDraft(int draftId) {
    for (final tab in state.windows) {
      if (tab.draftId != draftId) continue;
      select(tab.id);
      return tab.id;
    }
    return null;
  }

  void select(int id) {
    if (!state.windows.any((tab) => tab.id == id)) return;
    emit(ComposeWindowState(windows: state.windows, activeId: id));
  }

  void minimize(int id) {
    if (state.activeId != id) return;
    emit(
      ComposeWindowState(windows: state.windows, activeId: id, minimized: true),
    );
  }

  void recordDraft(int windowId, int draftId, {required DateTime modifiedAt}) {
    final index = state.windows.indexWhere((tab) => tab.id == windowId);
    if (index < 0) return;
    final tab = state.windows[index];
    if ((tab.draftId != null && tab.draftId != draftId) ||
        state.windows.any(
          (other) => other.id != windowId && other.draftId == draftId,
        )) {
      throw StateError('A draft must belong to exactly one live editor.');
    }
    final windows = List.of(state.windows);
    windows[index] = ComposeWindowEntry(
      id: windowId,
      seed: tab.seed,
      draftId: draftId,
      lastSavedAt: modifiedAt,
    );
    emit(
      ComposeWindowState(
        windows: windows,
        activeId: state.activeId,
        minimized: state.minimized,
      ),
    );
  }

  void closeWindow(int id) {
    final index = state.windows.indexWhere((tab) => tab.id == id);
    if (index < 0) return;
    final windows = List.of(state.windows)..removeAt(index);
    if (windows.isEmpty) {
      emit(const ComposeWindowState());
      return;
    }
    emit(
      ComposeWindowState(
        windows: windows,
        activeId: state.activeId == id
            ? windows[index.clamp(0, windows.length - 1)].id
            : state.activeId,
        minimized: state.minimized,
      ),
    );
  }
}
