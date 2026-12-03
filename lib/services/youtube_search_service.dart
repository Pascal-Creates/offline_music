import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/youtube_search_result.dart';

class YouTubeSearchService {
  YouTubeSearchService({http.Client? client})
    : _client = client ?? http.Client();

  final http.Client _client;

  static const String _apiKey = 'PLACEHOLDER';

  Future<List<YouTubeSearchResult>> searchVideos(String query) async {
    final trimmedQuery = query.trim();

    if (trimmedQuery.isEmpty) {
      return [];
    }

    final uri = Uri.https('www.googleapis.com', '/youtube/v3/search', {
      'part': 'snippet',
      'type': 'video',
      'maxResults': '50',
      'q': trimmedQuery,
      'key': _apiKey,
    });

    final response = await _client.get(uri);

    if (response.statusCode != 200) {
      throw Exception(
        'YouTube API error: ${response.statusCode} '
        '${response.body}',
      );
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;

    final items = data['items'] as List<dynamic>? ?? [];

    return items
        .map(
          (item) => YouTubeSearchResult.fromJson(item as Map<String, dynamic>),
        )
        .toList();
  }

  void dispose() {
    _client.close();
  }
}
