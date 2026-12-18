# Защита LAB 12 (Bean & Brew): BLoC и Cubit

## Где что лежит
Пакеты `flutter_bloc: ^8.1.3`, `equatable: ^2.0.5` (`pubspec.yaml`). Других новых пакетов нет.

| Требование | Файл / класс / метод |
|---|---|
| Состояния авторизации (Equatable, неизменяемые) | `lib/blocs/auth/auth_state.dart`: `AuthInitial`, `AuthLoading`, `AuthSuccess(username, email)`, `AuthError(message)`, у каждого `props` |
| `AuthCubit.login(email, password)` | `lib/blocs/auth/auth_cubit.dart`: проверка `student@narxoz.kz` / `123456`, `emit(AuthLoading)`, `Future.delayed(1500 ms)`, затем `AuthSuccess` или `AuthError` |
| Экран 1: Login с `BlocConsumer` | `lib/screens/login_screen.dart`: `Form` (email, пароль с показать/скрыть), `listener` (красный floating SnackBar при `AuthError`, `pushReplacement` на меню при `AuthSuccess`), `builder` (кнопка `loginButton` заменяется на `CircularProgressIndicator` при `AuthLoading`) |
| События корзины | `lib/blocs/cart/cart_event.dart`: `AddProductEvent(Product)`, `RemoveProductEvent(productId)`, `ClearCartEvent()`; для UI ещё `RemoveLineEvent`, `ChangeQuantityEvent`, `RestoreCartEvent` (UNDO) |
| Состояние корзины | `lib/blocs/cart/cart_state.dart`: `CartState(items, totalPrice, count)`, `contains(id)`, Equatable |
| `CartBloc` | `lib/blocs/cart/cart_bloc.dart`: `on<Event>(handler)` + `emit(new CartState)`, `onChange` сохраняет корзину в prefs |
| Кнопки Add в каталоге | `product_list_screen.dart` (`_toggleCart`), `product_detail_screen.dart` (`_addToCart`): `context.read<CartBloc>().add(AddProductEvent(...))` |
| Иконка корзины со счётчиком | `product_list_screen.dart`, AppBar: `BlocBuilder<CartBloc, CartState>(buildWhen: (a, b) => a.count != b.count)` вокруг `Badge` |
| Экран 3: корзина | `lib/screens/cart_screen.dart`: строки, кнопка удаления (`RemoveLineEvent`), итог (`state.totalPrice`), **Clear All** (общая кнопка из `lib/widgets/clear_all.dart`: сначала вопрос Cancel / Clear `confirmClearAll`, потом `ClearCartEvent`), UNDO (`RestoreCartEvent`) |
| Где стоят провайдеры | `lib/main.dart`: `MultiBlocProvider(AuthCubit, CartBloc)` выше `MaterialApp`, внутри `MultiProvider(Settings, Notes, Favorites)` |
| Выход | `profile_screen.dart`: карточка с e-mail (`ValueKey('accountEmail')`) и кнопка **Log out** (`ValueKey('logoutButton')`) -> `AuthCubit.logout()` -> `pushAndRemoveUntil(LoginScreen)` |

Дополнительно:
- `CartItem` теперь неизменяемый (`final` поля, `copyWith`, Equatable), `Drink` сравнивается по `id`.
- `CartProvider` удалён, вся корзина переехала в `CartBloc` (ключ `cart_items` и формат JSON те же, что в LAB 11).
- Сессия (обновлено к финалу): email и токен лежат в зашифрованном хранилище `flutter_secure_storage`
  (`lib/services/session_storage.dart`: Keychain на iOS, KeyStore на Android). `main()` читает сессию до `runApp`:
  есть сессия, значит старт в `AuthSuccess` без экрана входа. `logout()` удаляет её.
- Пароль нигде не хранится.

## Демонстрация
1. Открой приложение без сохранённой сессии: экран **Bean & Brew** с формой и подсказкой `Demo: student@narxoz.kz / 123456`.
2. Введи верный email и неверный пароль (например `wrong123`), нажми **Log in**: спиннер, потом красный floating SnackBar
   «Wrong email or password», остаёмся на экране входа.
3. Введи `123456`: спиннер вместо кнопки (~1,5 с), затем открывается меню.
4. Добавь 2 напитка в корзину (значок корзины): на иконке в AppBar счётчик 2.
5. Открой корзину: убери одну строку (счётчик и **Total** обновились), нажми **Clear All** (UNDO возвращает).
6. Назад в меню: счётчик 0 (бейдж скрыт).
7. Иконка профиля -> **Log out**: экран входа. Корзина и избранное остались (они принадлежат устройству).
8. Закрой приложение после входа и открой снова: сразу меню (запомнился только email).
9. LAB 10 и LAB 11 работают: меню по HTTP (режим полёта даёт экран ошибки и Retry), тема, имя и заметки сохраняются.

