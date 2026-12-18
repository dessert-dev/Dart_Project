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
  int locationSettingsOpened = 0;
  int appSettingsOpened = 0;

  @override
  Future<bool> isServiceEnabled() async => serviceEnabled;

  @override
  Future<LocationPermission> checkPermission() async => permission;

  @override
  Future<LocationPermission> requestPermission() async => permission;

  @override
  Future<GeoFix> getCurrentPosition() {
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
  double textScale = 1.0,
  ThemeMode mode = ThemeMode.light,
}) {
  return ChangeNotifierProvider(
    create: (_) => JournalProvider(prefs),
    child: MaterialApp(
      themeMode: mode,
      theme: ThemeData(useMaterial3: true),
      darkTheme: ThemeData(useMaterial3: true, brightness: Brightness.dark),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
        ),
        child: child!,
      ),
      home: JournalScreen(
        locationService: location ?? FakeLocation(),
        photoService: photos ?? FakePhotos(),
      ),
    ),
  );
}

Future<void> _bigView(WidgetTester tester,
    [Size size = const Size(800, 1600)]) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Future<void> _takePhoto(WidgetTester tester) async {
  final finder = find.byKey(const ValueKey('takePhotoButton'));
  await tester.scrollUntilVisible(finder, 100,
      scrollable: find.byType(Scrollable).first);
  await tester.tap(finder);
  await tester.pump();
}

JournalEntry _entry(String id, String caption) => JournalEntry(
      id: id,
      imagePath: '/fake/$id.jpg',
      caption: caption,
      latitude: 43.2369,
      longitude: 76.9099,
      accuracy: 5,
      createdAt: DateTime(2026, 12, 12, 14, 5),
    );

