// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2025-present Eliot Lew, Axichat Developers

import 'dart:io';

import 'package:analyzer/dart/analysis/analysis_context_collection.dart';
import 'package:analyzer/dart/analysis/results.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';

Future<void> main() async {
  final failures = <String>[];
  final roots = [
    'lib',
    'test',
    'integration_test',
  ].map(Directory.new).where((directory) => directory.existsSync()).toList();
  final contexts = AnalysisContextCollection(
    includedPaths: [for (final root in roots) root.absolute.path],
  );
  try {
    for (final root in roots) {
      final files = root
          .listSync(recursive: true)
          .whereType<File>()
          .where(
            (file) =>
                file.path.endsWith('.dart') &&
                !file.path.endsWith('.freezed.dart') &&
                !file.path.endsWith('.g.dart'),
          );
      for (final file in files) {
        final path = file.absolute.path;
        final session = contexts.contextFor(path).currentSession;
        final result = session.getParsedUnit(path);
        if (result is! ParsedUnitResult) {
          throw StateError('Could not parse ${file.path}');
        }
        failures.addAll(accessibilityContractIssues(result, path: file.path));
      }
    }
  } finally {
    await contexts.dispose();
  }
  if (failures.isNotEmpty) {
    stderr.writeln(failures.join('\n'));
    exitCode = 1;
    return;
  }
  stdout.writeln('Accessible control and menu identity contracts passed.');
}

List<String> accessibilityContractIssues(
  ParsedUnitResult result, {
  required String path,
}) {
  if (result.diagnostics.isNotEmpty) {
    throw ArgumentError(
      'Could not parse $path\n${result.diagnostics.join('\n')}',
    );
  }
  final visitor = _AccessibilityContractVisitor(
    path: path.replaceAll('\\', '/'),
    report: (node, message) =>
        '$path:${result.lineInfo.getLocation(node.offset).lineNumber}: $message',
  );
  result.unit.accept(visitor);
  return visitor.issues;
}

class _AccessibilityContractVisitor extends RecursiveAstVisitor<void> {
  _AccessibilityContractVisitor({required this.path, required this.report});

  final String path;
  final String Function(AstNode, String) report;
  final List<String> issues = [];

  static const _frameworkControls = <String>{
    'IconButton',
    'TextButton',
    'ElevatedButton',
    'OutlinedButton',
    'FilledButton',
    'FloatingActionButton',
    'ShadButton',
    'ShadIconButton',
    'ShadContextMenuItem',
    'AlertDialog',
    'SimpleDialog',
    'ShadDialog',
  };

  void _check(String type, ArgumentList arguments) {
    if (_frameworkControls.contains(type)) {
      if ((path.isEmpty || path.startsWith('lib/')) &&
          !path.startsWith('lib/src/common/ui/') &&
          !(type == 'ShadButton' &&
              path ==
                  'lib/src/accessibility/view/accessibility_action_menu.dart')) {
        issues.add(
          report(
            arguments,
            '$type must use the shared Axi control or surface in feature UI.',
          ),
        );
      }
      return;
    }
    final named = <String, Expression>{
      for (final argument in arguments.arguments.whereType<NamedArgument>())
        argument.name.lexeme: argument.argumentExpression,
    };
    if (type == 'AxiIconButton') {
      final label = named['semanticLabel'];
      if (label == null ||
          label is NullLiteral ||
          (label is SimpleStringLiteral && label.value.trim().isEmpty)) {
        issues.add(
          report(
            arguments,
            'AxiIconButton requires a nonempty accessible name.',
          ),
        );
      }
    }
    if (type == 'AxiMenuAction') {
      final key = named['key'];
      if (key == null || key is NullLiteral) {
        issues.add(
          report(
            arguments,
            'AxiMenuAction requires an explicit stable action key.',
          ),
        );
      } else {
        final localized = _LocalizationReferenceVisitor();
        key.accept(localized);
        if (localized.found) {
          issues.add(
            report(
              key,
              'An action key must not change with the display language.',
            ),
          );
        }
      }
    }
  }

  @override
  void visitInstanceCreationExpression(InstanceCreationExpression node) {
    final parts = node.constructorName.toSource().split('.');
    for (final type in [
      'AxiIconButton',
      'AxiMenuAction',
      ..._frameworkControls,
    ]) {
      if (parts.contains(type)) _check(type, node.argumentList);
    }
    super.visitInstanceCreationExpression(node);
  }

  @override
  void visitMethodInvocation(MethodInvocation node) {
    final parts = <String>[
      if (node.target is Identifier || node.target is PropertyAccess)
        ...node.target!.toSource().split('.'),
      node.methodName.name,
    ];
    for (final type in [
      'AxiIconButton',
      'AxiMenuAction',
      ..._frameworkControls,
    ]) {
      if (parts.contains(type) &&
          !(_frameworkControls.contains(type) &&
              node.methodName.name == 'styleFrom')) {
        _check(type, node.argumentList);
      }
    }
    super.visitMethodInvocation(node);
  }
}

class _LocalizationReferenceVisitor extends RecursiveAstVisitor<void> {
  bool found = false;

  @override
  void visitSimpleIdentifier(SimpleIdentifier node) {
    if (node.name == 'l10n' || node.name == '_l10n') found = true;
    super.visitSimpleIdentifier(node);
  }
}
