import 'package:flutter/material.dart';

import 'package:offline_music/services/data_service.dart';
import 'package:offline_music/services/file_service.dart';
import 'package:offline_music/services/audio_service.dart';
import 'package:offline_music/services/cover_service.dart';
import 'package:offline_music/services/song_import_service.dart';

import 'package:offline_music/models/song.dart';
import 'package:offline_music/models/import_result.dart';
import 'package:offline_music/models/import_summary.dart';

import 'package:offline_music/screens/player_screen.dart';

import 'package:offline_music/controllers/player_controller.dart';

import 'package:offline_music/widgets/mini_player.dart';

import 'dart:io';

import 'package:path/path.dart' as path;

class AllSongsScreen extends StatefulWidget {
  const AllSongsScreen({super.key});

  @override
  State<AllSongsScreen> createState() => _AllSongsScreenState();
}

class _AllSongsScreenState extends State<AllSongsScreen> {
  final DataService dataService = DataService();
  final FileService fileService = FileService();
  final AudioService audioService = AudioService();
  final CoverService coverService = CoverService();

  List<Song> songs = [];
  bool isLoading = true;
  bool isImporting = false;
  bool isDeleting = false;

  bool isMassImporting = false;

  int importProgress = 0;
  int totalFilesToImport = 0;

  int successfulImports = 0;
  int skippedImports = 0;
  int failedImports = 0;

  late final SongImportService songImportService;

  @override
  void initState() {
    super.initState();

    songImportService = SongImportService(
      dataService: dataService,
      fileService: fileService,
      audioService: audioService,
      coverService: coverService,
    );

    loadSongs();
  }

  Future<void> loadSongs() async {
    try {
      final result = await dataService.getSongs();

      if (!mounted) return;

      setState(() {
        songs = result;
        isLoading = false;
      });
    } catch (error) {
      if (!mounted) return;

      setState(() {
        isLoading = false;
      });

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Could not load songs: $error')));
    }
  }

  String formatDuration(Duration duration) {
    final minutes = duration.inMinutes;
    final seconds = (duration.inSeconds % 60).toString().padLeft(2, '0');

    return '$minutes:$seconds';
  }

  // IMPORT SONG

