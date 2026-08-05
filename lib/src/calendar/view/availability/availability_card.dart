// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'package:axichat/src/app.dart';
import 'package:axichat/src/calendar/models/calendar_availability_message.dart';
import 'package:axichat/src/calendar/task/time_formatter.dart';
import 'package:axichat/src/common/ui/ui.dart';
import 'package:axichat/src/localization/app_localizations.dart';
import 'package:axichat/src/localization/localization_extensions.dart';
import 'package:flutter/material.dart';

const double _availabilityCardRadius = 18.0;
const double _availabilityAccentWidth = 4.0;
const double _availabilityAccentRadius = 14.0;
const double _availabilityContentSpacing = 6.0;
const double _availabilitySectionSpacing = 8.0;
const int _availabilityRequestDescriptionMaxLines = 3;

const EdgeInsets _availabilityCardPadding = EdgeInsets.symmetric(
  horizontal: 12,
  vertical: 10,
);
const EdgeInsets _availabilityFooterPadding = EdgeInsets.only(top: 4);

const List<InlineSpan> _emptyInlineSpans = <InlineSpan>[];

class CalendarAvailabilityMessageCard extends StatelessWidget {
  const CalendarAvailabilityMessageCard({
    super.key,
    required this.message,
    this.footerDetails = _emptyInlineSpans,
    this.onOpen,
  });

  final CalendarAvailabilityMessage message;
  final List<InlineSpan> footerDetails;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final accentColor = _accentColorForMessage(context, message);
    final bool isShare = message.maybeMap(
      share: (_) => true,
      orElse: () => false,
    );
    final ShapeBorder cardShape = ContinuousRectangleBorder(
      borderRadius: BorderRadius.circular(_availabilityCardRadius),
      side: BorderSide(color: colors.border),
    );
    final Widget card = Ink(
      decoration: ShapeDecoration(color: colors.card, shape: cardShape),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _AvailabilityAccent(color: accentColor),
          Expanded(
            child: Padding(
              padding: _availabilityCardPadding,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: _availabilityContentSpacing,
                children: [
                  message.map(
                    share: (value) =>
                        _AvailabilityShareBody(share: value.share),
                    request: (value) =>
                        _AvailabilityRequestBody(request: value.request),
                    response: (value) =>
                        _AvailabilityResponseBody(response: value.response),
                  ),
                  if (footerDetails.isNotEmpty)
                    Padding(
                      padding: _availabilityFooterPadding,
                      child: ChatInlineDetails(details: footerDetails),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
    if (!isShare || onOpen == null) {
      return card;
    }
    return Material(
      color: Colors.transparent,
      child: InkWell(onTap: onOpen, customBorder: cardShape, child: card),
    );
  }
}

class _AvailabilityAccent extends StatelessWidget {
  const _AvailabilityAccent({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: _availabilityAccentWidth,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(_availabilityAccentRadius),
        ),
      ),
    );
  }
}

class _AvailabilityShareBody extends StatelessWidget {
  const _AvailabilityShareBody({required this.share});

  final CalendarAvailabilityShare share;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final overlay = share.overlay;
    final String rangeLabel = _formatRange(
      l10n,
      overlay.rangeStart.value,
      overlay.rangeEnd.value,
    );
    return _AvailabilityShareContent(rangeLabel: rangeLabel);
  }
}

class _AvailabilityShareContent extends StatelessWidget {
  const _AvailabilityShareContent({required this.rangeLabel});

  final String rangeLabel;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final textTheme = context.textTheme;
    final TextStyle helperStyle = textTheme.small.copyWith(
      color: context.colorScheme.mutedForeground,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: _availabilitySectionSpacing,
      children: [
        Text(
          l10n.calendarAvailabilityCardShareLabel,
          style: textTheme.large.copyWith(fontWeight: FontWeight.w600),
        ),
        Text(
          rangeLabel,
          style: textTheme.small.copyWith(
            color: context.colorScheme.mutedForeground,
          ),
        ),
        Text(l10n.calendarAvailabilityCardShareSubtitle, style: helperStyle),
      ],
    );
  }
}

class _AvailabilityRequestBody extends StatelessWidget {
  const _AvailabilityRequestBody({required this.request});

  final CalendarAvailabilityRequest request;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final textTheme = context.textTheme;
    final title = request.title?.trim();
    final description = request.description?.trim();
    final requestTitle = title?.isNotEmpty == true
        ? title!
        : l10n.calendarAvailabilityRequestTitleFallback;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: _availabilitySectionSpacing,
      children: [
        Text(
          l10n.calendarAvailabilityRequestFallback,
          style: textTheme.large.copyWith(fontWeight: FontWeight.w600),
        ),
        Text(
          requestTitle,
          style: textTheme.small.copyWith(
            color: context.colorScheme.foreground,
            fontWeight: FontWeight.w600,
          ),
        ),
        Text(
          _formatRange(l10n, request.start.value, request.end.value),
          style: textTheme.small.copyWith(
            color: context.colorScheme.mutedForeground,
          ),
        ),
        if (description?.isNotEmpty == true)
          Text(
            description!,
            style: textTheme.small.copyWith(
              color: context.colorScheme.mutedForeground,
            ),
            maxLines: _availabilityRequestDescriptionMaxLines,
            overflow: TextOverflow.ellipsis,
          ),
      ],
    );
  }
}

class _AvailabilityResponseBody extends StatelessWidget {
  const _AvailabilityResponseBody({required this.response});

  final CalendarAvailabilityResponse response;

  @override
  Widget build(BuildContext context) {
    final textTheme = context.textTheme;
    final l10n = context.l10n;
    final label = response.status.isAccepted
        ? l10n.calendarAvailabilityResponseAcceptedFallback
        : l10n.calendarAvailabilityResponseDeclinedFallback;
    final note = response.note?.trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: _availabilitySectionSpacing,
      children: [
        Text(
          label,
          style: textTheme.large.copyWith(fontWeight: FontWeight.w600),
        ),
        if (note?.isNotEmpty == true)
          Text(
            note!,
            style: textTheme.small.copyWith(
              color: context.colorScheme.mutedForeground,
            ),
          ),
      ],
    );
  }
}

Color _accentColorForMessage(
  BuildContext context,
  CalendarAvailabilityMessage message,
) {
  final colors = context.colorScheme;
  return message.map(
    share: (_) => colors.primary,
    request: (_) => colors.primary,
    response: (value) =>
        value.response.status.isAccepted ? colors.primary : colors.destructive,
  );
}

String _formatRange(AppLocalizations l10n, DateTime start, DateTime end) {
  final String startLabel = TimeFormatter.formatFriendlyDateTime(l10n, start);
  final String endLabel = TimeFormatter.formatFriendlyDateTime(l10n, end);
  if (startLabel == endLabel) {
    return startLabel;
  }
  return l10n.commonRangeLabel(startLabel, endLabel);
}
