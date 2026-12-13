abstract class SearchException implements Exception {
  const SearchException(this.message);

  final String message;

  @override
  String toString() => message;
}

class SearchNetworkException extends SearchException {
  const SearchNetworkException()
    : super('No internet connection. Please check your connection.');
}

class SearchTimeoutException extends SearchException {
  const SearchTimeoutException()
    : super('The request timed out. Please try again.');
}

class YouTubeApiException extends SearchException {
  const YouTubeApiException(super.message, {this.statusCode});

  final int? statusCode;
}

class SearchParsingException extends SearchException {
  const SearchParsingException() : super('The server returned invalid data.');
}
