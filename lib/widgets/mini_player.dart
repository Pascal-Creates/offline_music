import 'dart:io';

import 'package:flutter/material.dart';
import 'package:offline_music/controllers/player_controller.dart';
import 'package:offline_music/screens/player_screen.dart';

class MiniPlayer extends StatelessWidget {
  const MiniPlayer({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = PlayerControllerScope.of(context);

    return AnimatedBuilder(
      animation: controller,
      builder: (context, child) {
        final song = controller.currentSong;
        final hasSong = song != null;

        // Check whether a cover image is available.
        final coverPath = song?.coverPath;
        final hasCover =
            coverPath != null &&
            coverPath.isNotEmpty &&
            File(coverPath).existsSync();

        return Material(
          elevation: 8,
          color: Theme.of(context).colorScheme.surfaceContainer,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (hasSong && controller.totalDuration > Duration.zero)
                LinearProgressIndicator(
                  value:
                      (controller.currentPosition.inMilliseconds /
                              controller.totalDuration.inMilliseconds)
                          .clamp(0.0, 1.0),
                ),

              ListTile(
                leading: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    width: 50,
                    height: 50,
                    color: Theme.of(context)
                        .colorScheme
                        .surfaceContainerHighest,
                    child: hasCover
                        ? Image.file(
                            File(coverPath),
                            width: 50,
                            height: 50,
                            fit: BoxFit.cover,
                          )
                        : Icon(
                            hasSong ? Icons.music_note : Icons.library_music,
                          ),
                  ),
                ),

                title: Text(
                  hasSong ? song.title : 'No song selected',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),

                subtitle: Text(
                  hasSong
                      ? controller.isPlaying
                            ? 'Playing'
                            : 'Paused'
                      : 'Choose a song from your library',
                ),

                // Open the player only when a song is selected.
                onTap: hasSong
                    ? () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => PlayerScreen(
                              song: song,
                              songs: List.of(controller.queue),
                              isPlayingAtStart: controller.isPlaying,
                            ),
                          ),
                        );
                      }
                    : null,

                trailing: hasSong
                    ? Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: 'Previous song',
                            onPressed: controller.previousSong,
                            icon: const Icon(Icons.skip_previous),
                          ),
                          IconButton(
                            tooltip: controller.isPlaying ? 'Pause' : 'Play',
                            onPressed: controller.togglePlayPause,
                            icon: Icon(
                              controller.isPlaying
                                  ? Icons.pause
                                  : Icons.play_arrow,
                            ),
                          ),
                          IconButton(
                            tooltip: 'Next song',
                            onPressed: controller.nextSong,
                            icon: const Icon(Icons.skip_next),
                          ),
                        ],
                      )
                    : const Icon(Icons.music_note),
              ),
            ],
          ),
        );
      },
    );
  }
}
