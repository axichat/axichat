// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/common/ui/axi_spacing.dart';
import 'package:material_ui/material_ui.dart';

class AxiSizing extends ThemeExtension<AxiSizing> {
  static const double listEndItemHeightFactor = 1.5;

  const AxiSizing({
    this.authFormMaxWidth = 400,
    this.inputHeight = 48,
    this.recipientAvatarSize = 20,
    this.recipientSummaryAvatarSize = 16,
    this.switchWidth = 48,
    this.switchHeight = 28,
    this.switchThumbSize = 20,
    this.authenticatorQrSize = 224,
    this.checkboxSize = 20,
    this.checkboxCheckSize = 16,
    this.inlineButtonHeight = 20,
    this.contentTabHeight = 48,
    this.countBadgeMinHeight = 20,
    this.composerMinHeight = 56,
    this.composerSubjectMinHeight = 32,
    this.chatFavoriteIconSize = 16,
    this.popupMenuItemHeight = 32,
    this.popupMenuItemIconSize = 16,
    this.popupMenuMaxHeight = 320,
    this.attachmentPreviewMetadataHeight = 64,
    this.attachmentPreviewDetailsHeight = 96,
    this.emailSendPreviewMaxHeight = 160,
    this.emojiPickerHeight = 320,
    this.chatActionBadgeMinHeight = 16,
    this.calendarMonthEventMinHeight = 24,
    this.compactControlSize = 32,
    this.compactControlTapTarget = 32,
    this.attachmentVignetteMaxHeightFraction = 0.3,
    this.attachmentVignetteFadeFactor = 3.55,
    this.attachmentImageMaxHeight = 1000,

    required this.iconButtonSize,
    required this.iconButtonTapTarget,
    required this.iconButtonIconSize,
    required this.buttonHeightSm,
    required this.buttonHeightRegular,
    required this.buttonHeightLg,
    required this.menuItemHeight,
    required this.menuItemIconSize,
    required this.menuMinWidth,
    required this.menuMaxWidth,
    required this.accountMenuMaxWidth,
    required this.menuMaxHeight,
    required this.listButtonHeight,
    required this.listTileOneLineMinHeight,
    required this.listTileTwoLineMinHeight,
    required this.chatTileMinHeight,
    required this.chatMessageMaxWidth,
    required this.attachmentPreviewExtent,
    required this.attachmentGalleryTileMaxCrossAxisExtent,
    required this.attachmentGalleryTileAspectRatio,
    required this.appBarHeight,
    required this.appBarElevation,
    required this.appBarScrolledUnderElevation,
    required this.dialogMaxWidth,
    required this.toastMaxWidth,
    this.toastWidePaneWidthFraction = 0.8,
    required this.dialogMaxHeightFraction,
    required this.composeWindowWidth,
    required this.composeWindowExpandedWidth,
    required this.composeWindowHeight,
    required this.composeWindowExpandedHeight,
    required this.composeWindowMinWidth,
    required this.composeWindowMinHeight,
    required this.composeWindowPadding,
    required this.composeWindowStackOffset,
    required this.mediaPreviewMaxScale,
    required this.inputSuffixButtonSize,
    required this.inputSuffixIconSize,
    required this.sheetDragHandleWidth,
    required this.sheetDragHandleHeight,
    required this.modalShadowBlur,
    required this.modalShadowOffsetY,
    required this.progressIndicatorSize,
    required this.progressIndicatorStrokeWidth,
    required this.progressIndicatorBarHeight,
    this.statusDotSize = 20,
    required this.statusDotIconSize,
    required this.statusDotPulseExtent,
    required this.statusIndicatorMinHeight,
    required this.navigationRailCollapsedWidth,
    required this.navigationRailExpandedWidth,
    required this.desktopPrimaryPaneMinWidth,
    required this.desktopListMaxWidth,
    required this.desktopPrimaryPaneMaxWidth,
    required this.desktopSecondaryPaneMinWidth,
    required this.desktopPaneResizeHandleWidth,
    required this.desktopPaneKeyboardResizeStep,
    required this.calendarZoomCompactHourHeight,
    required this.calendarZoomComfortHourHeight,
    required this.calendarZoomExpandedHourHeight,
    required this.calendarDayViewHourHeight,
    required this.calendarWeekHeaderHeight,
    required this.calendarMonthCellMinHeight,
    required this.calendarMonthOverviewBreakpoint,
    required this.calendarMonthActivitySize,
    required this.calendarSidebarMinWidth,
    required this.compactPaneEdgeSwipeWidth,
    required this.profileCompactMaxWidth,
    required this.profileWideSidebarMinWidth,
    required this.profileWideSidebarMaxWidth,
    required this.profileWideSettingsMinWidth,
    required this.profileHeaderCompactMaxWidth,
    required this.profileHeaderWideMaxWidth,
  });

