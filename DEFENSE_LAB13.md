# Защита LAB 13 (Bean & Brew): камера, галерея и GPS

## Где что лежит
Пакеты (`pubspec.yaml`): `image_picker ^1.2.4`, `geolocator ^14.2.0`, `permission_handler 12.0.0`,
`path_provider ^2.1.6`.

| Требование | Файл / класс / метод |
|---|---|
| Разрешения Android | `android/app/src/main/AndroidManifest.xml`: `INTERNET`, `CAMERA`, `ACCESS_FINE_LOCATION`, `ACCESS_COARSE_LOCATION`, `READ_MEDIA_IMAGES`, `READ_EXTERNAL_STORAGE` с `android:maxSdkVersion="32"`, `<uses-feature android.hardware.camera android:required="false"/>` |
| Описания для iOS | `ios/Runner/Info.plist`: `NSCameraUsageDescription`, `NSPhotoLibraryUsageDescription`, `NSLocationWhenInUseUsageDescription`, `CFBundleDisplayName = Bean & Brew`. Папка `ios/` сгенерирована командой `flutter create --platforms=ios` |
| Проверка включён ли GPS | `LocationService.isServiceEnabled()` (`Geolocator.isLocationServiceEnabled()`), `LocationService.fetch()`; экран `new_entry_screen.dart`, `_locate()`: в карточке местоположения текст «Location is off» и кнопка **Settings** -> `openLocationSettings()` |
| Камера / галерея | `lib/services/photo_service.dart`, `PhotoService.pick(ImageSource)`: `imageQuality: 80`, `maxWidth` / `maxHeight: 1600`, `preferredCameraDevice: CameraDevice.rear`, результат `PhotoResult(status, path)` со статусами `ok / cancelled / denied / permanentlyDenied` |
| Запрос разрешения камеры | `PhotoService.pick`: на Android/iOS перед `ImageSource.camera` вызывается `Permission.camera.request()`; `isPermanentlyDenied` -> диалог **Open settings** -> `openAppSettings()`; `denied` -> SnackBar. На web этот шаг пропускается (браузер спрашивает сам) |
| Какая камера открывается | Своей камеры в приложении нет: **Camera** открывает обычное приложение камеры телефона (Android: системная камера, iOS: `UIImagePickerController`, в браузере телефона: `<input type="file" capture="environment">`). Зум, 0.5×, вспышку и смену камеры даёт сам телефон. На компьютере в браузере вместо камеры открывается выбор файла |
| Копия фото | `PhotoService._keep`: файл из кэша копируется в `getApplicationDocumentsDirectory()/journal/<timestamp>.jpg`; на web файлов нет, поэтому сжатые байты сохраняются как `data:image/jpeg;base64,...` |
| Превью | `new_entry_screen.dart`: рамка 4:3, пока фото нет: «No photo yet» и «Saved at 80% quality, max 1600 px», пока открыта камера: спиннер. Фото рисует `JournalPhoto` (`lib/widgets/journal_photo.dart`): `Image.file(File(path))`, на web `Image.memory` из `data:` URL, `errorBuilder` для битого файла. Крестик **Remove photo** убирает черновик |
| Геолокация | `lib/services/location_service.dart`: `checkPermission` -> `requestPermission` (если `denied`) -> `deniedForever`: кнопка **Settings** в карточке местоположения (`Geolocator.openAppSettings()`) -> `getCurrentPosition(locationSettings: LocationSettings(accuracy: high, timeLimit: 15 s))`. Ошибки превращаются в `LocationException(reason)`: `serviceDisabled / denied / deniedForever / timeout / other` |
| Показ координат | `new_entry_screen.dart`, `_locationCard`: GPS запускается сам при открытии экрана (`addPostFrameCallback` -> `_locate`), пока делается фото. Спиннер «Getting a GPS fix (high accuracy)…», потом широта и долгота (5 знаков) и `Accuracy ±N m`, кнопка **Refresh location**. При ошибке причина текстом и **Settings** (GPS выключен или запрещён навсегда) либо **Try again** |
| Лента дневника | `journal_screen.dart`: лента больших карточек (фото 16:10, подпись, координаты ± точность, время), новые сверху, пустое состояние «No entries yet». Кнопка **New entry** открывает `NewEntryScreen`: Camera / Gallery, превью, подпись (пустая -> «Coffee moment»), **Save entry** (без фото кнопка неактивна: «Add a photo first») добавляет запись и закрывает экран. Выход без сохранения удаляет файл черновика. Удаление записи: кнопка-корзина в строке (`ValueKey('deleteEntry_<id>')`), корзина на полноэкранном фото (`PhotoViewerScreen` закрывается с `true`) или свайп `Dismissible`, всегда с UNDO. **Clear All** над лентой: вопрос Cancel / Clear, UNDO (`JournalProvider.clear` / `restoreAll`), файлы фото удаляются только когда UNDO уже недоступно. |
| Модель | `lib/models/journal_entry.dart`: `JournalEntry` (Equatable, `toJson`/`fromJson`, координаты необязательные) |
| Состояние и хранение | `lib/providers/journal_provider.dart`: `add` (в начало), `remove`, `restore` (UNDO), JSON в `shared_preferences`, ключ `journal_entries` (`local_storage.dart`); битый JSON -> пустой список. Регистрация в `main.dart` (`MultiProvider`) |
| Вход на экран | `profile_screen.dart`: плитка **Photo Journal** (`ValueKey('journalTile')`) -> `Navigator.push(JournalScreen)` |
| Тесты | `test/journal_provider_test.dart` (модель, провайдер), `test/journal_photo_test.dart`, `test/journal_screen_test.dart` (лента и экран New entry с подставными сервисами: камера, галерея, отмена, отказы, ошибки GPS, удаление и UNDO, Clear All, переполнение 320/390/1024 x 1.0/1.5 x светлая/тёмная) |

