# Защита LAB 13 (Bean & Brew): камера, галерея и GPS

## Где что лежит
Пакеты (`pubspec.yaml`): `image_picker ^1.2.4`, `geolocator ^14.2.0`, `permission_handler 12.0.0`,
`path_provider ^2.1.6`.

| Требование | Файл / класс / метод |
|---|---|
| Разрешения Android | `android/app/src/main/AndroidManifest.xml`: `INTERNET`, `CAMERA`, `ACCESS_FINE_LOCATION`, `ACCESS_COARSE_LOCATION`, `READ_MEDIA_IMAGES`, `READ_EXTERNAL_STORAGE` с `android:maxSdkVersion="32"`, `<uses-feature android.hardware.camera android:required="false"/>` |
| Описания для iOS | `ios/Runner/Info.plist`: `NSCameraUsageDescription`, `NSPhotoLibraryUsageDescription`, `NSLocationWhenInUseUsageDescription`, `CFBundleDisplayName = Bean & Brew`. Папка `ios/` сгенерирована командой `flutter create --platforms=ios` |
| Проверка включён ли GPS | `LocationService.isServiceEnabled()` (`Geolocator.isLocationServiceEnabled()`), `LocationService.fetch()`; экран `journal_screen.dart`, `_fetchLocation()`: SnackBar с действием **Settings** -> `openLocationSettings()` |
| Камера / галерея | `lib/services/photo_service.dart`, `PhotoService.pick(ImageSource)`: `imageQuality: 80`, `maxWidth: 1080`, результат `PhotoResult(status, path)` со статусами `ok / cancelled / denied / permanentlyDenied` |
| Запрос разрешения камеры | `PhotoService.pick`: на Android/iOS перед `ImageSource.camera` вызывается `Permission.camera.request()`; `isPermanentlyDenied` -> диалог **Open settings** -> `openAppSettings()`; `denied` -> SnackBar. На web этот шаг пропускается (браузер спрашивает сам) |
| Камера в браузере | `lib/screens/web_camera_screen.dart` (только web, пакет `camera`). Выбор объектива в `lib/services/camera_lenses.dart` (`CameraLenses`): по имени камеры (`Back Camera`, `Back Ultra Wide Camera`, `Front Camera`) открывается основная задняя; кнопка смены камеры переключает фронтальная / задняя за одно нажатие (`flipTarget`); кнопки **0.5× / 1× / 2×** и щипок (`onScaleUpdate`) как в обычной камере, `choose()` решает, сменить объектив или приблизить. Зум браузера `setZoomLevel`, если браузер его не умеет, превью увеличивается `Transform.scale`, а снимок обрезается по центру (`lib/services/image_crop.dart`) |
| Копия фото | `PhotoService._keep`: файл из кэша копируется в `getApplicationDocumentsDirectory()/journal/<timestamp>.jpg` (на web не копируется) |
| Превью | `lib/widgets/journal_photo.dart`, `JournalPhoto`: `Image.file(File(path))`, на web `Image.network`, `errorBuilder` для битого файла; рамка `ClipRRect(radius 16)` 4:3, иконка `photo_camera_outlined` и «No photo yet», если фото нет |
| Геолокация | `lib/services/location_service.dart`: `checkPermission` -> `requestPermission` (если `denied`) -> `deniedForever`: диалог **Open settings** (`Geolocator.openAppSettings()`) -> `getCurrentPosition(locationSettings: LocationSettings(accuracy: high, timeLimit: 15 s))`. Ошибки превращаются в `LocationException(reason)`: `serviceDisabled / denied / deniedForever / timeout / other` |
| Показ координат | `journal_screen.dart`, `_locationPanel`: спиннер `CircularProgressIndicator`, потом Latitude / Longitude (6 знаков), Accuracy `±N m`, Altitude, Time. Автоматически после фото и по кнопке **Fetch Current GPS Location** (кнопка отключена на время запроса) |
| Лента дневника | `journal_screen.dart`: поле Caption, **Save Entry to Diary** (неактивна без фото; пустая подпись -> SnackBar), запись добавляется сверху, после сохранения черновик (фото, подпись, координаты) очищается. Удаление записи: кнопка-корзина в строке (`ValueKey('deleteEntry_<id>')`), корзина на полноэкранном фото (`PhotoViewerScreen` закрывается с `true`) или свайп `Dismissible`, всегда с UNDO. **Clear All** рядом с заголовком Diary: вопрос Cancel / Clear, UNDO (`JournalProvider.clear` / `restoreAll`), файлы фото удаляются только когда UNDO уже недоступно. Пустое состояние «No entries yet» |
| Модель | `lib/models/journal_entry.dart`: `JournalEntry` (Equatable, `toJson`/`fromJson`, координаты необязательные) |
| Состояние и хранение | `lib/providers/journal_provider.dart`: `add` (в начало), `remove`, `restore` (UNDO), JSON в `shared_preferences`, ключ `journal_entries` (`local_storage.dart`); битый JSON -> пустой список. Регистрация в `main.dart` (`MultiProvider`) |
| Вход на экран | `profile_screen.dart`: плитка **Photo Journal** (`ValueKey('journalTile')`) -> `Navigator.push(JournalScreen)` |
| Тесты | `test/journal_provider_test.dart` (модель, провайдер), `test/journal_screen_test.dart` (экран с подставными сервисами, переполнение 320/390/1024 x 1.0/1.5 x светлая/тёмная) |

