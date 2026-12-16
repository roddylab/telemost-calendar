<p align="right"><b>Русский</b> | <a href="README.en.md">English</a></p>

<p align="center"><img src="docs/icon.png" width="112" alt=""></p>

<h1 align="center">Интеграция Яндекс Телемост в календарь MacOS</h1>

<p align="center">В поле видеовызова Календаря macOS появляется «Яндекс Телемост». Выберите его, и в событии будет ссылка на новую встречу.</p>

<p align="center">
  <a href="https://github.com/roddylab/telemost-calendar/releases/latest/download/TelemostCalendar.dmg">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="docs/download-dark.svg">
      <img src="docs/download-light.svg" alt="Скачать для macOS" height="56">
    </picture>
  </a>
</p>

<p align="center">
  <img src="https://img.shields.io/github/v/release/roddylab/telemost-calendar" alt="Версия">
  <img src="https://img.shields.io/badge/macOS-13%2B-black" alt="macOS 13+">
  <img src="https://img.shields.io/badge/Apple%20Silicon%20%7C%20Intel-universal-blue" alt="Apple Silicon и Intel">
  <img src="https://img.shields.io/github/license/roddylab/telemost-calendar" alt="Лицензия MIT">
</p>

<p align="center">
  <img src="docs/calendar-menu.png" width="376" alt="Меню видеовызова в Календаре: Нет, FaceTime, Яндекс Телемост">
</p>

## Как это работает

1. Откройте приложение «Интеграция Яндекс Телемост в календарь MacOS» и войдите рабочим аккаунтом Яндекс 360.
2. В событии Календаря нажмите на значок камеры в поле «Место или видеовызов» и выберите «Яндекс Телемост».
3. Календарь получит новую встречу: в событии появятся ссылка, кнопка «Открыть» и данные для звонка по SIP.

<p align="center">
  <img src="docs/calendar-event.png" width="390" alt="Событие со ссылкой на встречу в Телемосте и данными для SIP">
</p>

После входа приложение можно закрыть: Календарь сам вызывает расширение. Удалять приложение не нужно, расширение находится внутри него. В приложении можно выбрать зал ожидания для новых встреч.

## Требования

- macOS 13 Ventura или новее, Mac на Apple Silicon или Intel: сборка универсальная.
- Рабочий аккаунт Яндекс 360 для бизнеса. Для личных аккаунтов API Телемоста отвечает ошибкой `ApiRestrictedToOrganizations`.

## Установка

1. Скачайте `TelemostCalendar.dmg` кнопкой выше или со страницы [Releases](https://github.com/roddylab/telemost-calendar/releases).
2. Откройте DMG и перетащите «Интеграция Яндекс Телемост в календарь MacOS» в «Программы».
3. Откройте приложение и нажмите «Войти через Яндекс».

Приложение подписано Developer ID и нотаризовано Apple, поэтому macOS открывает его без предупреждений.

## Конфиденциальность

Токен Яндекса хранится только на вашем Mac, и доступ к нему есть только у приложения и расширения. Приложение обращается только к `oauth.yandex.ru`, `cloud-api.yandex.net` и `login.yandex.ru`, не отправляет аналитику и не читает события календаря. Отозвать доступ можно в аккаунте Яндекса: «Безопасность», затем «Устройства и доступы».

## Неполадки

**В меню нет «Яндекс Телемоста».** Откройте приложение хотя бы раз и перезапустите Календарь. Проверить, видит ли система расширение:

```bash
pluginkit -m -p com.apple.calendar.virtualconference
```

**Календарь пишет «Время запроса истекло».** Так Календарь называет любую ошибку расширения. Если дело во входе или в типе аккаунта, сразу откроется приложение и объяснит, что сделать. Иначе проверьте интернет и нажмите «Повторить».

## Разработка

Сборка из исходников (Xcode 16 или новее): скопируйте `Config/Local.example.xcconfig` в `Config/Local.xcconfig`, впишите свою команду разработчика (`DEVELOPMENT_TEAM`) и выполните:

```bash
xcodebuild -project TelemostCalendar.xcodeproj -scheme TelemostCalendar -configuration Release -derivedDataPath build build
```

Тесты: `swift test --package-path Packages/TelemostKit`. Структура проекта описана в `project.yml` ([XcodeGen](https://github.com/yonaskolb/XcodeGen)). Выпуск собирается на Mac: `scripts/build-dmg.sh` подписывает DMG сертификатом Developer ID, `scripts/notarize.sh` нотаризует его, затем `gh release create vX.Y.Z` публикует DMG с текстом из CHANGELOG. В GitHub Actions та же сборка запускается только вручную (`.github/workflows/release.yml`).

## Оговорка

Неофициальное приложение, не связано с Яндексом. Яндекс и Телемост — товарные знаки их владельцев. Лицензия [MIT](LICENSE).