`JournalScreen` принимает необязательные `LocationService` и `PhotoService` и передаёт их в `NewEntryScreen`: в тестах подставляются фейки, плагины не нужны.

## Демонстрация на эмуляторе Android
1. Запусти эмулятор (Pixel, API 33+). Сбрось разрешения перед показом:
   `adb shell pm reset-permissions -p com.example.coffee_house` (после этого приложение снова спросит всё с нуля).
2. Задай координаты: кнопка `...` в панели эмулятора (Extended Controls) -> **Location** -> введи точку, например Narxoz University, Алматы
   (примерно 43.2129, 76.8913) -> **Set location**.
3. Войди (`student@narxoz.kz` / `123456`) -> иконка профиля -> плитка **Photo Journal**: «No entries yet».
4. **New entry**: системный запрос геопозиции -> **While using the app**. Сразу спиннер «Getting a GPS fix…»,
   потом координаты и точность.
5. **Camera**: системный запрос камеры -> **While using the app**. Открывается обычная камера телефона (на эмуляторе
   виртуальная 3D-комната). Сделай снимок и подтверди: фото в рамке превью.
6. Напиши подпись, **Save entry**: экран закрылся, запись сверху ленты: большое фото, подпись, координаты, время.
7. Смахни запись влево: SnackBar **UNDO** возвращает её. Перезапусти приложение: записи на месте.
8. **New entry** -> **Gallery**: выбор из галереи эмулятора; отмена выбора ничего не ломает.
9. Выключи Location в шторке эмулятора -> **New entry**: «Location is off. Turn on GPS to tag the photo.»,
   кнопка **Settings** открывает системные настройки GPS. Запись можно сохранить и без координат.
10. «Don't ask again»: сбрось разрешения (шаг 1), **New entry** -> **Camera** -> **Deny**; ещё раз **Camera** -> снова
   **Deny** (после второго отказа Android больше не показывает диалог). Третье нажатие: системного окна нет,
   приложение показывает свой диалог «Camera is blocked» -> **Open Settings** -> там включить Camera.
   Аналогично для геолокации: «Location is blocked for Bean & Brew» и кнопка **Settings**.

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
около 48 МБ в RAM), место на диске и трафик при отправке на сервер. 1600 px по большей стороне и качество 80 это визуально то же
самое для экрана телефона, но файл 200-400 КБ.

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
`dart:io` `File` недоступен, а blob-URL браузера умирает после перезагрузки, поэтому фото хранится как `data:` URL и
`JournalPhoto` рисует его через `Image.memory`.
`errorBuilder` показывает значок вместо падения, если файл удалён.

**Что будет, если геолокация (GPS) выключена?**
`Geolocator.isLocationServiceEnabled()` вернёт `false`. Разрешение при этом может быть выдано, но позиции нет.
Мы не пытаемся получить координаты, а показываем в карточке местоположения причину и кнопку **Settings**, которая
вызывает `Geolocator.openLocationSettings()`.

**`LocationAccuracy.high` и батарея?**
`high` включает GPS-чип: точнее (единицы метров), но дольше и сильнее разряжает батарею. `low` / `medium` используют сеть,
быстрее и экономнее, но точность сотни метров. Для отметки места фото берём `high` один раз, а не непрерывный поток.
`timeLimit: 15 с` не даёт ждать вечно (`TimeoutException` -> «No GPS fix in time. Try again outside.»).

**Почему `desiredAccuracy` устарел?**
В лабораторной написано `getCurrentPosition(desiredAccuracy: LocationAccuracy.high)`. В новых версиях `geolocator`
параметр убран в пользу `locationSettings: LocationSettings(accuracy: ..., timeLimit: ...)`: туда же собраны
платформенные настройки (`AndroidSettings`, `AppleSettings`) и лимит времени.

**Зачем проверять `mounted` после `await`?**
Пока ждём камеру или GPS (секунды), пользователь может закрыть экран. После `await` контекст и `State` могли быть
уничтожены, и `setState` или `ScaffoldMessenger.of(context)` бросят ошибку. Проверка `if (!mounted) return;` это
защита (и требование линтера `use_build_context_synchronously`).

**Почему открывается обычная камера телефона, а не своя внутри приложения?**
`image_picker` вызывает системную камеру: на Android интент `ACTION_IMAGE_CAPTURE`, на iOS `UIImagePickerController`,
в браузере телефона `<input capture="environment">`. В ней уже есть зум, 0.5×, вспышка и смена камеры, и всё работает
одинаково на любом телефоне. Своя камера на `getUserMedia` (была раньше) зависела от браузера: Safari показывает каждый
объектив iPhone отдельной камерой, зум поддерживают не все. `preferredCameraDevice: CameraDevice.rear` просит заднюю
камеру, но это подсказка: телефон открывает свою камеру так, как привык пользователь.

**Почему `PhotoService` и `LocationService` отдельные классы?**
Плагины недоступны в тестах (нет платформы). Экран получает сервисы через конструктор, тесты подставляют фейки,
которые возвращают заранее заданный результат. Так проверяются все ветки (отказ навсегда, GPS выключен, таймаут)
без эмулятора.

## Что можно проверить только на устройстве
Реальные системные диалоги, «Don't ask again», открытие настроек, камера, GPS-фикс и копирование файла в папку документов.
Для iOS нужен Mac: `permission_handler` требует в `ios/Podfile` макросы `PERMISSION_CAMERA=1` и т. п.
(Podfile создаётся при первой сборке под iOS).
