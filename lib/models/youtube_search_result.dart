class YouTubeSearchResult {
  final String videoId;
  final String title;
  final String channelTitle;
  final String? thumbnailUrl;

  const YouTubeSearchResult({
    required this.videoId,
    required this.title,
    required this.channelTitle,
    this.thumbnailUrl,
  });

  factory YouTubeSearchResult.fromJson(Map<String, dynamic> json) {
    final snippet = json['snippet'] as Map<String, dynamic>;

    final thumbnails = snippet['thumbnails'] as Map<String, dynamic>?;

    final thumbnail =
        thumbnails?['medium'] as Map<String, dynamic>? ??
        thumbnails?['default'] as Map<String, dynamic>?;

    return YouTubeSearchResult(
      videoId: json['id']['videoId'] as String,
      title: snippet['title'] as String,
      channelTitle: snippet['channelTitle'] as String,
      thumbnailUrl: thumbnail?['url'] as String?,
    );
  }
}