  Future<void> importSong() async {
    if (isImporting || isDeleting || isMassImporting) return;

    setState(() {
      isImporting = true;
    });

    try {
      final originalFile = await fileService.pickMusicFile();

      if (originalFile == null) return;

      final result = await songImportService.importFile(originalFile);

      if (!mounted) return;

      switch (result.status) {
        case ImportStatus.imported:
          await loadSongs();

          if (!mounted) return;

          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Song successfully imported.')),
          );
          break;

        case ImportStatus.alreadyExists:
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Song already imported.')),
          );
          break;

        case ImportStatus.unsupportedFormat:
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Unsupported file format.')),
          );
          break;
      }
    } catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Could not import song: $error')));
    } finally {
      if (mounted) {
        setState(() {
          isImporting = false;
        });
      }
    }
  }

  Future<void> importMultipleSongs() async {
    if (isImporting || isDeleting || isMassImporting) return;

    setState(() {
      isMassImporting = true;
      importProgress = 0;
      totalFilesToImport = 0;
      successfulImports = 0;
      skippedImports = 0;
      failedImports = 0;
    });

    try {
      final files = await fileService.pickMusicFiles();

      if (!mounted) return;

      if (files.isEmpty) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('No files selected.')));
        return;
      }

      setState(() {
        totalFilesToImport = files.length;
      });

      final summary = await songImportService.importFiles(
        files,
        onProgress: (processed, total) {
          if (!mounted) return;

          setState(() {
            importProgress = processed;
            totalFilesToImport = total;
          });
        },
      );

      if (!mounted) return;

      setState(() {
        successfulImports = summary.imported;
        skippedImports = summary.skipped;
        failedImports = summary.failed;
      });

      await loadSongs();

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Imported: ${summary.imported} · '
            'Skipped: ${summary.skipped} · '
            'Failed: ${summary.failed}',
          ),
          duration: const Duration(seconds: 5),
        ),
      );
    } catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Mass import failed: $error')));
    } finally {
      if (mounted) {
        setState(() {
          isMassImporting = false;
        });
      }
    }
  }

  // SELECT SONGS TO DELETE.
  Future<void> showDeleteSongsDialog() async {
    if (songs.isEmpty || isDeleting || isImporting || isMassImporting) return;

    final Set<int> selectedIds = {};

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Select Songs to Delete'),
              content: SizedBox(
                width: double.maxFinite,
                height: 350,
                child: Column(
                  children: [
                    Text('${selectedIds.length} of ${songs.length} selected'),
                    const SizedBox(height: 8),
                    Expanded(
                      child: ListView.builder(
                        itemCount: songs.length,
                        itemBuilder: (context, index) {
                          final song = songs[index];
                          final id = song.id!;

                          return CheckboxListTile(
                            value: selectedIds.contains(id),
                            title: Text(
                              song.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Text(formatDuration(song.duration)),
                            secondary: const Icon(Icons.music_note_rounded),
                            controlAffinity: ListTileControlAffinity.leading,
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
                  ],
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
                  onPressed: selectedIds.isEmpty
                      ? null
                      : () => Navigator.pop(dialogContext, true),
                  child: Text('Continue (${selectedIds.length})'),
                ),
              ],
            );
          },
        );
      },
    );

    if (confirmed != true || !mounted) return;

    final deleteConfirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Delete Permanently?'),
          content: Text(
            'Do you really want to delete '
            '${selectedIds.length} '
            '${selectedIds.length == 1 ? 'song' : 'songs'} '
            'from your library?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Delete'),
            ),
          ],
        );
      },
    );

    if (deleteConfirmed != true || !mounted) return;

    setState(() {
      isDeleting = true;
    });

    int deletedCount = 0;

    try {
      final playerController = PlayerControllerScope.of(context);

      await playerController.prepareSongsForDeletion(selectedIds);

      for (final id in selectedIds) {
        // Retrieve the complete song record, including its file path.
        final song = await dataService.getSongById(id);

        if (song == null) {
          throw Exception('Song with ID $id was not found.');
        }

        // Delete the file from the managed music directory.
        final musicDirectory = await fileService.getMusicDirectory();
        final file = File(song.filePath);

        // Ensure that the file is located directly inside the music directory.
        final normalizedDirectory = path.normalize(
          musicDirectory.absolute.path,
        );
        final normalizedFile = path.normalize(file.absolute.path);

        if (path.dirname(normalizedFile) != normalizedDirectory) {
          throw Exception('Song file is outside the music directory.');
        }

        if (await file.exists()) {
          await fileService.deleteFile(file);
        }

        // Only then delete the database entry and playlist associations.
        await dataService.deleteSong(id);
        deletedCount++;
      }

      await loadSongs();

      if (!mounted) return;

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Deleted $deletedCount song(s).')));
    } catch (error) {
      if (!mounted) return;

      await loadSongs();

      if (!mounted) return;

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Error deleting songs: $error')));
    } finally {
      if (mounted) {
        setState(() {
          isDeleting = false;
        });
      }
    }
  }

  @override
  void dispose() {
    audioService.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Offline Music - All Songs',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        centerTitle: true,
        bottom: isMassImporting
            ? PreferredSize(
                preferredSize: const Size.fromHeight(52),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('Importing songs...'),
                          Text('$importProgress / $totalFilesToImport'),
                        ],
                      ),
                      const SizedBox(height: 6),
                      LinearProgressIndicator(
                        value: totalFilesToImport > 0
                            ? importProgress / totalFilesToImport
                            : 0,
                      ),
                    ],
                  ),
                ),
              )
            : null,
        actions: [
          PopupMenuButton<String>(
            tooltip: 'More options',
            icon: const Icon(Icons.more_vert),

            onSelected: (value) {
              if (value == 'import') {
                importSong();
              } else if (value == 'mass_import') {
                importMultipleSongs();
              } else if (value == 'delete_songs') {
                showDeleteSongsDialog();
              }
            },

            itemBuilder: (context) => [
              PopupMenuItem<String>(
                value: 'import',
                enabled: !isImporting && !isDeleting && !isMassImporting,
                child: const Row(
                  children: [
                    Icon(Icons.upload_outlined),
                    SizedBox(width: 12),
                    Text('Import Song'),
                  ],
                ),
              ),
              PopupMenuItem<String>(
                value: 'mass_import',
                enabled: !isImporting && !isDeleting && !isMassImporting,
                child: const Row(
                  children: [
                    Icon(Icons.library_music_outlined),
                    SizedBox(width: 12),
                    Text('Import Multiple Songs'),
                  ],
                ),
              ),

              PopupMenuItem<String>(
                value: 'delete_songs',
                enabled:
                    songs.isNotEmpty &&
                    !isDeleting &&
                    !isImporting &&
                    !isMassImporting,
                child: const Row(
                  children: [
                    Icon(Icons.delete_outline_rounded),
                    SizedBox(width: 12),
                    Text('Delete Songs'),
                  ],
                ),
              ),

              // Add more menu items here later.
            ],
          ),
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
                  // HEADER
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
                        child: Row(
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
                                Icons.library_music_rounded,
                                size: 42,
                                color: colorScheme.primary,
                              ),
                            ),
                            const SizedBox(width: 18),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'YOUR MUSIC',
                                    style: theme.textTheme.labelMedium
                                        ?.copyWith(
                                          letterSpacing: 1.4,
                                          fontWeight: FontWeight.bold,
                                          color: colorScheme.onPrimaryContainer
                                              .withValues(alpha: 0.7),
                                        ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    'All Songs',
                                    style: theme.textTheme.titleLarge?.copyWith(
                                      fontWeight: FontWeight.bold,
                                      color: colorScheme.onPrimaryContainer,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    '${songs.length} '
                                    '${songs.length == 1 ? 'Song' : 'Songs'}',
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      color: colorScheme.onPrimaryContainer
                                          .withValues(alpha: 0.8),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),

                  // SECTION TITLE
                  if (songs.isNotEmpty)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                        child: Row(
                          children: [
                            Text(
                              'All Songs',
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
                              'Your imported music will appear here.',
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                  // SONG TILES
                  if (songs.isNotEmpty)
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
                      sliver: SliverList(
                        delegate: SliverChildBuilderDelegate((context, index) {
                          final song = songs[index];
                          final hasCover =
                              song.coverPath != null &&
                              File(song.coverPath!).existsSync();

                          return Card(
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
                                  image: hasCover
                                      ? DecorationImage(
                                          image: FileImage(
                                            File(song.coverPath!),
                                          ),
                                          fit: BoxFit.cover,
                                        )
                                      : null,
                                ),
                                child: hasCover
                                    ? null
                                    : Icon(
                                        Icons.music_note_rounded,
                                        color: colorScheme.onSecondaryContainer,
                                      ),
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
                              // Tap: open player without autoplay.
                              onTap: () {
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
                              // Play button: open player and autoplay.
                              trailing: IconButton(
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
                        }, childCount: songs.length),
                      ),
                    ),
                ],
              ),
            ),
    );
  }
}
