// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:material_ui/material_ui.dart';

const baseAnimationDuration = Duration(milliseconds: 300);
const messageBubbleAnimationDuration = Duration(milliseconds: 620);
const authCompletionAnimationDuration = Duration(milliseconds: 300);
const authProgressRampDuration = Duration(seconds: 3);

class AxiMotion extends ThemeExtension<AxiMotion> {
  const AxiMotion({
    required this.buttonBounceScale,
    required this.buttonCompactBounceScale,
    required this.buttonPressDurationFactor,
    required this.buttonReleaseDurationFactor,
    required this.iconButtonBounceScale,
    required this.iconButtonCompactBounceScale,
    required this.iconButtonHoverScale,
    required this.iconButtonPressDurationFactor,
    required this.iconButtonReleaseDurationFactor,
    required this.tapBounceScale,
    required this.tapHoverScale,
    required this.tapSplashAlpha,
    required this.tapHoverAlpha,
    required this.tapFocusAlpha,
    required this.composerBannerSlideOffset,
    required this.composerBannerTransitionDuration,
    required this.composerBannerMinVisibilityDuration,
    required this.statusBannerSlideOffset,
    required this.statusBannerSuccessDuration,
    required this.longSnackBarDuration,
    required this.endpointBorderShineDuration,
    required this.endpointBorderShinePauseDuration,
    required this.shimmerDuration,
    required this.compactPaneSwipeScrimOpacityFactor,
    required this.statusPulseDuration,
    required this.statusPulsePauseDuration,
    required this.statusPulseHaloOpacity,
    required this.statusPulseMaxScale,
    required this.pageHorizontalSlideOffset,
    required this.pageVerticalSlideOffset,
    this.hiddenOpacity = 0,
    this.attachmentVignetteOpacity = 0.88,
    this.messageArrivalSlideOffset = const Offset(0.22, 0),
    this.shortSnackBarDuration = const Duration(seconds: 4),
  });

  final double buttonBounceScale;
  final double buttonCompactBounceScale;
  final double buttonPressDurationFactor;
  final double buttonReleaseDurationFactor;
  final double iconButtonBounceScale;
  final double iconButtonCompactBounceScale;
  final double iconButtonHoverScale;
  final double iconButtonPressDurationFactor;
  final double iconButtonReleaseDurationFactor;
  final double tapBounceScale;
  final double tapHoverScale;
  final double tapSplashAlpha;
  final double tapHoverAlpha;
  final double tapFocusAlpha;
  final Offset messageArrivalSlideOffset;
  final Offset composerBannerSlideOffset;
  final Duration composerBannerTransitionDuration;
  final Duration composerBannerMinVisibilityDuration;
  final Offset statusBannerSlideOffset;
  final Duration statusBannerSuccessDuration;
  final Duration shortSnackBarDuration;
  final Duration longSnackBarDuration;
  final Duration endpointBorderShineDuration;
  final Duration endpointBorderShinePauseDuration;
  final Duration shimmerDuration;
  final double compactPaneSwipeScrimOpacityFactor;
  final Duration statusPulseDuration;
  final Duration statusPulsePauseDuration;
  final double statusPulseHaloOpacity;
  final double attachmentVignetteOpacity;
  final double hiddenOpacity;
  final double statusPulseMaxScale;
  final Offset pageHorizontalSlideOffset;
  final Offset pageVerticalSlideOffset;