  final double authFormMaxWidth;
  final double inputHeight;
  final double recipientAvatarSize;
  final double recipientSummaryAvatarSize;
  final double switchWidth;
  final double switchHeight;
  final double switchThumbSize;
  final double authenticatorQrSize;
  final double checkboxSize;
  final double checkboxCheckSize;
  final double inlineButtonHeight;
  final double contentTabHeight;
  final double attachmentVignetteMaxHeightFraction;
  final double attachmentVignetteFadeFactor;
  final double attachmentImageMaxHeight;

  final double iconButtonSize;
  final double iconButtonTapTarget;
  final double iconButtonIconSize;
  final double buttonHeightSm;
  final double buttonHeightRegular;
  final double buttonHeightLg;
  final double menuItemHeight;
  final double menuItemIconSize;
  final double menuMinWidth;
  final double menuMaxWidth;
  final double accountMenuMaxWidth;
  final double menuMaxHeight;
  final double listButtonHeight;
  final double listTileOneLineMinHeight;
  final double listTileTwoLineMinHeight;
  final double chatTileMinHeight;
  final double chatMessageMaxWidth;
  final double attachmentPreviewExtent;
  final double attachmentGalleryTileMaxCrossAxisExtent;
  final double attachmentGalleryTileAspectRatio;
  final double appBarHeight;
  final double appBarElevation;
  final double appBarScrolledUnderElevation;
  final double dialogMaxWidth;
  final double toastMaxWidth;
  final double toastWidePaneWidthFraction;
  final double countBadgeMinHeight;
  final double composerMinHeight;
  final double composerSubjectMinHeight;
  final double chatFavoriteIconSize;
  final double popupMenuItemHeight;
  final double popupMenuItemIconSize;
  final double popupMenuMaxHeight;
  final double attachmentPreviewMetadataHeight;
  final double attachmentPreviewDetailsHeight;
  final double emailSendPreviewMaxHeight;
  final double emojiPickerHeight;
  final double chatActionBadgeMinHeight;
  final double calendarMonthEventMinHeight;
  final double compactControlSize;
  final double compactControlTapTarget;

  double get compactInputInset => (inputHeight - compactControlSize) / 2;

  final double dialogMaxHeightFraction;
  final double composeWindowWidth;
  final double composeWindowExpandedWidth;
  final double composeWindowHeight;
  final double composeWindowExpandedHeight;
  final double composeWindowMinWidth;
  final double composeWindowMinHeight;
  final double composeWindowPadding;
  final double composeWindowStackOffset;
  final double mediaPreviewMaxScale;
  final double inputSuffixButtonSize;
  final double inputSuffixIconSize;
  final double sheetDragHandleWidth;
  final double sheetDragHandleHeight;
  final double modalShadowBlur;
  final double modalShadowOffsetY;
  final double progressIndicatorSize;
  double get progressIndicatorMinDiameter => 10;
  double get progressIndicatorMaxDiameter => 16;
  final double progressIndicatorStrokeWidth;
  final double progressIndicatorBarHeight;
  final double statusDotSize;
  final double statusDotIconSize;
  final double statusDotPulseExtent;
  final double statusIndicatorMinHeight;
  final double navigationRailCollapsedWidth;
  final double navigationRailExpandedWidth;
  final double desktopPrimaryPaneMinWidth;
  final double desktopListMaxWidth;

