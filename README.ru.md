![CivMods · Civilization VI · Affectwave](art/cover.svg)

<p align="center">
<a href="README.md">English</a> · <strong>Русский</strong> &nbsp; ◆ &nbsp;
<a href="https://github.com/PhenomeNnN/CivMods/releases/latest">Скачать моды</a> &nbsp; ◆ &nbsp;
<a href="https://github.com/PhenomeNnN/CivMods/issues/new/choose">Сообщить об ошибке</a>
</p>

Три самостоятельных мода для **Sid Meier’s Civilization VI**. Выберите любой из них. Coexistence MP и Sync Guard можно использовать вместе.

<table>
<tr>
<td align="center" valign="top" width="33%">
<a href="docs/pantheons.md#ru"><img width="100%" src="art/pantheons.svg" alt="Infinite Pantheons"></a>
<br><strong>Infinite Pantheons</strong> <code>1.0 β</code>
<p>Получайте бонусы разных верований до основания пантеона.</p>
<a href="https://steamcommunity.com/sharedfiles/filedetails/?id=3855898435">Steam</a> · <a href="https://github.com/PhenomeNnN/CivMods/releases/download/collection-v1/InfinitePantheons-1.0-beta.zip"><strong>ZIP</strong></a> · <a href="docs/pantheons.md#ru">Гайд</a>
</td>
<td align="center" valign="top" width="33%">
<a href="docs/districts.md#ru"><img width="100%" src="art/districts.svg" alt="Coexistence MP"></a>
<br><strong>Coexistence MP</strong> <code>0.2</code>
<p>Сохраняйте ресурсы под районами в сетевой игре.</p>
<a href="https://steamcommunity.com/sharedfiles/filedetails/?id=3855613539">Steam</a> · <a href="https://github.com/PhenomeNnN/CivMods/releases/download/collection-v1/DistrictResourcesMP-0.2.0.zip"><strong>ZIP</strong></a> · <a href="docs/districts.md#ru">Гайд</a>
</td>
<td align="center" valign="top" width="33%">
<a href="docs/sync.md#ru"><img width="100%" src="art/sync.svg" alt="Sync Guard"></a>
<br><strong>Sync Guard</strong> <code>0.6</code>
<p>Сверяйте карту с хостом и исправляйте расхождения на клетках.</p>
<a href="https://steamcommunity.com/sharedfiles/filedetails/?id=3855128366">Steam</a> · <a href="https://github.com/PhenomeNnN/CivMods/releases/download/collection-v1/MultiplayerSyncGuard-0.6.0.zip"><strong>ZIP</strong></a> · <a href="docs/sync.md#ru">Гайд</a>
</td>
</tr>
</table>

## Установка

**Steam Workshop** · Откройте Steam на карточке мода, нажмите «Подписаться» и дождитесь загрузки. Перезапустите игру и включите мод в меню «Дополнительный контент» → «Моды».

**ZIP · Windows** · Распакуйте архив нужного мода в папку ниже. В каждой папке мода должен лежать файл `.modinfo`.

```text
Documents\My Games\Sid Meier's Civilization VI\Mods\
├── InfinitePantheons\InfinitePantheons.modinfo
├── DistrictResourcesMP\DistrictResourcesMP.modinfo
└── MultiplayerSyncGuard\MultiplayerSyncGuard.modinfo
```

> [!IMPORTANT]
> Оставьте одну копию каждого мода. Для сетевой партии сверьте версии у всех игроков и начните новую игру. Номер версии в Steam может отличаться от версии на GitHub.

## Перед первым ходом

| Мод | Что проверить |
| --- | --- |
| [Infinite Pantheons](InfinitePantheons/) | Отключите Pantheon Exploit Hotfix. Бесплатные поселенцы и строители доступны с правилами Gathering Storm. |
| [Coexistence MP](DistrictResourcesMP/) | Отключите исходный Coexistence of Districts and Resources. |
| [Sync Guard](MultiplayerSyncGuard/) | Начните с режима Seamless. Для смены режима нажмите <kbd>Ctrl</kbd> + <kbd>Alt</kbd> + <kbd>F9</kbd>. |

Проверены игровые данные и симуляции Lua. Поведение в реальной сетевой партии ещё требует проверки.

[Тесты и сборка](docs/development.md) · [Авторы и источники](CREDITS.md) · [История выпусков](https://github.com/PhenomeNnN/CivMods/releases)
