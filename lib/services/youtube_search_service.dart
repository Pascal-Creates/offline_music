import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/search_exception.dart';
import '../models/youtube_search_result.dart';

class YouTubeSearchService {
  YouTubeSearchService({http.Client? client})
    : _client = client ?? http.Client();

  final http.Client _client;

  static const String _apiKey = 'PLACEHOLDER';

  static const Duration _requestTimeout = Duration(seconds: 15);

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

    late final http.Response response;

    try {
      response = await _client.get(uri).timeout(_requestTimeout);
    } on TimeoutException {
      throw const SearchTimeoutException();
    } on http.ClientException {
      throw const SearchNetworkException();
    }

    if (response.statusCode != 200) {
      throw _handleApiError(response);
    }

    return _parseSearchResults(response.body);
  }

  YouTubeApiException _handleApiError(http.Response response) {
    final statusCode = response.statusCode;

    final message = switch (statusCode) {
      400 => 'Invalid search request.',
      401 => 'YouTube API authentication failed.',
      403 => 'YouTube API access denied or quota exceeded.',
      404 => 'YouTube API endpoint not found.',
      429 => 'Too many requests. Please try again later.',
      >= 500 => 'YouTube server error. Please try again later.',
      _ => 'YouTube API request failed.',
    };

    return YouTubeApiException(message, statusCode: statusCode);
  }

  List<YouTubeSearchResult> _parseSearchResults(String responseBody) {
    try {
      final decodedData = jsonDecode(responseBody);

      if (decodedData is! Map<String, dynamic>) {
        throw const FormatException('Invalid response structure.');
      }

      final items = decodedData['items'];

      if (items == null) {
        return [];
      }

      if (items is! List) {
        throw const FormatException('Invalid items structure.');
      }

      return items.map((item) {
        if (item is! Map<String, dynamic>) {
          throw const FormatException('Invalid video item.');
        }

        return YouTubeSearchResult.fromJson(item);
      }).toList();
    } on FormatException {
      throw const SearchParsingException();
    } on TypeError {
      throw const SearchParsingException();
    }
  }

  void dispose() {
    _client.close();
  }
}