`JournalScreen` принимает необязательные `LocationService` и `PhotoService`: в тестах подставляются фейки, плагины не нужны.

## Демонстрация на эмуляторе Android
1. Запусти эмулятор (Pixel, API 33+). Сбрось разрешения перед показом:
   `adb shell pm reset-permissions -p com.example.coffee_house` (после этого приложение снова спросит всё с нуля).
2. Задай координаты: кнопка `...` в панели эмулятора (Extended Controls) -> **Location** -> введи точку, например Narxoz University, Алматы
   (примерно 43.2129, 76.8913) -> **Set location**.
3. Войди (`student@narxoz.kz` / `123456`) -> иконка профиля -> плитка **Photo Journal**.
4. **Take Photo**: системный запрос камеры -> **While using the app**. Камера эмулятора показывает виртуальную
   3D-комнату. Сделай снимок и подтверди: превью появилось, затем спиннер, затем Latitude / Longitude / Accuracy
   (первый запрос геопозиции тоже спросит разрешение).
5. Напиши подпись, **Save Entry to Diary**: запись сверху ленты с миниатюрой, координатами и временем. Поля очистились.
6. Смахни запись влево: SnackBar **UNDO** возвращает её. Перезапусти приложение: записи на месте.
7. **Pick Gallery**: выбор из галереи эмулятора; отмена выбора ничего не ломает.
8. Выключи Location в шторке эмулятора -> **Fetch Current GPS Location**: SnackBar «Location services are off»,
   кнопка **Settings** открывает системные настройки GPS.
9. «Don't ask again»: сбрось разрешения (шаг 1), нажми **Take Photo** -> **Deny**; ещё раз **Take Photo** -> снова
   **Deny** (после второго отказа Android больше не показывает диалог). Третье нажатие: системного окна нет,
   приложение показывает свой диалог «Camera permission needed» -> **Open settings** -> там включить Camera.
   Аналогично для геолокации (`deniedForever`).

## Вопросы и ответы
**Зачем `NSCameraUsageDescription` на iOS?**
Без этой строки в `Info.plist` iOS при первом обращении к камере завершает приложение сразу (SIGABRT), а App Store
отклоняет сборку при ревью. Текст из ключа показывается в системном запросе («Bean & Brew would like to access the
camera» + наше объяснение), поэтому он должен ясно говорить, зачем доступ. То же для `NSPhotoLibraryUsageDescription`
и `NSLocationWhenInUseUsageDescription`.

**Что значит «Don't ask again» на Android?**
После двух отказов (на Android 11+ достаточно второго) система больше не показывает диалог. `permission_handler`
возвращает статус `permanentlyDenied` (в `geolocator` это `deniedForever`), а `request()` отвечает мгновенно и без
окна. Включить разрешение может только пользователь в настройках приложения. Поэтому приложение обязано объяснить
причину и открыть настройки: `openAppSettings()`. Иначе кнопка просто «не работает».

**Зачем сжимать фото (`imageQuality`, `maxWidth`)?**
Снимок камеры бывает 4000x3000 пикселей и 5-10 МБ. Несжатое фото съедает память при декодировании (4000x3000x4 байта =
около 48 МБ в RAM), место на диске и трафик при отправке на сервер. 1080 px по ширине и качество 80 это визуально то же
самое для экрана телефона, но в разы меньше.

