# Защита LAB 11 (Bean & Brew): локальное хранилище

## Где что лежит
Пакет `shared_preferences: ^2.2.2`. Все ключи в одном месте: `lib/services/local_storage.dart`.

| Требование | Ключ | Файл / метод |
|---|---|---|
| Тёмная тема, переключатель | `app_theme_dark_mode` (bool) | `ProfileScreen` (`SwitchListTile` «Dark mode») -> `SettingsProvider.setDarkMode` |
| Загрузка темы до `runApp()` | | `main()` в `lib/main.dart`: `WidgetsFlutterBinding.ensureInitialized()`, `await SharedPreferences.getInstance()`, `runApp(CoffeeApp(prefs: prefs))`. `MaterialApp(theme, darkTheme, themeMode)` |
| Имя пользователя | `user_display_name` (String) | `TextField` + кнопка **Save** -> `SettingsProvider.saveDisplayName`; геттер `displayName` = `getString(...) ?? 'Guest User'` |
| Заметки | `notes_list` (String с JSON) | `NoteItem` (`toJson`, `factory fromJson`), `NotesProvider.add / toggle / remove / restore`, каждый метод вызывает `_save()` = `jsonEncode(list.map(toJson).toList())` |
| Холодный рестарт | | `SettingsProvider` и `NotesProvider` читают prefs в конструкторе, поэтому данные есть уже на первом кадре |
| Корзина и избранное (бонус) | `cart_items`, `favorite_ids` | `CartBloc(prefs:)` (до LAB 12 `CartProvider`), `FavoritesProvider(prefs:)`; `Drink/CartItem.toJson/fromJson` |

Экран один: **Profile & Notes** (иконка с человечком в AppBar меню): шапка «Hello, <имя>», поле имени + Save,
переключатель Dark mode, поле «New note» + список (чекбокс, зачёркивание, удаление свайпом влево или корзинкой, с UNDO).
Добавление: новая заметка вставляется в начало (`insert(0, ...)`), `id` это время в микросекундах, дата
`2026-12-01 14:30` форматируется вручную (без пакета `intl`).

Меню (`ProductService`) на диск НЕ кэшируется, это нарочно: иначе в режиме полёта вместо экрана ошибки
с **Retry Connection** (LAB 10) показывалась бы старая копия.

## Демонстрация
1. Открой экран **Profile & Notes**: в шапке «Hello, Guest User».
2. Введи имя (например Ann), нажми **Save**: SnackBar «Name saved», шапка «Hello, Ann».
3. Включи **Dark mode**: тема меняется сразу.
4. Добавь 2 заметки (новая сверху), отметь одну галочкой. Удали одну и нажми UNDO.
5. Вернись в меню: добавь напиток в корзину, отметь сердечком другой.
6. Смахни приложение из списка недавних (force-kill) и открой снова.
7. Результат: сразу тёмная тема (без белой вспышки), имя Ann, обе заметки с отметкой, корзина и избранное на месте.
8. LAB 10 всё ещё работает: включи режим полёта, перезапусти приложение: экран ошибки и **Retry Connection**;
   выключи режим полёта, нажми Retry: меню загрузилось (а имя, заметки и корзина при этом остались).

## Вопросы и ответы
**SharedPreferences и Keychain / KeyStore: в чём разница?**
`shared_preferences` хранит данные открытым текстом: на Android это XML-файл в
`/data/data/<package>/shared_prefs`, на iOS это plist `NSUserDefaults`, на вебе `localStorage`.
Они не зашифрованы, на рутованном телефоне или в бэкапе их можно прочитать. Поэтому пароли, токены и ключи
там хранить нельзя. Для секретов есть `flutter_secure_storage`: он кладёт данные в iOS Keychain и Android
KeyStore (шифрование). SharedPreferences подходит для настроек: тема, имя, флаги.

**Зачем `WidgetsFlutterBinding.ensureInitialized()` до `runApp()`?**
`getInstance()` обращается к нативной части через platform channel. Канал работает, только когда движок
Flutter уже связан с приложением (binding). `runApp()` создаёт binding сам, но мы вызываем плагин ДО
`runApp()`, поэтому вызываем `ensureInitialized()` вручную. Без него будет ошибка «Binding has not yet been initialized».

**Почему тема загружается в `main()`, а не в `initState`?**
Чтение prefs асинхронное. Если читать его после старта, первый кадр рисуется светлым, а затем тема
переключается: белая вспышка. Мы ждём `await getInstance()` ДО `runApp()`, и `SettingsProvider` получает
готовый объект: `isDarkMode` читается синхронно, первый кадр уже тёмный.

**Почему `jsonEncode` / `toJson`?**
Prefs умеют хранить только примитивы: `bool`, `int`, `double`, `String` и `List<String>`. Список объектов
`NoteItem` так не сохранить. Превращаем каждую заметку в `Map` (`toJson`), весь список кодируем в одну
строку (`jsonEncode`), а при чтении `jsonDecode` + `NoteItem.fromJson` собирают объекты обратно.

**Что делает `??`?**
Оператор «если слева null, возьми справа». `prefs.getString('user_display_name') ?? 'Guest User'`:
пока имя не сохранено, `getString` вернёт `null`, и в шапке будет `Guest User`. В `fromJson` то же самое
защищает от отсутствующих полей (`json['title']?.toString() ?? ''`).

**Почему `getInstance()` асинхронный?**
Первый раз он читает файл с диска / обращается к нативной платформе, это не мгновенно, поэтому возвращает
`Future`. После `await` все чтения (`getString`, `getBool`) уже синхронные, из кэша в памяти. Записи
(`setString`) снова возвращают `Future`.

**Почему меню не кэшируется на диск?**
Кэш скрыл бы ошибку сети: в режиме полёта приложение показало бы старое меню, а не экран ошибки с Retry,
которого требует LAB 10. Мы храним только пользовательские данные (имя, тему, заметки, корзину, избранное).

**Что если JSON в prefs повреждён?**
`NotesProvider._load` и `CartBloc._load` оборачивают `jsonDecode` в `try/catch`: при ошибке список
пустой, приложение не падает (есть тесты).

**Ограничения SharedPreferences, чем отличается от Hive / sqflite?**
Это маленькое хранилище «ключ-значение»: подходит для настроек и небольших списков. Весь список заметок
перезаписывается целиком при каждом изменении, нет запросов, фильтров, индексов и связей, нет миграций,
большие объёмы данных замедляют запуск. Для больших или связанных данных берут Hive (быстрая NoSQL-база,
объекты через адаптеры) или sqflite / drift (SQLite с запросами `SELECT`, индексами, связями).

**Почему при запуске нет белой вспышки даже до Flutter?**
Пока движок Flutter загружается, Android показывает свой экран запуска. Его фон
(`android/app/src/main/res/values/colors.xml`, `launch_bg`) сделан кофейно-коричневым
и для светлой, и для тёмной темы (`values*/styles.xml`, `values-v31` для Android 12+).
А тема самого приложения уже известна до `runApp()`, поэтому первый кадр Flutter сразу тёмный.