  double desktopColumnInset(double width) =>
      ((width - desktopPrimaryPaneMinWidth - desktopListMaxWidth) / 2).clamp(
        0.0,
        double.infinity,
      );
  final double desktopPrimaryPaneMaxWidth;
  final double desktopSecondaryPaneMinWidth;
  final double desktopPaneResizeHandleWidth;
  final double desktopPaneKeyboardResizeStep;
  final double calendarZoomCompactHourHeight;
  final double calendarZoomComfortHourHeight;
  final double calendarZoomExpandedHourHeight;
  final double calendarDayViewHourHeight;
  final double calendarWeekHeaderHeight;
  final double calendarMonthCellMinHeight;
  final double calendarMonthOverviewBreakpoint;
  final double calendarMonthActivitySize;
  final double calendarSidebarMinWidth;
  final double compactPaneEdgeSwipeWidth;
  final double profileCompactMaxWidth;
  final double profileWideSidebarMinWidth;
  final double profileWideSidebarMaxWidth;
  final double profileWideSettingsMinWidth;
  final double profileHeaderCompactMaxWidth;
  final double profileHeaderWideMaxWidth;

  @override
  AxiSizing copyWith({
    double? authFormMaxWidth,
    double? inputHeight,
    double? recipientAvatarSize,
    double? recipientSummaryAvatarSize,
    double? switchWidth,
    double? switchHeight,
    double? switchThumbSize,
    double? authenticatorQrSize,
    double? checkboxSize,
    double? checkboxCheckSize,
    double? inlineButtonHeight,
    double? contentTabHeight,

    double? iconButtonSize,
    double? iconButtonTapTarget,
    double? iconButtonIconSize,
    double? buttonHeightSm,
    double? buttonHeightRegular,
    double? buttonHeightLg,
    double? menuItemHeight,
    double? menuItemIconSize,
    double? menuMinWidth,
    double? menuMaxWidth,
    double? accountMenuMaxWidth,
    double? menuMaxHeight,
    double? listButtonHeight,
    double? listTileOneLineMinHeight,
    double? listTileTwoLineMinHeight,
    double? chatTileMinHeight,
    double? chatMessageMaxWidth,
    double? attachmentPreviewExtent,
    double? attachmentGalleryTileMaxCrossAxisExtent,
    double? attachmentGalleryTileAspectRatio,
    double? appBarHeight,
    double? appBarElevation,
    double? appBarScrolledUnderElevation,
    double? dialogMaxWidth,
    double? toastMaxWidth,
    double? toastWidePaneWidthFraction,
    double? countBadgeMinHeight,
    double? composerMinHeight,
    double? composerSubjectMinHeight,
    double? chatFavoriteIconSize,
    double? popupMenuItemHeight,
    double? popupMenuItemIconSize,
    double? popupMenuMaxHeight,
    double? attachmentPreviewMetadataHeight,
    double? attachmentPreviewDetailsHeight,
    double? emailSendPreviewMaxHeight,
    double? emojiPickerHeight,
    double? chatActionBadgeMinHeight,
    double? calendarMonthEventMinHeight,
    double? compactControlSize,
    double? compactControlTapTarget,
    double? attachmentVignetteMaxHeightFraction,
    double? attachmentVignetteFadeFactor,
    double? attachmentImageMaxHeight,
    double? dialogMaxHeightFraction,
    double? composeWindowWidth,
    double? composeWindowExpandedWidth,
    double? composeWindowHeight,
    double? composeWindowExpandedHeight,
    double? composeWindowMinWidth,
    double? composeWindowMinHeight,
    double? composeWindowPadding,
    double? composeWindowStackOffset,
    double? mediaPreviewMaxScale,
    double? inputSuffixButtonSize,
    double? inputSuffixIconSize,
    double? sheetDragHandleWidth,
    double? sheetDragHandleHeight,
    double? modalShadowBlur,
    double? modalShadowOffsetY,
    double? progressIndicatorSize,
    double? progressIndicatorStrokeWidth,
    double? progressIndicatorBarHeight,
    double? statusDotSize,
    double? statusDotIconSize,
    double? statusDotPulseExtent,
    double? statusIndicatorMinHeight,
    double? navigationRailCollapsedWidth,
    double? navigationRailExpandedWidth,
    double? desktopPrimaryPaneMinWidth,
    double? desktopListMaxWidth,
    double? desktopPrimaryPaneMaxWidth,
    double? desktopSecondaryPaneMinWidth,
    double? desktopPaneResizeHandleWidth,
    double? desktopPaneKeyboardResizeStep,
    double? calendarZoomCompactHourHeight,
    double? calendarZoomComfortHourHeight,
    double? calendarZoomExpandedHourHeight,
    double? calendarDayViewHourHeight,
    double? calendarWeekHeaderHeight,
    double? calendarMonthCellMinHeight,
    double? calendarMonthOverviewBreakpoint,
    double? calendarMonthActivitySize,
    double? calendarSidebarMinWidth,
    double? compactPaneEdgeSwipeWidth,
    double? profileCompactMaxWidth,
    double? profileWideSidebarMinWidth,
    double? profileWideSidebarMaxWidth,
    double? profileWideSettingsMinWidth,
    double? profileHeaderCompactMaxWidth,
    double? profileHeaderWideMaxWidth,
  }) {
    return AxiSizing(
      authFormMaxWidth: authFormMaxWidth ?? this.authFormMaxWidth,
      inputHeight: inputHeight ?? this.inputHeight,
      recipientAvatarSize: recipientAvatarSize ?? this.recipientAvatarSize,
      recipientSummaryAvatarSize:
          recipientSummaryAvatarSize ?? this.recipientSummaryAvatarSize,
      switchWidth: switchWidth ?? this.switchWidth,
      switchHeight: switchHeight ?? this.switchHeight,
      switchThumbSize: switchThumbSize ?? this.switchThumbSize,
      authenticatorQrSize: authenticatorQrSize ?? this.authenticatorQrSize,
      checkboxSize: checkboxSize ?? this.checkboxSize,
      checkboxCheckSize: checkboxCheckSize ?? this.checkboxCheckSize,
      inlineButtonHeight: inlineButtonHeight ?? this.inlineButtonHeight,
      contentTabHeight: contentTabHeight ?? this.contentTabHeight,

      iconButtonSize: iconButtonSize ?? this.iconButtonSize,
      iconButtonTapTarget: iconButtonTapTarget ?? this.iconButtonTapTarget,
      iconButtonIconSize: iconButtonIconSize ?? this.iconButtonIconSize,
      buttonHeightSm: buttonHeightSm ?? this.buttonHeightSm,
      buttonHeightRegular: buttonHeightRegular ?? this.buttonHeightRegular,
      buttonHeightLg: buttonHeightLg ?? this.buttonHeightLg,
      menuItemHeight: menuItemHeight ?? this.menuItemHeight,
      menuItemIconSize: menuItemIconSize ?? this.menuItemIconSize,
      menuMinWidth: menuMinWidth ?? this.menuMinWidth,
      menuMaxWidth: menuMaxWidth ?? this.menuMaxWidth,
      accountMenuMaxWidth: accountMenuMaxWidth ?? this.accountMenuMaxWidth,
      menuMaxHeight: menuMaxHeight ?? this.menuMaxHeight,
      listButtonHeight: listButtonHeight ?? this.listButtonHeight,
      listTileOneLineMinHeight:
          listTileOneLineMinHeight ?? this.listTileOneLineMinHeight,
      listTileTwoLineMinHeight:
          listTileTwoLineMinHeight ?? this.listTileTwoLineMinHeight,
      chatTileMinHeight: chatTileMinHeight ?? this.chatTileMinHeight,
      chatMessageMaxWidth: chatMessageMaxWidth ?? this.chatMessageMaxWidth,
      attachmentPreviewExtent:
          attachmentPreviewExtent ?? this.attachmentPreviewExtent,
      attachmentGalleryTileMaxCrossAxisExtent:
          attachmentGalleryTileMaxCrossAxisExtent ??
          this.attachmentGalleryTileMaxCrossAxisExtent,
      attachmentGalleryTileAspectRatio:
          attachmentGalleryTileAspectRatio ??
          this.attachmentGalleryTileAspectRatio,
      appBarHeight: appBarHeight ?? this.appBarHeight,
      appBarElevation: appBarElevation ?? this.appBarElevation,
      appBarScrolledUnderElevation:
          appBarScrolledUnderElevation ?? this.appBarScrolledUnderElevation,
      dialogMaxWidth: dialogMaxWidth ?? this.dialogMaxWidth,
      toastMaxWidth: toastMaxWidth ?? this.toastMaxWidth,
      toastWidePaneWidthFraction:
          toastWidePaneWidthFraction ?? this.toastWidePaneWidthFraction,
      countBadgeMinHeight: countBadgeMinHeight ?? this.countBadgeMinHeight,
      composerMinHeight: composerMinHeight ?? this.composerMinHeight,
      composerSubjectMinHeight:
          composerSubjectMinHeight ?? this.composerSubjectMinHeight,
      chatFavoriteIconSize: chatFavoriteIconSize ?? this.chatFavoriteIconSize,
      popupMenuItemHeight: popupMenuItemHeight ?? this.popupMenuItemHeight,
      popupMenuItemIconSize:
          popupMenuItemIconSize ?? this.popupMenuItemIconSize,
      popupMenuMaxHeight: popupMenuMaxHeight ?? this.popupMenuMaxHeight,
      attachmentPreviewMetadataHeight:
          attachmentPreviewMetadataHeight ??
          this.attachmentPreviewMetadataHeight,
      attachmentPreviewDetailsHeight:
          attachmentPreviewDetailsHeight ?? this.attachmentPreviewDetailsHeight,
      emailSendPreviewMaxHeight:
          emailSendPreviewMaxHeight ?? this.emailSendPreviewMaxHeight,
      emojiPickerHeight: emojiPickerHeight ?? this.emojiPickerHeight,
      chatActionBadgeMinHeight:
          chatActionBadgeMinHeight ?? this.chatActionBadgeMinHeight,
      calendarMonthEventMinHeight:
          calendarMonthEventMinHeight ?? this.calendarMonthEventMinHeight,
      compactControlSize: compactControlSize ?? this.compactControlSize,
      compactControlTapTarget:
          compactControlTapTarget ?? this.compactControlTapTarget,
      attachmentVignetteFadeFactor:
          attachmentVignetteFadeFactor ?? this.attachmentVignetteFadeFactor,
      attachmentVignetteMaxHeightFraction:
          attachmentVignetteMaxHeightFraction ??
          this.attachmentVignetteMaxHeightFraction,
      attachmentImageMaxHeight:
          attachmentImageMaxHeight ?? this.attachmentImageMaxHeight,
      dialogMaxHeightFraction:
          dialogMaxHeightFraction ?? this.dialogMaxHeightFraction,
      composeWindowWidth: composeWindowWidth ?? this.composeWindowWidth,
      composeWindowExpandedWidth:
          composeWindowExpandedWidth ?? this.composeWindowExpandedWidth,
      composeWindowHeight: composeWindowHeight ?? this.composeWindowHeight,
      composeWindowExpandedHeight:
          composeWindowExpandedHeight ?? this.composeWindowExpandedHeight,
      composeWindowMinWidth:
          composeWindowMinWidth ?? this.composeWindowMinWidth,
      composeWindowMinHeight:
          composeWindowMinHeight ?? this.composeWindowMinHeight,
      composeWindowPadding: composeWindowPadding ?? this.composeWindowPadding,
      composeWindowStackOffset:
          composeWindowStackOffset ?? this.composeWindowStackOffset,
      mediaPreviewMaxScale: mediaPreviewMaxScale ?? this.mediaPreviewMaxScale,
      inputSuffixButtonSize:
          inputSuffixButtonSize ?? this.inputSuffixButtonSize,
      inputSuffixIconSize: inputSuffixIconSize ?? this.inputSuffixIconSize,
      sheetDragHandleWidth: sheetDragHandleWidth ?? this.sheetDragHandleWidth,
      sheetDragHandleHeight:
          sheetDragHandleHeight ?? this.sheetDragHandleHeight,
      modalShadowBlur: modalShadowBlur ?? this.modalShadowBlur,
      modalShadowOffsetY: modalShadowOffsetY ?? this.modalShadowOffsetY,
      progressIndicatorSize:
          progressIndicatorSize ?? this.progressIndicatorSize,
      progressIndicatorStrokeWidth:
          progressIndicatorStrokeWidth ?? this.progressIndicatorStrokeWidth,
      progressIndicatorBarHeight:
          progressIndicatorBarHeight ?? this.progressIndicatorBarHeight,
      statusDotSize: statusDotSize ?? this.statusDotSize,
      statusDotIconSize: statusDotIconSize ?? this.statusDotIconSize,
      statusDotPulseExtent: statusDotPulseExtent ?? this.statusDotPulseExtent,
      statusIndicatorMinHeight:
          statusIndicatorMinHeight ?? this.statusIndicatorMinHeight,
      navigationRailCollapsedWidth:
          navigationRailCollapsedWidth ?? this.navigationRailCollapsedWidth,
      navigationRailExpandedWidth:
          navigationRailExpandedWidth ?? this.navigationRailExpandedWidth,
      desktopPrimaryPaneMinWidth:
          desktopPrimaryPaneMinWidth ?? this.desktopPrimaryPaneMinWidth,
      desktopListMaxWidth: desktopListMaxWidth ?? this.desktopListMaxWidth,
      desktopPrimaryPaneMaxWidth:
          desktopPrimaryPaneMaxWidth ?? this.desktopPrimaryPaneMaxWidth,
      desktopSecondaryPaneMinWidth:
          desktopSecondaryPaneMinWidth ?? this.desktopSecondaryPaneMinWidth,
      desktopPaneResizeHandleWidth:
          desktopPaneResizeHandleWidth ?? this.desktopPaneResizeHandleWidth,
      desktopPaneKeyboardResizeStep:
          desktopPaneKeyboardResizeStep ?? this.desktopPaneKeyboardResizeStep,
      calendarZoomCompactHourHeight:
          calendarZoomCompactHourHeight ?? this.calendarZoomCompactHourHeight,
      calendarZoomComfortHourHeight:
          calendarZoomComfortHourHeight ?? this.calendarZoomComfortHourHeight,
      calendarZoomExpandedHourHeight:
          calendarZoomExpandedHourHeight ?? this.calendarZoomExpandedHourHeight,
      calendarDayViewHourHeight:
          calendarDayViewHourHeight ?? this.calendarDayViewHourHeight,
      calendarWeekHeaderHeight:
          calendarWeekHeaderHeight ?? this.calendarWeekHeaderHeight,
      calendarMonthCellMinHeight:
          calendarMonthCellMinHeight ?? this.calendarMonthCellMinHeight,
      calendarMonthOverviewBreakpoint:
          calendarMonthOverviewBreakpoint ??
          this.calendarMonthOverviewBreakpoint,
      calendarMonthActivitySize:
          calendarMonthActivitySize ?? this.calendarMonthActivitySize,
      calendarSidebarMinWidth:
          calendarSidebarMinWidth ?? this.calendarSidebarMinWidth,
      compactPaneEdgeSwipeWidth:
          compactPaneEdgeSwipeWidth ?? this.compactPaneEdgeSwipeWidth,
      profileCompactMaxWidth:
          profileCompactMaxWidth ?? this.profileCompactMaxWidth,
      profileWideSidebarMinWidth:
          profileWideSidebarMinWidth ?? this.profileWideSidebarMinWidth,
      profileWideSidebarMaxWidth:
          profileWideSidebarMaxWidth ?? this.profileWideSidebarMaxWidth,
      profileWideSettingsMinWidth:
          profileWideSettingsMinWidth ?? this.profileWideSettingsMinWidth,
      profileHeaderCompactMaxWidth:
          profileHeaderCompactMaxWidth ?? this.profileHeaderCompactMaxWidth,
      profileHeaderWideMaxWidth:
          profileHeaderWideMaxWidth ?? this.profileHeaderWideMaxWidth,
    );
  }