## Вопросы и ответы
**`BlocBuilder`, `BlocListener`, `BlocConsumer`: в чём разница?**
`BlocBuilder` перестраивает виджеты по состоянию (`builder` должен быть чистой функцией, без побочных эффектов).
`BlocListener` вызывает `listener` один раз на смену состояния: для разовых действий (SnackBar, навигация, диалог),
ничего не рисует. `BlocConsumer` это оба сразу: и `listener`, и `builder`. На экране входа нужен именно он:
SnackBar и переход это listener, замена кнопки на спиннер это builder.

**Зачем Equatable?**
Bloc сравнивает новое состояние со старым через `==`. Без Equatable у двух `AuthError('x')` разные адреса в памяти,
и они считались бы разными. С `props` равные по данным состояния равны: `emit` равного состояния игнорируется
(кроме самого первого), `BlocBuilder` не перестраивается зря, а в тестах можно писать
`expect(state, const AuthError('x'))` и `emitsInOrder([...])`.

**Cubit и Bloc: что выбрать?**
Cubit это методы: `cubit.login(...)` и внутри `emit(...)`. Меньше кода, подходит для простого потока, поэтому
авторизация это `AuthCubit`. Bloc это события: `bloc.add(Event)`, обработчик `on<Event>` решает, какое состояние
выдать. Каждое изменение это именованный объект, видно историю (`onEvent`, `onTransition`), легко логировать и
тестировать. Корзина имеет много действий (add, remove, clear, quantity, restore), поэтому это `CartBloc`.

**Почему состояния неизменяемые?**
Если менять один и тот же объект (`items.add(...)`), старое и новое состояние это один и тот же объект,
`==` всегда `true`, и UI не узнает о смене. Новый объект на каждое изменение даёт сравнение, предсказуемость
(состояние не изменит случайный виджет) и простой UNDO: достаточно сохранить прошлый список. Поэтому `final` поля,
`copyWith` у `CartItem` и `List.unmodifiable` в `CartState`.

**Что делает `emit`?**
Кладёт новое состояние в поток (`stream`) блока. Если оно равно текущему, ничего не происходит. Иначе блок
вызывает `onChange` (у нас там сохранение корзины), и все `BlocBuilder` / `BlocListener` получают новое состояние.
`emit` можно вызывать только из обработчика события или метода Cubit.

**Что такое `on<Event>`?**
Регистрация обработчика события в конструкторе Bloc: `on<AddProductEvent>(_onAdd)`. Обработчик получает событие и
`Emitter`; по событию он считает новое состояние и вызывает `emit(CartState(...))`. События обрабатываются по очереди.

**Где стоит `BlocProvider` и почему?**
В `main.dart`, выше `MaterialApp`. Тогда любой экран и любой маршрут (меню, деталь, корзина, профиль) находит один и
тот же `AuthCubit` и `CartBloc` через `context.read`. Если поставить ниже, то у каждого Navigator-маршрута
контекст был бы без блока, и экран, открытый через `Navigator.push`, не нашёл бы его.

**`context.read<CartBloc>().add(...)` и `BlocBuilder`: когда что?**
`read` это разовое обращение без подписки: в обработчиках нажатий (`onPressed`) отправляем событие. `BlocBuilder`
(или `context.watch`) подписывается на состояние и перестраивает виджет: им показываем счётчик, список, итог.
`read` внутри `build` для отображения не годится: экран не обновится.

**Что такое `buildWhen`?**
Условие `(previous, current) => bool`: перестраивать ли `builder`. У бейджа корзины
`buildWhen: (a, b) => a.count != b.count`, поэтому он не перерисовывается, если изменилась только цена или
порядок строк, а число позиций то же.

**Почему Provider остался для избранного, темы и заметок?**
Это простое общее состояние без бизнес-правил: переключатель, список id, список заметок. `ChangeNotifier` проще,
чем писать события. BLoC нужен там, где есть поток действий и правила: вход (состояния загрузка / успех / ошибка) и корзина
(слияние позиций, минимум 1 штука, UNDO, сохранение). Оба подхода уживаются: оба сидят выше `MaterialApp`.

**Почему пароль не сохраняется и где лежит токен?**
`SharedPreferences` это открытый текст: на рутованном телефоне его можно прочитать. Поэтому токен и email лежат в
зашифрованном хранилище ОС через `flutter_secure_storage`, а пароль не сохраняется совсем. Сервера авторизации в проекте
нет, поэтому токен создаётся в приложении; в реальном его выдал бы сервер.
