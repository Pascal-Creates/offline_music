import 'package:flutter/material.dart';

import 'dart:io';

import 'package:offline_music/models/song.dart';
import 'package:offline_music/controllers/player_controller.dart';

class PlayerScreen extends StatefulWidget {
  final Song song;
  final List<Song> songs;
  final bool isPlayingAtStart;

  const PlayerScreen({
    super.key,
    required this.song,
    required this.songs,
    required this.isPlayingAtStart,
  });

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
  late PlayerController playerController;
  bool _initialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    if (_initialized) return;

    playerController = PlayerControllerScope.of(context);
    _initialized = true;

    // Only load the song if the correct one is not already active.
    // This prevents playback from being unnecessarily reset
    // when the PlayerScreen is reopened.
    if (playerController.currentSong?.id != widget.song.id) {
      final index = widget.songs.indexWhere(
        (song) => song.id == widget.song.id,
      );

      if (widget.songs.isNotEmpty) {
        playerController.playSong(
          songs: widget.songs,
          index: index < 0 ? 0 : index,
          autoplay: widget.isPlayingAtStart,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: playerController,
      builder: (context, child) {
        final currentSong = playerController.currentSong;
        final currentPosition = playerController.currentPosition;
        final totalDuration = playerController.totalDuration;
        final isPlaying = playerController.isPlaying;
        final coverColor = playerController.currentCoverColor;

        final isShuffleEnabled = playerController.isShuffleEnabled;
        final isReplayEnabled = playerController.isReplayEnabled;

        // Determine the target background color for the AppBar and player.
        final backgroundColor =
            coverColor ?? Theme.of(context).scaffoldBackgroundColor;

        // Determine the brightness of the target background color.
        final isDark = backgroundColor.computeLuminance() < 0.4;

        final buttonIconColor = isDark ? Colors.white : Colors.black;

        final buttonBackgroundColor = isDark
            ? Colors.white.withValues(alpha: 0.15)
            : Colors.black.withValues(alpha: 0.08);

        final activeButtonColor = isDark
            ? Colors.white.withValues(alpha: 0.30)
            : Colors.black.withValues(alpha: 0.16);

        final textColor = isDark ? Colors.white : Colors.black;

        return TweenAnimationBuilder<Color?>(
          tween: ColorTween(end: backgroundColor),
          duration: const Duration(milliseconds: 500),
          curve: Curves.easeInOut,
          builder: (context, animatedColor, child) {
            final color = animatedColor ?? backgroundColor;

            // Adjust the text color during the background animation.
            final animatedIsDark = color.computeLuminance() < 0.4;
            final animatedTextColor = animatedIsDark
                ? Colors.white
                : Colors.black;

            return Scaffold(
              backgroundColor: color,
              appBar: AppBar(
                title: const Text(
                  'Offline Music - Player',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                backgroundColor: color,
                foregroundColor: animatedTextColor,
                centerTitle: true,
                elevation: 0,
                scrolledUnderElevation: 0,
                forceMaterialTransparency: false,
              ),
              body: Container(color: color, child: child),
            );
          },
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child:
                        currentSong?.coverPath != null &&
                            currentSong!.coverPath!.isNotEmpty
                        ? Image.file(
                            File(currentSong.coverPath!),
                            width: 250,
                            height: 250,
                            fit: BoxFit.cover,
                            errorBuilder: (context, error, stackTrace) {
                              return SizedBox(
                                width: 250,
                                height: 250,
                                child: Icon(
                                  Icons.music_note,
                                  size: 70,
                                  color: textColor,
                                ),
                              );
                            },
                          )
                        : SizedBox(
                            width: 250,
                            height: 250,
                            child: Icon(
                              Icons.music_note,
                              size: 70,
                              color: textColor,
                            ),
                          ),
                  ),

                  const SizedBox(height: 30),

                  Text(
                    currentSong?.title ?? 'No songs available',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: textColor,
                    ),
                  ),

                  const SizedBox(height: 10),

                  if (totalDuration > Duration.zero) ...[
                    SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        activeTrackColor: buttonIconColor,
                        inactiveTrackColor: buttonIconColor.withValues(
                          alpha: 0.25,
                        ),
                        thumbColor: buttonIconColor,
                        overlayColor: buttonIconColor.withValues(alpha: 0.12),
                      ),
                      child: Slider(
                        value: currentPosition.inMilliseconds
                            .clamp(0, totalDuration.inMilliseconds)
                            .toDouble(),
                        max: totalDuration.inMilliseconds.toDouble(),
                        onChanged: (value) {
                          playerController.seek(
                            Duration(milliseconds: value.toInt()),
                          );
                        },
                      ),
                    ),

                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '${currentPosition.inMinutes}:${(currentPosition.inSeconds % 60).toString().padLeft(2, '0')}',
                          style: TextStyle(color: textColor),
                        ),
                        Text(
                          '${totalDuration.inMinutes}:${(totalDuration.inSeconds % 60).toString().padLeft(2, '0')}',
                          style: TextStyle(color: textColor),
                        ),
                      ],
                    ),
                  ],

                  const SizedBox(height: 10),

                  // Main controls: previous, rewind, play/pause, fast-forward, and next.
                  Row(
                    children: [
                      Expanded(
                        child: Center(
                          child: IconButton(
                            onPressed: playerController.previousSong,
                            icon: const Icon(Icons.skip_previous),
                            iconSize: 40,
                            color: buttonIconColor,
                            style: IconButton.styleFrom(
                              backgroundColor: buttonBackgroundColor,
                              fixedSize: const Size(56, 56),
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: Center(
                          child: IconButton(
                            onPressed: playerController.skipBackward10Seconds,
                            icon: const Icon(Icons.replay_10),
                            iconSize: 40,
                            color: buttonIconColor,
                            style: IconButton.styleFrom(
                              backgroundColor: buttonBackgroundColor,
                              fixedSize: const Size(56, 56),
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: Center(
                          child: IconButton(
                            onPressed: playerController.togglePlayPause,
                            icon: Icon(
                              isPlaying ? Icons.pause : Icons.play_arrow,
                            ),
                            iconSize: 52,
                            color: buttonIconColor,
                            style: IconButton.styleFrom(
                              backgroundColor: buttonBackgroundColor,
                              fixedSize: const Size(70, 70),
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: Center(
                          child: IconButton(
                            onPressed: playerController.skipForward10Seconds,
                            icon: const Icon(Icons.forward_10),
                            iconSize: 40,
                            color: buttonIconColor,
                            style: IconButton.styleFrom(
                              backgroundColor: buttonBackgroundColor,
                              fixedSize: const Size(56, 56),
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: Center(
                          child: IconButton(
                            onPressed: playerController.nextSong,
                            icon: const Icon(Icons.skip_next),
                            iconSize: 40,
                            color: buttonIconColor,
                            style: IconButton.styleFrom(
                              backgroundColor: buttonBackgroundColor,
                              fixedSize: const Size(56, 56),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 8),

                  // Shuffle on the left and repeat on the right, below Play/Pause.
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      IconButton(
                        onPressed: playerController.toggleShuffle,
                        tooltip: 'Shuffle',
                        icon: const Icon(Icons.shuffle),
                        iconSize: 30,
                        color: buttonIconColor,
                        style: IconButton.styleFrom(
                          backgroundColor: isShuffleEnabled
                              ? activeButtonColor
                              : buttonBackgroundColor,
                          fixedSize: const Size(56, 56),
                        ),
                      ),

                      const SizedBox(width: 36),

                      IconButton(
                        onPressed: playerController.toggleReplay,
                        tooltip: 'Replay',
                        icon: const Icon(Icons.repeat_one),
                        iconSize: 30,
                        color: buttonIconColor,
                        style: IconButton.styleFrom(
                          backgroundColor: isReplayEnabled
                              ? activeButtonColor
                              : buttonBackgroundColor,
                          fixedSize: const Size(56, 56),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