  @override
  AxiSizing lerp(AxiSizing? other, double t) {
    if (other == null) return this;
    return t < 0.5 ? this : other;
  }
}

const AxiSizing axiSizing = AxiSizing(
  iconButtonSize: 40,
  iconButtonTapTarget: 48,
  iconButtonIconSize: 20,
  buttonHeightSm: 24,
  buttonHeightRegular: 40,
  buttonHeightLg: 48,
  menuItemHeight: 32,
  menuItemIconSize: 16,
  menuMinWidth: 0,
  menuMaxWidth: 320,
  accountMenuMaxWidth: 512,
  menuMaxHeight: 320,
  listButtonHeight: 48,
  listTileOneLineMinHeight: 56,
  listTileTwoLineMinHeight: 72,
  chatTileMinHeight: 60,
  chatMessageMaxWidth: 720,
  attachmentPreviewExtent: 72,
  attachmentGalleryTileMaxCrossAxisExtent: 224,
  attachmentGalleryTileAspectRatio: 1,
  appBarHeight: 56,
  appBarElevation: 0,
  appBarScrolledUnderElevation: 0,
  dialogMaxWidth: 640,
  toastMaxWidth: 512,
  dialogMaxHeightFraction: 0.9,
  composeWindowWidth: axiSpaceXxl * 4,
  composeWindowExpandedWidth: 720,
  composeWindowHeight: 576,
  composeWindowExpandedHeight: 640,
  composeWindowMinWidth: 360,
  composeWindowMinHeight: 260,
  composeWindowPadding: 12,
  composeWindowStackOffset: 20,
  mediaPreviewMaxScale: 4,
  inputSuffixButtonSize: 24,
  inputSuffixIconSize: 16,
  sheetDragHandleWidth: 32,
  sheetDragHandleHeight: 4,
  modalShadowBlur: 32,
  modalShadowOffsetY: 16,
  progressIndicatorSize: 16,
  progressIndicatorStrokeWidth: 2,
  progressIndicatorBarHeight: 8,
  statusDotIconSize: 11,
  statusDotPulseExtent: 20,
  statusIndicatorMinHeight: 24,
  navigationRailCollapsedWidth: 72,
  navigationRailExpandedWidth: 216,
  desktopPrimaryPaneMinWidth: 240,
  desktopListMaxWidth: 800,
  desktopPrimaryPaneMaxWidth: 480,
  desktopSecondaryPaneMinWidth: 360,
  desktopPaneResizeHandleWidth: 8,
  desktopPaneKeyboardResizeStep: 24,
  calendarZoomCompactHourHeight: 64,
  calendarZoomComfortHourHeight: 120,
  calendarZoomExpandedHourHeight: 184,
  calendarDayViewHourHeight: 192,
  calendarWeekHeaderHeight: 40,
  calendarMonthCellMinHeight: 120,
  calendarMonthOverviewBreakpoint: 640,
  calendarMonthActivitySize: 4,
  calendarSidebarMinWidth: 220,
  compactPaneEdgeSwipeWidth: 20,
  profileCompactMaxWidth: 500,
  profileWideSidebarMinWidth: 340,
  profileWideSidebarMaxWidth: 460,
  profileWideSettingsMinWidth: 300,
  profileHeaderCompactMaxWidth: 320,
  profileHeaderWideMaxWidth: 420,
);

