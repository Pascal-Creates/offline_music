class ImportSummary {
  final int imported;
  final int skipped;
  final int failed;

  const ImportSummary({
    required this.imported,
    required this.skipped,
    required this.failed,
  });
}
