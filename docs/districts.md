[← CivMods](../README.md) · [Русский](#ru) · [Steam Workshop](https://steamcommunity.com/sharedfiles/filedetails/?id=3855613539) · [Download ZIP](https://github.com/PhenomeNnN/CivMods/releases/download/collection-v1/DistrictResourcesMP-0.2.0.zip) · [Source](../DistrictResourcesMP/)

<img align="right" width="195" alt="Coexistence MP" src="../art/districts.svg">

# Coexistence MP · 0.2

<a id="en"></a>

## English

Place a district on a revealed iron deposit. When the game reports the resource removal and the new district together, the mod asks all clients to restore one unit of the resource on that tile.

1. Disable the original **Coexistence of Districts and Resources** on every computer.
2. Start a new game with Coexistence MP enabled. Sync Guard is optional.
3. Place a district over a resource and compare the host and guest maps at the next turn.

The game checks ownership and the district again before applying the change. A saved marker prevents duplicate restoration. Missing or separate events can leave the tile empty. Harvesting a resource on purpose should leave it harvested.

The mod adds harvest options for strategic and luxury resources and ley lines. Existing harvest rewards are preserved. Look for `DWRMP restore` in `Lua.log` to confirm that the restoration ran.

[Installation](../README.md) · [Report a bug](https://github.com/PhenomeNnN/CivMods/issues/new/choose)

---

<a id="ru"></a>

## Русский

Поставьте район на открытом месторождении железа. Если игра одновременно сообщит об удалении ресурса и размещении района, мод отправит всем участникам команду вернуть одну единицу ресурса на эту клетку.

1. Отключите исходный **Coexistence of Districts and Resources** на каждом компьютере.
2. Начните новую игру с Coexistence MP. Sync Guard можно подключить отдельно.
3. Поставьте район на ресурс и сравните карты хоста и гостя на следующем ходу.

Перед восстановлением игра повторно проверяет район и владельца. Сохранённая отметка защищает от дублирования. Если события пришли раздельно или одно потерялось, клетка может остаться пустой. При обычном сборе строителем ресурс должен исчезнуть.

Мод добавляет варианты сбора стратегических ресурсов, ресурсов роскоши и лей-линий. Существующие награды сохраняются. Успешное восстановление отмечается строкой `DWRMP restore` в `Lua.log`.

[Установка](../README.ru.md) · [Сообщить об ошибке](https://github.com/PhenomeNnN/CivMods/issues/new/choose)
