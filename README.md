![CivMods · Civilization VI · Affectwave](art/cover.svg)

<p align="center">
<strong>English</strong> · <a href="README.ru.md">Русский</a> &nbsp; ◆ &nbsp;
<a href="https://github.com/PhenomeNnN/CivMods/releases/latest">Downloads</a> &nbsp; ◆ &nbsp;
<a href="https://github.com/PhenomeNnN/CivMods/issues/new/choose">Report a bug</a>
</p>

Three standalone mods for **Sid Meier’s Civilization VI**. Pick the ones you want. Coexistence MP and Sync Guard also work together.

<table>
<tr>
<td align="center" valign="top" width="33%">
<a href="docs/pantheons.md#en"><img width="100%" src="art/pantheons.svg" alt="Infinite Pantheons"></a>
<br><strong>Infinite Pantheons</strong> <code>1.0 β</code>
<p>Collect multiple belief bonuses before founding your pantheon.</p>
<a href="https://steamcommunity.com/sharedfiles/filedetails/?id=3855898435">Steam</a> · <a href="https://github.com/PhenomeNnN/CivMods/releases/download/collection-v1/InfinitePantheons-1.0-beta.zip"><strong>ZIP</strong></a> · <a href="docs/pantheons.md#en">Guide</a>
</td>
<td align="center" valign="top" width="33%">
<a href="docs/districts.md#en"><img width="100%" src="art/districts.svg" alt="Coexistence MP"></a>
<br><strong>Coexistence MP</strong> <code>0.2</code>
<p>Keep resources under districts in multiplayer games.</p>
<a href="https://steamcommunity.com/sharedfiles/filedetails/?id=3855613539">Steam</a> · <a href="https://github.com/PhenomeNnN/CivMods/releases/download/collection-v1/DistrictResourcesMP-0.2.0.zip"><strong>ZIP</strong></a> · <a href="docs/districts.md#en">Guide</a>
</td>
<td align="center" valign="top" width="33%">
<a href="docs/sync.md#en"><img width="100%" src="art/sync.svg" alt="Sync Guard"></a>
<br><strong>Sync Guard</strong> <code>0.6</code>
<p>Check the host’s map and repair verified tile differences.</p>
<a href="https://steamcommunity.com/sharedfiles/filedetails/?id=3855128366">Steam</a> · <a href="https://github.com/PhenomeNnN/CivMods/releases/download/collection-v1/MultiplayerSyncGuard-0.6.0.zip"><strong>ZIP</strong></a> · <a href="docs/sync.md#en">Guide</a>
</td>
</tr>
</table>

## Installation

**Steam Workshop** · Follow a Steam link above, subscribe and wait for the download. Restart the game and enable the mod under **Additional Content → Mods**.

**ZIP · Windows** · Extract the individual mod ZIP into the folder below. Each mod folder should contain its own `.modinfo` file.

```text
Documents\My Games\Sid Meier's Civilization VI\Mods\
├── InfinitePantheons\InfinitePantheons.modinfo
├── DistrictResourcesMP\DistrictResourcesMP.modinfo
└── MultiplayerSyncGuard\MultiplayerSyncGuard.modinfo
```

> [!IMPORTANT]
> Keep only one copy of each mod. For multiplayer, match versions across all players and start a new game. Workshop releases can differ from GitHub builds.

## Before turn one

| Mod | What to check |
| --- | --- |
| [Infinite Pantheons](InfinitePantheons/) | Disable Pantheon Exploit Hotfix. Free settlers and builders require Gathering Storm rules. |
| [Coexistence MP](DistrictResourcesMP/) | Disable the original Coexistence of Districts and Resources. |
| [Sync Guard](MultiplayerSyncGuard/) | Start in Seamless mode. To switch modes press <kbd>Ctrl</kbd> + <kbd>Alt</kbd> + <kbd>F9</kbd>. |

Local tests cover rules data and simulated Lua events. Live multiplayer behavior still needs verification.

[Testing and packaging](docs/development.md) · [Credits](CREDITS.md) · [Release history](https://github.com/PhenomeNnN/CivMods/releases)
