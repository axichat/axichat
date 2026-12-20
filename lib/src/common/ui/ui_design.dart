// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

extension AxiSemanticTextTheme on ShadTextTheme {
  TextStyle get authTitle => custom['axi.authTitle'] ?? h3;
  TextStyle get pageTitle => custom['axi.pageTitle'] ?? h4;
  TextStyle get sectionTitle => custom['axi.sectionTitle'] ?? large;
  TextStyle get chatTitle => custom['axi.chatTitle'] ?? p;
  TextStyle get chatTitleUnread => custom['axi.chatTitleUnread'] ?? large;
  TextStyle get chatPreviewSubject =>
      custom['axi.chatPreviewSubject'] ?? fieldLabel;
  TextStyle get body => custom['axi.body'] ?? p;
  TextStyle get compactBody => custom['axi.compactBody'] ?? small;
  TextStyle get supporting => custom['axi.supporting'] ?? muted;
  TextStyle get secondaryControl => custom['axi.secondaryControl'] ?? small;
  TextStyle get fieldLabel => custom['axi.fieldLabel'] ?? small;
  TextStyle get fieldLabelSecondary =>
      custom['axi.fieldLabelSecondary'] ?? small;
  TextStyle get fieldInput => custom['axi.fieldInput'] ?? p;
  TextStyle get buttonLabel => custom['axi.buttonLabel'] ?? small;
  TextStyle get compactButtonLabel =>
      custom['axi.compactButtonLabel'] ?? buttonLabel;
  TextStyle get metadata => custom['axi.metadata'] ?? muted;
  TextStyle get attachmentTitle => custom['axi.attachmentTitle'] ?? fieldLabel;
  TextStyle get attachmentMetadata =>
      custom['axi.attachmentMetadata'] ?? metadata;
  TextStyle get countBadge => custom['axi.countBadge'] ?? small;
  TextStyle get accountLabel => custom['axi.accountLabel'] ?? p;
  TextStyle get menuSectionLabel => custom['axi.menuSectionLabel'] ?? small;
  TextStyle get menuLabel => custom['axi.menuLabel'] ?? small;
  TextStyle get toastBody => custom['axi.toastBody'] ?? small;
  TextStyle get toastTitle => custom['axi.toastTitle'] ?? small;
  TextStyle get messageAnnotation => custom['axi.messageAnnotation'] ?? muted;
  TextStyle get messageAnnotationOnAccent =>
      custom['axi.messageAnnotationOnAccent'] ?? muted;
  TextStyle get searchMatch => custom['axi.searchMatch'] ?? small;
  TextStyle get error => custom['axi.error'] ?? small;
  TextStyle get destructiveAction => custom['axi.destructiveAction'] ?? small;
}

const appDisplayName = 'Axichat';
const androidIconPath = '@mipmap/ic_launcher';

const emojiFontFamily = 'NotoColorEmoji';
const emojiFontFallback = <String>[emojiFontFamily];
const dmSansFontFamily = 'DMSans';
const dmSansFontFallback = <String>[emojiFontFamily];
const dmSansOpticalSizeAxis = 'opsz';
const dmSansDefaultOpticalSize = 16.0;
const dmSansMinOpticalSize = 9.0;
const dmSansMaxOpticalSize = 40.0;
const dmSansWeightAxis = 'wght';
const dmSansDefaultWeight = 600.0;
const dmSansMinWeight = 400.0;
const dmSansMaxWeight = 700.0;
const interFontFamily = 'Inter';
const interFontFallback = <String>[dmSansFontFamily, emojiFontFamily];

extension AxiTextThemeTokens on ShadTextTheme {
  TextStyle get labelSm => muted.copyWith(fontSize: 10, height: 1);

  TextStyle get label => muted.copyWith(fontSize: 12, height: 1);

  TextStyle get sectionLabelM => muted.copyWith(
    fontSize: 12,
    fontWeight: FontWeight.w500,
    letterSpacing: 0.4,
  );

  TextStyle get sectionLabelLg => muted.copyWith(
    fontSize: 14,
    fontWeight: FontWeight.w500,
    letterSpacing: 0.4,
  );
}

extension AxiTextStyleStrength on TextStyle {
  TextStyle get strong => copyWith(fontWeight: FontWeight.w600);

  TextStyle strongIf(bool enabled) => enabled ? strong : this;
}

const smallScreen = 840.0;
const mediumScreen = smallScreen;
const largeScreen = 1200.0;
const compactDeviceBreakpoint = 600.0;
const appBarActionOverflowBreakpoint = compactDeviceBreakpoint;

const mobileHoverStrategies = ShadHoverStrategies(
  hover: {ShadHoverStrategy.onLongPressDown},
  unhover: {
    ShadHoverStrategy.onLongPressUp,
    ShadHoverStrategy.onLongPressCancel,
  },
);

const inputSubtextInsets = EdgeInsets.only(
  left: 8.0,
  top: 2.0,
  right: 8.0,
  bottom: 4.0,
);
