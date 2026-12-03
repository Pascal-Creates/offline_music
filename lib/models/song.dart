class Song {
  String title;
  Duration duration;
  String filePath;
  String fileHash;
  int? id;

  String? coverPath;

  int? coverColor;

  Song({
    required this.title,
    required this.duration,
    required this.filePath,
    required this.fileHash,
    this.id,

    this.coverPath,

    this.coverColor,
  });

  factory Song.fromMap(Map<String, Object?> map) {
    return Song(
      id: map['id'] as int,
      title: map['title'] as String,
      duration: Duration(milliseconds: map['duration'] as int),
      filePath: map['filePath'] as String,
      fileHash: map['fileHash'] as String,
      coverPath: map['coverPath'] as String?,
      coverColor: map['coverColor'] as int?,
    );
  }
}
