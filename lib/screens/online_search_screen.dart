import 'package:flutter/material.dart';
import 'package:offline_music/models/youtube_search_result.dart';
import 'package:offline_music/services/youtube_search_service.dart';
import 'package:offline_music/widgets/mini_player.dart';

class OnlineSearchScreen extends StatefulWidget {
  const OnlineSearchScreen({super.key});

  @override
  State<OnlineSearchScreen> createState() => _OnlineSearchScreenState();
}

class _OnlineSearchScreenState extends State<OnlineSearchScreen> {
  final TextEditingController _searchController = TextEditingController();
  final YouTubeSearchService _searchService = YouTubeSearchService();

  List<YouTubeSearchResult> _results = [];

  bool _isLoading = false;
  bool _hasSearched = false;

  String? _errorMessage;

  Future<void> _search() async {
    final query = _searchController.text.trim();

    if (query.isEmpty || _isLoading) return;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _results = [];
      _hasSearched = true;
    });

    try {
      final results = await _searchService.searchVideos(query);

      if (!mounted) return;

      setState(() {
        _results = results;
      });
    } catch (error, stackTrace) {
      debugPrint('Search error: $error');
      debugPrintStack(stackTrace: stackTrace);

      if (!mounted) return;

      setState(() {
        _errorMessage = 'Search failed. Please try again.';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  void _showSongDetails(YouTubeSearchResult result) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Song details'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (result.thumbnailUrl != null)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.network(
                      result.thumbnailUrl!,
                      width: double.infinity,
                      height: 180,
                      fit: BoxFit.cover,
                      errorBuilder: _buildDialogImageError,
                    ),
                  ),

                const SizedBox(height: 16),

                Text(
                  result.title,
                  style: Theme.of(context).textTheme.titleMedium,
                ),

                const SizedBox(height: 8),

                Text(
                  'Channel: ${result.channelTitle}',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),

                const SizedBox(height: 12),

                Text(
                  'Video ID: ${result.videoId}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),

                const SizedBox(height: 16),

                const Text(
                  'The download option will be available '
                  'once the authorized download source is configured.',
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Close'),
            ),
            FilledButton.icon(
              onPressed: null,
              icon: const Icon(Icons.download),
              label: const Text('Download'),
            ),
          ],
        );
      },
    );
  }

  Widget _buildDialogImageError(
    BuildContext context,
    Object error,
    StackTrace? stackTrace,
  ) {
    return const SizedBox(
      height: 100,
      child: Center(child: Icon(Icons.music_note, size: 48)),
    );
  }

  Widget _buildSearchContent() {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_errorMessage != null) {
      return _buildErrorState();
    }

    if (_results.isEmpty) {
      return _buildEmptyState();
    }

    return _buildResultsList();
  }

  Widget _buildErrorState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.error_outline, size: 48, color: Colors.redAccent),
          const SizedBox(height: 12),
          Text(_errorMessage!, textAlign: TextAlign.center),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: _isLoading ? null : _search,
            icon: const Icon(Icons.refresh),
            label: const Text('Try again'),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Text(
        _hasSearched ? 'No results found.' : 'Search for your favorite music.',
        textAlign: TextAlign.center,
      ),
    );
  }

  Widget _buildResultsList() {
    return ListView.separated(
      itemCount: _results.length,
      separatorBuilder: (context, index) {
        return const Divider(height: 20);
      },
      itemBuilder: (context, index) {
        final result = _results[index];

        return ListTile(
          contentPadding: EdgeInsets.zero,
          leading: SizedBox(
            width: 100,
            height: 60,
            child: result.thumbnailUrl != null
                ? Image.network(
                    result.thumbnailUrl!,
                    fit: BoxFit.cover,
                    errorBuilder: _buildListImageError,
                  )
                : const Icon(Icons.music_note),
          ),
          title: Text(
            result.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          subtitle: Text(
            result.channelTitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          trailing: const Icon(Icons.add_circle_outline),
          onTap: () => _showSongDetails(result),
        );
      },
    );
  }

  Widget _buildListImageError(
    BuildContext context,
    Object error,
    StackTrace? stackTrace,
  ) {
    return const Icon(Icons.music_note);
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchService.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Offline Music - Search',
          style: TextStyle(fontWeight: FontWeight.bold, letterSpacing: 0.3),
        ),
        centerTitle: true,
      ),
      bottomNavigationBar: const MiniPlayer(),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            TextField(
              controller: _searchController,
              textInputAction: TextInputAction.search,
              onSubmitted: (query) => _search(),
              decoration: InputDecoration(
                hintText: 'Song or artist...',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: IconButton(
                  icon: const Icon(Icons.arrow_forward),
                  onPressed: _isLoading ? null : _search,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Expanded(child: _buildSearchContent()),
          ],
        ),
      ),
    );
  }
}