**Опасные и обычные разрешения?**
Обычные (normal), например `INTERNET`, выдаются автоматически при установке и пользователь их не видит. Опасные
(dangerous), например `CAMERA`, `ACCESS_FINE_LOCATION`, дают доступ к приватным данным: с Android 6 их надо запрашивать
в рантайме, а пользователь может отказать или отозвать в настройках. Поэтому в манифесте разрешение объявляют, а в
коде проверяют и запрашивают.

**FINE и COARSE?**
`ACCESS_FINE_LOCATION` это GPS, точность единицы метров. `ACCESS_COARSE_LOCATION` это сеть / Wi-Fi, точность
сотни метров. С Android 12 пользователь может дать только приблизительную точность, поэтому объявляют оба.

**`READ_MEDIA_IMAGES` и `READ_EXTERNAL_STORAGE`?**
До Android 13 (API 32) чтение чужих фото требовало `READ_EXTERNAL_STORAGE`, поэтому он с `maxSdkVersion="32"`.
С Android 13 доступ к картинкам даёт `READ_MEDIA_IMAGES`. Лучший вариант это системный Photo Picker (его и использует
`image_picker` на новых Android): пользователь выбирает фото сам, приложению разрешение на всю галерею не нужно.

**Зачем копировать фото в папку документов?**
`image_picker` кладёт файл в кэш (временная папка): система может очистить его в любой момент, и запись дневника
останется с битой ссылкой. `getApplicationDocumentsDirectory()` хранится, пока приложение установлено.

**Почему `Image.file`, а не `Image.network`?**
Фото это локальный файл на устройстве (путь), а не URL: `Image.file(File(path))` читает его с диска без сети. На web
`dart:io` `File` недоступен, поэтому `JournalPhoto` там использует `Image.network(path)` (путь это blob-URL браузера).
`errorBuilder` показывает значок вместо падения, если файл удалён.

**Что будет, если геолокация (GPS) выключена?**
`Geolocator.isLocationServiceEnabled()` вернёт `false`. Разрешение при этом может быть выдано, но позиции нет.
Мы не пытаемся получить координаты, а показываем SnackBar с кнопкой **Settings**, которая вызывает
`Geolocator.openLocationSettings()`.

**`LocationAccuracy.high` и батарея?**
`high` включает GPS-чип: точнее (единицы метров), но дольше и сильнее разряжает батарею. `low` / `medium` используют сеть,
быстрее и экономнее, но точность сотни метров. Для отметки места фото берём `high` один раз, а не непрерывный поток.
`timeLimit: 15 с` не даёт ждать вечно (`TimeoutException` -> «Could not get location»).

**Почему `desiredAccuracy` устарел?**
В лабораторной написано `getCurrentPosition(desiredAccuracy: LocationAccuracy.high)`. В новых версиях `geolocator`
параметр убран в пользу `locationSettings: LocationSettings(accuracy: ..., timeLimit: ...)`: туда же собраны
платформенные настройки (`AndroidSettings`, `AppleSettings`) и лимит времени.

**Зачем проверять `mounted` после `await`?**
Пока ждём камеру или GPS (секунды), пользователь может закрыть экран. После `await` контекст и `State` могли быть
уничтожены, и `setState` или `ScaffoldMessenger.of(context)` бросят ошибку. Проверка `if (!mounted) return;` это
защита (и требование линтера `use_build_context_synchronously`).

**Почему на iPhone раньше фронтальная камера включалась только с 3-го нажатия?**
Safari показывает каждый объектив iPhone отдельной камерой (Back Camera, Back Ultra Wide Camera, Back Dual Wide Camera,
Back Triple Camera...). Старая кнопка шла по списку по очереди. Теперь `CameraLenses.flipTarget` сразу выбирает
фронтальную, а из фронтальной возвращает основную заднюю. Логика без плагина, поэтому покрыта тестами
(`test/web_camera_test.dart`, `test/web_camera_screen_test.dart` с подставной камерой).

**Почему `PhotoService` и `LocationService` отдельные классы?**
Плагины недоступны в тестах (нет платформы). Экран получает сервисы через конструктор, тесты подставляют фейки,
которые возвращают заранее заданный результат. Так проверяются все ветки (отказ навсегда, GPS выключен, таймаут)
без эмулятора.

## Что можно проверить только на устройстве
Реальные системные диалоги, «Don't ask again», открытие настроек, камера, GPS-фикс и копирование файла в папку документов.
Для iOS нужен Mac: `permission_handler` требует в `ios/Podfile` макросы `PERMISSION_CAMERA=1` и т. п.
(Podfile создаётся при первой сборке под iOS).
