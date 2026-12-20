// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

part of 'signup_avatar_cubit.dart';

class SignupAvatarState extends Equatable {
  const SignupAvatarState({
    required this.backgroundColor,
    this.avatar,
    this.carouselAvatar,
    this.carouselRunning = false,
    this.carouselStartedAt,
    this.processing = false,
    this.errorType,
    this.errorMaxKilobytes,
    this.backgroundLocked = false,
    this.lockedBackgroundColor,
  });

  static const Object _unset = Object();

  final EditableAvatar? avatar;
  final EditableAvatar? carouselAvatar;
  final bool carouselRunning;
  final DateTime? carouselStartedAt;
  final bool processing;
  final SignupAvatarErrorType? errorType;
  final int? errorMaxKilobytes;
  final Color backgroundColor;
  final bool backgroundLocked;
  final Color? lockedBackgroundColor;

  Uint8List? get displayedBytes => avatar?.bytes ?? carouselAvatar?.bytes;

  Uint8List? get previewBytes => carouselAvatar?.bytes ?? avatar?.bytes;

  bool get hasCarouselPreview => carouselAvatar != null;

  bool get hasUserSelectedAvatar => avatar != null;

  bool get canUseCarouselAvatar => !processing && carouselAvatar != null;

  bool get canShuffleBackground =>
      (carouselAvatar?.template ?? avatar?.template)?.canCustomizeBackground ??
      false;

  AvatarEditorMode get editorMode =>
      avatar?.editorMode ?? AvatarEditorMode.none;

  SignupAvatarState copyWith({
    Object? avatar = _unset,
    Object? carouselAvatar = _unset,
    bool? carouselRunning,
    Object? carouselStartedAt = _unset,
    bool? processing,
    SignupAvatarErrorType? errorType,
    int? errorMaxKilobytes,
    Color? backgroundColor,
    bool? backgroundLocked,
    Object? lockedBackgroundColor = _unset,
    bool clearError = false,
  }) {
    return SignupAvatarState(
      backgroundColor: backgroundColor ?? this.backgroundColor,
      avatar: identical(avatar, _unset)
          ? this.avatar
          : avatar as EditableAvatar?,
      carouselAvatar: identical(carouselAvatar, _unset)
          ? this.carouselAvatar
          : carouselAvatar as EditableAvatar?,
      carouselRunning: carouselRunning ?? this.carouselRunning,
      carouselStartedAt: identical(carouselStartedAt, _unset)
          ? this.carouselStartedAt
          : carouselStartedAt as DateTime?,
      processing: processing ?? this.processing,
      errorType: clearError ? null : errorType ?? this.errorType,
      errorMaxKilobytes: clearError
          ? null
          : errorMaxKilobytes ?? this.errorMaxKilobytes,
      backgroundLocked: backgroundLocked ?? this.backgroundLocked,
      lockedBackgroundColor: identical(lockedBackgroundColor, _unset)
          ? this.lockedBackgroundColor
          : lockedBackgroundColor as Color?,
    );
  }

  @override
  List<Object?> get props => [
    avatar,
    carouselAvatar,
    carouselRunning,
    carouselStartedAt,
    processing,
    errorType,
    errorMaxKilobytes,
    backgroundColor,
    backgroundLocked,
    lockedBackgroundColor,
  ];
}
