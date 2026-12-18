import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:coffee_house/models/journal_entry.dart';
import 'package:coffee_house/providers/journal_provider.dart';
import 'package:coffee_house/screens/journal_screen.dart';
import 'package:coffee_house/screens/new_entry_screen.dart';
import 'package:coffee_house/screens/photo_viewer_screen.dart';
import 'package:coffee_house/services/location_service.dart';
import 'package:coffee_house/services/photo_service.dart';

import 'test_helpers.dart';

class FakePhotos extends PhotoService {
  PhotoResult result;
  ImageSource? lastSource;
  int settingsOpened = 0;
  final deleted = <String>[];

  FakePhotos(
      [this.result = const PhotoResult(PhotoStatus.ok, '/fake/coffee.jpg')]);

  @override
  Future<PhotoResult> pick(ImageSource source) async {
    lastSource = source;
    return result;
  }

  @override
  Future<bool> openSettings() async {
    settingsOpened++;
    return true;
  }

  @override
  Future<void> delete(String path) async => deleted.add(path);
}

/// Overrides only the low-level calls: the real [fetch] flow is tested.
class FakeLocation extends LocationService {
  bool serviceEnabled = true;
  LocationPermission permission = LocationPermission.whileInUse;
  Completer<GeoFix>? gate;
  Object? error;
  int calls = 0;
  int locationSettingsOpened = 0;
  int appSettingsOpened = 0;

  /// A location that answers at once with [fix].
  FakeLocation.ready([GeoFix fix = _fix])
      : gate = Completer<GeoFix>()..complete(fix);

  FakeLocation();

  @override
  Future<bool> isServiceEnabled() async => serviceEnabled;

  @override
  Future<LocationPermission> checkPermission() async => permission;

  @override
  Future<LocationPermission> requestPermission() async => permission;

  @override
  Future<GeoFix> getCurrentPosition() {
    calls++;
    if (error != null) return Future.error(error!);
    return (gate ??= Completer<GeoFix>()).future;
  }

  @override
  Future<bool> openLocationSettings() async {
    locationSettingsOpened++;
    return true;
  }

  @override
  Future<bool> openAppSettings() async {
    appSettingsOpened++;
    return true;
  }
}

const _fix = GeoFix(
  latitude: 43.2369,
  longitude: 76.9099,
  accuracy: 5,
  altitude: 700,
);

Widget _app(
  SharedPreferences prefs, {
  FakeLocation? location,
  FakePhotos? photos,
  JournalProvider? journal,
  double textScale = 1.0,
  ThemeMode mode = ThemeMode.light,
}) {
  final screen = JournalScreen(
    locationService: location ?? FakeLocation.ready(),
    photoService: photos ?? FakePhotos(),
  );
  final app = MaterialApp(
    themeMode: mode,
    theme: ThemeData(useMaterial3: true),
    darkTheme: ThemeData(useMaterial3: true, brightness: Brightness.dark),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        textScaler: TextScaler.linear(textScale),
      ),
      child: child!,
    ),
    home: screen,
  );
  return journal != null
      ? ChangeNotifierProvider.value(value: journal, child: app)
      : ChangeNotifierProvider(
          create: (_) => JournalProvider(prefs),
          child: app,
        );
}

Future<void> _bigView(WidgetTester tester,
    [Size size = const Size(800, 1600)]) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// Feed -> "New entry" screen.
Future<void> _openNewEntry(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('newEntryButton')));
  await tester.pumpAndSettle();
  expect(find.byType(NewEntryScreen), findsOneWidget);
}