const AxiSizing axiCompactSizing = AxiSizing(
  inputHeight: 40,
  iconButtonSize: 36,
  iconButtonTapTarget: 40,
  iconButtonIconSize: 16,
  buttonHeightSm: 24,
  buttonHeightRegular: 40,
  buttonHeightLg: 40,
  menuItemHeight: 32,
  menuItemIconSize: 16,
  menuMinWidth: 0,
  menuMaxWidth: 320,
  accountMenuMaxWidth: 512,
  menuMaxHeight: 320,
  listButtonHeight: 40,
  listTileOneLineMinHeight: 40,
  listTileTwoLineMinHeight: 52,
  chatTileMinHeight: 48,
  chatMessageMaxWidth: 720,
  attachmentPreviewExtent: 64,
  attachmentGalleryTileMaxCrossAxisExtent: 256,
  attachmentGalleryTileAspectRatio: 1,
  appBarHeight: 48,
  appBarElevation: 0,
  appBarScrolledUnderElevation: 0,
  dialogMaxWidth: 640,
  toastMaxWidth: 512,
  dialogMaxHeightFraction: 0.9,
  composeWindowWidth: axiSpaceXxl * 4,
  composeWindowExpandedWidth: 720,
  composeWindowHeight: 576,
  composeWindowExpandedHeight: 640,
  composeWindowMinWidth: 360,
  composeWindowMinHeight: 260,
  composeWindowPadding: 12,
  composeWindowStackOffset: 20,
  mediaPreviewMaxScale: 4,
  inputSuffixButtonSize: 24,
  inputSuffixIconSize: 16,
  sheetDragHandleWidth: 32,
  sheetDragHandleHeight: 4,
  modalShadowBlur: 32,
  modalShadowOffsetY: 16,
  progressIndicatorSize: 16,
  progressIndicatorStrokeWidth: 2,
  progressIndicatorBarHeight: 8,
  statusDotIconSize: 11,
  statusDotPulseExtent: 20,
  statusIndicatorMinHeight: 24,
  navigationRailCollapsedWidth: 56,
  navigationRailExpandedWidth: 216,
  desktopPrimaryPaneMinWidth: 240,
  desktopListMaxWidth: 800,
  desktopPrimaryPaneMaxWidth: 480,
  desktopSecondaryPaneMinWidth: 360,
  desktopPaneResizeHandleWidth: 8,
  desktopPaneKeyboardResizeStep: 24,
  calendarZoomCompactHourHeight: 52,
  calendarZoomComfortHourHeight: 96,
  calendarZoomExpandedHourHeight: 148,
  calendarDayViewHourHeight: 156,
  calendarWeekHeaderHeight: 32,
  calendarMonthCellMinHeight: 96,
  calendarMonthOverviewBreakpoint: 640,
  calendarMonthActivitySize: 4,
  calendarSidebarMinWidth: 192,
  compactPaneEdgeSwipeWidth: 20,
  profileCompactMaxWidth: 500,
  profileWideSidebarMinWidth: 240,
  profileWideSidebarMaxWidth: 280,
  profileWideSettingsMinWidth: 300,
  profileHeaderCompactMaxWidth: 320,
  profileHeaderWideMaxWidth: 420,
);
