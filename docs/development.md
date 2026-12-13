[← CivMods](../README.md) · [Русский](#ru)

# Tests and packaging

The three top-level mod folders contain the game files. Each `.modinfo` is the package manifest. Node.js and Python are only needed for development.

## Local checks

Tested with Node.js 22 and Python 3.12. Run from the repository root.

```sh
npm ci --ignore-scripts
npm test
python tests/sync-harvest.py
python tools/package_mods.py
```

The Lua simulations cover district placement, duplicate notifications, host and guest comparisons, recovery modes and tile repairs. The SQL test checks harvest behavior with two row orders. The packager validates manifests, writes one ZIP per mod in `packages/` and checks every archived file against its source.

## Checks with Civilization VI installed

Set the game directory and the path to a **base-game** DebugGameplay.sqlite from a clean game. The Python checks work on an in-memory copy. The chooser test reads the installed Lua file. Game files stay local.

```powershell
$game = "C:\Program Files (x86)\Steam\steamapps\common\Sid Meier's Civilization VI"
$db = "$env:LOCALAPPDATA\Firaxis Games\Sid Meier's Civilization VI\Cache\DebugGameplay.sqlite"
node tests/pantheons.cjs "$game"
python tests/pantheons.py "$game" "$db"
python tests/sync-harvest.py --db "$db"
```

The first command simulates button clicks, Esc timing and final confirmation. The second checks belief mappings for the base game and Gathering Storm using the installed expansion XML. The third checks harvest results against the selected database.

<a id="ru"></a>

## Проверка и сборка

В трёх папках модов лежат игровые файлы. Для установки достаточно одного ZIP. Для разработки использовались Node.js 22 и Python 3.12.

Выполните первый блок команд из корня репозитория. Тесты проверяют обработку событий при размещении районов, сетевую сверку, режимы восстановления и правила сбора ресурсов. Скрипт сборки проверяет манифесты и создаёт три отдельных архива в `packages/`. Содержимое каждого архива сверяется с исходниками.

Для второго блока укажите путь к установленной игре и базе DebugGameplay.sqlite из чистой партии с базовыми правилами. Для проверки Gathering Storm понадобятся файлы дополнения. Тесты читают данные локально и вносят изменения только в копию базы в памяти.

Для проверки в игре создайте отдельную партию. Сравните результаты у хоста и гостя до и после следующего хода. Для пантеонов проверьте повторный выбор, а затем основание пантеона и загрузку сохранения.