Future<void> _tapKey(WidgetTester tester, String key) async {
  final finder = find.byKey(ValueKey(key));
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

JournalEntry _entry(String id, String caption, {bool gps = true}) =>
    JournalEntry(
      id: id,
      imagePath: '/fake/$id.jpg',
      caption: caption,
      latitude: gps ? 43.2369 : null,
      longitude: gps ? 76.9099 : null,
      accuracy: gps ? 5 : null,
      createdAt: DateTime(2026, 12, 12, 14, 5),
    );

Future<JournalProvider> _journalWith(List<JournalEntry> entries) async {
  final journal = JournalProvider(await mockPrefs());
  for (final e in entries.reversed) {
    journal.add(e); // add() puts the newest on top
  }
  return journal;
}

FilledButton _saveButton(WidgetTester tester) => tester
    .widget<FilledButton>(find.byKey(const ValueKey('saveEntryButton')));

void main() {
  // ------------------------------------------------------------------ feed

  testWidgets('empty journal: message and the New entry button',
      (tester) async {
    await _bigView(tester);
    await tester.pumpWidget(_app(await mockPrefs()));
    expect(find.text('Photo Journal'), findsOneWidget);
    expect(find.text('No entries yet'), findsOneWidget);
    expect(find.text('New entry'), findsOneWidget);
    expect(find.byKey(const ValueKey('clearAllButton')), findsNothing);
  });

  testWidgets('feed: newest first, entry without GPS shows "No location"',
      (tester) async {
    await _bigView(tester);
    final journal = await _journalWith([
      _entry('2', 'Second cup', gps: false),
      _entry('1', 'First cup'),
    ]);
    await tester.pumpWidget(_app(await mockPrefs(), journal: journal));
    final second = tester.getTopLeft(find.text('Second cup'));
    final first = tester.getTopLeft(find.text('First cup'));
    expect(second.dy, lessThan(first.dy));
    expect(find.text('No location'), findsOneWidget);
    expect(find.text('43.236900, 76.909900 · ±5 m'), findsOneWidget);
    expect(tester.takeException(), isNull); // missing file -> errorBuilder
  });

  // ------------------------------------------------------------- new entry

  testWidgets('new entry: GPS starts at once, spinner, then coordinates',
      (tester) async {
    await _bigView(tester);
    final location = FakeLocation();
    await tester.pumpWidget(_app(await mockPrefs(), location: location));
    await tester.tap(find.byKey(const ValueKey('newEntryButton')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('No photo yet'), findsOneWidget);
    expect(find.text('Getting a GPS fix (high accuracy)…'), findsOneWidget);
    expect(find.text('Add a photo first'), findsOneWidget);
    expect(_saveButton(tester).onPressed, isNull);

    location.gate!.complete(_fix);
    await tester.pumpAndSettle();
    expect(find.text('43.23690, 76.90990'), findsOneWidget);
    expect(find.text('Accuracy ±5 m'), findsOneWidget);
    expect(location.calls, 1);

    await _tapKey(tester, 'refreshLocation');
    expect(location.calls, 2);
  });

  testWidgets('camera photo + caption -> Save adds it on top of the feed',
      (tester) async {
    await _bigView(tester);
    final photos = FakePhotos();
    final journal = await _journalWith([_entry('1', 'Old cup')]);
    await tester.pumpWidget(
        _app(await mockPrefs(), photos: photos, journal: journal));
    await _openNewEntry(tester);

    await _tapKey(tester, 'takePhotoButton');
    expect(photos.lastSource, ImageSource.camera);
    expect(find.text('No photo yet'), findsNothing);
    expect(find.text('Save entry'), findsOneWidget);

    await tester.enterText(
        find.byKey(const ValueKey('captionField')), '  Flat white  ');
    await _tapKey(tester, 'saveEntryButton');

    expect(find.byType(NewEntryScreen), findsNothing); // back to the feed
    expect(find.text('Saved to your journal'), findsOneWidget);
    expect(journal.entries.first.caption, 'Flat white');
    expect(journal.entries.first.imagePath, '/fake/coffee.jpg');
    expect(journal.entries.first.latitude, 43.2369);
    expect(journal.entries.first.accuracy, 5);
    expect(journal.entries, hasLength(2));
    expect(
      tester.getTopLeft(find.text('Flat white')).dy,
      lessThan(tester.getTopLeft(find.text('Old cup')).dy),
    );
    expect(photos.deleted, isEmpty); // a saved photo stays
  });

  testWidgets('empty caption gets a default one', (tester) async {
    await _bigView(tester);
    final journal = await _journalWith([]);
    await tester.pumpWidget(_app(await mockPrefs(), journal: journal));
    await _openNewEntry(tester);
    await _tapKey(tester, 'pickGalleryButton');
    await _tapKey(tester, 'saveEntryButton');
    expect(journal.entries.single.caption, 'Coffee moment');
  });

  testWidgets('Gallery uses the gallery source', (tester) async {
    await _bigView(tester);
    final photos = FakePhotos();
    await tester.pumpWidget(_app(await mockPrefs(), photos: photos));
    await _openNewEntry(tester);
    await _tapKey(tester, 'pickGalleryButton');
    expect(photos.lastSource, ImageSource.gallery);
  });

  testWidgets('a new photo replaces the draft and deletes the old file',
      (tester) async {
    await _bigView(tester);
    final photos = FakePhotos();
    await tester.pumpWidget(_app(await mockPrefs(), photos: photos));
    await _openNewEntry(tester);
    await _tapKey(tester, 'takePhotoButton');

    // the same path again (Android may reuse it): nothing is deleted
    await _tapKey(tester, 'takePhotoButton');
    expect(photos.deleted, isEmpty);

    photos.result = const PhotoResult(PhotoStatus.ok, '/fake/second.jpg');
    await _tapKey(tester, 'pickGalleryButton');
    expect(photos.deleted, ['/fake/coffee.jpg']);

    await _tapKey(tester, 'removePhoto');
    expect(find.text('No photo yet'), findsOneWidget);
    expect(photos.deleted, ['/fake/coffee.jpg', '/fake/second.jpg']);
  });

  testWidgets('going back without saving deletes the draft file',
      (tester) async {
    await _bigView(tester);
    final photos = FakePhotos();
    final journal = await _journalWith([]);
    await tester.pumpWidget(
        _app(await mockPrefs(), photos: photos, journal: journal));
    await _openNewEntry(tester);
    await _tapKey(tester, 'takePhotoButton');
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(photos.deleted, ['/fake/coffee.jpg']);
    expect(journal.entries, isEmpty);
  });

  testWidgets('cancelled picker: nothing changes', (tester) async {
    await _bigView(tester);
    final photos = FakePhotos(const PhotoResult(PhotoStatus.cancelled));
    await tester.pumpWidget(_app(await mockPrefs(), photos: photos));
    await _openNewEntry(tester);
    await _tapKey(tester, 'takePhotoButton');
    expect(find.text('No photo yet'), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('camera denied: SnackBar', (tester) async {
    await _bigView(tester);
    final photos = FakePhotos(const PhotoResult(PhotoStatus.denied));
    await tester.pumpWidget(_app(await mockPrefs(), photos: photos));
    await _openNewEntry(tester);
    await _tapKey(tester, 'takePhotoButton');
    expect(find.text('Camera permission is needed to take a photo'),
        findsOneWidget);
  });

  testWidgets('camera "Don\'t ask again": dialog -> Open Settings',
      (tester) async {
    await _bigView(tester);
    final photos = FakePhotos(const PhotoResult(PhotoStatus.permanentlyDenied));
    await tester.pumpWidget(_app(await mockPrefs(), photos: photos));
    await _openNewEntry(tester);
    await _tapKey(tester, 'takePhotoButton');
    expect(find.text('Camera is blocked'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('openSettingsButton')));
    await tester.pumpAndSettle();
    expect(photos.settingsOpened, 1);
    expect(find.text('Camera is blocked'), findsNothing);
  });

  testWidgets('GPS off: message + Settings opens the location settings',
      (tester) async {
    await _bigView(tester);
    final location = FakeLocation()..serviceEnabled = false;
    await tester.pumpWidget(_app(await mockPrefs(), location: location));
    await _openNewEntry(tester);
    expect(find.text('Location is off. Turn on GPS to tag the photo.'),
        findsOneWidget);
    await _tapKey(tester, 'locationSettings');
    expect(location.locationSettingsOpened, 1);
  });

  testWidgets('location denied forever: Settings opens the app settings',
      (tester) async {
    await _bigView(tester);
    final location = FakeLocation()
      ..permission = LocationPermission.deniedForever;
    await tester.pumpWidget(_app(await mockPrefs(), location: location));
    await _openNewEntry(tester);
    expect(
      find.text('Location is blocked for Bean & Brew. Allow it in Settings.'),
      findsOneWidget,
    );
    await _tapKey(tester, 'locationSettings');
    expect(location.appSettingsOpened, 1);
  });

  testWidgets('location denied: Try again asks once more', (tester) async {
    await _bigView(tester);
    final location = FakeLocation()..permission = LocationPermission.denied;
    await tester.pumpWidget(_app(await mockPrefs(), location: location));
    await _openNewEntry(tester);
    expect(find.text('Location permission denied.'), findsOneWidget);

    location
      ..permission = LocationPermission.whileInUse
      ..gate = (Completer<GeoFix>()..complete(_fix));
    await _tapKey(tester, 'retryLocation');
    expect(find.text('Accuracy ±5 m'), findsOneWidget);
  });

  testWidgets('GPS timeout / other errors never crash', (tester) async {
    await _bigView(tester);
    final location = FakeLocation()..error = TimeoutException('slow');
    await tester.pumpWidget(_app(await mockPrefs(), location: location));
    await _openNewEntry(tester);
    expect(find.text('No GPS fix in time. Try again outside.'), findsOneWidget);

    location.error = StateError('x');
    await _tapKey(tester, 'retryLocation');
    expect(find.text('Could not get the location.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('entry saved without GPS when the fix failed', (tester) async {
    await _bigView(tester);
    final journal = await _journalWith([]);
    final location = FakeLocation()..serviceEnabled = false;
    await tester.pumpWidget(
        _app(await mockPrefs(), location: location, journal: journal));
    await _openNewEntry(tester);
    await _tapKey(tester, 'takePhotoButton');
    await _tapKey(tester, 'saveEntryButton');
    expect(journal.entries.single.hasLocation, isFalse);
    expect(find.text('No location'), findsOneWidget);
  });

  // -------------------------------------------------------- open / delete

  testWidgets('tap on a photo opens it full screen; its trash deletes it',
      (tester) async {
    await _bigView(tester);
    final journal = await _journalWith([_entry('1', 'Latte art')]);
    await tester.pumpWidget(_app(await mockPrefs(), journal: journal));
    await tester.tap(find.byKey(const ValueKey('openEntry_1')));
    await tester.pumpAndSettle();
    expect(find.byType(PhotoViewerScreen), findsOneWidget);
    expect(find.byType(InteractiveViewer), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('deletePhoto')));
    await tester.pumpAndSettle();
    expect(find.byType(PhotoViewerScreen), findsNothing);
    expect(journal.entries, isEmpty);
    expect(find.text('Entry deleted'), findsOneWidget);
  });

  testWidgets('swipe left deletes; UNDO brings it back with its photo',
      (tester) async {
    await _bigView(tester);
    final photos = FakePhotos();
    final journal = await _journalWith([_entry('1', 'Cortado')]);
    await tester.pumpWidget(
        _app(await mockPrefs(), photos: photos, journal: journal));
    await tester.drag(find.text('Cortado'), const Offset(-700, 0));
    await tester.pumpAndSettle();
    expect(journal.entries, isEmpty);

    await tester.tap(find.text('UNDO'));
    await tester.pumpAndSettle();
    expect(journal.entries.single.caption, 'Cortado');
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
    expect(photos.deleted, isEmpty); // UNDO kept the file
  });

  testWidgets('the photo file goes only when UNDO is no longer possible',
      (tester) async {
    await _bigView(tester);
    final photos = FakePhotos();
    final journal = await _journalWith([_entry('1', 'Mocha')]);
    await tester.pumpWidget(
        _app(await mockPrefs(), photos: photos, journal: journal));
    await tester.tap(find.byKey(const ValueKey('deleteEntry_1')));
    await tester.pumpAndSettle();
    expect(journal.entries, isEmpty);
    expect(photos.deleted, isEmpty); // UNDO still possible

    await tester.pump(const Duration(seconds: 10)); // SnackBar closes
    await tester.pumpAndSettle();
    expect(photos.deleted, ['/fake/1.jpg']);
  });

  testWidgets('Clear All asks first; Cancel keeps, Clear + UNDO, then files go',
      (tester) async {
    await _bigView(tester);
    final photos = FakePhotos();
    final journal =
        await _journalWith([_entry('2', 'Two'), _entry('1', 'One')]);
    await tester.pumpWidget(
        _app(await mockPrefs(), photos: photos, journal: journal));

    await tester.tap(find.text('Clear All'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(journal.entries, hasLength(2));

    await tester.tap(find.text('Clear All'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('confirmClearJournal')));
    await tester.pumpAndSettle();
    expect(journal.entries, isEmpty);
    expect(find.text('No entries yet'), findsOneWidget);
    await tester.tap(find.text('UNDO'));
    await tester.pumpAndSettle();
    expect(journal.entries, hasLength(2));

    await tester.tap(find.text('Clear All'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('confirmClearJournal')));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 10)); // SnackBar closes
    await tester.pumpAndSettle();
    expect(photos.deleted, unorderedEquals(['/fake/1.jpg', '/fake/2.jpg']));
  });

  testWidgets('Profile tile opens the Photo Journal', (tester) async {
    await _bigView(tester);
    final prefs = await mockPrefs();
    await tester.pumpWidget(testApp(prefs, session: loggedInSession));
    await tester.tap(find.byTooltip('Profile & Notes'));
    await tester.pumpAndSettle();
    expect(find.text('Coffee photos with location'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('journalTile')));
    await tester.pumpAndSettle();
    expect(find.byType(JournalScreen), findsOneWidget);
    expect(find.text('No entries yet'), findsOneWidget);
  });

  // ------------------------------------------------------------ overflow

  for (final dark in [false, true]) {
    for (final width in [320.0, 390.0, 1024.0]) {
      for (final scale in [1.0, 1.5]) {
        testWidgets(
            'no overflow: width $width, text x$scale, '
            '${dark ? 'dark' : 'light'}', (tester) async {
          await _bigView(tester, Size(width, 700));
          final prefs = await mockPrefs({
            'journal_entries':
                '[${'{"id":"1","imagePath":"/x.jpg","caption":"A very long '
                    'caption about the best flat white of the whole week",'
                    '"latitude":43.2369,"longitude":76.9099,"accuracy":5.0,'
                    '"createdAt":"2026-12-12T14:05:00.000"}'}]',
          });
          await tester.pumpWidget(_app(
            prefs,
            textScale: scale,
            mode: dark ? ThemeMode.dark : ThemeMode.light,
          ));
          await tester.pumpAndSettle();
          expect(find.textContaining('A very long caption'), findsOneWidget);
          expect(tester.takeException(), isNull);

          await _openNewEntry(tester);
          await _tapKey(tester, 'takePhotoButton');
          expect(find.text('Accuracy ±5 m'), findsOneWidget);
          expect(tester.takeException(), isNull);
        });
      }
    }
  }
}
