const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { lua, lauxlib, lualib, to_luastring, to_jsstring } = require('fengari');
const { XMLParser, XMLValidator } = require('fast-xml-parser');
const root = path.join(__dirname, '..', 'MultiplayerSyncGuard');
const read = file => fs.readFileSync(path.join(root, file), 'utf8');
const manifest = read('MultiplayerSyncGuard.modinfo');
assert.equal(XMLValidator.validate(manifest), true);
const info = new XMLParser({ ignoreAttributes: false }).parse(manifest).Mod;
assert.equal(info['@_version'], '6');
assert.match(info.Properties.Name, /0\.6$/);
const keys = new XMLParser({ignoreAttributes:false}).parse(read('Input.xml')).GameInfo;
assert.deepEqual(keys.InputActions.InsertOrIgnore.map(x=>x['@_ActionId']), ['MPG_Resync','MPG_Mode']);
assert.deepEqual(keys.InputActionDefaultGestures.InsertOrIgnore.map(x=>x['@_GestureData'].slice(-2)), ['F8','F9']);
const [base, ai, stamp, ...adapters] = info.InGameActions.UpdateDatabase;
assert.equal(ai.File,'MPG_Openings.sql');
assert.equal(ai.Criteria,'MPG_Prehistoric');
assert.equal(ai.Properties.LoadOrder,100000001);
assert.equal(stamp.File,'MPG_CoexistMP.sql');
assert.equal(stamp.Criteria,'MPG_CoexistMP');
assert.equal(base.File, 'MPG_Version.sql');
assert.equal(info.InGameActions.ImportFiles.File, 'MPG_Repair.lua');
assert.deepEqual(adapters.map(a=>a.Criteria),['MPG_Coexist','MPG_CoexistMP']);
for (const action of adapters) {
  assert.equal(action.File,'MPG_Harvest.sql');
  assert.equal(action.Properties.LoadOrder,114515);
  assert(info.ActionCriteria.Criteria.some(c=>c['@_id']===action.Criteria && c.ModInUse));
}
for (const file of info.Files.File) {
  const contents = read(file);
  if (file.endsWith('.xml')) assert.equal(XMLValidator.validate(contents), true);
}
assert.equal(info.InGameActions.AddGameplayScripts.File, 'MPG_Core.lua');
assert.equal(info.InGameActions.AddUserInterfaces.File, 'MPG_Network.xml');
function verify(source) {
  const state = lauxlib.luaL_newstate();
  lualib.luaL_openlibs(state);
  if (lauxlib.luaL_loadbuffer(state, to_luastring(source), null, to_luastring('sync-guard')) !== lua.LUA_OK ||
      lua.lua_pcall(state, 0, 0, 0) !== lua.LUA_OK) {
    throw new Error(to_jsstring(lua.lua_tostring(state, -1)));
  }
}
const setup = [
  'local repair = ' + JSON.stringify(read('MPG_Repair.lua')),
  'local core = ' + JSON.stringify(read('MPG_Core.lua')),
  'local ui = ' + JSON.stringify(read('MPG_Network.lua')),
].join('\n');
const fixture = fs.readFileSync(path.join(__dirname, 'sync-guard.lua'), 'utf8');
verify(setup + '\n' + fixture);
verify(setup + '\n' + fixture.split('assert(not peer(')[0] + '\n'
  + fs.readFileSync(path.join(__dirname, 'sync-repairs.lua'), 'utf8'));
// Optional read-only check against an installed ruleset. GameInfo creates Index
// at runtime, so use deterministic synthetic indices only for this fixture.
if (process.argv[2]) {
  const db = new (require('node:sqlite').DatabaseSync)(process.argv[2], {readOnly: true});
  const specs = read('MPG_Core.lua').split('for _, spec in ipairs({')[1].split('}) do')[0];
  const rows = {};
  let tablesChecked = 0;
  for (const match of specs.matchAll(/\{([^{}]+)\}/g)) {
    const [table, ...columns] = JSON.parse('[' + match[1] + ']');
    tablesChecked++;
    const fields = columns.filter(x => x !== 'Index');
    const available = db.prepare('PRAGMA table_info(' + table + ')').all().map(row => row.name);
    if (!available.length && table === 'RSTFlavors') continue;
    for (const field of fields) assert(available.includes(field), table + '.' + field);
    rows[table] = db.prepare('SELECT ' + fields.join(',') + ' FROM ' + table).all();
  }
  db.close();
  assert.equal(tablesChecked, 35);
  const data = Object.entries(rows).map(([name, list]) => name + '={' +
    list.map((row, i) => '{Index=' + i + ',' + Object.entries(row).filter(([,v]) => v !== null)
      .map(([k,v]) => k + '=' + JSON.stringify(v)).join(',') + '}').join(',') + '}').join(',\n');
  verify(setup + '\nlocal tables = {' + data + '}\n' +
    fixture.split('assert(not peer(')[0].replace('local function log(message)', `
      gameInfo.RSTFlavors = nil
      for name, rows in pairs(tables) do
        gameInfo[name] = function()
          local i = 0
          return function() i = i + 1; return rows[id == 0 and i or #rows + 1 - i] end
        end
      end
      local function log(message)
        if message:find("MPG skipped ") then
          assert(not tables.RSTFlavors and message:find("MPG skipped RSTFlavors "), message)
        end
    `) + `
      local a, b = peer(0), peer(1)
      checkpoint(a,b)
      assert(#b.shared.MPG_Checkpoints[0].differences == 0)
    `);
  console.log('PASS: database fields and reversed rule order, tables:', Object.keys(rows).length, 'rows:', Object.values(rows).flat().length);
}
