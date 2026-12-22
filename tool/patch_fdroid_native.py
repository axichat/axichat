"""Configure the isolated F-Droid checkout to use source-built Android libraries."""

import os
import sys
from pathlib import Path


def main():
    archive_dir = Path(sys.argv[1]).resolve(strict=True)
    cache = Path(os.environ["PUB_CACHE"]).resolve(strict=True)
    if cache != Path.cwd() / ".pub-cache" or not archive_dir.is_dir():
        raise SystemExit("Expected the project-local F-Droid cache and PDFium srclib.")

    pdfium = cache / "hosted/pub.dev/pdfium_dart-0.4.4"
    integrity = (pdfium / "lib/src/pdfium_archive_integrity.dart").read_text()
    if "const pdfiumRelease = 'chromium%2F8125';" not in integrity:
        raise SystemExit("Check the PDFium source revision against pdfium_dart.")

    hook = pdfium / "hook/build.dart"
    if not hook.resolve(strict=True).is_relative_to(cache):
        raise SystemExit("PDFium hook is outside the isolated cache.")
    dart = hook.read_text()
    dart = dart.replace("  if (await output.exists()) return;\n", "")
    start = dart.index("  final archiveUri = Uri.parse(")
    end = dart.index("  final archive = TarDecoder()", start)
    if "verifyPdfiumArchive(archiveName, response.bodyBytes);" not in dart[start:end]:
        raise SystemExit("Unexpected PDFium archive loader.")
    # The published digest covers a different, prebuilt archive. Only read
    # the local srclib output here. There is no network fallback.
    dart = (
        dart[:start]
        + f"  final archiveUri = Directory(r'{archive_dir}').uri.resolve(archiveName);\n"
        + "  final bytes = await File.fromUri(archiveUri).readAsBytes();\n"
        + dart[end:]
    ).replace("import '../lib/src/proxy_http_client.dart';\n", "")
    dart = dart.replace("GZipDecoder().decodeBytes(response.bodyBytes)", "GZipDecoder().decodeBytes(bytes)")
    if "response." in dart or "getPdfiumArchive" in dart or "'" in str(archive_dir):
        raise SystemExit("Unexpected PDFium hook or srclib path.")

    # Flutter reads native hook options during pub get. Refresh them before
    # applying any edits to the generated Flutter plugin list.
    pubspec = Path("pubspec.yaml")
    yaml = pubspec.read_text()
    source = "    sqlite3:\n      source: sqlcipher\n"
    if yaml.count(source) != 1:
        raise SystemExit("Expected sqlite3's SQLCipher hook configuration.")
    pubspec.write_text(yaml.replace(source, "    sqlite3:\n      source: system\n      name: sqlcipher\n"))
    hook.write_text(dart)


if __name__ == "__main__":
    main()
