[← CivMods](../README.md) · [Русский](#ru) · [Steam Workshop](https://steamcommunity.com/sharedfiles/filedetails/?id=3855128366) · [Download ZIP](https://github.com/PhenomeNnN/CivMods/releases/download/collection-v1/MultiplayerSyncGuard-0.6.0.zip) · [Source](../MultiplayerSyncGuard/)

<img align="right" width="195" alt="Sync Guard" src="../art/sync.svg">

# Sync Guard · 0.6

<a id="en"></a>

## English

Start a fresh multiplayer game with the same version on every machine. The guest compares local state with the host. A missing resource under a new district or a missing Wetlands floodplain may be recoverable.

Press <kbd>Ctrl</kbd> + <kbd>Alt</kbd> + <kbd>F9</kbd> to cycle modes.

| Mode | Automatic response |
| --- | --- |
| Seamless · default | Request a snapshot if the mismatch repeats on the next turn |
| Balanced | Allow a full resync if the problem persists after a snapshot request |
| Strict | Allow a full resync after two consecutive mismatches in one category |
| Diagnostic | Log checks only. Database rules remain active |

Outside Diagnostic, guests can press <kbd>Ctrl</kbd> + <kbd>Alt</kbd> + <kbd>F8</kbd> twice within five seconds for a manual request. Automatic requests to the engine wait for the guest to end their turn.

A repair needs a prior matching check and a unique solution matching two host checksums. The guest verifies each change and can correct at most two tiles per check. The host map stays untouched. Desyncs and loading screens are still possible.

**Compatibility.** With Coexistence, Sync Guard resolves ambiguous harvest technology requirements. With Prehistoric Era, it removes up to 38 known duplicate AI research preferences. These rule changes also affect single-player games.

[Installation](../README.md) · [Report a bug](https://github.com/PhenomeNnN/CivMods/issues/new/choose)

---

<a id="ru"></a>

## Русский

Начните сетевую партию с одинаковой версией мода у всех участников. Гость сверяет состояние игры с хостом. Если под новым районом пропал ресурс или исчезла пойма Wetlands, мод может восстановить клетку.

Нажмите <kbd>Ctrl</kbd> + <kbd>Alt</kbd> + <kbd>F9</kbd> для смены режима.

| Режим | Реакция на расхождение |
| --- | --- |
| Seamless · по умолчанию | Запрос снимка при повторе на следующем ходу |
| Balanced | Возможна полная синхронизация, если проблема осталась после запроса снимка |
| Strict | Возможна полная синхронизация после двух расхождений подряд в одной категории |
| Diagnostic | Только запись в журнал. Правила базы данных сохраняются |

Вне Diagnostic гость может дважды за пять секунд нажать <kbd>Ctrl</kbd> + <kbd>Alt</kbd> + <kbd>F8</kbd> для ручного запроса. Автоматические запросы к движку отправляются при завершении хода гостя.

Для правки нужны предыдущая успешная сверка и единственный вариант, совпадающий с двумя контрольными суммами хоста. За одну проверку можно исправить до двух клеток. После каждой правки гость проверяет результат. Карта хоста остаётся без изменений. Рассинхроны и загрузочные экраны всё ещё возможны.

**Совместимость.** С Coexistence мод устраняет неоднозначный выбор технологии сбора, а с Prehistoric Era убирает до 38 известных дублей в приоритетах исследований ИИ. Эти изменения правил действуют и в одиночной игре.

[Установка](../README.ru.md) · [Сообщить об ошибке](https://github.com/PhenomeNnN/CivMods/issues/new/choose)
