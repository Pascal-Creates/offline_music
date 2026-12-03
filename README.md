# Offline Music

A Flutter-based music player for managing and playing locally stored music.

## Features

- Import local music files
- Browse and manage your music library
- Create and manage playlists
- Audio playback with `just_audio`
- Shuffle playback
- Search for videos using the YouTube Data API
- Generate cover thumbnails
- Store music and playlist data locally using SQLite

## Screenshots

<!-- Add application screenshots here -->

<!-- Example:
![Home Screen](screenshots/home.png)
![Player Screen](screenshots/player.png)
-->

## Built With

- Flutter
- Dart
- SQLite (`sqflite`)
- `just_audio`
- YouTube Data API
- `file_picker`
- `path_provider`

## Getting Started

### Prerequisites

- Flutter SDK
- Dart SDK
- Android Studio or Visual Studio Code

### Installation

Clone the repository:

```bash
git clone https://github.com/YOUR_USERNAME/offline_music.git
```

Navigate to the project directory:

```bash
cd offline_music
```

Install the dependencies:

```bash
flutter pub get
```

Run the application:

```bash
flutter run
```

### YouTube API

Online video search requires a YouTube Data API key.

Do not commit API keys or other credentials to this repository. For a publicly distributed application, consider handling API requests through a backend.

## Project Structure

```text
lib/
├── controllers/
├── models/
├── screens/
├── services/
├── widgets/
└── main.dart
```

## Project Status

Offline Music is currently under development.

Features and functionality may change over time.

## Contributing

Contributions, suggestions and bug reports are welcome.

Feel free to open an issue or submit a pull request.

## License

This project is licensed under the MIT License. See the [LICENSE](LICENSE) file for details.