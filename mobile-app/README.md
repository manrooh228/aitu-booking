# AITU Booking — Mobile Application

This directory contains the Flutter mobile application for **AITU Booking**, a diploma project at **Astana IT University** for the **2026–2027 academic year**.

The project aims to help students find available study rooms and reserve them through an interactive campus map. The mobile application targets both Android and iOS using a shared Dart codebase.

## Current status

This is the starting point of mobile development. The initial Flutter project has been created with Android and iOS platform support, a basic application entry point, and the default widget test.

The app currently displays the Flutter demonstration counter screen with the AITU Booking title. Authentication, room booking, the interactive map, and backend integration have not been implemented yet. Features will be developed incrementally as part of the diploma project.

## Planned functionality

- Browse rooms using an interactive building and floor map.
- View room availability and select a time slot.
- Create, view, and cancel room reservations.
- Receive room availability updates from the backend.
- Book lecturer consultations in a later development stage.

The application is planned to communicate with the project's FastAPI backend through REST APIs and WebSocket updates. Requirements, architecture, and interface designs are available in the repository's [documentation](../docs/) and [main README](../README.md).

## Getting started

Install Flutter and the platform tools required for your target device. Android development requires the Android SDK and an emulator or a connected device. iOS development requires macOS and Xcode, with signing configured when running on a physical device.

From the repository root:

```sh
cd mobile-app
flutter pub get
flutter devices
flutter run
```

## Checks

Run these commands from `mobile-app/`:

```sh
flutter analyze
flutter test
```

## Project structure

- `lib/main.dart` — application entry point and starter screen.
- `test/widget_test.dart` — starter widget test.
- `android/` — Android platform project.
- `ios/` — iOS platform project.
- `pubspec.yaml` — application metadata, dependencies, and asset configuration.
