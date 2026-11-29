# E-FORECAST Flutter Web UI

E-FORECAST is a Flutter-based web interface for a household electricity consumption and bill forecasting system.

## Technologies Used
- Flutter
- Dart
- Material Design

## Project Structure
- `lib/landing/` — Landing page sections and widgets
- `lib/models/` — Energy-related data models
- `lib/screens/` — Application screens
- `lib/theme/` — App colors and themes
- `lib/widgets/` — Reusable UI components
- `web/` — Web application files

## Getting Started

### Requirements
- Flutter with a Dart SDK matching `pubspec.yaml`
- Google Chrome
- A running [E-FORECAST FastAPI backend](https://github.com/Jez-Mocha/eforecast) with its local PostgreSQL database migrated

### Run the Project

```bash
git clone --branch main https://github.com/Jez-Mocha/E-FORECAST-Flutter-Web-UI.git
cd E-FORECAST-Flutter-Web-UI
flutter pub get
flutter run -d chrome
```

The app defaults to `http://127.0.0.1:8000`. To use a different development API, pass `--dart-define=API_BASE_URL=http://127.0.0.1:8001` to `flutter run` or `flutter build web`.

Run `flutter analyze`, `flutter test`, and `flutter build web` from the project root. See [third-party notices](THIRD_PARTY_NOTICES.md) for the bundled icon license.

## Purpose
This repository contains the E-FORECAST user interface for development and academic project collaboration.
