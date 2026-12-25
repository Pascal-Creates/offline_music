import 'dart:io';

class FileSaveResult {
  final File file;
  final bool created;

  const FileSaveResult({required this.file, required this.created});
}