Future<void> _pumpJournal(
  WidgetTester tester,
  JournalProvider journal,
  FakePhotos photos,
) async {
  await tester.pumpWidget(
    ChangeNotifierProvider.value(
      value: journal,
      child: MaterialApp(
        home: JournalScreen(
          locationService: FakeLocation(),
          photoService: photos,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('initially: placeholder, no location, save disabled, empty feed',
      (tester) async {
    await _bigView(tester);
    await tester.pumpWidget(_app(await mockPrefs()));
    expect(find.text('Photo Journal'), findsOneWidget);
    expect(find.text('No photo yet'), findsOneWidget);
    expect(find.byIcon(Icons.photo_camera_outlined), findsOneWidget);
    expect(find.text('Location not fetched'), findsOneWidget);
    expect(find.text('No entries yet'), findsOneWidget);
    final save = tester.widget<FilledButton>(
      find.byKey(const ValueKey('saveEntryButton')),
    );
    expect(save.onPressed, isNull);
  });

  testWidgets('photo -> preview + automatic GPS: spinner, then coordinates',
      (tester) async {
    await _bigView(tester);
    final location = FakeLocation();
    final photos = FakePhotos();
    await tester.pumpWidget(
        _app(await mockPrefs(), location: location, photos: photos));

    await _takePhoto(tester);
    await tester.pump();
    expect(photos.lastSource, ImageSource.camera);
    expect(find.text('No photo yet'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(
      tester
          .widget<OutlinedButton>(find.byKey(const ValueKey('fetchGpsButton')))
          .onPressed,
      isNull,
    );

    location.gate!.complete(_fix);
    await tester.pump();
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('43.236900'), findsOneWidget);
    expect(find.text('76.909900'), findsOneWidget);
    expect(find.text('±5 m'), findsOneWidget);
    expect(tester.takeException(), isNull); // missing file -> errorBuilder
  });

  testWidgets('Pick Gallery uses the gallery source', (tester) async {
    await _bigView(tester);
    final photos = FakePhotos();
    final location = FakeLocation()..error = StateError('x');
    await tester.pumpWidget(
        _app(await mockPrefs(), photos: photos, location: location));
    await tester.tap(find.byKey(const ValueKey('pickGalleryButton')));
    await tester.pumpAndSettle();
    expect(photos.lastSource, ImageSource.gallery);
    // a failing GPS never crashes: SnackBar
    expect(find.text('Could not get location'), findsOneWidget);
  });

  testWidgets('photo preview: Retake picks again, Remove clears the draft',
      (tester) async {
    await _bigView(tester);
    final photos = FakePhotos();
    final location = FakeLocation()
      ..gate = (Completer<GeoFix>()..complete(_fix));
    await tester.pumpWidget(
        _app(await mockPrefs(), photos: photos, location: location));
    await _takePhoto(tester);
    await tester.pumpAndSettle();
    expect(find.text('No photo yet'), findsNothing);

    photos.lastSource = null;
    await tester.tap(find.byKey(const ValueKey('retakePhoto')));
    await tester.pumpAndSettle();
    expect(photos.lastSource, ImageSource.camera);

    // Retake returned the same file: it must not be deleted.
    expect(photos.deleted, isEmpty);

    await tester.tap(find.byKey(const ValueKey('removePhoto')));
    await tester.pumpAndSettle();
    expect(find.text('No photo yet'), findsOneWidget);
    expect(find.text('Location not fetched'), findsOneWidget);
    expect(photos.deleted, ['/fake/coffee.jpg']); // the draft file is gone
  });

  testWidgets('Retake with a new file deletes the old draft file',
      (tester) async {
    await _bigView(tester);
    final photos = FakePhotos();
    final location = FakeLocation()
      ..gate = (Completer<GeoFix>()..complete(_fix));
    await tester.pumpWidget(
        _app(await mockPrefs(), photos: photos, location: location));
    await _takePhoto(tester);
    await tester.pumpAndSettle();

    photos.result = const PhotoResult(PhotoStatus.ok, '/fake/second.jpg');
    await tester.tap(find.byKey(const ValueKey('retakePhoto')));
    await tester.pumpAndSettle();
    expect(photos.deleted, ['/fake/coffee.jpg']);
  });

  testWidgets('leaving the screen deletes an unsaved draft, not saved ones',
      (tester) async {
    await _bigView(tester);
    final photos = FakePhotos();
    final location = FakeLocation()
      ..gate = (Completer<GeoFix>()..complete(_fix));
    await tester.pumpWidget(
        _app(await mockPrefs(), photos: photos, location: location));

    // 1st photo is saved as an entry: its file must stay.
    await _takePhoto(tester);
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const ValueKey('captionField')), 'Saved one');
    await tester.tap(find.byKey(const ValueKey('saveEntryButton')));
    await tester.pumpAndSettle();
    expect(photos.deleted, isEmpty);

    // 2nd photo is a draft when the screen closes.
    photos.result = const PhotoResult(PhotoStatus.ok, '/fake/draft.jpg');
    await _takePhoto(tester);
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox()); // screen disposed
    expect(photos.deleted, ['/fake/draft.jpg']);
  });

  testWidgets('cancelled picker: nothing changes', (tester) async {
    await _bigView(tester);
    final photos = FakePhotos(const PhotoResult(PhotoStatus.cancelled));
    await tester.pumpWidget(_app(await mockPrefs(), photos: photos));
    await _takePhoto(tester);
    await tester.pumpAndSettle();
    expect(find.text('No photo yet'), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('GPS off: SnackBar with Settings action', (tester) async {
    await _bigView(tester);
    final location = FakeLocation()..serviceEnabled = false;
    await tester.pumpWidget(_app(await mockPrefs(), location: location));
    await tester.tap(find.byKey(const ValueKey('fetchGpsButton')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Location services are off'), findsOneWidget);
    await tester.tap(find.text('Settings'));
    await tester.pump();
    expect(location.locationSettingsOpened, 1);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('location denied: SnackBar', (tester) async {
    await _bigView(tester);
    final location = FakeLocation()..permission = LocationPermission.denied;
    await tester.pumpWidget(_app(await mockPrefs(), location: location));
    await tester.tap(find.byKey(const ValueKey('fetchGpsButton')));
    await tester.pumpAndSettle();
    expect(find.text('Location permission denied'), findsOneWidget);
  });

  testWidgets('location deniedForever: dialog with Open settings',
      (tester) async {
    await _bigView(tester);
    final location = FakeLocation()
      ..permission = LocationPermission.deniedForever;
    await tester.pumpWidget(_app(await mockPrefs(), location: location));
    await tester.tap(find.byKey(const ValueKey('fetchGpsButton')));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    await tester.tap(find.text('Open settings'));
    await tester.pumpAndSettle();
    expect(location.appSettingsOpened, 1);
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('location timeout: SnackBar', (tester) async {
    await _bigView(tester);
    final location = FakeLocation()..error = TimeoutException('slow');
    await tester.pumpWidget(_app(await mockPrefs(), location: location));
    await tester.tap(find.byKey(const ValueKey('fetchGpsButton')));
    await tester.pumpAndSettle();
    expect(find.text('Could not get location'), findsOneWidget);
  });

  testWidgets('camera permanently denied: dialog -> Open settings',
      (tester) async {
    await _bigView(tester);
    final photos = FakePhotos(const PhotoResult(PhotoStatus.permanentlyDenied));
    await tester.pumpWidget(_app(await mockPrefs(), photos: photos));
    await _takePhoto(tester);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.text('Camera permission needed'), findsOneWidget);
    await tester.tap(find.text('Open settings'));
    await tester.pumpAndSettle();
    expect(photos.settingsOpened, 1);
    expect(find.text('No photo yet'), findsOneWidget);
  });

  testWidgets('camera denied: SnackBar', (tester) async {
    await _bigView(tester);
    final photos = FakePhotos(const PhotoResult(PhotoStatus.denied));
    await tester.pumpWidget(_app(await mockPrefs(), photos: photos));
    await _takePhoto(tester);
    await tester.pumpAndSettle();
    expect(find.text('Camera permission denied'), findsOneWidget);
  });

  testWidgets('save: caption required, then entry on top and draft cleared',
      (tester) async {
    await _bigView(tester);
    final prefs = await mockPrefs();
    final location = FakeLocation();
    await tester.pumpWidget(_app(prefs, location: location));
    await _takePhoto(tester);
    location.gate!.complete(_fix);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('saveEntryButton')));
    await tester.pump();
    expect(find.text('Write a caption first'), findsOneWidget);
    expect(find.text('No entries yet'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('captionField')),
      'Morning latte',
    );
    await tester.tap(find.byKey(const ValueKey('saveEntryButton')));
    await tester.pumpAndSettle();

    expect(find.text('No entries yet'), findsNothing);
    expect(find.text('Morning latte'), findsOneWidget); // in the feed only
    expect(find.text('43.236900, 76.909900 · ±5 m'), findsOneWidget);
    // draft cleared
    expect(find.text('No photo yet'), findsOneWidget);
    expect(find.text('Location not fetched'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.byKey(const ValueKey('saveEntryButton')))
          .onPressed,
      isNull,
    );
    expect(prefs.getString('journal_entries'), contains('Morning latte'));
  });

  testWidgets('entry without GPS shows "No location"; newest first',
      (tester) async {
    await _bigView(tester);
    final location = FakeLocation()..error = StateError('no gps');
    await tester.pumpWidget(_app(await mockPrefs(), location: location));
    for (final caption in ['first', 'second']) {
      await _takePhoto(tester);
      await tester.pumpAndSettle();
      await tester.enterText(
          find.byKey(const ValueKey('captionField')), caption);
      await tester.tap(find.byKey(const ValueKey('saveEntryButton')));
      await tester.pumpAndSettle();
    }
    expect(find.text('No location'), findsNWidgets(2));
    expect(
      tester.getTopLeft(find.text('second')).dy,
      lessThan(tester.getTopLeft(find.text('first')).dy),
    );
  });

  testWidgets('tap on a saved entry opens the photo full screen',
      (tester) async {
    await _bigView(tester);
    final prefs = await mockPrefs();
    final journal = JournalProvider(prefs)..add(_entry('1', 'Latte art'));
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: journal,
        child: MaterialApp(
            home: JournalScreen(
          locationService: FakeLocation(),
          photoService: FakePhotos(),
        )),
      ),
    );
    final tile = find.byKey(const ValueKey('openEntry_1'));
    await tester.scrollUntilVisible(tile, 100,
        scrollable: find.byType(Scrollable).first);
    await tester.tap(tile);
    await tester.pumpAndSettle();

    expect(find.byType(PhotoViewerScreen), findsOneWidget);
    expect(find.byType(InteractiveViewer), findsOneWidget); // zoom
    expect(find.text('43.236900, 76.909900 · ±5 m'), findsOneWidget);
    expect(find.text('2026-12-12 14:05'), findsOneWidget);

    await tester.tap(find.byType(BackButton)); // top-left back arrow
    await tester.pumpAndSettle();
    expect(find.byType(PhotoViewerScreen), findsNothing);
  });

  testWidgets('swipe to delete + UNDO', (tester) async {
    await _bigView(tester);
    final prefs = await mockPrefs();
    final journal = JournalProvider(prefs)..add(_entry('1', 'Latte art'));
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: journal,
        child: MaterialApp(
            home: JournalScreen(
          locationService: FakeLocation(),
          photoService: FakePhotos(),
        )),
      ),
    );
    expect(find.text('Latte art'), findsOneWidget);
    expect(find.text('2026-12-12 14:05'), findsOneWidget);

    await tester.drag(find.text('Latte art'), const Offset(-600, 0));
    await tester.pumpAndSettle();
    expect(find.text('Latte art'), findsNothing);
    expect(find.text('No entries yet'), findsOneWidget);
    expect(find.text('Entry deleted'), findsOneWidget);
    expect(prefs.getString('journal_entries'), isNot(contains('Latte art')));

    await tester.tap(find.text('UNDO'));
    await tester.pumpAndSettle();
    expect(find.text('Latte art'), findsOneWidget);
    expect(prefs.getString('journal_entries'), contains('Latte art'));
  });

  testWidgets('photo file is deleted only when UNDO is no longer possible',
      (tester) async {
    await _bigView(tester);
    final prefs = await mockPrefs();
    final photos = FakePhotos();
    final journal = JournalProvider(prefs)
      ..add(_entry('1', 'Keep me'))
      ..add(_entry('2', 'Delete me'));
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: journal,
        child: MaterialApp(
          home: JournalScreen(
            locationService: FakeLocation(),
            photoService: photos,
          ),
        ),
      ),
    );

    // Deleted + UNDO: the file stays.
    await tester.drag(find.text('Keep me'), const Offset(-600, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.text('UNDO'));
    await tester.pumpAndSettle();
    expect(photos.deleted, isEmpty);

    // Deleted, SnackBar times out: the file is removed.
    await tester.drag(find.text('Delete me'), const Offset(-600, 0));
    await tester.pumpAndSettle();
    expect(photos.deleted, isEmpty, reason: 'UNDO is still on screen');
    await tester.pump(const Duration(seconds: 10)); // SnackBar closes
    await tester.pumpAndSettle();
    expect(photos.deleted, ['/fake/2.jpg']);
  });

  testWidgets('trash button deletes an entry, UNDO brings it back',
      (tester) async {
    await _bigView(tester);
    final prefs = await mockPrefs();
    final journal = JournalProvider(prefs)..add(_entry('1', 'Latte art'));
    await _pumpJournal(tester, journal, FakePhotos());

    await tester.tap(find.byKey(const ValueKey('deleteEntry_1')));
    await tester.pumpAndSettle();
    expect(find.text('Latte art'), findsNothing);
    expect(find.text('Entry deleted'), findsOneWidget);

    await tester.tap(find.text('UNDO'));
    await tester.pumpAndSettle();
    expect(find.text('Latte art'), findsOneWidget);
  });

  testWidgets('trash button on the full-screen photo deletes the entry',
      (tester) async {
    await _bigView(tester);
    final prefs = await mockPrefs();
    final journal = JournalProvider(prefs)
      ..add(_entry('1', 'Keep me'))
      ..add(_entry('2', 'Latte art'));
    await _pumpJournal(tester, journal, FakePhotos());

    await tester.tap(find.byKey(const ValueKey('openEntry_2')));
    await tester.pumpAndSettle();
    expect(find.byType(PhotoViewerScreen), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('deletePhoto')));
    await tester.pumpAndSettle();
    expect(find.byType(PhotoViewerScreen), findsNothing);
    expect(find.text('Latte art'), findsNothing);
    expect(find.text('Keep me'), findsOneWidget);
    expect(find.text('Entry deleted'), findsOneWidget);
    expect(journal.entries.map((e) => e.id), ['1']);
  });

  testWidgets('Clear All asks first; Cancel keeps, Clear + UNDO, then files go',
      (tester) async {
    await _bigView(tester);
    final prefs = await mockPrefs();
    final photos = FakePhotos();
    final journal = JournalProvider(prefs);
    await _pumpJournal(tester, journal, photos);
    expect(find.text('Clear All'), findsNothing); // nothing to clear

    journal
      ..add(_entry('1', 'First'))
      ..add(_entry('2', 'Second'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Clear All'));
    await tester.pumpAndSettle();
    expect(find.text('Clear the photo journal?'), findsOneWidget);
    expect(
      find.text('All 2 entries and their photos will be deleted.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(journal.entries, hasLength(2));

    await tester.tap(find.text('Clear All'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('confirmClearJournal')));
    await tester.pumpAndSettle();
    expect(find.text('No entries yet'), findsOneWidget);
    expect(find.text('Photo journal cleared'), findsOneWidget);
    expect(prefs.getString('journal_entries'), '[]');
    expect(photos.deleted, isEmpty, reason: 'UNDO is still on screen');

    await tester.tap(find.text('UNDO'));
    await tester.pumpAndSettle();
    expect(journal.entries.map((e) => e.caption), ['Second', 'First']);
    expect(photos.deleted, isEmpty);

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
          final location = FakeLocation();
          await tester.pumpWidget(_app(
            prefs,
            location: location,
            textScale: scale,
            mode: dark ? ThemeMode.dark : ThemeMode.light,
          ));
          await _takePhoto(tester);
          location.gate!.complete(_fix);
          await tester.pumpAndSettle();
          expect(find.text('±5 m'), findsOneWidget);
          expect(tester.takeException(), isNull);
        });
      }
    }
  }
}
