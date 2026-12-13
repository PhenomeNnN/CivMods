const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { lua, lauxlib, lualib, to_luastring, to_jsstring } = require('fengari');
const { XMLParser, XMLValidator } = require('fast-xml-parser');

const root = path.join(__dirname, '..', 'DistrictResourcesMP');
const read = file => fs.readFileSync(path.join(root, file), 'utf8');
const manifest = read('DistrictResourcesMP.modinfo');
assert.equal(XMLValidator.validate(manifest), true);
assert.equal(XMLValidator.validate(read('UI/DWRMP_Observer.xml')), true);
const info = new XMLParser({ ignoreAttributes: false }).parse(manifest).Mod;
assert.equal(info.Blocks.Mod['@_id'], 'dbba139e-6e0a-48c7-ac0f-eea71e4d5dac');
for (const file of info.Files.File) assert.ok(fs.statSync(path.join(root, file)).isFile());

const state = lauxlib.luaL_newstate();
lualib.luaL_openlibs(state);
const source = [
  `local gameplaySource = ${JSON.stringify(read('Scripts/DWRMP_Restore.lua'))}`,
  `local observerSource = ${JSON.stringify(read('UI/DWRMP_Observer.lua'))}`,
  fs.readFileSync(path.join(__dirname, 'district-resources-mp.lua'), 'utf8'),
].join('\n');
const loaded = lauxlib.luaL_loadbuffer(state, to_luastring(source), null, to_luastring('district resources MP'));
if (loaded !== lua.LUA_OK || lua.lua_pcall(state, 0, 0, 0) !== lua.LUA_OK) {
  throw new Error(to_jsstring(lua.lua_tostring(state, -1)));
}
