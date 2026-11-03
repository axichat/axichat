// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

enum UiDesignMode {
  current,
  refined,
  experimental;

  bool get isRefined => this != current;
  bool get isExperimental => this == experimental;

  UiDesignMode withRefined(bool enabled) =>
      enabled ? (this == current ? refined : this) : current;

  UiDesignMode withExperimental(bool enabled) =>
      enabled ? experimental : (this == experimental ? refined : this);
}

class UiDesignTheme extends ThemeExtension<UiDesignTheme> {
  const UiDesignTheme(this.mode);

  final UiDesignMode mode;

  @override
  UiDesignTheme copyWith({UiDesignMode? mode}) =>
      UiDesignTheme(mode ?? this.mode);

  @override
  UiDesignTheme lerp(UiDesignTheme? other, double t) =>
      other == null || t < 0.5 ? this : other;
}

extension AxiSemanticTextTheme on ShadTextTheme {
  TextStyle get authTitle => custom['axi.authTitle'] ?? h3;
  TextStyle get pageTitle => custom['axi.pageTitle'] ?? h4;
  TextStyle get sectionTitle => custom['axi.sectionTitle'] ?? large;
  TextStyle get chatTitle => custom['axi.chatTitle'] ?? p;
  TextStyle get chatTitleUnread => custom['axi.chatTitleUnread'] ?? large;
  TextStyle get body => custom['axi.body'] ?? p;
  TextStyle get compactBody => custom['axi.compactBody'] ?? small;
  TextStyle get supporting => custom['axi.supporting'] ?? muted;
  TextStyle get secondaryControl => custom['axi.secondaryControl'] ?? small;
  TextStyle get fieldLabel => custom['axi.fieldLabel'] ?? small;
  TextStyle get fieldLabelSecondary =>
      custom['axi.fieldLabelSecondary'] ?? small;
  TextStyle get fieldInput => custom['axi.fieldInput'] ?? p;
  TextStyle get buttonLabel => custom['axi.buttonLabel'] ?? small;
  TextStyle get metadata => custom['axi.metadata'] ?? muted;
  TextStyle get messageAnnotation => custom['axi.messageAnnotation'] ?? muted;
  TextStyle get messageAnnotationOnAccent =>
      custom['axi.messageAnnotationOnAccent'] ?? muted;
  TextStyle get searchMatch => custom['axi.searchMatch'] ?? small;
  TextStyle get error => custom['axi.error'] ?? small;
  TextStyle get destructiveAction => custom['axi.destructiveAction'] ?? small;
}
