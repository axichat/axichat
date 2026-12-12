// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/common/ui/ui_design.dart';
import 'package:axichat/src/common/ui/ui.dart'
    show
        axiBorderRadius,
        axiBorders,
        axiSpacing,
        emojiFontFallback,
        inputSubtextInsets,
        interFontFallback,
        interFontFamily;
import 'package:axichat/src/settings/bloc/settings_cubit.dart' show ShadColor;
import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class ChatNeutrals {
  const ChatNeutrals({
    this.backgroundLight = const Color(0xFFFAFBFC),
    this.cardLight = const Color(0xFFFFFFFF),
    this.borderLight = const Color(0xFFE2E8F0),
    this.foregroundLight = const Color(0xFF1E293B),
    this.secondaryControlFgLight = const Color(0xFF526174),
    this.mutedFgLight = const Color(0xFF64748B),
    this.recvEdgeLight = const Color(0xFFE5E7EB),
    this.timestampLight = const Color(0xFF9CA3AF),
    this.scrollbarLight = const Color(0xFFCBD5E1),
    this.scrollbarHoverLight = const Color(0xFF94A3B8),
    this.backgroundDark = const Color(0xFF0B0B0B),
    this.cardDark = const Color(0xFF141414),
    this.borderDark = const Color(0xFF2A2A2A),
    this.foregroundDark = const Color(0xFFF5F5F5),
    this.secondaryControlFgDark = const Color(0xFF9B9B9B),
    this.mutedFgDark = const Color(0xFF9B9B9B),
    this.recvEdgeDark = const Color(0xFF3A3A3A),
    this.timestampDark = const Color(0xFF7B7B7B),
    this.scrollbarDark = const Color(0xFF3A3A3A),
    this.scrollbarHoverDark = const Color(0xFF4A4A4A),
  });

  final Color backgroundLight;
  final Color cardLight;
  final Color borderLight;
  final Color foregroundLight;
  final Color secondaryControlFgLight;
  final Color mutedFgLight;
  final Color recvEdgeLight;
  final Color timestampLight;
  final Color scrollbarLight;
  final Color scrollbarHoverLight;

  final Color backgroundDark;
  final Color cardDark;
  final Color borderDark;
  final Color foregroundDark;
  final Color secondaryControlFgDark;
  final Color mutedFgDark;
  final Color recvEdgeDark;
  final Color timestampDark;
  final Color scrollbarDark;
  final Color scrollbarHoverDark;
}

@immutable
class ChatThemeTokens extends ThemeExtension<ChatThemeTokens> {
  const ChatThemeTokens({
    required this.recvEdge,
    required this.timestamp,
    required this.scrollbar,
    required this.scrollbarHover,
    required this.mediaOverlay,
    required this.mediaForeground,
  });

  final Color recvEdge;
  final Color timestamp;
  final Color scrollbar;
  final Color scrollbarHover;
  final Color mediaOverlay;
  final Color mediaForeground;

  factory ChatThemeTokens.fromNeutrals(
    ChatNeutrals neutrals,
    Brightness brightness,
  ) {
    if (brightness == Brightness.light) {
      return ChatThemeTokens(
        recvEdge: neutrals.recvEdgeLight,
        timestamp: neutrals.timestampLight,
        scrollbar: neutrals.scrollbarLight,
        scrollbarHover: neutrals.scrollbarHoverLight,
        mediaOverlay: neutrals.cardDark,
        mediaForeground: neutrals.foregroundDark,
      );
    }
    return ChatThemeTokens(
      recvEdge: neutrals.recvEdgeDark,
      timestamp: neutrals.timestampDark,
      scrollbar: neutrals.scrollbarDark,
      scrollbarHover: neutrals.scrollbarHoverDark,
      mediaOverlay: neutrals.cardDark,
      mediaForeground: neutrals.foregroundDark,
    );
  }

  @override
  ChatThemeTokens copyWith({
    Color? recvEdge,
    Color? timestamp,
    Color? scrollbar,
    Color? scrollbarHover,
    Color? mediaOverlay,
    Color? mediaForeground,
  }) {
    return ChatThemeTokens(
      recvEdge: recvEdge ?? this.recvEdge,
      timestamp: timestamp ?? this.timestamp,
      scrollbar: scrollbar ?? this.scrollbar,
      scrollbarHover: scrollbarHover ?? this.scrollbarHover,
      mediaOverlay: mediaOverlay ?? this.mediaOverlay,
      mediaForeground: mediaForeground ?? this.mediaForeground,
    );
  }

