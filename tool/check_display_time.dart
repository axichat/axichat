// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026-present Eliot Lew, Axichat Developers

import 'dart:io';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';

void main() {
  for (final file in Directory(
    'lib/src',
  ).listSync(recursive: true).whereType<File>()) {
    final path = file.path.replaceAll(Platform.pathSeparator, '/');
    if (!path.endsWith('.dart') ||
        !(path.contains('/view/') ||
            path.contains('/common/ui/') ||
            path.endsWith('/app.dart') ||
            path.endsWith('/chat_timeline_projection.dart'))) {
      continue;
    }
    final parsed = parseString(content: file.readAsStringSync(), path: path);
    parsed.unit.accept(
      _DisplayTimeVisitor((node) {
        final line = parsed.lineInfo.getLocation(node.offset).lineNumber;
        stderr.writeln(
          '$path:$line Project the instant through DisplayTimeZone before formatting or grouping it.',
        );
        exitCode = 1;
      }),
    );
  }
}

class _DisplayTimeVisitor extends RecursiveAstVisitor<void> {
  _DisplayTimeVisitor(this.report);

  final void Function(AstNode node) report;

  static const _formatters = {
    'format',
    'formatTime',
    'formatShortDate',
    'formatFullDate',
    'formatMediumDate',
    'formatShortMonthDay',
    'formatCompactDate',
    'formatFriendlyDateTime',
    'formatFriendlyDate',
    'fromDateTime',
    'dateOnly',
    'isSameDay',
  };

  bool _rawClock(Expression? value) {
    if (value is PostfixExpression) return _rawClock(value.operand);
    if (value is ParenthesizedExpression) return _rawClock(value.expression);
    if (value is MethodInvocation) {
      return value.target?.toSource() == 'DateTime' &&
          value.methodName.name == 'now';
    }
    final field = switch (value) {
      PrefixedIdentifier() => value.identifier.name,
      PropertyAccess() => value.propertyName.name,
      _ => null,
    };
    return const {
      'timestamp',
      'modifiedAt',
      'updatedAt',
      'publishedAt',
      'markedAt',
      'pinnedAt',
    }.contains(field);
  }

  @override
  void visitMethodInvocation(MethodInvocation node) {
    final name = node.methodName.name;
    if (name == 'toLocal' ||
        (_formatters.contains(name) &&
            node.argumentList.arguments.any(
              (arg) => _rawClock(arg.argumentExpression),
            ))) {
      report(node);
    }
    super.visitMethodInvocation(node);
  }

  @override
  void visitPropertyAccess(PropertyAccess node) {
    if (const {
          'year',
          'month',
          'day',
          'weekday',
          'hour',
          'minute',
        }.contains(node.propertyName.name) &&
        _rawClock(node.target)) {
      report(node);
    }
    super.visitPropertyAccess(node);
  }
}
