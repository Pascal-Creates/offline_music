import 'package:flutter/material.dart';
import 'package:offline_music/services/data_service.dart';
import 'package:offline_music/models/playlist.dart';
import 'package:offline_music/models/song.dart';
import 'package:offline_music/screens/player_screen.dart';
import 'package:offline_music/widgets/mini_player.dart';
import 'dart:io';

class PlaylistScreen extends StatefulWidget {
  final Playlist playlist;

  const PlaylistScreen({super.key, required this.playlist});

  @override
  State<PlaylistScreen> createState() => _PlaylistScreenState();
}

class _PlaylistScreenState extends State<PlaylistScreen> {
  final DataService dataService = DataService();

  List<Song> songs = [];
  bool isLoading = true;

  bool isEditing = false;
  List<Song> _originalSongs = [];

  @override
  void initState() {
    super.initState();
    loadSongs();
  }

  Future<void> loadSongs() async {
    final result = await dataService.getSongsFromPlaylist(widget.playlist.id!);

    if (!mounted) return;

    setState(() {
      songs = result;
      isLoading = false;
    });
  }

  void _onReorder(int oldIndex, int newIndex) {
    if (!isEditing || oldIndex == newIndex) return;

    if (newIndex > oldIndex) {
      newIndex--;
    }

    setState(() {
      final song = songs.removeAt(oldIndex);
      songs.insert(newIndex, song);
    });
  }

  void _startEditing() {
    setState(() {
      _originalSongs = List<Song>.from(songs);
      isEditing = true;
    });
  }

