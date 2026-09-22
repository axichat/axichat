// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:bloc/bloc.dart';
import 'package:axichat/src/common/transport.dart';
import 'package:axichat/src/storage/models.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter/material.dart';

part 'compose_window_state.dart';

class ComposeWindowCubit extends Cubit<ComposeWindowState> {
  ComposeWindowCubit() : super(const ComposeWindowState());

  int _nextId = 0;
  int _nextSession = 0;

  int openDraft({required ComposeDraftSeed seed}) {
    final draftId = seed.id;
    if (draftId != null && requestReopenDraft(draftId)) {
      return state.windows
          .singleWhere(
            (entry) => entry.seed.id == draftId && !entry.isMinimized,
          )
          .id;
    }
    if (draftId != null) {
      final existingIndex = state.windows.indexWhere(
        (entry) => entry.seed.id == draftId,
      );
      if (existingIndex != -1) {
        final windows = List<ComposeWindowEntry>.of(state.windows);
        final existing = windows.removeAt(existingIndex);
        windows.add(
          existing.copyWith(
            view: ComposeWindowView.normal,
            seed: seed,
            session: _nextSession++,
          ),
        );
        emit(state.copyWith(windows: windows));
        return existing.id;
      }
    }
    final entry = ComposeWindowEntry(
      id: _nextId++,
      view: ComposeWindowView.normal,
      seed: seed,
      session: _nextSession++,
    );
    emit(state.copyWith(windows: [...state.windows, entry]));
    return entry.id;
  }

  bool requestReopenDraft(int draftId) {
    final index = state.windows.indexWhere(
      (entry) => entry.seed.id == draftId && !entry.isMinimized,
    );
    if (index == -1) return false;
    final windows = List<ComposeWindowEntry>.of(state.windows);
    final entry = windows.removeAt(index);
    windows.add(entry);
    emit(
      state.copyWith(
        windows: windows,
        reopeningWindowIds: {...state.reopeningWindowIds, entry.id},
      ),
    );
    return true;
  }

  void finishReopenDraft(int windowId, {ComposeDraftSeed? seed}) {
    if (!state.reopeningWindowIds.contains(windowId)) return;
    final windows = state.windows
        .map((entry) {
          if (entry.id != windowId || seed == null) return entry;
          if (entry.seed.id != seed.id) {
            throw StateError('A compose window cannot change draft identity.');
          }
          return entry.copyWith(seed: seed, session: _nextSession++);
        })
        .toList(growable: false);
    emit(
      state.copyWith(
        windows: windows,
        reopeningWindowIds: {...state.reopeningWindowIds}..remove(windowId),
      ),
    );
  }

  void recordDraft(int windowId, ResolvedDraft resolvedDraft) {
    final index = state.windows.indexWhere((entry) => entry.id == windowId);
    if (index == -1) return;
    final current = state.windows[index];
    final draft = resolvedDraft.draft;
    final causalToken = draft.causalToken!;
    if (current.seed.id == draft.id &&
        current.seed.causalToken == causalToken) {
      return;
    }
    _updateWindow(
      windowId,
      (entry) => entry.copyWith(
        seed: ComposeDraftSeed.fromResolvedDraft(
          resolvedDraft,
          causalToken: causalToken,
        ),
      ),
    );
  }

  void minimize(int id) => _updateWindow(
    id,
    (entry) => entry.copyWith(view: ComposeWindowView.minimized),
  );

  void restoreDraft({required int windowId, required ComposeDraftSeed seed}) {
    final index = state.windows.indexWhere((entry) => entry.id == windowId);
    if (index == -1) return;
    final current = state.windows[index];
    final currentDraftId = current.seed.id;
    final restoredDraftId = seed.id;
    if (currentDraftId == null ||
        restoredDraftId == null ||
        currentDraftId != restoredDraftId) {
      throw StateError('A compose window cannot change draft identity.');
    }
    if (!current.isMinimized) return;
    final windows = List<ComposeWindowEntry>.of(state.windows)..removeAt(index);
    windows.add(
      current.copyWith(
        view: ComposeWindowView.normal,
        seed: seed,
        session: _nextSession++,
      ),
    );
    emit(state.copyWith(windows: windows));
  }

  void toggleExpanded(int id) => _updateWindow(
    id,
    (entry) => entry.copyWith(
      view: entry.isExpanded
          ? ComposeWindowView.normal
          : ComposeWindowView.expanded,
    ),
  );

  void closeWindow(int id) => emit(
    state.copyWith(
      windows: state.windows.where((entry) => entry.id != id).toList(),
      reopeningWindowIds: {...state.reopeningWindowIds}..remove(id),
    ),
  );

  void closeMissingMinimizedDrafts(Set<int> availableDraftIds) {
    final windows = state.windows
        .where((entry) {
          final draftId = entry.seed.id;
          return !entry.isMinimized ||
              draftId == null ||
              availableDraftIds.contains(draftId);
        })
        .toList(growable: false);
    if (windows.length != state.windows.length) {
      emit(state.copyWith(windows: windows));
    }
  }

  void updateOffset(int id, Offset offset) =>
      _updateWindow(id, (entry) => entry.copyWith(offset: offset));

  void _updateWindow(
    int id,
    ComposeWindowEntry Function(ComposeWindowEntry) update,
  ) {
    var changed = false;
    final next = state.windows.map((entry) {
      if (entry.id != id) {
        return entry;
      }
      final updated = update(entry);
      if (updated != entry) {
        changed = true;
      }
      return updated;
    }).toList();
    if (!changed) {
      return;
    }
    emit(state.copyWith(windows: next));
  }

  @override
  Future<void> close() async {
    emit(const ComposeWindowState());
    await super.close();
  }
}