  @override
  ChatThemeTokens lerp(ThemeExtension<ChatThemeTokens>? other, double t) {
    if (other is! ChatThemeTokens) return this;
    return ChatThemeTokens(
      recvEdge: Color.lerp(recvEdge, other.recvEdge, t) ?? recvEdge,
      timestamp: Color.lerp(timestamp, other.timestamp, t) ?? timestamp,
      scrollbar: Color.lerp(scrollbar, other.scrollbar, t) ?? scrollbar,
      scrollbarHover:
          Color.lerp(scrollbarHover, other.scrollbarHover, t) ?? scrollbarHover,
      mediaOverlay:
          Color.lerp(mediaOverlay, other.mediaOverlay, t) ?? mediaOverlay,
      mediaForeground:
          Color.lerp(mediaForeground, other.mediaForeground, t) ??
          mediaForeground,
    );
  }
}

class AppTheme {
  const AppTheme._();

  static const double _minimumTextContrast = 4.5;
  static const double _minimumControlContrast = 3;

  static ShadThemeData build({
    required ShadColor shadColor,
    required Brightness brightness,
    required TargetPlatform platform,
    ChatNeutrals neutrals = const ChatNeutrals(),
    UiDesignMode designMode = UiDesignMode.refined,
  }) {
    final bool useAppleSystemTypography =
        platform == TargetPlatform.macOS || platform == TargetPlatform.iOS;
    final baseScheme = ShadColorScheme.fromName(
      shadColor.name,
      brightness: brightness,
    );
    final neutralScheme = brightness == Brightness.light
        ? _lightScheme(baseScheme, neutrals)
        : _darkScheme(baseScheme, neutrals);
    final patchedScheme = neutralScheme.copyWith(
      custom: {
        ...neutralScheme.custom,
        'axi.info': ShadColorScheme.fromName(
          ShadColor.blue.name,
          brightness: brightness,
        ).primary,
      },
      primaryForeground: _primaryForeground(
        preferred: baseScheme.primaryForeground,
        fill: baseScheme.primary,
        surfaces: neutralScheme,
        base: baseScheme,
        neutrals: neutrals,
      ),
    );
    final baseTextTheme = ShadTextTheme();
    TextStyle inter(TextStyle style, Color color) {
      if (useAppleSystemTypography) {
        return style.copyWith(
          fontFamily: 'CupertinoSystemText',
          fontFamilyFallback: emojiFontFallback,
          color: color,
        );
      }
      return style.copyWith(
        fontFamily: interFontFamily,
        fontFamilyFallback: interFontFallback,
        color: color,
      );
    }

    TextStyle heading(TextStyle style, Color color) {
      if (useAppleSystemTypography) {
        return style.copyWith(
          fontFamily: 'CupertinoSystemDisplay',
          fontFamilyFallback: emojiFontFallback,
          color: color,
        );
      }
      return style.copyWith(
        fontFamily: interFontFamily,
        fontFamilyFallback: interFontFallback,
        color: color,
      );
    }

    final Color foreground = patchedScheme.foreground;
    final Color mutedForeground = patchedScheme.mutedForeground;
    TextStyle semantic(
      double size,
      double lineHeight,
      FontWeight weight,
      Color color,
    ) => inter(baseTextTheme.p, color).copyWith(
      fontSize: size,
      height: lineHeight / size,
      fontWeight: weight,
      letterSpacing: 0,
    );
    final mediaShadows = [Shadow(color: neutrals.cardDark, blurRadius: 2)];
    final textTheme = baseTextTheme.copyWith(
      h1Large: heading(baseTextTheme.h1Large, foreground),
      h1: heading(baseTextTheme.h1, foreground),
      h2: heading(baseTextTheme.h2, foreground),
      h3: heading(baseTextTheme.h3, foreground),
      h4: heading(baseTextTheme.h4, foreground),
      lead: inter(baseTextTheme.lead, foreground),
      large: inter(baseTextTheme.large, foreground),
      small: designMode.isRefined
          ? semantic(14, 20, FontWeight.w400, foreground)
          : inter(baseTextTheme.small, foreground),
      p: designMode.isRefined
          ? semantic(16, 24, FontWeight.w400, foreground)
          : inter(baseTextTheme.p, foreground),
      blockquote: inter(baseTextTheme.blockquote, foreground),
      table: inter(baseTextTheme.table, foreground),
      list: inter(baseTextTheme.list, foreground),
      muted: inter(baseTextTheme.muted, mutedForeground),
      custom: {
        'axi.authTitle': semantic(
          designMode.isRefined ? 24 : 28,
          designMode.isRefined ? 32 : 36,
          FontWeight.w600,
          foreground,
        ),
        'axi.pageTitle': semantic(20, 28, FontWeight.w600, foreground),
        'axi.sectionTitle': semantic(16, 24, FontWeight.w600, foreground),
        'axi.chatTitle': semantic(16, 24, FontWeight.w500, foreground),
        'axi.chatTitleUnread': semantic(16, 24, FontWeight.w600, foreground),
        'axi.chatPreviewSubject': semantic(14, 20, FontWeight.w500, foreground),
        'axi.body': semantic(16, 24, FontWeight.w400, foreground),
        'axi.compactBody': semantic(12, 16, FontWeight.w400, foreground),
        'axi.supporting': semantic(14, 20, FontWeight.w400, mutedForeground),
        'axi.secondaryControl': semantic(
          14,
          20,
          FontWeight.w400,
          brightness == Brightness.light
              ? neutrals.secondaryControlFgLight
              : neutrals.secondaryControlFgDark,
        ),
        'axi.fieldLabel': semantic(14, 20, FontWeight.w500, foreground),
        'axi.fieldLabelSecondary': semantic(
          14,
          20,
          FontWeight.w500,
          brightness == Brightness.light
              ? neutrals.secondaryControlFgLight
              : neutrals.secondaryControlFgDark,
        ),
        'axi.fieldInput': semantic(
          platform == TargetPlatform.android || platform == TargetPlatform.iOS
              ? 16
              : 14,
          platform == TargetPlatform.android || platform == TargetPlatform.iOS
              ? 24
              : 20,
          FontWeight.w400,
          foreground,
        ),
        'axi.buttonLabel': semantic(14, 20, FontWeight.w600, foreground),
        'axi.metadata': semantic(12, 16, FontWeight.w400, mutedForeground),
        'axi.attachmentTitle': semantic(
          14,
          20,
          FontWeight.w500,
          neutrals.foregroundDark,
        ).copyWith(shadows: mediaShadows),
        'axi.attachmentMetadata': semantic(
          12,
          16,
          FontWeight.w400,
          neutrals.foregroundDark,
        ).copyWith(shadows: mediaShadows),
        'axi.countBadge': semantic(12, 16, FontWeight.w600, foreground),
        'axi.accountLabel': semantic(14, 20, FontWeight.w400, foreground),
        'axi.menuLabel': semantic(
          platform == TargetPlatform.android || platform == TargetPlatform.iOS
              ? 16
              : 14,
          platform == TargetPlatform.android || platform == TargetPlatform.iOS
              ? 24
              : 20,
          FontWeight.w400,
          foreground,
        ),
        'axi.menuSectionLabel': semantic(
          12,
          16,
          FontWeight.w600,
          mutedForeground,
        ),
        'axi.toastBody': semantic(14, 20, FontWeight.w400, foreground),
        'axi.toastTitle': semantic(14, 20, FontWeight.w600, foreground),
        'axi.messageAnnotation': semantic(
          12,
          16,
          FontWeight.w400,
          mutedForeground,
        ).copyWith(fontStyle: FontStyle.italic),
        'axi.messageAnnotationOnAccent': semantic(
          12,
          16,
          FontWeight.w400,
          patchedScheme.primaryForeground,
        ).copyWith(fontStyle: FontStyle.italic),
        'axi.searchMatch': TextStyle(
          color: patchedScheme.secondaryForeground,
          backgroundColor: patchedScheme.secondary,
          fontWeight: FontWeight.w600,
        ),
        'axi.error': semantic(
          14,
          20,
          FontWeight.w400,
          patchedScheme.destructive,
        ),
        'axi.destructiveAction': semantic(
          14,
          20,
          FontWeight.w600,
          patchedScheme.destructive,
        ),
      },
    );

    final theme = ShadThemeData(
      brightness: brightness,
      colorScheme: patchedScheme,
      textTheme: textTheme,
      inputTheme: ShadInputTheme(
        style: designMode.isRefined
            ? textTheme.fieldInput
            : textTheme.muted.copyWith(color: foreground),
        placeholderStyle: designMode.isRefined
            ? textTheme.fieldInput.copyWith(color: mutedForeground)
            : textTheme.muted,
      ),
      ghostButtonTheme: ShadButtonTheme(
        foregroundColor: patchedScheme.foreground,
        hoverForegroundColor: patchedScheme.foreground,
        pressedForegroundColor: patchedScheme.foreground,
      ),
      linkButtonTheme: ShadButtonTheme(
        foregroundColor: patchedScheme.foreground,
        hoverForegroundColor: patchedScheme.foreground,
        pressedForegroundColor: patchedScheme.foreground,
      ),
      primaryDialogTheme: const ShadDialogTheme(
        actionsAxis: Axis.horizontal,
        expandActionsWhenTiny: false,
      ),
      alertDialogTheme: const ShadDialogTheme(
        actionsAxis: Axis.horizontal,
        expandActionsWhenTiny: false,
      ),
      decoration: ShadDecoration(
        errorStyle: designMode.isRefined ? textTheme.error : null,
        errorPadding: designMode.isRefined
            ? EdgeInsets.symmetric(vertical: axiSpacing.xs)
            : inputSubtextInsets,
        border: ShadBorder.fromBorderSide(
          ShadBorderSide(color: patchedScheme.border, width: axiBorders.width),
        ),
      ),
      radius: axiBorderRadius,
    );
    final primary = theme.primaryButtonTheme;
    final hoverFill = primary.hoverBackgroundColor ?? patchedScheme.primary;
    final pressedFill = primary.pressedBackgroundColor ?? hoverFill;
    final labelColor = patchedScheme.primaryForeground;

    bool keepsLabelReadable(Color fill) =>
        _primaryForeground(
          preferred: labelColor,
          fill: fill,
          surfaces: patchedScheme,
          base: baseScheme,
          neutrals: neutrals,
        ) ==
        labelColor;

    Color interactionFill(Color fill) {
      if (keepsLabelReadable(fill)) return fill;
      final tinted = Color.alphaBlend(fill, patchedScheme.foreground);
      return keepsLabelReadable(tinted) ? tinted : patchedScheme.primary;
    }

    return theme.copyWith(
      primaryButtonTheme: primary.copyWith(
        hoverBackgroundColor: interactionFill(hoverFill),
        pressedBackgroundColor: interactionFill(pressedFill),
        hoverForegroundColor: labelColor,
        pressedForegroundColor: labelColor,
      ),
    );
  }