  Future<void> _finishEditing() async {
    try {
      final playlistId = widget.playlist.id;
      if (playlistId == null) {
        throw StateError('Playlist has no database ID.');
      }

      final songIds = songs.map((song) {
        final id = song.id;
        if (id == null) {
          throw StateError('Song has no database ID.');
        }
        return id;
      }).toList();

      await dataService.reorderPlaylistSongs(playlistId, songIds);

      if (!mounted) return;

      setState(() {
        isEditing = false;
        _originalSongs = [];
      });

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Playlist order saved.')));
    } catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not save playlist order: $error')),
      );
    }
  }

  void _cancelEditing() {
    setState(() {
      songs = List<Song>.from(_originalSongs);
      _originalSongs = [];
      isEditing = false;
    });
  }

  String formatDuration(Duration duration) {
    final minutes = duration.inMinutes;
    final seconds = (duration.inSeconds % 60).toString().padLeft(2, '0');

    return '$minutes:$seconds';
  }

  // ADD SONGS

  Future<void> addSongs() async {
    final librarySongs = await dataService.getSongs();

    if (!mounted) return;

    if (librarySongs.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Your library is empty.')));
      return;
    }

    final existingIds = songs
        .where((song) => song.id != null)
        .map((song) => song.id!)
        .toSet();

    final availableSongs = librarySongs
        .where((song) => song.id != null && !existingIds.contains(song.id))
        .toList();

    if (availableSongs.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('All songs are already in this playlist.'),
        ),
      );
      return;
    }

    final selectedIds = <int>{};

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Add Songs'),
              content: SizedBox(
                width: double.maxFinite,
                height: 350,
                child: ListView.builder(
                  itemCount: availableSongs.length,
                  itemBuilder: (context, index) {
                    final song = availableSongs[index];
                    final id = song.id!;

                    return CheckboxListTile(
                      value: selectedIds.contains(id),
                      title: Text(song.title),
                      secondary: const Icon(Icons.music_note_rounded),
                      onChanged: (checked) {
                        setDialogState(() {
                          if (checked == true) {
                            selectedIds.add(id);
                          } else {
                            selectedIds.remove(id);
                          }
                        });
                      },
                    );
                  },
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    Navigator.pop(dialogContext, false);
                  },
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () {
                    Navigator.pop(dialogContext, true);
                  },
                  child: Text('Add (${selectedIds.length})'),
                ),
              ],
            );
          },
        );
      },
    );

    if (confirmed != true || !mounted) return;

    for (final songId in selectedIds) {
      await dataService.addSongToPlaylist(widget.playlist.id!, songId);
    }

    await loadSongs();

    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('${selectedIds.length} song(s) added.')),
    );
  }

  // REMOVE SONGS

  Future<void> removeSongsFromPlaylist() async {
    if (songs.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('This playlist contains no songs.')),
      );
      return;
    }

    final selectedIds = <int>{};

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Remove Songs'),
              content: SizedBox(
                width: double.maxFinite,
                height: 350,
                child: ListView.builder(
                  itemCount: songs.length,
                  itemBuilder: (context, index) {
                    final song = songs[index];
                    final id = song.id;

                    return CheckboxListTile(
                      value: id != null && selectedIds.contains(id),
                      title: Text(song.title),
                      secondary: const Icon(Icons.music_note_rounded),
                      onChanged: id == null
                          ? null
                          : (checked) {
                              setDialogState(() {
                                if (checked == true) {
                                  selectedIds.add(id);
                                } else {
                                  selectedIds.remove(id);
                                }
                              });
                            },
                    );
                  },
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    Navigator.pop(dialogContext, false);
                  },
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () {
                    Navigator.pop(dialogContext, true);
                  },
                  child: Text('Remove (${selectedIds.length})'),
                ),
              ],
            );
          },
        );
      },
    );

    if (confirmed != true || !mounted) return;

    for (final songId in selectedIds) {
      await dataService.removeSongFromPlaylist(widget.playlist.id!, songId);
    }

    await loadSongs();

    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('${selectedIds.length} song(s) removed.')),
    );
  }

  // DELETE PLAYLIST

  Future<void> deletePlaylist() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          icon: const Icon(
            Icons.delete_outline_rounded,
            size: 36,
            color: Colors.red,
          ),
          title: const Text('Delete playlist?'),
          content: Text(
            'Do you really want to delete '
            '"${widget.playlist.name}"? '
            'The songs will remain in your library.',
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext, false);
              },
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: Colors.red,
                foregroundColor: Colors.white,
              ),
              onPressed: () {
                Navigator.pop(dialogContext, true);
              },
              child: const Text('Delete'),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !mounted) return;

    try {
      await dataService.deletePlaylist(widget.playlist.id!);

      if (!mounted) return;

      final messenger = ScaffoldMessenger.of(context);

      Navigator.pop(context);

      messenger.showSnackBar(
        const SnackBar(
          content: Text('Playlist deleted'),
          duration: Duration(seconds: 2),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Failed to delete playlist.'),
          duration: Duration(seconds: 3),
        ),
      );
    }
  }

  // DESIGN

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.playlist.name,
          style: TextStyle(fontWeight: FontWeight.bold, letterSpacing: 0.3),
        ),
        centerTitle: true,
        actions: [
          if (isEditing) ...[
            IconButton(
              tooltip: 'Cancel editing',
              icon: const Icon(Icons.close_rounded),
              onPressed: _cancelEditing,
            ),
            IconButton(
              tooltip: 'Save order',
              icon: const Icon(Icons.check_rounded),
              onPressed: _finishEditing,
            ),
          ] else ...[
            IconButton(
              tooltip: 'Edit playlist order',
              icon: const Icon(Icons.edit_rounded),
              onPressed: _startEditing,
            ),
            PopupMenuButton<String>(
              icon: const Icon(Icons.more_vert_rounded),
              tooltip: 'Playlist menu',
              onSelected: (value) {
                if (value == 'add') {
                  addSongs();
                } else if (value == 'remove') {
                  removeSongsFromPlaylist();
                } else if (value == 'delete') {
                  deletePlaylist();
                }
              },
              itemBuilder: (context) => const [
                PopupMenuItem(
                  value: 'add',
                  child: Row(
                    children: [
                      Icon(Icons.playlist_add_rounded),
                      SizedBox(width: 12),
                      Text('Add Songs'),
                    ],
                  ),
                ),
                PopupMenuItem(
                  value: 'remove',
                  child: Row(
                    children: [
                      Icon(Icons.remove_circle_outline_rounded),
                      SizedBox(width: 12),
                      Text('Remove Songs'),
                    ],
                  ),
                ),
                PopupMenuDivider(),
                PopupMenuItem(
                  value: 'delete',
                  child: Row(
                    children: [
                      Icon(Icons.delete_outline_rounded, color: Colors.red),
                      SizedBox(width: 12),
                      Text('Delete Playlist'),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
      bottomNavigationBar: const MiniPlayer(),
      body: isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: loadSongs,
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  // PLAYLIST HEADER

                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: colorScheme.primaryContainer,
                          borderRadius: BorderRadius.circular(24),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 76,
                                  height: 76,
                                  decoration: BoxDecoration(
                                    color: colorScheme.primary.withValues(
                                      alpha: 0.12,
                                    ),
                                    borderRadius: BorderRadius.circular(18),
                                  ),
                                  child: Icon(
                                    Icons.queue_music_rounded,
                                    size: 42,
                                    color: colorScheme.primary,
                                  ),
                                ),
                                const SizedBox(width: 18),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'YOUR PLAYLIST',
                                        style: theme.textTheme.labelMedium
                                            ?.copyWith(
                                              letterSpacing: 1.4,
                                              fontWeight: FontWeight.bold,
                                              color: colorScheme
                                                  .onPrimaryContainer
                                                  .withValues(alpha: 0.7),
                                            ),
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        widget.playlist.name,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.titleLarge
                                            ?.copyWith(
                                              fontWeight: FontWeight.bold,
                                              color: colorScheme
                                                  .onPrimaryContainer,
                                            ),
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        '${songs.length} '
                                        '${songs.length == 1 ? 'Song' : 'Songs'}',
                                        style: theme.textTheme.bodyMedium
                                            ?.copyWith(
                                              color: colorScheme
                                                  .onPrimaryContainer
                                                  .withValues(alpha: 0.8),
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 20),

                            // PLAYLIST CONTROLS

                            // PLAYLIST CONTROLS
                            Row(
                              children: [
                                Expanded(
                                  child: FilledButton.icon(
                                    onPressed: songs.isEmpty || isEditing
                                        ? null
                                        : () {
                                            Navigator.push(
                                              context,
                                              MaterialPageRoute(
                                                builder: (context) =>
                                                    PlayerScreen(
                                                      song: songs.first,
                                                      songs: songs,
                                                      isPlayingAtStart: true,
                                                    ),
                                              ),
                                            );
                                          },
                                    icon: const Icon(Icons.play_arrow_rounded),
                                    label: const Text('Play all'),
                                    style: FilledButton.styleFrom(
                                      minimumSize: const Size(
                                        double.infinity,
                                        48,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: FilledButton.icon(
                                    onPressed: songs.isEmpty || isEditing
                                        ? null
                                        : () {
                                            final shuffledSongs =
                                                List<Song>.from(songs)
                                                  ..shuffle();

                                            Navigator.push(
                                              context,
                                              MaterialPageRoute(
                                                builder: (context) =>
                                                    PlayerScreen(
                                                      song: shuffledSongs.first,
                                                      songs: shuffledSongs,
                                                      isPlayingAtStart: true,
                                                    ),
                                              ),
                                            );
                                          },
                                    icon: const Icon(Icons.shuffle_rounded),
                                    label: const Text('Shuffle'),
                                    style: FilledButton.styleFrom(
                                      minimumSize: const Size(
                                        double.infinity,
                                        48,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),

                  // SONG LIST HEADING
                  if (songs.isNotEmpty)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                        child: Row(
                          children: [
                            Text(
                              'Songs',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const Spacer(),
                            Text(
                              '${songs.length} tracks',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                  // EMPTY STATE
                  if (songs.isEmpty)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: Padding(
                        padding: const EdgeInsets.all(28),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.library_music_outlined,
                              size: 72,
                              color: colorScheme.onSurfaceVariant.withValues(
                                alpha: 0.6,
                              ),
                            ),
                            const SizedBox(height: 18),
                            Text(
                              'No songs yet',
                              style: theme.textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Add songs from your library '
                              'to fill this playlist.',
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 20),
                            FilledButton.icon(
                              onPressed: addSongs,
                              icon: const Icon(Icons.playlist_add_rounded),
                              label: const Text('Add Songs'),
                            ),
                          ],
                        ),
                      ),
                    ),

                  // SONG CARDS
                  if (songs.isNotEmpty)
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
                      sliver: SliverReorderableList(
                        onReorder: _onReorder,
                        itemCount: songs.length,
                        itemBuilder: (context, index) {
                          final song = songs[index];

                          return Card(
                            key: ValueKey(song.id),
                            elevation: 0,
                            margin: const EdgeInsets.symmetric(vertical: 4),
                            color: colorScheme.surfaceContainerLow,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: ListTile(
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 5,
                              ),
                              leading: Container(
                                width: 46,
                                height: 46,
                                decoration: BoxDecoration(
                                  color: colorScheme.secondaryContainer,
                                  borderRadius: BorderRadius.circular(12),
                                  image:
                                      song.coverPath != null &&
                                          File(song.coverPath!).existsSync()
                                      ? DecorationImage(
                                          image: FileImage(
                                            File(song.coverPath!),
                                          ),
                                          fit: BoxFit.cover,
                                        )
                                      : null,
                                ),
                                child:
                                    song.coverPath == null ||
                                        !File(song.coverPath!).existsSync()
                                    ? Icon(
                                        Icons.music_note_rounded,
                                        color: colorScheme.onSecondaryContainer,
                                      )
                                    : null,
                              ),
                              title: Text(
                                song.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              subtitle: Padding(
                                padding: const EdgeInsets.only(top: 5),
                                child: Text(
                                  formatDuration(song.duration),
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                              onTap: isEditing
                                  ? null
                                  : () {
                                      Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (context) => PlayerScreen(
                                            song: song,
                                            songs: songs,
                                            isPlayingAtStart: false,
                                          ),
                                        ),
                                      );
                                    },
                              trailing: isEditing
                                  ? ReorderableDragStartListener(
                                      index: index,
                                      child: const Padding(
                                        padding: EdgeInsets.symmetric(
                                          horizontal: 8,
                                        ),
                                        child: Icon(
                                          Icons.drag_handle_rounded,
                                          color: Colors.grey,
                                          size: 28,
                                        ),
                                      ),
                                    )
                                  : IconButton(
                                      tooltip: 'Play song',
                                      icon: Icon(
                                        Icons.play_circle_outline_rounded,
                                        size: 30,
                                        color: colorScheme.primary,
                                      ),
                                      onPressed: () {
                                        Navigator.push(
                                          context,
                                          MaterialPageRoute(
                                            builder: (context) => PlayerScreen(
                                              song: song,
                                              songs: songs,
                                              isPlayingAtStart: true,
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                            ),
                          );
                        },
                      ),
                    ),
                ],
              ),
            ),
    );
  }
}
