// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:material_ui/material_ui.dart';

class AxiRadii extends ThemeExtension<AxiRadii> {
  const AxiRadii({
    required this.container,
    required this.containerSm,
    required this.squircle,
    required this.squircleSm,
    required this.button,
    required this.buttonSm,
    required this.avatarSquircleRadiusFraction,
    required this.pill,
    this.badge = 10,
  });

  final double container;
  final double containerSm;
  final double squircle;
  final double squircleSm;
  final double button;
  final double buttonSm;
  final double avatarSquircleRadiusFraction;
  final double pill;
  final double badge;

  @override
  AxiRadii copyWith({
    double? container,
    double? containerSm,
    double? squircle,
    double? squircleSm,
    double? button,
    double? buttonSm,
    double? avatarSquircleRadiusFraction,
    double? pill,
    double? badge,
  }) {
    return AxiRadii(
      container: container ?? this.container,
      containerSm: containerSm ?? this.containerSm,
      squircle: squircle ?? this.squircle,
      squircleSm: squircleSm ?? this.squircleSm,
      button: button ?? this.button,
      buttonSm: buttonSm ?? this.buttonSm,
      avatarSquircleRadiusFraction:
          avatarSquircleRadiusFraction ?? this.avatarSquircleRadiusFraction,
      pill: pill ?? this.pill,
      badge: badge ?? this.badge,
    );
  }

  @override
  AxiRadii lerp(AxiRadii? other, double t) {
    if (other == null) return this;
    return t < 0.5 ? this : other;
  }
}

const double axiContainerRadius = 8;
const double axiContainerRadiusSm = 4;
const double axiSquircleRadius = 12;
const double axiAvatarSquircleRadiusFraction = 0.30;
const BorderRadius axiBorderRadius = BorderRadius.all(
  Radius.circular(axiContainerRadius),
);

const AxiRadii axiRadii = AxiRadii(
  container: axiContainerRadius,
  containerSm: axiContainerRadiusSm,
  squircle: axiSquircleRadius,
  squircleSm: axiContainerRadius,
  button: axiSquircleRadius,
  buttonSm: axiContainerRadius,
  avatarSquircleRadiusFraction: axiAvatarSquircleRadiusFraction,
  pill: 1000,
);

final AxiRadii axiCompactRadii = axiRadii.copyWith(
  button: 6,
  buttonSm: axiContainerRadiusSm,
);
