import 'package:flutter/material.dart';

import 'controllers/player_controller.dart';
import 'screens/home_screen.dart';

void main() {
  runApp(const OfflineMusicApp());
}

class OfflineMusicApp extends StatefulWidget {
  const OfflineMusicApp({super.key});

  @override
  State<OfflineMusicApp> createState() => _OfflineMusicAppState();
}

class _OfflineMusicAppState extends State<OfflineMusicApp> {
  late final PlayerController _playerController;

  @override
  void initState() {
    super.initState();
    _playerController = PlayerController();
  }

  @override
  void dispose() {
    _playerController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PlayerControllerScope(
      controller: _playerController,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'Offline Music',
        home: const HomeScreen(),
      ),
    );
  }
}
