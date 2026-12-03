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

## Project Status

Offline Music is currently under active development.

This repository represents the current development state of the application. Features and functionality may still be incomplete, and changes are expected as development continues.

**Known Limitations:**
- Online Search may not work reliably in the current version.
- The download functionality in the Online Search section has not been implemented yet.

## Screenshots

| Home | Library | Player |
|:---:|:---:|:---:|
| <img src="assets/screenshots/home.jpg" width="150" alt="Home Screen"> | <img src="assets/screenshots/library.jpg" width="150" alt="Library Screen"> | <img src="assets/screenshots/player.jpg" width="150" alt="Player Screen"> |

| Playlists | All Songs | Online Search |
|:---:|:---:|:---:|
| <img src="assets/screenshots/playlist.jpg" width="150" alt="Playlists Screen"> | <img src="assets/screenshots/all-songs.jpg" width="150" alt="All Songs Screen"> | <img src="assets/screenshots/online-search.jpg" width="150" alt="Online Search Screen"> |

*Note: The screenshots may not reflect the latest version of the application.*

## Built With

- Flutter
- Dart
- YouTube Data API
- SQLite (`sqflite`)
- `just_audio`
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
git clone https://github.com/Pascal-Creates/offline_music.git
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

## Contributing

Contributions, suggestions and bug reports are welcome.

Feel free to open an issue or submit a pull request.

## License

This project is licensed under the MIT License. See the [LICENSE](LICENSE) file for details.