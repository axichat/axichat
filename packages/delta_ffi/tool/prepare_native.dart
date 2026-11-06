import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

Future<void> main(List<String> arguments) async {
  await prepareNative(Directory.fromUri(Platform.script.resolve('../')),
      checkOnly: arguments.contains('--check'));
}

Future<List<File>> nativePreparationInputs(Directory package) async {
  final files = <File>[
    File('${package.path}/rust/Cargo.toml'),
    File('${package.path}/rust/Cargo.lock'),
    File('${package.path}/rust/build.rs'),
    File('${package.path}/tool/prepare_native.dart'),
  ];
  final patches = Directory('${package.path}/rust/patches');
  await for (final entry in patches.list()) {
    if (entry is File) files.add(entry);
  }
  files.sort((left, right) => left.path.compareTo(right.path));
  return files;
}

Future<void> prepareNative(Directory package, {bool checkOnly = false}) async {
  package =
      Directory(package.absolute.path.replaceFirst(RegExp(r'[\\/]+$'), ''));
  final manifest = await File('${package.path}/rust/Cargo.toml').readAsString();
  final revisions = RegExp(r'rev\s*=\s*"([0-9a-f]{40})"')
      .allMatches(manifest)
      .map((match) => match.group(1)!)
      .toSet();
  if (revisions.length != 1) {
    throw StateError('Native source revision is ambiguous.');
  }
  final revision = revisions.single;
  final inputs = await nativePreparationInputs(package);
  final bytes = <int>[...utf8.encode(revision)];
  for (final file in inputs) {
    bytes.addAll(utf8.encode(file.path
        .substring(package.path.length)
        .replaceAll(Platform.pathSeparator, '/')));
    bytes.addAll(await file.readAsBytes());
  }
  final fingerprint = sha256.convert(bytes).toString();
  final source = Directory('${package.path}/rust/.prepared/deltachat');
  final marker = File('${source.path}/.axichat-prepared');
  if (marker.existsSync() && await marker.readAsString() == fingerprint) {
    await _verifyPatches(package, source, inputs);
    return;
  }
  if (checkOnly) {
    throw StateError(
        'Native sources are missing or stale. Run dart packages/delta_ffi/tool/prepare_native.dart.');
  }
  final cargoHome = Platform.environment['CARGO_HOME'];
  final userDirectory =
      Platform.environment[Platform.isWindows ? 'USERPROFILE' : 'HOME'];
  if ((cargoHome == null || cargoHome.isEmpty) && userDirectory == null) {
    throw StateError('Cargo home is unavailable.');
  }
  final databases = Directory(
      '${cargoHome == null || cargoHome.isEmpty ? '$userDirectory/.cargo' : cargoHome}/git/db');
  Directory? repository;
  if (databases.existsSync()) {
    await for (final entry in databases.list()) {
      if (entry is! Directory ||
          !entry.path
              .split(Platform.pathSeparator)
              .last
              .startsWith('deltachat-core-rust-')) {
        continue;
      }
      final result = await Process.run('git',
          ['--git-dir', entry.path, 'cat-file', '-e', '$revision^{commit}']);
      if (result.exitCode == 0) {
        repository = entry;
        break;
      }
    }
  }
  if (repository == null) {
    final cache = Directory('${package.path}/rust/.prepared/source.git');
    await cache.create(recursive: true);
    await _run('git', ['init', '--bare', cache.path]);
    await _run('git', [
      '--git-dir',
      cache.path,
      'fetch',
      '--depth=1',
      'https://gitlab.com/axichat/deltachat-core-rust.git',
      revision
    ]);
    repository = cache;
  }
  if (source.existsSync()) {
    if (!marker.existsSync()) {
      throw StateError('Unrecognized generated native source directory.');
    }
    await source.delete(recursive: true);
  }
  await source.create(recursive: true);
  await marker.writeAsString('preparing', flush: true);
  final archive = await Process.start(
      'git', ['--git-dir', repository.path, 'archive', revision]);
  final extract = await Process.start('tar', ['-xf', '-', '-C', source.path]);
  final archiveErrors = archive.stderr.transform(utf8.decoder).join();
  final extractErrors = extract.stderr.transform(utf8.decoder).join();
  final output = extract.stdout.drain<void>();
  await archive.stdout.pipe(extract.stdin);
  if (await archive.exitCode != 0 || await extract.exitCode != 0) {
    throw StateError(
        'Cannot prepare native source: ${await archiveErrors} ${await extractErrors}');
  }
  await output;
  for (final patch in inputs.where((file) => file.path.endsWith('.patch'))) {
    await _run(
        'git',
        [
          'apply',
          '--unsafe-paths',
          '--directory=${source.path}',
          patch.absolute.path
        ],
        workingDirectory: package.parent.parent.path);
  }
  await _verifyPatches(package, source, inputs);
  final ffiManifest =
      await File('${source.path}/deltachat-ffi/Cargo.toml').readAsString();
  if (!ffiManifest.contains('"rlib"')) {
    throw StateError('Pinned Delta FFI must expose its Rust library.');
  }
  await marker.writeAsString(fingerprint, flush: true);
}

Future<void> _verifyPatches(
    Directory package, Directory source, List<File> inputs) async {
  if (!File('${source.path}/src/authentication.rs').existsSync()) {
    throw StateError('Native authentication patch was not applied.');
  }
  for (final patch in inputs.where((file) => file.path.endsWith('.patch'))) {
    await _run(
        'git',
        [
          'apply',
          '--reverse',
          '--check',
          '--unsafe-paths',
          '--directory=${source.path}',
          patch.absolute.path
        ],
        workingDirectory: package.parent.parent.path);
  }
}

Future<void> _run(String executable, List<String> arguments,
    {String? workingDirectory}) async {
  final result = await Process.run(executable, arguments,
      workingDirectory: workingDirectory);
  if (result.exitCode != 0) {
    throw ProcessException(executable, arguments,
        '${result.stdout}\n${result.stderr}', result.exitCode);
  }
}