  static Color _primaryForeground({
    required Color preferred,
    required Color fill,
    required ShadColorScheme surfaces,
    required ShadColorScheme base,
    required ChatNeutrals neutrals,
  }) => _foregroundForFill(
    preferred: preferred,
    fill: fill,
    surfaces: surfaces,
    minimum: _minimumTextContrast,
    alternatives: [
      base.foreground,
      base.background,
      neutrals.cardLight,
      neutrals.backgroundDark,
    ],
  );

  static Color focusIndicatorColor({
    required Color preferred,
    required Color fill,
    required ShadColorScheme surfaces,
  }) => _foregroundForFill(
    preferred: preferred,
    fill: fill,
    surfaces: surfaces,
    minimum: _minimumControlContrast,
    alternatives: [
      surfaces.ring,
      surfaces.foreground,
      surfaces.primaryForeground,
      surfaces.background,
    ],
  );

  static Color _foregroundForFill({
    required Color preferred,
    required Color fill,
    required ShadColorScheme surfaces,
    required double minimum,
    required Iterable<Color> alternatives,
  }) {
    double minimumContrast(Color foreground) {
      var minimum = double.infinity;
      for (final surface in [
        surfaces.background,
        surfaces.card,
        surfaces.popover,
      ]) {
        final background = Color.alphaBlend(fill, surface);
        final foregroundLuminance = Color.alphaBlend(
          foreground,
          background,
        ).computeLuminance();
        final backgroundLuminance = background.computeLuminance();
        final contrast = foregroundLuminance > backgroundLuminance
            ? (foregroundLuminance + 0.05) / (backgroundLuminance + 0.05)
            : (backgroundLuminance + 0.05) / (foregroundLuminance + 0.05);
        if (contrast < minimum) minimum = contrast;
      }
      return minimum;
    }

    var foreground = preferred;
    var contrast = minimumContrast(foreground);
    if (contrast >= minimum) return foreground;
    for (final candidate in alternatives) {
      final candidateContrast = minimumContrast(candidate);
      if (candidateContrast > contrast) {
        foreground = candidate;
        contrast = candidateContrast;
      }
    }
    return foreground;
  }

  static ChatThemeTokens tokens({
    required Brightness brightness,
    ChatNeutrals neutrals = const ChatNeutrals(),
  }) {
    return ChatThemeTokens.fromNeutrals(neutrals, brightness);
  }

  static ShadColorScheme _lightScheme(
    ShadColorScheme base,
    ChatNeutrals neutrals,
  ) {
    return base.copyWith(
      background: neutrals.backgroundLight,
      card: neutrals.cardLight,
      popover: neutrals.cardLight,
      border: neutrals.borderLight,
      foreground: neutrals.foregroundLight,
      mutedForeground: neutrals.mutedFgLight,
      ring: neutrals.foregroundLight,
    );
  }

  static ShadColorScheme _darkScheme(
    ShadColorScheme base,
    ChatNeutrals neutrals,
  ) {
    return base.copyWith(
      background: neutrals.backgroundDark,
      card: neutrals.cardDark,
      popover: neutrals.cardDark,
      border: neutrals.borderDark,
      foreground: neutrals.foregroundDark,
      mutedForeground: neutrals.mutedFgDark,
      ring: neutrals.foregroundDark,
    );
  }
}
