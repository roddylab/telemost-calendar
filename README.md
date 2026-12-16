<p align="right"><b>Русский</b> | <a href="README.en.md">English</a></p>

<p align="center"><img src="docs/icon.png" width="112" alt=""></p>

<h1 align="center">Интеграция Яндекс Телемост в календарь MacOS</h1>

<p align="center">В поле видеовызова Календаря macOS появляется «Яндекс Телемост». Выберите его, и в событии будет ссылка на новую встречу.</p>

<p align="center">
  <img src="https://img.shields.io/badge/macOS-13%2B-black" alt="macOS 13+">
  <img src="https://img.shields.io/github/license/roddylab/telemost-calendar" alt="Лицензия MIT">
</p>

<p align="center">
  <img src="docs/calendar-menu.png" width="376" alt="Меню видеовызова в Календаре: Нет, FaceTime, Яндекс Телемост">
</p>

## Как это работает

1. Откройте приложение «Телемост для Календаря» и войдите рабочим аккаунтом Яндекс 360.
2. В событии Календаря нажмите на значок камеры в поле «Место или видеовызов» и выберите «Яндекс Телемост».
3. Календарь получит новую встречу: в событии появятся ссылка, кнопка «Открыть» и данные для звонка по SIP.

<p align="center">
  <img src="docs/calendar-event.png" width="390" alt="Событие со ссылкой на встречу в Телемосте и данными для SIP">
</p>

Держать приложение открытым не нужно: Календарь сам вызывает расширение. В приложении можно выбрать зал ожидания для новых встреч.

## Требования

- macOS 13 Ventura или новее.
- Рабочий аккаунт Яндекс 360 для бизнеса. Для личных аккаунтов API Телемоста отвечает ошибкой `ApiRestrictedToOrganizations`.

## Установка

Готовая сборка с нотаризацией появится в [Releases](https://github.com/roddylab/telemost-calendar/releases). Пока приложение собирается из исходников, нужен Xcode 16 или новее:

```bash
git clone https://github.com/roddylab/telemost-calendar.git && cd telemost-calendar
cp Config/Local.example.xcconfig Config/Local.xcconfig
```

Впишите в `Config/Local.xcconfig` свою команду разработчика (`DEVELOPMENT_TEAM`), затем:

```bash
xcodebuild -project TelemostCalendar.xcodeproj -scheme TelemostCalendar -configuration Release -derivedDataPath build build
cp -R build/Build/Products/Release/TelemostCalendar.app /Applications/
```

Откройте «Телемост для Календаря» из «Программ» и нажмите «Войти через Яндекс».

## Конфиденциальность

Токен Яндекса хранится только на вашем Mac, и доступ к нему есть только у приложения и расширения. Приложение обращается только к `oauth.yandex.ru`, `cloud-api.yandex.net` и `login.yandex.ru`, не отправляет аналитику и не читает события календаря. Отозвать доступ можно в аккаунте Яндекса: «Безопасность», затем «Устройства и доступы».

## Неполадки

**В меню нет «Яндекс Телемоста».** Откройте приложение хотя бы раз и перезапустите Календарь. Проверить, видит ли система расширение:

```bash
pluginkit -m -p com.apple.calendar.virtualconference
```

**Календарь пишет «Время запроса истекло».** Так Календарь называет любую ошибку расширения. Если дело во входе или в типе аккаунта, сразу откроется приложение и объяснит, что сделать. Иначе проверьте интернет и нажмите «Повторить».

## Разработка

Тесты: `swift test --package-path Packages/TelemostKit`. Структура проекта описана в `project.yml` ([XcodeGen](https://github.com/yonaskolb/XcodeGen)). Тег `vX.Y.Z` собирает, подписывает и нотаризует DMG в GitHub Actions (`.github/workflows/release.yml`).

## Оговорка

Неофициальное приложение, не связано с Яндексом. Яндекс и Телемост — товарные знаки их владельцев. Лицензия [MIT](LICENSE).
