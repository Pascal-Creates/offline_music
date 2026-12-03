import 'package:flutter/material.dart';
import 'package:offline_music/models/playlist.dart';
import 'package:offline_music/screens/playlist_screen.dart';
import 'package:offline_music/screens/all_songs_screen.dart';
import 'package:offline_music/services/data_service.dart';
import 'package:offline_music/widgets/mini_player.dart';

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key});

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  final DataService dataService = DataService();
  final TextEditingController playlistNameController = TextEditingController();

  List<Playlist> playlists = [];
  bool isLoading = true;

  @override
  void initState() {
    super.initState();
    loadPlaylists();
  }

  Future<void> loadPlaylists() async {
    try {
      final loadedPlaylists = await dataService.getPlaylists();

      if (!mounted) return;

      setState(() {
        playlists = loadedPlaylists;
        isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        isLoading = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Failed to load playlists.')),
      );
    }
  }

  void openPlaylist(Playlist playlist) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => PlaylistScreen(playlist: playlist),
      ),
    ).then((_) {
      loadPlaylists();
    });
  }

  Future<void> createPlaylist() async {
    playlistNameController.clear();

    final playlistName = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Create Playlist'),
          content: TextField(
            controller: playlistNameController,
            autofocus: true,
            decoration: const InputDecoration(
              hintText: 'Playlist name',
              border: OutlineInputBorder(),
            ),
            textCapitalization: TextCapitalization.sentences,
            onSubmitted: (value) {
              final name = value.trim();

              if (name.isNotEmpty) {
                Navigator.pop(dialogContext, name);
              }
            },
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () {
                final name = playlistNameController.text.trim();

                if (name.isNotEmpty) {
                  Navigator.pop(dialogContext, name);
                }
              },
              child: const Text('Create'),
            ),
          ],
        );
      },
    );

    if (!mounted || playlistName == null || playlistName.isEmpty) {
      return;
    }

    try {
      await dataService.createPlaylist(playlistName);

      if (!mounted) return;

      await loadPlaylists();

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Playlist "$playlistName" created.')),
      );
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Failed to create playlist.')),
      );
    }
  }

  @override
  void dispose() {
    playlistNameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Offline Music - Library',
          style: TextStyle(fontWeight: FontWeight.bold, letterSpacing: 0.3),
        ),
        centerTitle: true,
      ),
      bottomNavigationBar: const MiniPlayer(),
      body: isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: loadPlaylists,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16),
                children: [
                  Card(
                    child: ListTile(
                      leading: const CircleAvatar(
                        child: Icon(Icons.library_music),
                      ),
                      title: const Text('All Songs'),
                      subtitle: const Text('View all imported songs'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => const AllSongsScreen(),
                          ),
                        ).then((_) {
                          loadPlaylists();
                        });
                      },
                    ),
                  ),
                  const SizedBox(height: 24),
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Your Playlists',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Create Playlist',
                        onPressed: createPlaylist,
                        icon: const Icon(Icons.add),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (playlists.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 32),
                      child: Column(
                        children: [
                          Icon(Icons.queue_music, size: 56, color: Colors.grey),
                          SizedBox(height: 12),
                          Text(
                            'No playlists yet',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          SizedBox(height: 6),
                          Text(
                            'Create a playlist to organize your music.',
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    )
                  else
                    ...playlists.map(
                      (playlist) => Card(
                        child: ListTile(
                          leading: const CircleAvatar(
                            child: Icon(Icons.queue_music),
                          ),
                          title: Text(playlist.name),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => openPlaylist(playlist),
                        ),
                      ),
                    ),
                ],
              ),
            ),
    );
  }
}
