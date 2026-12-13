// Load the real chooser with its type hints removed. No game source is packaged.
const fs = require('fs'), path = require('path');
const {lua,lualib,lauxlib,to_luastring,to_jsstring}=require("fengari");
const read=name=>fs.readFileSync(name,'utf8').replace(/^\uFEFF/,'');
const base = read(path.join(process.argv[2],"Base/Assets/UI/Choosers/PantheonChooser.lua"))
  .replace(/:(table|number|boolean|string)\b/g,'');
const L=lauxlib.luaL_newstate(); lualib.luaL_openlibs(L);
for (const part of [read("tests/pantheons.lua"),read("InfinitePantheons/AWIP_Gameplay.lua"),base,
                    read("InfinitePantheons/AWIP_Chooser.lua"),"checkChooser()"]) {
    if (lauxlib.luaL_dostring(L,to_luastring(part))!==lua.LUA_OK)
        throw Error(to_jsstring(lua.lua_tostring(L,-1)));
}
console.log("Ctrl, repeat, immediate confirmation, guards and Prehistoric Era events passed.");
