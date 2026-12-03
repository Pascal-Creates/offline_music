enum ImportStatus { imported, unsupportedFormat, alreadyExists }

class ImportResult {
  final ImportStatus status;

  const ImportResult(this.status);

  bool get isSuccess => status == ImportStatus.imported;
}