  @override
  AxiMotion copyWith({
    double? buttonBounceScale,
    double? buttonCompactBounceScale,
    double? buttonPressDurationFactor,
    double? buttonReleaseDurationFactor,
    double? iconButtonBounceScale,
    double? iconButtonCompactBounceScale,
    double? iconButtonHoverScale,
    double? iconButtonPressDurationFactor,
    double? iconButtonReleaseDurationFactor,
    double? tapBounceScale,
    double? tapHoverScale,
    double? tapSplashAlpha,
    double? tapHoverAlpha,
    double? tapFocusAlpha,
    Offset? messageArrivalSlideOffset,
    Offset? composerBannerSlideOffset,
    Duration? composerBannerTransitionDuration,
    Duration? composerBannerMinVisibilityDuration,
    Offset? statusBannerSlideOffset,
    Duration? statusBannerSuccessDuration,
    Duration? shortSnackBarDuration,
    Duration? longSnackBarDuration,
    Duration? endpointBorderShineDuration,
    Duration? endpointBorderShinePauseDuration,
    Duration? shimmerDuration,
    double? compactPaneSwipeScrimOpacityFactor,
    Duration? statusPulseDuration,
    Duration? statusPulsePauseDuration,
    double? statusPulseHaloOpacity,
    double? attachmentVignetteOpacity,
    double? hiddenOpacity,
    double? statusPulseMaxScale,
    Offset? pageHorizontalSlideOffset,
    Offset? pageVerticalSlideOffset,
  }) {
    return AxiMotion(
      buttonBounceScale: buttonBounceScale ?? this.buttonBounceScale,
      buttonCompactBounceScale:
          buttonCompactBounceScale ?? this.buttonCompactBounceScale,
      buttonPressDurationFactor:
          buttonPressDurationFactor ?? this.buttonPressDurationFactor,
      buttonReleaseDurationFactor:
          buttonReleaseDurationFactor ?? this.buttonReleaseDurationFactor,
      iconButtonBounceScale:
          iconButtonBounceScale ?? this.iconButtonBounceScale,
      iconButtonCompactBounceScale:
          iconButtonCompactBounceScale ?? this.iconButtonCompactBounceScale,
      iconButtonHoverScale: iconButtonHoverScale ?? this.iconButtonHoverScale,
      iconButtonPressDurationFactor:
          iconButtonPressDurationFactor ?? this.iconButtonPressDurationFactor,
      iconButtonReleaseDurationFactor:
          iconButtonReleaseDurationFactor ??
          this.iconButtonReleaseDurationFactor,
      tapBounceScale: tapBounceScale ?? this.tapBounceScale,
      tapHoverScale: tapHoverScale ?? this.tapHoverScale,
      tapSplashAlpha: tapSplashAlpha ?? this.tapSplashAlpha,
      tapHoverAlpha: tapHoverAlpha ?? this.tapHoverAlpha,
      tapFocusAlpha: tapFocusAlpha ?? this.tapFocusAlpha,
      messageArrivalSlideOffset:
          messageArrivalSlideOffset ?? this.messageArrivalSlideOffset,
      composerBannerSlideOffset:
          composerBannerSlideOffset ?? this.composerBannerSlideOffset,
      composerBannerTransitionDuration:
          composerBannerTransitionDuration ??
          this.composerBannerTransitionDuration,
      composerBannerMinVisibilityDuration:
          composerBannerMinVisibilityDuration ??
          this.composerBannerMinVisibilityDuration,
      statusBannerSlideOffset:
          statusBannerSlideOffset ?? this.statusBannerSlideOffset,
      statusBannerSuccessDuration:
          statusBannerSuccessDuration ?? this.statusBannerSuccessDuration,
      shortSnackBarDuration:
          shortSnackBarDuration ?? this.shortSnackBarDuration,
      longSnackBarDuration: longSnackBarDuration ?? this.longSnackBarDuration,
      endpointBorderShineDuration:
          endpointBorderShineDuration ?? this.endpointBorderShineDuration,
      endpointBorderShinePauseDuration:
          endpointBorderShinePauseDuration ??
          this.endpointBorderShinePauseDuration,
      shimmerDuration: shimmerDuration ?? this.shimmerDuration,
      compactPaneSwipeScrimOpacityFactor:
          compactPaneSwipeScrimOpacityFactor ??
          this.compactPaneSwipeScrimOpacityFactor,
      statusPulseDuration: statusPulseDuration ?? this.statusPulseDuration,
      statusPulsePauseDuration:
          statusPulsePauseDuration ?? this.statusPulsePauseDuration,
      statusPulseHaloOpacity:
          statusPulseHaloOpacity ?? this.statusPulseHaloOpacity,
      attachmentVignetteOpacity:
          attachmentVignetteOpacity ?? this.attachmentVignetteOpacity,
      hiddenOpacity: hiddenOpacity ?? this.hiddenOpacity,
      statusPulseMaxScale: statusPulseMaxScale ?? this.statusPulseMaxScale,
      pageHorizontalSlideOffset:
          pageHorizontalSlideOffset ?? this.pageHorizontalSlideOffset,
      pageVerticalSlideOffset:
          pageVerticalSlideOffset ?? this.pageVerticalSlideOffset,
    );
  }

  @override
  AxiMotion lerp(AxiMotion? other, double t) {
    if (other == null) return this;
    return t < 0.5 ? this : other;
  }
}

const AxiMotion axiMotion = AxiMotion(
  buttonBounceScale: 0.95,
  buttonCompactBounceScale: 0.93,
  buttonPressDurationFactor: 4 / 15,
  buttonReleaseDurationFactor: 3 / 5,
  iconButtonBounceScale: 0.9,
  iconButtonCompactBounceScale: 0.86,
  iconButtonHoverScale: 0.97,
  iconButtonPressDurationFactor: 4 / 15,
  iconButtonReleaseDurationFactor: 3 / 5,
  tapBounceScale: 0.96,
  tapHoverScale: 0.985,
  tapSplashAlpha: 0.18,
  tapHoverAlpha: 0.08,
  tapFocusAlpha: 0.32,
  composerBannerSlideOffset: Offset(0.0, 0.22),
  composerBannerTransitionDuration: Duration(milliseconds: 280),
  composerBannerMinVisibilityDuration: Duration(milliseconds: 500),
  statusBannerSlideOffset: Offset(0.0, -(1 / 12)),
  statusBannerSuccessDuration: Duration(milliseconds: 900),
  longSnackBarDuration: Duration(seconds: 8),
  endpointBorderShineDuration: Duration(milliseconds: 1800),
  endpointBorderShinePauseDuration: Duration(seconds: 5),
  shimmerDuration: Duration(milliseconds: 1200),
  compactPaneSwipeScrimOpacityFactor: 0.15,
  statusPulseDuration: Duration(milliseconds: 800),
  statusPulsePauseDuration: Duration(milliseconds: 7200),
  statusPulseHaloOpacity: 0.64,
  statusPulseMaxScale: 1.7,
  pageHorizontalSlideOffset: Offset(1, 0),
  pageVerticalSlideOffset: Offset(0, 1),
);

final AxiMotion axiDesktopMotion = axiMotion.copyWith(
  buttonBounceScale: 0.98,
  buttonCompactBounceScale: 0.98,
  iconButtonBounceScale: 0.97,
  iconButtonCompactBounceScale: 0.97,
  iconButtonHoverScale: 0.995,
  tapBounceScale: 0.98,
  tapHoverScale: 0.995,
);
